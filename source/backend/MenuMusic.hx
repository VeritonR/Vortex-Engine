package backend;

import openfl.media.Sound;

/**
 * The "Menu Music" option: which music the menus play, whatever the mods that are on say.
 *
 * - "Mods" (how it always was): the mods decide, with their files ("music/freakyMenu") and their scripts.
 * - "Off": the menus are silent. It's a music with nothing on it, so their beats and fades go on as usual.
 * - "Default": the game's own.
 * - The folder of a mod: that mod's, on every menu.
 *
 * It's for the music of the menus (the title, main, story, options...), V-Slice's Freeplay when no song is picked and Character Select.
 * The songs, Freeplay's previews, the pause and the results aren't touched.
 */
class MenuMusic
{
	public static inline final MODS:String = 'Mods';
	public static inline final OFF:String = 'Off';
	public static inline final DEFAULT:String = 'Default';

	static inline final THEME:String = 'freakyMenu';
	static final THEMES:Array<String> = [THEME, 'freeplayRandom', 'stayFunky'];
	static inline final NORMAL_BPM:Float = 102; //(the game's own menu music)

	static var keptFor:String = null; //(the choice what's kept is for)
	static var files:Map<String, String> = [];
	static var sounds:Map<String, Sound> = [];
	static var silence:Sound = null;
	static var streamed:Sound = null; //(the picked one, while it's played straight from its file: see apply())
	static var timer:flixel.util.FlxTimer = null;

	public static inline function active():Bool
		return ClientPrefs.data.menuMusic != MODS && ClientPrefs.data.menuMusic != null;

	static function refresh():Void
	{
		if(keptFor == ClientPrefs.data.menuMusic) return;
		keptFor = ClientPrefs.data.menuMusic;
		files = [];
		sounds = [];
		streamed = null;
	}

	// The music of the menus a name is of ("freakyMenu/freakyMenu" and the mods' "freakyMenu-EXE" are the menus' theme), null for any other
	static function themeOf(key:String):String
	{
		if(key == null) return null;
		var name:String = key.substr(key.lastIndexOf('/') + 1).toLowerCase();
		if(name.startsWith(THEME.toLowerCase())) return THEME;
		for (theme in THEMES)
			if(name == theme.toLowerCase()) return theme;
		return null;
	}

	/**
	 * What's played in the place of a music the menus ask for. Null when the option leaves it alone (or it isn't one of the menus').
	 */
	public static function get(key:String):Sound
	{
		if(!active()) return null;
		var theme:String = themeOf(key);
		if(theme == null) return null;
		refresh();

		if(ClientPrefs.data.menuMusic == OFF) return silent();

		// (kept here: the game lets go of the sounds that aren't used from one screen to the next, and this one is playing)
		var sound:Sound = sounds.get(theme);
		if(sound != null) return sound;

		var file:String = fileFor(theme);
		#if sys
		if(file != null && Paths.currentTrackedSounds.exists(file)) sound = Paths.currentTrackedSounds.get(file);
		else if(file != null && SoundLoader.validFile(file)) sound = SoundLoader.decodeMusicFile(MobileStorage.forLime(file));
		#end
		if(sound == null) return null;
		if(!Paths.currentTrackedSounds.exists(file)) Paths.currentTrackedSounds.set(file, sound);
		sounds.set(theme, sound);
		return sound;
	}

	#if HSCRIPT_ALLOWED
	// The menus' musics as V-Slice 0.9 has them
	static final PLACES:Map<String, String> = [
		'freakyMenu' => 'ui/main-menu/freaky-menu',
		'freeplayRandom' => 'ui/freeplay/freeplay-random',
		'stayFunky' => 'ui/character-select/stay-funky'
	];
	static var patchedBPM:Float = 0; //(of the menus' theme a script put, 0 for none)
	static var patchedTheme:Sound = null; //(that theme, kept for as long as it's the one: it's asked for on every menu)
	static var patchedFile:String = null;

	/**
	 * What V-Slice scripts put in the place of a music of the menus with a `@patch` on `FunkinSound.playMusicTrack()`, which is what
	 * plays them on V-Slice (see hxc.HxcPatches). Null when they leave it alone.
	 */
	public static function fromPatches(key:String):Sound
	{
		var place:String = PLACES.get(key);
		if(place == null) return null;
		var slot = hxc.HxcPatches.find('funkin.audio.FunkinSound', 'playMusicTrack');
		if(slot == null) return null;

		var asked:Dynamic = null;
		var ran:Bool = false;
		var given:Array<Dynamic> = [funkin.assets.Paths.music(place), {looped: true}];
		var state = hxc.HxcPatches.begin(slot, null, given);
		if(!state.skip)
		{
			ran = true;
			asked = state.args[0];
			state.result = true;
		}
		hxc.HxcPatches.end(state);
		if(!ran) return silent(); //(a script plays its own)

		var track:funkin.assets.Paths.MusicAssetPathBuilder = Std.downcast(asked, funkin.assets.Paths.MusicAssetPathBuilder);
		if(track == null || track.toString() == place) return null;
		var file:String = track.audio().path;
		if(key == THEME && patchedTheme != null && patchedFile == file) return patchedTheme;
		var sound:Sound = track.audio().toSound();
		if(sound != null && key == THEME)
		{
			patchedTheme = sound;
			patchedFile = file;
			patchedBPM = 0;
			var data:Dynamic = funkin.audio.FunkinSound.musicMetadata(track);
			var changes:Array<Dynamic> = (data != null) ? data.timeChanges : null;
			if(changes != null && changes.length > 0 && changes[0].bpm > 0) patchedBPM = changes[0].bpm;
		}
		return sound;
	}

