package funkin.audio;

import openfl.media.Sound;

/**
 * V-Slice's sound class: a regular sound, with the shortcuts scripts use to play things.
 * Sounds can be given as what `funkin.Paths` returns or as their path inside the sounds folder.
 */
class FunkinSound extends FlxSound
{
	/**
	 * If it was paused (and not stopped), like V-Slice's.
	 */
	public var paused(get, never):Bool;
	function get_paused():Bool return @:privateAccess this._paused;

	/**
	 * Makes a sound the game's music (`FlxG.sound.music`), like V-Slice's.
	 */
	/**
	 * V-Slice's: told the new volume whenever the game's volume changes.
	 */
	public static var onVolumeChanged(get, never):flixel.util.FlxSignal.FlxTypedSignal<Float->Void>;
	static var _onVolumeChanged:flixel.util.FlxSignal.FlxTypedSignal<Float->Void> = null;
	static function get_onVolumeChanged():flixel.util.FlxSignal.FlxTypedSignal<Float->Void>
	{
		if(_onVolumeChanged == null)
		{
			_onVolumeChanged = new flixel.util.FlxSignal.FlxTypedSignal<Float->Void>();
			var before:Float->Void = FlxG.sound.volumeHandler;
			FlxG.sound.volumeHandler = function(volume:Float)
			{
				if(before != null) before(volume);
				_onVolumeChanged.dispatch(volume);
			};
		}
		return _onVolumeChanged;
	}

	/**
	 * Another sound with the same audio (V-Slice's), at the same volume, not playing.
	 */
	public function clone():FunkinSound
	{
		var sound:FunkinSound = new FunkinSound();
		@:privateAccess
		if(_sound != null) sound.loadEmbedded(_sound, looped, autoDestroy);
		sound.volume = volume;
		FlxG.sound.list.add(sound);
		return sound;
	}

	public static function setMusic(newMusic:FlxSound, autoDestroyOldMusic:Bool = false):Void
	{
		// (0.9's gets rid of the music there was: the one made by `playMusicTrack()` does)
		if(autoDestroyOldMusic && FlxG.sound.music != null && FlxG.sound.music != newMusic)
		{
			var old:FlxSound = FlxG.sound.music;
			FlxG.sound.music = null;
			dispose(old);
		}
		FlxG.sound.music = newMusic;
		if(newMusic != null) FlxG.sound.list.remove(newMusic);
	}

	/**
	 * Sounds made by scripts (`new FunkinSound().loadEmbedded(...)`) go with the others, so they stop when leaving the song.
	 */
	public function new()
	{
		super();
		FlxG.sound.list.add(this);
	}

	/**
	 * A sound that has to play even when every sound channel is taken (32 at once): one of the others is stopped to make room for it,
	 * like V-Slice makes a channel for it. For the song's voices and what has to be heard.
	 */
	public var important:Bool = false;

	public var isPlaying(get, never):Bool;
	function get_isPlaying():Bool return playing;

	public var muted(default, set):Bool = false;
	function set_muted(value:Bool):Bool
	{
		if(value == muted) return value;

		if(value) unmutedVolume = volume;
		muted = value;
		volume = value ? 0 : unmutedVolume;
		return value;
	}
	var unmutedVolume:Float = 1;

	public function togglePlayback():FunkinSound
	{
		if(playing) pause();
		else resume();
		return this;
	}

	// Takes a sound out of everything of the game that keeps track of it
	static function forget(sound:FlxSound):Void
	{
		@:privateAccess
		{
			FlxG.sound.defaultSoundGroup.sounds.remove(sound);
			FlxG.sound.defaultMusicGroup.sounds.remove(sound);
			if(sound.group != null) sound.group.sounds.remove(sound);
		}
		Reflect.setField(sound, 'group', null); //without what the sound does when its group changes, which a destroyed one can't do
		FlxG.sound.list.remove(sound, true);
		if(FlxG.sound.music == sound) FlxG.sound.music = null;
	}

