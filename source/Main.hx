package;

import debug.FPSCounter;

import flixel.graphics.FlxGraphic;
import flixel.FlxGame;
import openfl.filters.BitmapFilter;
import flixel.FlxState;
import haxe.io.Path;
import openfl.Assets;
import openfl.Lib;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.display.StageScaleMode;
import lime.app.Application;
import states.TitleState;

#if HSCRIPT_ALLOWED
import crowplexus.iris.Iris;
import psychlua.HScript.HScriptInfos;
#end

#if (linux || mac)
import lime.graphics.Image;
#end

#if desktop
import backend.ALSoftConfig; // Just to make sure DCE doesn't remove this, since it's not directly referenced anywhere else.
#end

//crash handler stuff
#if CRASH_HANDLER
import openfl.events.UncaughtErrorEvent;
import haxe.CallStack;
import haxe.io.Path;
#end

import backend.Highscore;

// NATIVE API STUFF, YOU CAN IGNORE THIS AND SCROLL //
#if (linux && !debug)
@:cppInclude('./external/gamemode_client.h')
@:cppFileCode('#define GAMEMODE_AUTO')
#end

#if mac
// hxcpp 4.3.2's zlib takes every Mac for the old Mac OS and turns fdopen into NULL, which breaks the system's own stdio.h in the
// current Xcode. With fdopen already defined (as itself) it is left alone. The official file goes first, so that its group exists.
@:buildXml('<include name="${HXCPP}/src/hx/libs/zlib/Build.xml" /><files id="hxcpp_zlib"><compilerflag value="-Dfdopen=fdopen" if="macos" /></files>')
#end

// Android: the game's library is made for phones with 16 KB memory pages too (some new ones, Android 15 and newer), which only
// load a library whose parts are aligned to 16 KB: it was aligned to 4 KB and those phones didn't start the game ("program
// alignment (4096) cannot be smaller than system page size"). Added to hxcpp's linker of the library; it costs nothing on the
// other phones. libVLC and libc++ come aligned (see fixes/README.md), and art/buildScripts/build_android.ps1 checks all of them.
// armv7 (32-bit phones): hxcpp compiles it for an older ARM without atomic instructions, so the compiler calls __atomic_* functions
// instead, which come from the NDK's libatomic. It wasn't linked, and those phones didn't start the game ("cannot locate symbol
// __atomic_compare_exchange_4"): linked statically now (build_android.ps1 checks that none is left missing)
#if android
@:buildXml('<linker id="dll" if="HXCPP_ARM64"><flag value="-Wl,-z,max-page-size=16384" /></linker><linker id="dll" if="HXCPP_ARMV7"><lib name="-latomic" /></linker>')
#end
// // // // // // // // //
class Main extends Sprite
{
	public static final game = {
		width: 1280, // WINDOW width
		height: 720, // WINDOW height
		initialState: TitleState, // initial game state
		framerate: 60, // default framerate
		skipSplash: true, // if the default flixel splash screen should be skipped
		startFullscreen: false // if the game should start at fullscreen mode
	};

	public static var fpsVar:FPSCounter;

	// You can pretty much ignore everything from here on - your code should go in your states.

	public static function main():Void
	{
		roomForGarbage();
		Lib.current.addChild(new Main());
	}

	// The garbage collector stops the game while it runs (30 ms on a fast PC with a big V-Slice mod, three times that on a slow one), and
	// it runs each time the game has made as much new memory as it keeps in small things. With twice that room (32 MB at least) it runs
	// half as often, the same length each time, for some tens of MB more kept free: a song with a big mod stutters every 7 s instead of
	// every 3.5 s. (Phones keep hxcpp's own: their RAM is tighter. The variables hxcpp reads, HXCPP_TARGET_FREE_SPACE and
	// HXCPP_MINIMUM_FREE_SPACE, still win when they're set)
	static function roomForGarbage():Void
	{
		#if (cpp && desktop)
		if(Sys.getEnv('HXCPP_TARGET_FREE_SPACE') == null) untyped __cpp__('hx::sgTargetFreeSpacePercentage = 200');
		if(Sys.getEnv('HXCPP_MINIMUM_FREE_SPACE') == null) untyped __cpp__('if (hx::sgMinimumFreeSpace < 32 * 1024 * 1024) hx::sgMinimumFreeSpace = 32 * 1024 * 1024');
		#end
	}

