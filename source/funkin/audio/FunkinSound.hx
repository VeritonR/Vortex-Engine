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

	public static function setMusic(newMusic:FlxSound):Void
	{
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

		var key:String = Std.string(asset);

		// A whole path of the file ("sounds/thing/name.ogg", "assets/shared/music/x.ogg", "shared:assets/shared/sounds/x.ogg"),
		// like V-Slice's FunkinSound.load takes: the sound's own name in its folder
		var ext:String = '.' + backend.Paths.SOUND_EXT;
		if(key.endsWith(ext))
		{
			var path:String = key.substr(key.indexOf(':') + 1);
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
		return music ? funkin.Paths.music(key) : funkin.Paths.sound(key);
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
		var sound:Sound = backend.MenuMusic.get(key); //(the "Menu Music" option)
		if(sound == null) sound = resolve(key, true);
		if(sound == null) return false;

		var volume:Float = (params != null && params.startingVolume != null) ? params.startingVolume : 1;
		var looped:Bool = (params == null || params.loop != false);
		FlxG.sound.playMusic(sound, volume, looped);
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
		super.updateTransform();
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
