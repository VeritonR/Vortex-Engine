package backend;

import flixel.util.FlxSave;
import flixel.input.keyboard.FlxKey;
import flixel.input.gamepad.FlxGamepadInputID;

import states.TitleState;

// Add a variable here and it will get automatically saved
@:structInit class SaveVariables {
	public var playerSkin:String = '';
	public var ghostNotes:Bool = false;
	public var laneUnderlay:Bool = false;
	public var laneUnderlayAlpha:Float = 0.5;
	public var shouldHideMouse:Bool = true;
	public var unlockedFramerate:Bool = false;
	public var vsyncMode:Int = 0;
	public var sustainWiggle:Bool = false;
	public var iconBop:Bool = false;
	public var scoreCamera:String = 'HUD';
	public var breakTimer:Bool = false;
	public var simulateScripts:Bool = false; //the pause menu's Skip Time plays the song hidden up to there, so its scripts run (see backend.SongSimulation)
	public var resumeCountdown:Bool = false; //"3, 2, 1, GO!" before the song goes on after a pause (online always has one)
	public var subtitles:Bool = true; //the lines of V-Slice songs' and cutscenes' subtitle files (.srt)
	public var songCredits:Bool = false; //the card with the song's name, composer and charter when a song starts
	public var tutorialButton:Bool = true; //the "Tutorial" button on the screens that have one (see backend.Tutorial)
	public var msOffsetDisplay:Bool = false; //Under the rating of a hit: how early or late it was ("+12ms Late"), like Kade Engine
	public var showLockedSongs:Bool = false; //Freeplay shows the songs of the weeks that are still locked ("startUnlocked": false)
	public var judgementCounter:String = 'Off'; //how many Sicks, Goods, Bads, Shits and misses, during songs: 'Off', 'Left' or 'Right' (see objects.JudgementCounter)
	public var keystrokes:String = 'Off'; //the keys being pressed shown during songs: 'Off', 'WASD', 'DFJK' or 'Custom' (see objects.Keystrokes)
	public var keystrokesLayouts:Array<Array<Float>> = []; //'Custom': where each key is, by the number of arrows (see objects.Keystrokes.customSpots)
	public var opponentView:Bool = true; //online: the other player's notes shown the way they see them (their downscroll, their lanes)
	public var downScroll:Bool = false;
	public var middleScroll:Bool = false;
	public var opponentStrums:Bool = true;
	public var fpsCounter:String = 'Off'; //'Off', 'Simple' or 'Detailed' (see debug.FPSCounter)
	public var showFPS:Bool = false; //if the counter is on at all (follows fpsCounter, it's here for the mods that read it)
	public var flashing:Bool = true;
	public var autoPause:Bool = true;
	public var antialiasing:Bool = true;
	public var noteSkin:String = 'Default';
	public var splashSkin:String = 'Psych';
	public var splashAlpha:Float = 0.6;
	public var holdCovers:Bool = true;
	public var resultsScreen:Bool = true; //V-Slice's results screen after a song or a week
	public var limitVSliceModules:Bool = false;
	public var vSliceScriptsOnPsychSongs:Bool = true;
	public var psychScriptsOnVSliceSongs:Bool = true;
	public var seasonalThemes:Bool = true; //the menus change for some times of the year (backend.Seasonal)
	public var stickerTransition:Bool = true; //V-Slice's stickers when going from a song back to the menus
	public var naughtyness:Bool = true; //if off, the results screen shows the tamer version of some animations
	public var lowQuality:Bool = false;
	public var shaders:Bool = true;
	public var textureQuality:String = 'Full'; //"Half": big images are sent to the GPU at half their size (see backend.TextureQuality)
	public var streamAudio:Bool = true; //songs and the menus' music are played straight from their files instead of loaded whole first (see Paths.songStreamFile)
	public var cacheOnGPU:Bool = #if !switch false #else true #end; // GPU Caching made by Raltyro
	public var framerate:Int = 60;
	public var windowMode:String = 'Windowed';
	public var sharpness:Null<Int> = 0;
	public var supersampling:String = 'Off'; //the game drawn bigger than the window and shrunk to it, like DSR (see backend.Supersampling)
	public var wideScreen:Bool = false; //on a window wider (or taller) than 16:9 a song (its stage and HUD) fills it instead of black bars (see backend.GameScaleMode)
	public var touchControls:String = #if mobile 'Arrows' #else 'Off' #end; //how songs are played by touching the screen (see backend.TouchControls)
	public var menuTouchPad:Bool = true;
	public var touchOpacity:Float = 1;
	public var touchArrowSize:Float = 1; //how big the player's arrows are with the touch controls (times the size they have, see backend.TouchControls.layoutStrums())
	public var touchButtonsLeft:Array<Float> = [0, 0]; //'Buttons': how far the left column of buttons was moved, in the game's pixels (see options.TouchButtonsEditorSubState)
	public var touchButtonsRight:Array<Float> = [0, 0]; //(the right column)
	public var touchButtonSize:Float = 1; //'Buttons': how big the buttons are (times their own size)
	public var touchUpscroll:Bool = false; //the touch controls' arrows at the top, the notes going up (they're at the bottom otherwise)
	public var vibrations:String = 'All'; //what the phone vibrates for when V-Slice mods ask: 'Off', 'Notes Only' or 'All' (see funkin.util.HapticUtil)
	public var computerInterface:Bool = false; //a phone shows songs as a computer does: no touch layout, and V-Slice mods' scripts see a computer (see backend.TouchControls.touchLayout())
	public var hardwareVideos:Bool = false; //Android: videos are read by the phone's video chip (see backend.VideoPlanes)
	public var renderResolution:String = '720p'; //phones: the lines of pixels the game is drawn at (see backend.MobileGraphics)
	public var shaderResolution:String = #if mobile 'Half' #else 'Full' #end; //the size the shaders over a whole camera are drawn at, half by default on phones (see backend.FilterResolution)
	public var camZooms:Bool = true;
	public var hideHud:Bool = false;
	public var noteOffset:Int = 0;
	public var arrowRGB:Array<Array<FlxColor>> = [
		[0xFFC24B99, 0xFFFFFFFF, 0xFF3C1F56],
		[0xFF00FFFF, 0xFFFFFFFF, 0xFF1542B7],
		[0xFF12FA05, 0xFFFFFFFF, 0xFF0A4447],
		[0xFFF9393F, 0xFFFFFFFF, 0xFF651038]];
	public var arrowRGBPixel:Array<Array<FlxColor>> = [
		[0xFFE276FF, 0xFFFFF9FF, 0xFF60008D],
		[0xFF3DCAFF, 0xFFF4FFFF, 0xFF003060],
		[0xFF71E300, 0xFFF6FFE6, 0xFF003100],
		[0xFFFF884E, 0xFFFFFAF5, 0xFF6C0000]];

	public var extraArrowRGB:Array<Array<FlxColor>> = ExtraKeys.defaultExtraColors();
	public var extraArrowRGBPixel:Array<Array<FlxColor>> = ExtraKeys.defaultExtraColors();

	public var ghostTapping:Bool = true;
	public var clickBetweenFrames:Bool = false; //(backend.ClickBetweenFrames)
	public var timeBarType:String = 'Time Left';
	public var scoreZoom:Bool = true;
	public var noReset:Bool = false;
	public var healthBarAlpha:Float = 1;
	public var smoothHealthBar:Bool = false;
	public var hitsoundVolume:Float = 0;
	public var pauseMusic:String = 'Tea Time';
	public var mainMenuStyle:String = 'Vortex'; //the main menu's buttons around a disc, or 'Classic': Psych's list in the middle
	public var windowColor:String = 'Default'; //the window's title bar (see backend.WindowColor)
	public var menusFrom:String = 'First Mod'; //the mod the menus are of: the first of the list, 'None' or a mod's folder (see Mods.menuMod())
	public var classicBF:Bool = false; //Boyfriend with the white shirt and the red cap (see backend.ClassicBF)
	public var menuMusic:String = 'Mods'; //(backend.MenuMusic: "Mods", "Off", "Default" or a mod's folder)
	public var checkForUpdates:Bool = false; //(Psych's, off and unused: mods may still read it)
	public var checkVortexUpdates:Bool = true; //the main menu says when a new version of Vortex Engine is out (see backend.UpdateChecker)
	public var skippedUpdate:String = ''; //the version the player said "not now" to
	public var comboStacking:Bool = true;
	public var gameplaySettings:Map<String, Dynamic> = [
		'scrollspeed' => 1.0,
		'scrolltype' => 'multiplicative', 
		// anyone reading this, amod is multiplicative speed mod, cmod is constant speed mod, and xmod is bpm based speed mod.
		// an amod example would be chartSpeed * multiplier
		// cmod would just be constantSpeed = chartSpeed
		// and xmod basically works by basing the speed on the bpm.
		// iirc (beatsPerSecond * (conductorToNoteDifference / 1000)) * noteSize (110 or something like that depending on it, prolly just use note.height)
		// bps is calculated by bpm / 60
		// oh yeah and you'd have to actually convert the difference to seconds which I already do, because this is based on beats and stuff. but it should work
		// just fine. but I wont implement it because I don't know how you handle sustains and other stuff like that.
		// oh yeah when you calculate the bps divide it by the songSpeed or rate because it wont scroll correctly when speeds exist.
		// -kade
		'songspeed' => 1.0,
		'healthgain' => 1.0,
		'healthloss' => 1.0,
		'healthdrain' => 0.0,
		'instakill' => false,
		'onlysick' => false,
		'randomchart' => false,
		'scrollswap' => false,
		'notefadein' => false,
		'notefadeout' => false,
		'randomspeed' => false,
		'ghostnotes' => false,
		'hiddennotes' => false,
		'practice' => false,
		'playasopponent' => false,
		'botplay' => false,
		'opponentplay' => false
	];

	public var comboOffset:Array<Int> = [0, 0, 0, 0];
	public var ratingOffset:Int = 0;
	public var sickWindow:Float = 45.0;
	public var goodWindow:Float = 90.0;
	public var badWindow:Float = 135.0;
	public var safeFrames:Float = 10.0;
	public var guitarHeroSustains:Bool = true;
	public var discordRPC:Bool = true;
	public var loadingScreen:Bool = true;
	public var language:String = 'en-US';
	public var freeplayStyle:String = 'V-Slice';
}