	/**
	 * Gets rid of a sound for good.
	 *
	 * The game keeps track of the sounds it makes (`FlxG.sound.load()`, `FlxG.sound.play()`), and goes through them when the state changes:
	 * one that was destroyed on its own is still there for it to find, which crashes the game. This is what scripts get for `sound.destroy()`.
	 */
	public static function dispose(sound:FlxSound):Void
	{
		if(sound == null) return;

		var alive:Bool = false;
		@:privateAccess alive = (sound._transform != null);
		if(alive) sound.stop();

		forget(sound);
		if(alive) sound.destroy();
	}

	static function resolve(asset:Dynamic, music:Bool = false):Sound
	{
		if(asset == null) return null;
		if(Std.isOfType(asset, Sound)) return asset;
		// (0.9's paths as objects, see funkin.assets.Paths)
		if(Std.isOfType(asset, funkin.assets.Paths.AssetPath)) return cast(asset, funkin.assets.Paths.AssetPath).toSound();
		if(Std.isOfType(asset, funkin.assets.Paths.MusicAssetPathBuilder)) return cast(asset, funkin.assets.Paths.MusicAssetPathBuilder).audio().toSound();

		var key:String = Std.string(asset);

		// A whole path of the file ("sounds/thing/name.ogg", "assets/shared/music/x.ogg", "shared:assets/shared/sounds/x.ogg"),
		// like V-Slice's FunkinSound.load takes: the sound's own name in its folder
		var ext:String = '.' + backend.Paths.SOUND_EXT;
		if(key.endsWith(ext))
		{
			var path:String = key.substr(key.indexOf(':') + 1);
			// (0.9's paths are the file's own place: "gameplay/stages/x/sounds/name.ogg" isn't "name" of "sounds", and what one of its
			// paths is as text also says which mod the file is from, see funkin.assets.Paths.ofWholePath)
			if(path.indexOf('/') > 0)
			{
				var file:funkin.assets.Paths.AssetPath = funkin.assets.Paths.sound(path);
				if(file.exists()) return file.toSound();
			}

			path = path.substr(0, path.length - ext.length);
			for (folder in ['sounds/', 'music/'])
			{
				var index:Int = path.indexOf(folder);
				if(index == 0 || (index > 0 && path.charAt(index - 1) == '/'))
				{
					var name:String = path.substr(index + folder.length);
					return folder == 'music/' ? funkin.Paths.music(name) : funkin.Paths.sound(name);
				}
			}
			key = path;
		}
		var sound:Sound = music ? funkin.Paths.music(key) : funkin.Paths.sound(key);
		// ("gameplay/songs/lan/ending": where 0.9 has the file, with no "sounds" folder)
		if(sound == null && key.indexOf('/') > 0)
			sound = (music ? funkin.assets.Paths.music(key).audio() : funkin.assets.Paths.sound(key)).toSound();
		return sound;
	}

	/**
	 * Plays a sound once and gets rid of it.
	 */
	public static function playOnce(asset:Dynamic, volume:Float = 1, ?onComplete:Void->Void, ?onLoad:Void->Void):FlxSound
	{
		var sound:Sound = resolve(asset);
		if(sound == null) return null;

		var result:FlxSound = FlxG.sound.play(sound, volume, false, null, true, onComplete);
		if(onLoad != null) onLoad();
		return result;
	}

	public static function load(asset:Dynamic, volume:Float = 1, looped:Bool = false, autoDestroy:Bool = false, autoPlay:Bool = false, persist:Bool = false,
			?onComplete:Void->Void, ?onLoad:Void->Void, important:Bool = false):FunkinSound
	{
		var sound:Sound = resolve(asset);
		if(sound == null) return null;

		// (one of its own instead of one of the game's recycled sounds: scripts keep these around, and use what only this class has)
		var result:FunkinSound = new FunkinSound();
		result.loadEmbedded(sound, looped, autoDestroy, onComplete);
		result.volume = volume;
		result.persist = persist;
		result.important = important;
		if(autoPlay) result.play();
		if(onLoad != null) onLoad();
		return result;
	}