	public function new()
	{
		super();

		#if (cpp && windows)
		backend.Native.fixScaling();
		#end

		#if mobile
		// (the game's own folder of the phone, where its files are copied to: see backend.MobileStorage)
		backend.MobileStorage.setup();
		#elseif (cpp && desktop)
		// The mods, the songs and everything the game reads or writes by itself are looked for from the folder the game was opened on,
		// which is its own when it's opened by clicking on it, and anything else when it's a shortcut, a launcher or a command line doing it
		try
		{
			var folder:String = haxe.io.Path.directory(Sys.programPath());
			if(folder != null && folder.length > 0 && sys.FileSystem.exists(folder)) Sys.setCwd(folder);
		}
		catch(e:Dynamic) {}
		#end
		#if VIDEOS_ALLOWED
		// (hxvlc 2.3's own options already have "--no-lua": options given here would take the place of all of them)
		hxvlc.util.Handle.init();
		#end

		#if LUA_ALLOWED
		Mods.pushGlobalMods();
		#end
		#if sys backend.ModInstall.recover(); #end //(a mod whose files were being changed when the game closed)
		backend.SaveFiles.bind(FlxG.save, 'funkin');
		// (the options are read by the title screen, which can be a mod's own: whose, it has to be known before)
		var menusFrom:Dynamic = Reflect.field(FlxG.save.data, 'menusFrom');
		if(Std.isOfType(menusFrom, String)) ClientPrefs.data.menusFrom = menusFrom;
		Mods.loadTopMod();
		Highscore.load();

		#if HSCRIPT_ALLOWED
		Iris.warn = function(x, ?pos:haxe.PosInfos) {
			Iris.logLevel(WARN, x, pos);
			var newPos:HScriptInfos = cast pos;
			if (newPos.showLine == null) newPos.showLine = true;
			var msgInfo:String = (newPos.funcName != null ? '(${newPos.funcName}) - ' : '')  + '${newPos.fileName}:';
			#if LUA_ALLOWED
			if (newPos.isLua == true) {
				msgInfo += 'HScript:';
				newPos.showLine = false;
			}
			#end
			if (newPos.showLine == true) {
				msgInfo += '${newPos.lineNumber}:';
			}
			msgInfo += ' $x';
			if (PlayState.instance != null && FlxG.state == PlayState.instance)
				PlayState.instance.addTextToDebug('WARNING: $msgInfo', FlxColor.YELLOW);
			else
				psychlua.StateScripts.print('WARNING: $msgInfo', FlxColor.YELLOW);
		}
		Iris.error = function(x, ?pos:haxe.PosInfos) {
			Iris.logLevel(ERROR, x, pos);
			var newPos:HScriptInfos = cast pos;
			if (newPos.showLine == null) newPos.showLine = true;
			var msgInfo:String = (newPos.funcName != null ? '(${newPos.funcName}) - ' : '')  + '${newPos.fileName}:';
			#if LUA_ALLOWED
			if (newPos.isLua == true) {
				msgInfo += 'HScript:';
				newPos.showLine = false;
			}
			#end
			if (newPos.showLine == true) {
				msgInfo += '${newPos.lineNumber}:';
			}
			msgInfo += ' $x';
			if (PlayState.instance != null && FlxG.state == PlayState.instance)
				PlayState.instance.addTextToDebug('ERROR: $msgInfo', FlxColor.RED);
			else
				psychlua.StateScripts.print('ERROR: $msgInfo', FlxColor.RED);
		}
		#if sys backend.MobileStorage.watchScreens(); #end
		psychlua.StateScripts.init();
		Iris.fatal = function(x, ?pos:haxe.PosInfos) {
			Iris.logLevel(FATAL, x, pos);
			var newPos:HScriptInfos = cast pos;
			if (newPos.showLine == null) newPos.showLine = true;
			var msgInfo:String = (newPos.funcName != null ? '(${newPos.funcName}) - ' : '')  + '${newPos.fileName}:';
			#if LUA_ALLOWED
			if (newPos.isLua == true) {
				msgInfo += 'HScript:';
				newPos.showLine = false;
			}
			#end
			if (newPos.showLine == true) {
				msgInfo += '${newPos.lineNumber}:';
			}
			msgInfo += ' $x';
			if (PlayState.instance != null)
				PlayState.instance.addTextToDebug('FATAL: $msgInfo', 0xFFBB0000);
		}
		#end

		#if LUA_ALLOWED Lua.set_callbacks_function(cpp.Callable.fromStaticFunction(psychlua.CallbackHandler.call)); #end
		Controls.instance = new Controls();
		ClientPrefs.loadDefaultKeys();
		#if ACHIEVEMENTS_ALLOWED Achievements.load(); #end
		var startState:Class<FlxState> = game.initialState;
		#if mobile
		// (the first time on a phone the game's files are copied to its folder before anything else)
		if(backend.MobileStorage.needsCopy()) startState = backend.MobileStorage.CopyState;
		#end
		var flxGame:FlxGame = new VortexGame(game.width, game.height, startState, game.framerate, game.framerate, game.skipSplash, game.startFullscreen);
		addChild(flxGame);
		// OpenFL tests what the mouse is over on every move, down to what each camera drew (all of a song's sprites, rasterized
		// to check): up to a second each time on a busy song. Flixel reads the mouse from the stage, not from these, and the
		// engine's own clickable things (tutorial, chat, screenshots) are on the stage too
		flxGame.mouseEnabled = false;
		flxGame.mouseChildren = false;
		// (V-Slice's mods change the size of the game for a song. Set once there's a state, which setting it tells about the size:
		// flixel may have made the first one already, while the game was being added)
		if(FlxG.state != null) FlxG.scaleMode = new backend.GameScaleMode();
		else FlxG.signals.postGameStart.addOnce(function() FlxG.scaleMode = new backend.GameScaleMode());
		backend.TouchControls.init(); //(the menus taken by touching, see backend.TouchMenus)
		backend.SoundLoader.guardDestroyedSounds();
		backend.MobileGraphics.apply(); //(phones: the resolution the game is drawn at)
		backend.MenuSides.install(); //(Widescreen: the menus' backgrounds on the bars around them)
		backend.FilterResolution.listen(); //(Shaders, "Half": the size the shaders over a camera are drawn at)
		backend.MobileGraphics.keepVSyncOff(); //(phones: VSync stays off, as the project asks)
		backend.RotatedCameras.install();
		backend.Native.WindowFocus.install();
		backend.Native.syncFullscreenOnRestore();
		#if (cpp && windows)
		backend.WindowDrag.install();
		#end
		backend.CustomCursor.init(); //(images/cursor.png, if there's one)
		backend.OnlineChat.init(); //(the online matches' chat, over every screen)
		backend.Screenshots.init(); //(the screenshot key, see the Controls menu)
		backend.Tutorial.init(); //(the "Tutorial" button of the screens that have one)
		backend.ExtraKeys.init(); //(songs with more or fewer than 4 arrows)
		#if sys
		backend.ModTexts.init(); //(Flixel reads the .xml of a mod)
		#end

		// (phones too: the FPS Counter option is there for them as well)
		fpsVar = new FPSCounter(10, 3, 0xFFFFFF);
		addChild(fpsVar);
		#if !mobile
		Lib.current.stage.align = "tl";
		Lib.current.stage.scaleMode = StageScaleMode.NO_SCALE;
		#end
		ClientPrefs.applyFPSCounter();

		#if (linux || mac) // fix the app icon not showing up on the Linux Panel / Mac Dock
		var icon = Image.fromFile(backend.MobileStorage.forLime("icon.png"));
		Lib.current.stage.window.setIcon(icon);
		#end

		#if html5
		FlxG.autoPause = false;
		FlxG.mouse.visible = false;
		#end

		// The time of each frame is the time it really took, not 1/framerate. Flixel only starts the game (FlxG.reset(), which turns
		// fixedTimestep back on) once Main is on the screen, after this, and again on FlxG.resetGame(): with it on, a frame that took
		// longer than the FPS limit asks for moved the game by less than it took, and below the limit everything went in slow motion,
		// a bit behind the music (the notes were hit late). V-Slice turns it off too
		FlxG.fixedTimestep = false;
		FlxG.signals.postGameReset.add(function() FlxG.fixedTimestep = false);
		FlxG.game.focusLostFramerate = 60;
		FlxG.keys.preventDefaultKeys = [TAB];
		
		#if CRASH_HANDLER
		backend.CrashHandler.init(); //(an error no longer closes the game: see states.CrashState)
		#end

		#if DISCORD_ALLOWED
		DiscordClient.prepare();
		#end

		// shader coords fix
		FlxG.signals.gameResized.add(function (w, h) {
		     if (FlxG.cameras != null) {
			   for (cam in FlxG.cameras.list) {
				if (cam != null && cam.filters != null)
					resetSpriteCache(cam.flashSprite);
			   }
			}

			if (FlxG.game != null)
			resetSpriteCache(FlxG.game);
		});
	}