class ClientPrefs {
	public static var data:SaveVariables = {};
	public static var defaultData:SaveVariables = {};

	//Every key has two binds, add your key bind down here and then add your control on options/ControlsSubState.hx and Controls.hx
	public static var keyBinds:Map<String, Array<FlxKey>> = [
		//Key Bind, Name for ControlsSubState
		'note_up'		=> [W, UP],
		'note_left'		=> [A, LEFT],
		'note_down'		=> [S, DOWN],
		'note_right'	=> [D, RIGHT],
		
		'ui_up'			=> [W, UP],
		'ui_left'		=> [A, LEFT],
		'ui_down'		=> [S, DOWN],
		'ui_right'		=> [D, RIGHT],
		
		'accept'		=> [SPACE, ENTER],
		'back'			=> [BACKSPACE, ESCAPE],
		'pause'			=> [ENTER, ESCAPE],
		'reset'			=> [R],
		
		'volume_mute'	=> [ZERO],
		'volume_up'		=> [NUMPADPLUS, PLUS],
		'volume_down'	=> [NUMPADMINUS, MINUS],
		
		'debug_1'		=> [SEVEN],
		'debug_2'		=> [EIGHT],

		'chat'			=> [T], //the online chat (see backend.OnlineChat)
		'screenshot'	=> [F3], //a picture for the gallery (see backend.Screenshots)
		'tutorial'		=> [F6] //the tutorial of the screen being used (see backend.Tutorial)
	];
	public static var gamepadBinds:Map<String, Array<FlxGamepadInputID>> = [
		'note_up'		=> [DPAD_UP, Y],
		'note_left'		=> [DPAD_LEFT, X],
		'note_down'		=> [DPAD_DOWN, A],
		'note_right'	=> [DPAD_RIGHT, B],
		
		'ui_up'			=> [DPAD_UP, LEFT_STICK_DIGITAL_UP],
		'ui_left'		=> [DPAD_LEFT, LEFT_STICK_DIGITAL_LEFT],
		'ui_down'		=> [DPAD_DOWN, LEFT_STICK_DIGITAL_DOWN],
		'ui_right'		=> [DPAD_RIGHT, LEFT_STICK_DIGITAL_RIGHT],
		
		'accept'		=> [A, START],
		'back'			=> [B],
		'pause'			=> [START],
		'reset'			=> [BACK]
	];
	public static var defaultKeys:Map<String, Array<FlxKey>> = null;
	public static var defaultButtons:Map<String, Array<FlxGamepadInputID>> = null;