	/**
	 * The scripts of the mods were loaded for a menu: its theme may have started before them (the game was just opened), and it's
	 * changed to the one they put. V-Slice loads its scripts before anything plays.
	 */
	public static function followPatches():Void
	{
		var music:FlxSound = FlxG.sound.music;
		if(active() || music == null || !music.playing || theme == null || !hxc.HxcPatches.any) return;
		var playing:Sound = @:privateAccess music._sound;
		if(playing != theme) return;

		var sound:Sound = fromPatches(THEME);
		if(sound == null) return;
		var volume:Float = music.volume;
		FlxG.sound.playMusic(sound, volume, true);
		if(volume < 0.7) FlxG.sound.music.fadeIn(1, volume, 0.7); //(the fade of the other one went with it)
		states.TitleState.menuMusicBPM = bpm(states.TitleState.titleBPM);
		Conductor.bpmChangeMap = [];
		Conductor.bpm = states.TitleState.menuMusicBPM;
	}
	#end

	static var theme:Sound = null; //(the menus' theme when nothing took its place)

	/** The menus' theme is about to play as it is: `Paths.music()` tells. */
	public static function asked(key:String, sound:Sound):Sound
	{
		if(key != THEME) return sound;
		theme = sound;
		#if HSCRIPT_ALLOWED
		patchedTheme = null;
		patchedFile = null;
		if(patchedBPM > 0)
		{
			patchedBPM = 0;
			states.TitleState.menuMusicBPM = bpm(states.TitleState.titleBPM);
		}
		#end
		return sound;
	}

	/**
	 * The file of a music of the menus, `normal` when the option leaves it alone and null when there's none to play.
	 */
	public static function fileOf(key:String, normal:String):String
	{
		if(!active() || themeOf(key) == null) return normal;
		if(ClientPrefs.data.menuMusic == OFF) return null;
		refresh();
		var file:String = fileFor(themeOf(key));
		return (file != null) ? file : normal;
	}

	// The picked mod's, or the game's own if it has none (or it isn't there anymore)
	static function fileFor(theme:String):String
	{
		if(files.exists(theme)) return files.get(theme);
		var file:String = null;
		#if MODS_ALLOWED
		if(ClientPrefs.data.menuMusic != DEFAULT) file = findIn(ClientPrefs.data.menuMusic, theme);
		#end
		if(file == null) file = Paths.getPath('music/$theme.${Paths.SOUND_EXT}', SOUND, null, false);
		files.set(theme, file);
		return file;
	}

	#if MODS_ALLOWED
	// A mod's file for it: "music/freakyMenu.ogg", V-Slice's "music/freakyMenu/freakyMenu.ogg", or for the menus' theme a variant of its
	// own ("music/freakyMenu-EXE"), which its scripts play
	static function findIn(mod:String, theme:String):String
	{
		var ext:String = '.' + Paths.SOUND_EXT;
		var wanted:String = theme.toLowerCase();
		for (folder in ['music', 'shared/music'])
		{
			var path:String = Paths.mods('$mod/$folder');
			if(!FileSystem.exists(path) || !FileSystem.isDirectory(path)) continue;

			var variant:String = null;
			var names:Array<String> = FileSystem.readDirectory(path);
			names.sort(Reflect.compare);
			var exact:String = null;
			for (name in names)
			{
				var lower:String = name.toLowerCase();
				if(!lower.startsWith(wanted)) continue;

				var file:String = null;
				var base:String = null;
				if(lower.endsWith(ext))
				{
					file = '$path/$name';
					base = lower.substr(0, lower.length - ext.length);
				}
				else if(FileSystem.isDirectory('$path/$name'))
				{
					base = lower;
					for (inside in FileSystem.readDirectory('$path/$name'))
						if(inside.toLowerCase() == lower + ext) file = '$path/$name/$inside';
				}
				if(file == null) continue;
				if(base == wanted)
				{
					if(exact == null) exact = file;
				}
				else if(variant == null && theme == THEME && base != wanted + 'intro') variant = file;
			}
			if(exact != null) return exact;
			if(variant != null) return variant;
		}
		return null;
	}
	#end

