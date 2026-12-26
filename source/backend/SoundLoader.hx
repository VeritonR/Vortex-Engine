package backend;

import openfl.media.Sound;

#if sys
import sys.FileSystem;
import sys.thread.Deque;
import sys.thread.Mutex;
import sys.thread.Thread;
#end

/**
 * Loads sound files without stopping the game while their files are read.
 *
 * The file is read by another thread, and whoever asked for the sound is called with it when it's ready. Turning it into raw audio
 * is done by the game's own thread: lime's code that does it can't run on two threads at once (it can freeze the whole game,
 * see `LoadingState.readFiles`), and the game's thread uses it all the time.
 *
 * That takes a good fraction of a second for a whole song, so what's only heard for a moment (the previews of the Freeplay menu)
 * can be loaded with `stream` instead: the sound is played straight from its file, turned into audio a bit at a time while it plays,
 * and it's ready on the next frame whatever its size.
 *
 * It's for sounds that are asked for in the middle of a menu (the songs of the Freeplay menus), not for what a state loads before showing up.
 * What's loaded goes to the same place the sounds loaded by `Paths` are kept in, so asking for it again there is instant
 * (not the streamed ones: a song played from that place has to be all there).
 */
class SoundLoader
{

	#if (windows && cpp && lime)
	static var lastMusicDecode:{
		path:String,
		modified:Float,
		size:Int,
		sound:cpp.vm.WeakRef<Sound>
	} = null;
	#end

	public static function decodeMusicFile(path:String):Sound
	{
		#if (windows && cpp && lime)

		// Only optimize music files.
		if(path == null ||
			('/' + path.replace('\\', '/'))
			.toLowerCase().indexOf('/music/') == -1)
		{
			return Sound.fromFile(path);
		}

		var fullPath:String = null;
		var modified:Float = 0;
		var size:Int = 0;

		try
		{
			fullPath = sys.FileSystem.fullPath(path);

			var stat = sys.FileSystem.stat(fullPath);

			modified = stat.mtime.getTime();
			size = stat.size;

			if(lastMusicDecode != null
				&& lastMusicDecode.path == fullPath
				&& lastMusicDecode.modified == modified
				&& lastMusicDecode.size == size)
			{
				var cached:Sound = lastMusicDecode.sound.get();

				if(cached != null)
				{
					var source:lime.media.AudioBuffer =
						@:privateAccess cached.__buffer;

					if(source != null
						&& source.src == null
						&& source.data != null
						&& source.data.length > 0)
					{
						var buffer = new lime.media.AudioBuffer();

						buffer.channels = source.channels;
						buffer.sampleRate = source.sampleRate;
						buffer.bitsPerSample = source.bitsPerSample;

						// Independent copy of the decoded PCM.
						buffer.data = lime.utils.UInt8Array.fromBytes(
							source.data.toBytes().sub(
								source.data.byteOffset,
								source.data.byteLength
							)
						);

						var sound:Sound =
							Sound.fromAudioBuffer(buffer);

						lastMusicDecode.sound =
							new cpp.vm.WeakRef<Sound>(sound);

						return sound;
					}
				}
			}
		}
		catch(e:Dynamic)
		{
			// Fall back to the original decoding method.
			fullPath = null;
		}

		var sound:Sound = Sound.fromFile(path);

		if(sound != null && fullPath != null)
		{
			lastMusicDecode = {
				path: fullPath,
				modified: modified,
				size: size,
				sound: new cpp.vm.WeakRef<Sound>(sound)
			};
		}

		return sound;

		#else
		return Sound.fromFile(path);
		#end
	}
	/**
	 * If these bytes are a sound lime can decode: an empty or broken audio file crashes the game inside lime itself, where nothing
	 * can catch it (a mod with a "Voices.ogg" of 0 bytes, Vs Tails.exe's Chasing). OGG (Vorbis), WAV, MP3 and FLAC are let through.
	 */
	public static function validBytes(bytes:haxe.io.Bytes):Bool
	{
		if(bytes == null || bytes.length < 64) return false;

		var head:String = bytes.getString(0, 4);
		if(head == 'OggS')
		{
			// (an OGG of something else than Vorbis, like Opus, isn't one lime can decode either)
			var start:String = bytes.getString(0, Std.int(Math.min(bytes.length, 128)));
			return start.indexOf('vorbis') > -1;
		}
		if(head == 'RIFF' || head == 'fLaC' || head.substr(0, 3) == 'ID3') return true;
		return bytes.get(0) == 0xFF && (bytes.get(1) & 0xE0) == 0xE0; //an MP3 frame
	}