	public static function resetKeys(controller:Null<Bool> = null) //Null = both, False = Keyboard, True = Controller
	{
		if(controller != true)
			for (key in keyBinds.keys())
				if(defaultKeys.exists(key))
					keyBinds.set(key, defaultKeys.get(key).copy());

		if(controller != false)
			for (button in gamepadBinds.keys())
				if(defaultButtons.exists(button))
					gamepadBinds.set(button, defaultButtons.get(button).copy());
	}

	public static function clearInvalidKeys(key:String)
	{
		var keyBind:Array<FlxKey> = keyBinds.get(key);
		var gamepadBind:Array<FlxGamepadInputID> = gamepadBinds.get(key);
		while(keyBind != null && keyBind.contains(NONE)) keyBind.remove(NONE);
		while(gamepadBind != null && gamepadBind.contains(NONE)) gamepadBind.remove(NONE);
	}

	public static function loadDefaultKeys()
	{
		ExtraKeys.addDefaultBinds(keyBinds); //(the keys of songs with more or fewer than 4 arrows)
		// (each list copied too: the menu changes them in place, and with nothing saved yet the default ones changed along)
		defaultKeys = [for (key => binds in keyBinds) key => binds.copy()];
		defaultButtons = [for (key => binds in gamepadBinds) key => binds.copy()];
	}