	/**
	 * The choices of the option: the mods with a music for the menus are after the fixed ones, by the name of their folder.
	 */
	public static function choices():Array<String>
	{
		var list:Array<String> = [MODS, OFF, DEFAULT];
		#if MODS_ALLOWED
		var mods:Array<String> = [for (mod in Mods.getModDirectories()) if(findIn(mod, THEME) != null) mod];
		mods.sort(function(a, b) return Reflect.compare(a.toLowerCase(), b.toLowerCase()));
		for (mod in mods)
			if(!list.contains(mod)) list.push(mod);
		#end
		return list;
	}

	/**
	 * The beats per minute the menus go by: `normal` (the title screen's file) when the option leaves the music alone.
	 */
	public static function bpm(normal:Float):Float
	{
		if(!active()) return #if HSCRIPT_ALLOWED (patchedBPM > 0) ? patchedBPM : #end normal;
		if(ClientPrefs.data.menuMusic == OFF || ClientPrefs.data.menuMusic == DEFAULT) return NORMAL_BPM;
		#if MODS_ALLOWED
		refresh();
		var file:String = findIn(ClientPrefs.data.menuMusic, THEME);
		if(file == null) return NORMAL_BPM;
		try
		{
			// (V-Slice's: what it says next to the music)
			var about:String = file.substr(0, file.length - Paths.SOUND_EXT.length - 1) + '-metadata.json';
			if(FileSystem.exists(about))
			{
				var data:Dynamic = haxe.Json.parse(File.getContent(about));
				var changes:Array<Dynamic> = data.timeChanges;
				var value:Float = (changes != null && changes.length > 0) ? changes[0].bpm : 0;
				if(value > 0) return value;
			}
			// (Psych's: the one of the mod's title screen)
			var title:String = Paths.mods(ClientPrefs.data.menuMusic + '/images/gfDanceTitle.json');
			if(FileSystem.exists(title))
			{
				var value:Float = tjson.TJSON.parse(File.getContent(title)).bpm;
				if(value > 0) return value;
			}
		}
		catch(e:Dynamic) {}
		#end
		return NORMAL_BPM;
	}

	/**
	 * The option was changed: the menu plays the one picked, once it stayed picked for a moment. It's played straight from its file:
	 * loading a whole music stopped the options for up to half a second on each choice gone through. The next time a menu starts its
	 * music, it's loaded like always.
	 */
	public static function apply():Void
	{
		refresh();
		if(timer != null) timer.cancel();
		if(ClientPrefs.data.menuMusic == OFF) play();
		else timer = new flixel.util.FlxTimer().start(0.35, function(_) play());
	}

	static function play():Void
	{
		if(Std.isOfType(FlxG.state, states.PlayState)) return;
		refresh();
		states.TitleState.menuMusicBPM = bpm(states.TitleState.titleBPM);
		Conductor.bpmChangeMap = [];
		Conductor.bpm = states.TitleState.menuMusicBPM;

		var sound:Sound = null;
		#if sys
		if(active() && ClientPrefs.data.menuMusic != OFF && !sounds.exists(THEME))
		{
			var file:String = fileFor(THEME);
			if(file != null && !Paths.currentTrackedSounds.exists(file)) sound = streamed = SoundLoader.openStream(file);
		}
		#end
		if(sound == null) sound = Paths.music(THEME);
		FlxG.sound.playMusic(sound, 0.7, true);
	}

	/**
	 * On the menus that have the menus' music: what a script of a mod put in its place is changed back (however it played it). Not under
	 * another screen, which may have a music of its own (the options' Pause Music).
	 */
	public static function watch(state:MusicBeatState):Void
	{
		if(!active() || state.subState != null) return;
		var music:FlxSound = FlxG.sound.music;
		if(music == null || !music.playing) return;
		if(!Std.isOfType(state, states.MainMenuState) && !Std.isOfType(state, states.TitleState) && !Std.isOfType(state, states.StoryMenuState)
			&& !Std.isOfType(state, states.CreditsState)) return;

		refresh();
		var playing:Sound = @:privateAccess music._sound;
		if(streamed != null && playing == streamed) return;
		var wanted:Sound = get(THEME);
		if(wanted == null || playing == wanted) return;
		var volume:Float = music.volume;
		FlxG.sound.playMusic(wanted, volume, true);
		if(volume < 0.7) FlxG.sound.music.fadeIn(1, volume, 0.7); //(the fade the script started went with its music)
	}

	// A music with nothing on it, 64 beats long
	static function silent():Sound
	{
		if(silence != null) return silence;
		var rate:Int = 8000;
		var buffer:lime.media.AudioBuffer = new lime.media.AudioBuffer();
		buffer.bitsPerSample = 16;
		buffer.channels = 1;
		buffer.sampleRate = rate;
		buffer.data = new lime.utils.UInt8Array(Math.round(64 * 60 / NORMAL_BPM * rate) * 2);
		silence = Sound.fromAudioBuffer(buffer);
		return silence;
	}
}