	/**
	 * The same, reading the start of a file (see `validBytes()`). A file that isn't there isn't one either.
	 */
	public static function validFile(file:String):Bool
	{
		try
		{
			if(file == null || !FileSystem.exists(file) || FileSystem.isDirectory(file)) return false;
			var input = sys.io.File.read(file, true);
			var bytes:haxe.io.Bytes = haxe.io.Bytes.alloc(128);
			var read:Int = 0;
			try
			{
				read = input.readBytes(bytes, 0, 128);
			}
			catch(e:Dynamic) {}
			input.close();
			if(read < 64) return false;
			return validBytes(bytes.sub(0, read));
		}
		catch(e:Dynamic)
		{
			return false;
		}
	}

	/**
	 * If a file can be played straight from it: an OGG with only its audio. An OGG video (a picture stream with the sound, which some
	 * mods have as a song's "Inst.ogg": Hypno's Lullaby's Ingrained) froze the game for good when played from the file, so it's
	 * loaded whole, the way songs are.
	 */
	public static function streamable(file:String):Bool
	{
		try
		{
			var input = sys.io.File.read(file, true);
			var bytes:haxe.io.Bytes = haxe.io.Bytes.alloc(64);
			var read:Int = 0;
			try read = input.readBytes(bytes, 0, 64) catch(e:Dynamic) {}
			input.close();
			if(read < 40 || bytes.getString(0, 4) != 'OggS') return false;

			// the first page of the file is its first stream's header, which has to be the Vorbis one
			var start:Int = 27 + bytes.get(26);
			return start + 7 <= read && bytes.get(start) == 1 && bytes.getString(start + 1, 6) == 'vorbis';
		}
		catch(e:Dynamic) {}
		return false;
	}

	/**
	 * Takes a sound out of flixel's list and groups, before it's destroyed: one destroyed while still in them crashed the game on
	 * the next change of screen, or when flixel reused it for another sound ("Null Object Reference" in FlxSound).
	 */
	public static function forget(sound:FlxSound):Void
	{
		if(sound == null) return;
		FlxG.sound.defaultSoundGroup.remove(sound);
		FlxG.sound.defaultMusicGroup.remove(sound);
		FlxG.sound.list.remove(sound, true);
		if(FlxG.sound.music == sound) FlxG.sound.music = null;
	}

	/**
	 * The sounds scripts destroyed themselves (`sound.destroy()`, which leaves them in flixel's list) are taken out of it every frame.
	 */
	public static function guardDestroyedSounds():Void
	{
		FlxG.signals.postUpdate.add(function()
		{
			var music:FlxSound = FlxG.sound.music;
			if(music != null && destroyed(music)) FlxG.sound.music = null;
			var gone:Array<FlxSound> = null;
			for (sound in FlxG.sound.list.members)
				if(sound != null && destroyed(sound))
				{
					if(gone == null) gone = [];
					gone.push(sound);
				}
			if(gone != null)
				for (sound in gone)
				{
					@:privateAccess FlxG.sound.defaultSoundGroup.sounds.remove(sound);
					@:privateAccess FlxG.sound.defaultMusicGroup.sounds.remove(sound);
					FlxG.sound.list.remove(sound, true);
				}
		});
	}

	static inline function destroyed(sound:FlxSound):Bool
		return @:privateAccess sound._transform == null;