	public static function saveSettings() {
		for (key in Reflect.fields(data))
			Reflect.setField(FlxG.save.data, key, Reflect.field(data, key));
		// (a song played with the touch layout turns Downscroll on for itself: the player's own is the one kept)
		if(TouchControls.realDownScroll != null) FlxG.save.data.downScroll = TouchControls.realDownScroll;

		#if ACHIEVEMENTS_ALLOWED Achievements.save(); #end
		funkin.save.Save.keepModOptions(); //(the options of V-Slice mods go with the engine's)
		FlxG.save.flush();

		//Placing this in a separate save so that it can be manually deleted without removing your Score and stuff
		var save:FlxSave = new FlxSave();
		save.bind('controls_v3', CoolUtil.getSavePath());
		save.data.keyboard = keyBinds;
		save.data.gamepad = gamepadBinds;
		save.flush();
		FlxG.log.add("Settings saved!");
	}

	// ------------------------------------------------------------------------------------------
	// The Shaders option, off for real
	// ------------------------------------------------------------------------------------------

	static var watchingShaders:Bool = false;

	/**
	 * With the Shaders option off, the effects scripts put on the screen are taken off before each frame is drawn: V-Slice's stages
	 * (the rain of Philly Streets) and mods' scripts don't look at the option, Psych's Lua does. The engine's own (the colors of
	 * the notes, the Sharpness option) stay.
	 */
	public static function watchShaders():Void
	{
		if(watchingShaders) return;
		watchingShaders = true;
		FlxG.signals.preDraw.add(function()
		{
			if(data.shaders) return;
			for (camera in FlxG.cameras.list)
				if(camera != null && camera.filters != null && camera.filters.length > 0)
				{
					var kept:Array<openfl.filters.BitmapFilter> = [for (filter in camera.filters) if(!isEffect(filter)) filter];
					if(kept.length != camera.filters.length) camera.filters = (kept.length > 0) ? kept : null;
				}

			@:privateAccess var gameFilters:Array<openfl.filters.BitmapFilter> = (FlxG.game != null) ? FlxG.game._filters : null;
			if(gameFilters != null && gameFilters.length > 0)
			{
				var kept:Array<openfl.filters.BitmapFilter> = [for (filter in gameFilters) if(!isEffect(filter) || options.GraphicsSettingsSubState.isEngineFilter(filter)) filter];
				if(kept.length != gameFilters.length) FlxG.game.setFilters((kept.length > 0) ? kept : null);
			}
		});
	}