	/**
	 * V-Slice's way of playing a part of a sound (Freeplay's previews): from `start` to `end`, each from 0 to 1 of its length. Here the
	 * whole sound is loaded, and starts at `start`. Gives a promise of the sound, like V-Slice's.
	 */
	public static function loadPartial(path:String, start:Float = 0, end:Float = 1, volume:Float = 1, looped:Bool = false, autoDestroy:Bool = false,
			autoPlay:Bool = true, ?onComplete:Void->Void, ?onLoad:Void->Void):lime.app.Promise<FunkinSound>
	{
		var promise:lime.app.Promise<FunkinSound> = new lime.app.Promise<FunkinSound>();
		var sound:FunkinSound = load(path, volume, looped, autoDestroy, false, false, onComplete, onLoad);
		if(sound != null && autoPlay) sound.play(false, Math.max(0, Math.min(1, start)) * sound.length);
		promise.complete(sound);
		return promise;
	}

	/**
	 * Changes the music, returns false if it's missing.
	 */
	public static function playMusic(key:String, ?params:Dynamic):Bool
	{
		// (`pathsFunction: INST`, a song's instrumental with a `suffix`: Freeplay's previews on V-Slice)
		var ofSong:Bool = params != null && Std.string(params.pathsFunction) == 'INST';
		var sound:Sound = ofSong ? funkin.Paths.inst(key, params.suffix) : backend.MenuMusic.get(key); //(the "Menu Music" option)
		var picked:Bool = !ofSong && sound != null;
		// (V-Slice's musics have a folder of their own: "honkers" is "music/honkers/honkers.ogg")
		if(sound == null && !ofSong) sound = funkin.Paths.music(key + '/' + key.substr(key.lastIndexOf('/') + 1));
		if(sound == null && !ofSong) sound = resolve(key, true);
		if(sound == null) return false;

		// (the one that's playing already goes on, unless it's asked to start again: scripts ask for theirs every time a menu opens)
		var current:FlxSound = FlxG.sound.music;
		if(!ofSong && current != null && current.playing && @:privateAccess current._sound == sound && (params == null || params.restartTrack != true))
			return false;

		// Its tempo is the one of the menu it's played on, for the beats of the screens and modules of the mods. (A song has its own)
		var data:Dynamic = null;
		if(!ofSong && !picked && funkin.Conductor.onMenu && (params == null || params.mapTimeChanges != false))
		{
			data = musicMetadata(new funkin.assets.Paths.MusicAssetPathBuilder(key));
			if(data == null) data = musicMetadata(new funkin.assets.Paths.MusicAssetPathBuilder(key, '', false));
			if(data != null && Std.isOfType(data.timeChanges, Array)) funkin.Conductor.instance.mapTimeChanges(data.timeChanges);
			else if(key == 'freakyMenu') funkin.Conductor.instance.forceBPM(states.TitleState.menuMusicBPM);
		}

		var volume:Float = (params != null && params.startingVolume != null) ? params.startingVolume : 1;
		var looped:Bool = (params != null && params.loop != null) ? params.loop : (data == null || data.looped != false);
		FlxG.sound.playMusic(sound, volume, looped);
		if(params != null && params.onComplete != null) FlxG.sound.music.onComplete = params.onComplete;

		// (from a part of it, from 0 to 1)
		var part:Dynamic = (params != null) ? params.partialParams : null;
		if(part != null && part.loadPartial == true && part.start != null && part.start > 0)
			FlxG.sound.music.time = Math.min(1, part.start) * FlxG.sound.music.length;
		if(params != null && params.onLoad != null) params.onLoad();
		return true;
	}

	// (V-Slice loads parts of songs for Freeplay's previews in a queue, which scripts empty before opening a song; nothing waits here)
	public static function emptyPartialQueue():Void {}

	// A sound that was destroyed does nothing when it's played, paused or resumed, like V-Slice's: scripts destroy one that
	// couldn't be loaded and go on to play it (Vs Kapi's cutscenes with no music, Hairball's Pico mix)
	override public function play(ForceRestart:Bool = false, StartTime:Float = 0.0, ?EndTime:Float):FlxSound
	{
		if(!exists) return this;
		if(important) makeRoom();
		return super.play(ForceRestart, StartTime, EndTime);
	}

	// (every channel taken: the sound that's been playing the longest of the ones that aren't the music nor important stops)
	@:access(openfl.media.SoundMixer)
	static function makeRoom():Void
	{
		if(openfl.media.SoundMixer.__soundChannels.length < openfl.media.SoundMixer.MAX_ACTIVE_CHANNELS) return;
		for (sound in FlxG.sound.list.members)
		{
			if(sound == null || !sound.playing || sound == FlxG.sound.music) continue;
			if(Std.isOfType(sound, FunkinSound) && cast(sound, FunkinSound).important) continue;
			sound.stop();
			return;
		}
	}