	/**
	 * Keeps a sound that has no audio (yet) from being given to another one. Flixel counts a sound that never loaded any as free
	 * (`exists` false), and the next `FlxG.sound.play()` loads its own audio into it: a song's voices it doesn't have got the countdown's
	 * sound, and played it again when the song started ("intro2" twice, "introGo" twice). It still plays nothing until it's given audio.
	 */
	public static function keepEmpty(sound:FlxSound):FlxSound
	{
		if(sound != null && !sound.exists && !destroyed(sound)) sound.exists = true;
		return sound;
	}

	/**
	 * If a sound was destroyed (by a script, `sound.destroy()`): it can't be used anymore.
	 */
	public static function isDestroyed(sound:FlxSound):Bool
		return sound != null && destroyed(sound);

	/**
	 * Keeps a track of a song where another one of it is: playing or paused, its time and its speed. Its volume is its own. Called on
	 * every frame. One shorter than the song stops at its end (a sound sent past it closes the game).
	 */
	public static function followTrack(track:FlxSound, lead:FlxSound):Void
	{
		if(track == null || lead == null || destroyed(track)) return;

		#if FLX_PITCH if(track.pitch != lead.pitch) track.pitch = lead.pitch; #end
		var time:Float = lead.time;
		if(!lead.playing || time >= track.length - 20)
		{
			if(track.playing) track.pause();
		}
		else if(!track.playing)
		{
			track.time = time; //(a paused one goes on from its own time, whatever play() is given)
			track.play(false, time);
		}
		else if(Math.abs(track.time - time) > 30) track.time = time;
	}

	static function warnInvalid(file:String):Void
		trace('The sound "$file" is empty or is not one that can be played: it was left out');

	#if sys
	static var jobs:Deque<{id:Int, file:String}> = null;
	static var results:Deque<{id:Int, file:String, bytes:haxe.io.Bytes}> = null;
	static var lock:Mutex = null;
	static var worker:Thread = null;

	// read by the loading thread too, always with the lock
	static var cancelled:Map<Int, Bool> = [];

	// the ones loaded with `stream`, opened by the game's thread on the next frame (if still wanted by then)
	static var streams:Array<{id:Int, file:String}> = [];
	#end

	static var callbacks:Map<Int, Sound->Void> = [];
	static var lastId:Int = 0;
	static var hooked:Bool = false;

	/**
	 * The file a sound would be loaded from, the same way `Paths.returnSound()` finds it. It may not exist.
	 * The current mod has to be the one the sound is looked for in when this is called, it doesn't matter after that.
	 */
	public static function getFile(key:String, ?path:String, modsAllowed:Bool = true):String
	{
		return Paths.getPath(Language.getFileTranslation(key) + '.${Paths.SOUND_EXT}', SOUND, path, modsAllowed);
	}

	/**
	 * If the sound of a file can be had right away: it was already loaded, or there's no such file (and so nothing to wait for).
	 */
	public static function isReady(file:String):Bool
	{
		if(file == null || Paths.currentTrackedSounds.exists(file)) return true;
		#if sys
		return !FileSystem.exists(file);
		#else
		return true;
		#end
	}

	/**
	 * Loads the sound of a file (see `getFile()`) and calls a function with it, with null if the file doesn't exist or couldn't be read.
	 * The function is called from the game's own thread: right away if the sound was already loaded, on a later frame otherwise.
	 *
	 * @return A number to give to `cancel()` if the sound isn't wanted anymore, 0 if the function was already called.
	 */
	public static function load(file:String, callback:Sound->Void, stream:Bool = false):Int
	{
		if(file == null)
		{
			callback(null);
			return 0;
		}

		if(Paths.currentTrackedSounds.exists(file))
		{
			Paths.localTrackedAssets.push(file);
			callback(Paths.currentTrackedSounds.get(file));
			return 0;
		}

		#if sys
		if(!FileSystem.exists(file))
		{
			callback(null);
			return 0;
		}

		start();

		var id:Int = ++lastId;
		callbacks.set(id, callback);
		if(stream && streamable(file)) streams.push({id: id, file: file});
		else jobs.add({id: id, file: file});
		return id;
		#else
		var sound:Sound = openfl.utils.Assets.exists(file, SOUND) ? openfl.utils.Assets.getSound(file) : null;
		if(sound != null)
		{
			Paths.currentTrackedSounds.set(file, sound);
			Paths.localTrackedAssets.push(file);
		}
		callback(sound);
		return 0;
		#end
	}