	// A filter that draws through a shader (the effects): the others (a blur...) are openfl's own
	static function isEffect(filter:openfl.filters.BitmapFilter):Bool
		return Std.isOfType(filter, openfl.filters.ShaderFilter);

	/**
	 * What a script giving a sprite a shader gets with the Shaders option off: no shader, unless it's one of the engine's
	 * own (the colors of the notes).
	 */
	public static function allowedShader(shader:Dynamic):Dynamic
	{
		if(shader == null || data.shaders || Std.isOfType(shader, shaders.RGBPalette.RGBPaletteShader)) return shader;
		return null;
	}

	/** Shows the FPS Counter the way the option says. */
	public static function applyFPSCounter():Void
	{
		data.showFPS = (data.fpsCounter != 'Off');
		if(Main.fpsVar == null) return;
		Main.fpsVar.visible = data.showFPS;
		Main.fpsVar.detailed = (data.fpsCounter == 'Detailed');
	}

	// Official Flixel requires a non-zero update rate. Use the highest supported
	// rate for the SDK's unlocked mode without losing the previous cap.
	public static function applyFramerate():Void
	{
		var fps = data.unlockedFramerate ? 320 : data.framerate;
		if(framerateLimit > 0 && fps > framerateLimit) fps = framerateLimit;
		if(fps > FlxG.drawFramerate)
		{
			FlxG.updateFramerate = fps;
			FlxG.drawFramerate = fps;
		}
		else
		{
			FlxG.drawFramerate = fps;
			FlxG.updateFramerate = fps;
		}
		keepPace();
	}

	/**
	 * Holds the game at a lower framerate than the option's for a while (a video that covers the screen has 24 to 60 pictures a second:
	 * more of them only drain a phone's battery). 0 gives the option's back.
	 */
	public static function limitFramerate(limit:Int):Void
	{
		if(framerateLimit == limit) return;
		framerateLimit = limit;
		if(limit < 1 || FlxG.drawFramerate > limit) applyFramerate();
	}
	static var framerateLimit:Int = 0;

	static var pacing:Bool = false;

	// With VSync the screen sets the pace: the game's own timer, which counts whole milliseconds, would come late for some of the
	// screen's frames at the same speed. It's only used for a Framerate lower than the screen's
	static function keepPace():Void
	{
		paceFrames = -1;
		if(data.vsyncMode == 0 || FlxG.stage == null) return;
		var screen:Int = refreshRate();
		if(FlxG.drawFramerate >= screen)
		{
			FlxG.stage.frameRate = Math.max(FlxG.drawFramerate, screen * 2);
			paceFrames = 0;
			paceFrom = haxe.Timer.stamp();
		}
		if(pacing) return;
		pacing = true;
		FlxG.signals.postUpdate.add(watchPace);
		// (flixel puts its own speed back when the window is used again)
		FlxG.signals.focusGained.add(function() FlxG.signals.preUpdate.addOnce(keepPace));
	}

	static var paceFrames:Int = -1; //(-1: the game's own timer has the pace)
	static var paceFrom:Float = 0;