	override public function resume():FlxSound
	{
		if(!exists) return this;
		return super.resume();
	}

	override public function pause():FlxSound
	{
		if(!exists) return this;
		return super.pause();
	}

	// (and its volume can still be set, like on V-Slice's: a destroyed sound has no transform left to put it on)
	override function updateTransform():Void
	{
		if(_transform == null) return;
		var adjust:Float = _volumeAdjust;
		_volumeAdjust *= gain;
		super.updateTransform();
		_volumeAdjust = adjust;
	}

	// ------------------------------------------------------------------------------------------
	// V-Slice 0.9's
	// ------------------------------------------------------------------------------------------

	/** A volume of its own on top of its volume (0.9's), for effects that fade it without touching what was set. */
	public var gain(default, set):Float = 1.0;
	function set_gain(value:Float):Float
	{
		if(value == gain) return value;
		gain = value;
		updateTransform();
		return value;
	}

	/** Where it's at, in milliseconds. */
	public var playbackTime(get, never):Float;
	function get_playbackTime():Float return time;

	/** If it's read from the file while it plays (0.9's long musics): here every sound is loaded whole. */
	public var isStreaming(get, never):Bool;
	function get_isStreaming():Bool return false;

	/** When it's set, the sounds played once (not looped) by `loadSound()` and the ones that use it aren't played. */
	public static var suppressOneShots:Bool = false;

	/**
	 * 0.9's way of loading a sound, from its path (`funkin.assets.Paths.sound()`, or what the old functions take): `params` has its
	 * `volume`, `looped`, `autoDestroy` (true unless said), `autoPlay`, `persist`, `onLoad` (given the sound) and `onComplete`.
	 */
	public static function loadSound(asset:Dynamic, ?params:Dynamic):FunkinSound
	{
		var looped:Bool = param(params, 'looped', false);
		var autoPlay:Bool = param(params, 'autoPlay', false);
		if(suppressOneShots && autoPlay && !looped) return null;

		var sound:Sound = resolve(asset);
		if(sound == null) return null;

		var result:FunkinSound = new FunkinSound();
		result.loadEmbedded(sound, looped, param(params, 'autoDestroy', true), param(params, 'onComplete', null));
		result.volume = param(params, 'volume', 1.0);
		result.persist = param(params, 'persist', false);
		var onLoad:Dynamic = param(params, 'onLoad', null);
		if(onLoad != null) onLoad(result);
		if(autoPlay) result.play();
		return result;
	}

	/** A sound played once and gotten rid of, 0.9's way (see `loadSound()`). */
	public static function playSoundOnce(asset:Dynamic, ?params:Dynamic):FunkinSound
	{
		return loadSound(asset, {
			autoDestroy: param(params, 'autoDestroy', true),
			autoPlay: param(params, 'autoPlay', true),
			looped: param(params, 'looped', false),
			persist: param(params, 'persist', false),
			volume: param(params, 'volume', 1.0),
			onComplete: param(params, 'onComplete', null),
			onLoad: param(params, 'onLoad', null)
		});
	}

	/**
	 * A part of a sound (0.9's): from `start` to `end` of `params`, each from 0 to 1 of its length. The whole sound is loaded here,
	 * and starts at `start`. Gives a promise of it.
	 */
	public static function loadPartialSound(asset:Dynamic, ?params:Dynamic):lime.app.Future<FunkinSound>
	{
		var autoPlay:Bool = param(params, 'autoPlay', false);
		var sound:FunkinSound = loadSound(asset, {
			looped: param(params, 'looped', false),
			autoDestroy: param(params, 'autoDestroy', true),
			persist: param(params, 'persist', false),
			volume: param(params, 'volume', 1.0),
			onComplete: param(params, 'onComplete', null),
			onLoad: param(params, 'onLoad', null)
		});
		if(sound != null && autoPlay) sound.play(false, Math.max(0, Math.min(1, param(params, 'start', 0.0))) * sound.length);
		return lime.app.Future.withValue(sound);
	}