	/**
	 * Loads several files and calls a function when all of them are done, with their sounds in the same order (null for the ones that failed
	 * and for the files that were given as null).
	 *
	 * @return The numbers of the sounds that are being waited for, to give to `cancelAll()`.
	 */
	public static function loadAll(files:Array<String>, callback:Array<Sound>->Void):Array<Int>
	{
		var sounds:Array<Sound> = [for (file in files) null];
		var ids:Array<Int> = [];
		var missing:Int = files.length;
		var started:Bool = false;

		function done():Void
		{
			missing--;
			if(missing < 1 && started) callback(sounds);
		}

		for (num => file in files)
		{
			var id:Int = load(file, function(sound:Sound)
			{
				sounds[num] = sound;
				done();
			});
			if(id != 0) ids.push(id);
		}

		// the ones that were ready called back before the loop was over
		started = true;
		if(missing < 1) callback(sounds);
		return ids;
	}

	/**
	 * Gives up on a sound that was asked for: its function isn't called, and if it wasn't being read yet it isn't even loaded.
	 */
	public static function cancel(id:Int):Void
	{
		if(id == 0 || !callbacks.exists(id)) return;

		callbacks.remove(id);
		#if sys
		lock.acquire();
		cancelled.set(id, true);
		lock.release();
		#end
	}

	public static function cancelAll(ids:Array<Int>):Void
	{
		if(ids == null) return;
		for (id in ids)
			cancel(id);
	}

	#if sys
	static function start():Void
	{
		if(worker == null)
		{
			jobs = new Deque();
			results = new Deque();
			lock = new Mutex();
			worker = Thread.create(work);
		}

		if(!hooked)
		{
			hooked = true;
			FlxG.signals.preUpdate.add(deliver);
		}
	}

	// The loading thread: one file at a time, in the order they were asked for
	static function work():Void
	{
		while(true)
		{
			var job = jobs.pop(true);
			if(job == null) continue;

			lock.acquire();
			var unwanted:Bool = cancelled.exists(job.id);
			if(unwanted) cancelled.remove(job.id);
			lock.release();
			if(unwanted) continue;

			var bytes:haxe.io.Bytes = null;
			try
			{
				bytes = sys.io.File.getBytes(job.file);
			}
			catch(e:Dynamic)
			{
				trace('Could not read the sound "${job.file}": $e');
			}
			results.add({id: job.id, file: job.file, bytes: bytes});
		}
	}

	// On the game's thread: hands the sounds that got ready to who asked for them
	static function deliver():Void
	{
		// the streamed ones: only the ones still wanted (a menu scrolled through quickly gives up on most of them)
		if(streams.length > 0)
		{
			var opening = streams;
			streams = [];
			for (job in opening)
			{
				var callback = callbacks.get(job.id);
				if(callback == null)
				{
					// Streams never enter the worker queue, so it can't consume this ID.
					lock.acquire();
					cancelled.remove(job.id);
					lock.release();
					continue;
				}
				callbacks.remove(job.id);
				callback(openStream(job.file));
			}
		}

		while(true)
		{
			var result = results.pop(false);
			if(result == null) break;

			var callback:Sound->Void = callbacks.get(result.id);
			if(callback == null)
			{
				// given up on while it was being read: it isn't kept, and there's nothing left to tell the loading thread about it
				lock.acquire();
				cancelled.remove(result.id);
				lock.release();
				continue;
			}
			callbacks.remove(result.id);

			var sound:Sound = null;
			if(Paths.currentTrackedSounds.exists(result.file)) sound = Paths.currentTrackedSounds.get(result.file);
			else if(result.bytes != null && !validBytes(result.bytes)) warnInvalid(result.file);
			else if(result.bytes != null)
			{
				try
				{
					var buffer:lime.media.AudioBuffer = lime.media.AudioBuffer.fromBytes(result.bytes);
					if(buffer != null) sound = Sound.fromAudioBuffer(buffer);
				}
				catch(e:Dynamic)
				{
					trace('Could not load the sound "${result.file}": $e');
				}
			}

			if(sound != null)
			{
				if(!Paths.currentTrackedSounds.exists(result.file)) Paths.currentTrackedSounds.set(result.file, sound);
				Paths.localTrackedAssets.push(result.file);
				callback(Paths.currentTrackedSounds.get(result.file));
			}
			else callback(null);
		}
	}