	// The screen doesn't hold the game back when its window is covered or minimized, or if the graphics card's settings say no: the
	// Framerate does it then, instead of twice the screen's pictures being made
	static function watchPace():Void
	{
		if(paceFrames < 0) return;
		paceFrames++;
		var time:Float = haxe.Timer.stamp() - paceFrom;
		if(time < 1) return;
		if(paceFrames / time > refreshRate() * 1.2)
		{
			paceFrames = -1;
			FlxG.stage.frameRate = FlxG.drawFramerate;
			return;
		}
		paceFrames = 0;
		paceFrom += time;
	}

	/** How many times a second the screen the window is on shows a picture. */
	public static function refreshRate():Int
	{
		var window = FlxG.stage.window;
		var rate:Int = (window.display != null && window.display.currentMode != null) ? window.display.currentMode.refreshRate : window.displayMode.refreshRate;
		return (rate > 0) ? rate : 60;
	}

	/** The Framerate the game starts with. */
	public static function defaultFramerate():Int
	{
		// (60 on phones: their screens go to 120 Hz and more, twice the drawing for a graphics card that has less to give, and the heat
		// and battery that come with it. It can be raised in the options)
		return #if mobile 60 #else Std.int(FlxMath.bound(refreshRate(), 60, 320)) #end;
	}

	public static function loadPrefs() {
		watchShaders();
		watchFullscreen();
		#if ACHIEVEMENTS_ALLOWED Achievements.load(); #end

		for (key in Reflect.fields(data))
			if (key != 'gameplaySettings' && Reflect.hasField(FlxG.save.data, key))
				Reflect.setField(data, key, Reflect.field(FlxG.save.data, key));
		
		// (saves from when it was only on or off: the counter that was on had more than the FPS)
		if(FlxG.save.data.fpsCounter == null && data.showFPS) data.fpsCounter = 'Detailed';
		applyFPSCounter();
		WindowColor.apply();

		#if (!html5 && !switch)
		FlxG.autoPause = ClientPrefs.data.autoPause;

		if(FlxG.save.data.framerate == null) data.framerate = defaultFramerate();
		#end

		if(data.vsyncMode != 0) data.vsyncMode = funkin.Preferences.applyVSync(data.vsyncMode);
		applyFramerate();

		if(FlxG.save.data.gameplaySettings != null)
		{
			var savedMap:Map<String, Dynamic> = FlxG.save.data.gameplaySettings;
			for (name => value in savedMap)
				data.gameplaySettings.set(name, value);
		}
		
		// flixel automatically saves your volume!
		if(FlxG.save.data.volume != null)
			FlxG.sound.volume = FlxG.save.data.volume;
		if (FlxG.save.data.mute != null)
			FlxG.sound.muted = FlxG.save.data.mute;

		#if DISCORD_ALLOWED DiscordClient.check(); #end

		// controls on a separate save file
		var save:FlxSave = new FlxSave();
		save.bind('controls_v3', CoolUtil.getSavePath());
		if(save != null)
		{
			if(save.data.keyboard != null)
			{
				var loadedControls:Map<String, Array<FlxKey>> = save.data.keyboard;
				for (control => keys in loadedControls)
					if(keyBinds.exists(control)) keyBinds.set(control, keys);
			}
			if(save.data.gamepad != null)
			{
				var loadedControls:Map<String, Array<FlxGamepadInputID>> = save.data.gamepad;
				for (control => keys in loadedControls)
					if(gamepadBinds.exists(control)) gamepadBinds.set(control, keys);
			}
			reloadVolumeKeys();
		}

		// (only when it changed: the options menu loads everything again when it closes, the window was put back in place each time)
		if (data.windowMode != null && data.windowMode != 'Fullscreen' && data.windowMode != 'Windowed') data.windowMode = 'Windowed';
		if (data.windowMode != null && data.windowMode != appliedWindowMode) applyWindowMode(data.windowMode, appliedWindowMode == null);

		if (data.sharpness != null) {
			options.GraphicsSettingsSubState.applySharpness(data.sharpness);
		}
		backend.Supersampling.apply(data.supersampling);
	}

	static var appliedWindowMode:String = null;