	/**
	 * Makes a music the game's (0.9's): `music` is what `funkin.assets.Paths.music()` gives. With `mapTimeChanges` (the default) the
	 * beat follows its metadata. False when it isn't played: it's missing, or it's the one playing already (without `forceRestart`).
	 */
	public static function playMusicTrack(music:Dynamic, ?params:Dynamic):Bool
	{
		var track:funkin.assets.Paths.MusicAssetPathBuilder = musicTrack(music);
		if(track == null) return false;
		var audio:funkin.assets.Paths.AssetPath = track.audio();

		var current:FlxSound = FlxG.sound.music;
		if(current != null && current.playing && Std.isOfType(current, FunkinSound))
		{
			var label:String = cast(current, FunkinSound).label;
			if(label == audio.path && !param(params, 'forceRestart', false)) return false;
			if(label != audio.path && !param(params, 'overrideExisting', true)) return false;
		}

		var looped:Dynamic = param(params, 'looped', null);
		if(param(params, 'mapTimeChanges', true))
		{
			var metadata:Dynamic = musicMetadata(track);
			if(metadata != null)
			{
				var changes:Array<Dynamic> = metadata.timeChanges;
				if(changes != null && changes.length > 0) funkin.Conductor.instance.mapTimeChanges(changes);
				if(looped == null && metadata.looped != null) looped = metadata.looped;
			}
		}

		var sound:FunkinSound = loadSound(audio, {
			looped: (looped != null) ? looped : true,
			persist: param(params, 'persist', false),
			autoDestroy: param(params, 'autoDestroy', false),
			autoPlay: false,
			volume: param(params, 'volume', 1.0),
			onComplete: param(params, 'onComplete', null)
		});
		if(sound == null) return false;
		sound.label = audio.path;

		setMusic(sound, true);
		if(param(params, 'autoPlay', true)) sound.play();
		var onLoad:Dynamic = param(params, 'onLoad', null);
		if(onLoad != null) onLoad(sound);
		return true;
	}

	/** `playMusicTrack()` from a part of the music (`start` and `end` of `params`, see `loadPartialSound()`), as a promise. */
	public static function playPartialMusicTrack(music:Dynamic, ?params:Dynamic):lime.app.Future<Bool>
	{
		var played:Bool = playMusicTrack(music, params);
		if(played && FlxG.sound.music != null)
		{
			var start:Float = param(params, 'start', 0.0);
			if(start > 0) FlxG.sound.music.time = Math.min(1, start) * FlxG.sound.music.length;
		}
		return lime.app.Future.withValue(played);
	}

	// What it was loaded from, to know if a music is the one playing already (see `playMusicTrack()`)
	var label:String = null;

	// A music as 0.9's builder of it, from that or from its name ("freakyMenu")
	static function musicTrack(music:Dynamic):funkin.assets.Paths.MusicAssetPathBuilder
	{
		if(music == null) return null;
		if(Std.isOfType(music, funkin.assets.Paths.MusicAssetPathBuilder)) return music;
		return funkin.assets.Paths.music(Std.string(music));
	}

	// The metadata of a music (its BPM, if it loops), null when it has none
	public static function musicMetadata(track:funkin.assets.Paths.MusicAssetPathBuilder):Dynamic
	{
		var path:funkin.assets.Paths.AssetPath = track.metadata();
		if(!path.exists()) return null;
		try
		{
			return haxe.Json.parse(funkin.Assets.getText(path.path));
		}
		catch(e:Dynamic) {}
		return null;
	}

	// A field of the parameters scripts give, or what it is when they don't
	static function param(params:Dynamic, name:String, missing:Dynamic):Dynamic
	{
		if(params == null) return missing;
		var value:Dynamic = Reflect.field(params, name);
		return (value != null) ? value : missing;
	}

	public static function stopAllAudio(musicToo:Bool = false, persistToo:Bool = false):Void
	{
		for (sound in FlxG.sound.list.members)
		{
			if(sound == null || sound == FlxG.sound.music) continue;
			if(!persistToo && sound.persist) continue;
			sound.stop();
		}
		if(musicToo && FlxG.sound.music != null) FlxG.sound.music.stop();
	}
}