	// The files of the sounds played straight from them, for as long as those are around
	static var streamFiles:haxe.ds.WeakMap<lime.media.AudioBuffer, String> = new haxe.ds.WeakMap();

	/**
	 * The file a sound is played straight from, null for one loaded whole.
	 */
	public static function streamFileOf(buffer:lime.media.AudioBuffer):String return (buffer != null) ? streamFiles.get(buffer) : null;

	/**
	 * Gives a sound played straight from its file (see `Paths.songStreamFile()`) all of its raw audio too, for what reads the whole of it:
	 * the waveforms of V-Slice scripts. It keeps playing from the file, the audio is only read. Nothing for a sound loaded whole, or one
	 * given it already. It stops the game for a fraction of a second: the bars that move to the music only read what's playing
	 * (see `funkin.audio.visualize.ScriptAnalyzer`).
	 */
	public static function fillStreamData(sound:Sound):Void
	{
		#if lime_vorbis
		if(sound != null) @:privateAccess fillBuffer(sound.__buffer);
		#end
	}

	public static function fillBuffer(buffer:lime.media.AudioBuffer):Void
	{
		#if lime_vorbis
		@:privateAccess if(buffer == null || buffer.data != null || buffer.__srcVorbisFile == null) return;

		@:privateAccess var vorbis:lime.media.vorbis.VorbisFile = buffer.__srcVorbisFile;
		var length:Int = Std.int(haxe.Int64.toInt(vorbis.pcmTotal()) * buffer.channels * (buffer.bitsPerSample / 8));
		if(length <= 0) return;

		// (from the start of the file to its end, then back where the stream was: what's playing was already read from there)
		var was:haxe.Int64 = vorbis.pcmTell();
		var data:lime.utils.UInt8Array = new lime.utils.UInt8Array(length);
		vorbis.pcmSeek(0);
		var total:Int = 0;
		while(total < length)
		{
			var read:Int = vorbis.read(data.buffer, total, Std.int(Math.min(65536, length - total)));
			if(read <= 0) break;
			total += read;
		}
		vorbis.pcmSeek(was);
		buffer.data = data;
		#end
	}

	/**
	 * The last sounds played straight from their files and their files, for the test runs that tell what played (`--events`, see
	 * TestWatch): those aren't on Paths' list of sounds. Null (nothing kept) unless one asks for it.
	 */
	public static var recentStreams:Array<{sound:Sound, file:String}> = null;

	// A sound played straight from its file (only OGG files can be, the others are loaded whole). On the game's thread, like all of lime's
	@:allow(backend.MenuMusic)
	@:allow(backend.Paths)
	static function openStream(file:String):Sound
	{
		if(!validFile(file))
		{
			warnInvalid(file);
			return null;
		}
		try
		{
			#if lime_vorbis
			if(file.toLowerCase().endsWith('.ogg'))
			{
				var buffer:lime.media.AudioBuffer = lime.media.AudioBuffer.fromVorbisFile(lime.media.vorbis.VorbisFile.fromFile(MobileStorage.forLime(file)));
				if(buffer != null)
				{
					streamFiles.set(buffer, file);
					var sound:Sound = Sound.fromAudioBuffer(buffer);
					if(recentStreams != null)
					{
						recentStreams.push({sound: sound, file: file});
						if(recentStreams.length > 8) recentStreams.shift();
					}
					return sound;
				}
			}
			#end
			return Sound.fromFile(backend.MobileStorage.forLime(file));
		}
		catch(e:Dynamic)
		{
			trace('Could not open the sound "$file": $e');
		}
		return null;
	}
	#end
}