	/**
	 * Keeps the "Window Mode" option saying what the window is: the game going fullscreen or back to a window some other way (Alt+Enter,
	 * F11, a mod's script setting `FlxG.fullscreen`) changes the option too, and it's saved. A mod that checks the option to know if the
	 * game is on fullscreen finds it right. What the option itself does isn't taken for one of those.
	 */
	static var watchingFullscreen:Bool = false;
	static var wasFullscreen:Null<Bool> = null;
	static function watchFullscreen():Void
	{
		#if desktop
		if(watchingFullscreen) return;
		watchingFullscreen = true;
		FlxG.signals.postUpdate.add(function()
		{
			// the game may cause stutter with this enabled!!
			// backend.Native.keepFullscreenCapturable(); //(screenshots of Windows see the game when it's fullscreen)
			var full:Bool = FlxG.fullscreen;
			if(wasFullscreen == null || full == wasFullscreen)
			{
				wasFullscreen = full;
				return;
			}
			wasFullscreen = full;

			var mode:String = full ? 'Fullscreen' : 'Windowed';
			if(appliedWindowMode == mode && data.windowMode == mode) return; //(the option did it)

			appliedWindowMode = mode;
			data.windowMode = mode;
			if(FlxG.save.data != null)
			{
				FlxG.save.data.windowMode = mode;
				FlxG.save.flush();
			}
		});
		#end
	}

	/**
	 * Puts the window in one of the modes of the "Window Mode" option: "Windowed" or "Fullscreen".
	 * (saves from when there was a "Borderless" one get a window)
	 *
	 * @param starting 	When the game is opening: a window is left the size it opened with, instead of being made 1280x720 again.
	 */
	public static function applyWindowMode(mode:String, starting:Bool = false):Void
	{
		appliedWindowMode = mode;
		var window = flixel.FlxG.stage.window;
		if (window == null) return;

		// the monitor the window is on, not always the main one
		var screen = (window.display != null) ? window.display.bounds : null;
		var screenX:Int = (screen != null) ? Std.int(screen.x) : 0;
		var screenY:Int = (screen != null) ? Std.int(screen.y) : 0;
		var screenWidth:Int = (screen != null) ? Std.int(screen.width) : Std.int(openfl.system.Capabilities.screenResolutionX);
		var screenHeight:Int = (screen != null) ? Std.int(screen.height) : Std.int(openfl.system.Capabilities.screenResolutionY);

		switch (mode)
		{
			case 'Fullscreen':
				flixel.FlxG.fullscreen = true;
			default:
				flixel.FlxG.fullscreen = false;
				window.borderless = false;
				if (starting) return;
				WindowKeeper.free(function() {
					flixel.FlxG.resizeWindow(1280, 720);
					window.x = screenX + Std.int((screenWidth - 1280) / 2);
					window.y = screenY + Std.int((screenHeight - 720) / 2);
				});
		}
	}

	inline public static function getGameplaySetting(name:String, defaultValue:Dynamic = null, ?customDefaultValue:Bool = false):Dynamic
	{
		if(!customDefaultValue) defaultValue = defaultData.gameplaySettings.get(name);
		return /*PlayState.isStoryMode ? defaultValue : */ (data.gameplaySettings.exists(name) ? data.gameplaySettings.get(name) : defaultValue);
	}

	public static function reloadVolumeKeys()
	{
		TitleState.muteKeys = keyBinds.get('volume_mute').copy();
		TitleState.volumeDownKeys = keyBinds.get('volume_down').copy();
		TitleState.volumeUpKeys = keyBinds.get('volume_up').copy();
		toggleVolumeKeys(true);
	}
	public static function toggleVolumeKeys(?turnOn:Bool = true)
	{
		final emptyArray = [];
		FlxG.sound.muteKeys = turnOn ? TitleState.muteKeys : emptyArray;
		FlxG.sound.volumeDownKeys = turnOn ? TitleState.volumeDownKeys : emptyArray;
		FlxG.sound.volumeUpKeys = turnOn ? TitleState.volumeUpKeys : emptyArray;
	}
}