	static function resetSpriteCache(sprite:Sprite):Void {
		@:privateAccess {
		        sprite.__cacheBitmap = null;
			sprite.__cacheBitmapData = null;
			// (and the other two pictures a filter is drawn with: OpenFL only makes them again when they're too small, and one left at the
			// old window's size, after leaving fullscreen, had the shaders' camera drawn bigger and moved over, part of the stage twice)
			sprite.__cacheBitmapData2 = null;
			sprite.__cacheBitmapData3 = null;
		}
	}

}

/**
 * Flixel's game, with the engine's own filters kept on it: a mod that puts its filters on the whole game
 * (`FlxG.game.setFilters([...])`, for a shader effect) or takes them all out used to take the Sharpness option's away too,
 * until the option was changed again. It stays, after the mod's (on the picture they make).
 */
class VortexGame extends FlxGame
{
	public function new(width:Int, height:Int, state:Class<FlxState>, updateFramerate:Int, drawFramerate:Int, skipSplash:Bool, fullscreen:Bool)
	{
		super(width, height, state, updateFramerate, drawFramerate, skipSplash, fullscreen);
		// (the volume: keys that reach any of them, and the bar that shows it. Before the game starts, which makes the bar)
		backend.VolumeKeys.install();
		_customSoundTray = objects.VolumeBar;
	}

	override public function setFilters(filters:Array<BitmapFilter>):Void
	{
		super.setFilters(options.GraphicsSettingsSubState.withEngineFilters(filters));
	}
}
