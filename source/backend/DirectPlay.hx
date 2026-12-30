package backend;

#if sys
import openfl.display.BitmapData;
import openfl.display.PNGEncoderOptions;
import openfl.events.Event;
import options.OptionsState;
#if !mobile import options.GraphicsSettingsSubState.applySharpness; #end
import sys.FileSystem;
import sys.io.File;
import backend.Native.AppExit;

/**
 * Opens the game right on a song, to test one without going through the menus. It only does anything when the game is started with a song:
 *
 *   VortexEngine.exe --song=stress --mod=base --difficulty=hard --player=pico --botplay --shots=5,20 --quit=25
 *
 * --song=NAME          The song, by the name of its folder.
 * --difficulty=NAME    One of its difficulties ("hard", "erect"...), the default one if left out.
 * --mod=FOLDER         Folder of the mod it's from, or "base" for the V-Slice content that comes with the game. The first one that has it if left out.
 * --player=ID          Player of Character Select to play as ("pico"), which is what picks a song's Pico Mix.
 * --botplay            The notes are hit by themselves.
 * --practice           Practice mode: the player can't die, to get to the end of a song without the notes being hit for it.
 * --opponent           Plays the opponent's side ("Play as Opponent"). Without it that modifier is off for the run, whatever is saved.
 * --onlysick --randomchart --scrollswap --notefadein --notefadeout --randomspeed --hiddennotes --speedmiss --instakill
 *                    --healthdrain=0.5   Gameplay changers on for this run (off unless given, whatever is saved).
 * --rate=2             How fast the song is played, like the option of the gameplay changers.
 * --keycount=5         The song is played with that many arrows on each side (1 to 9), whatever its chart says: to see how they look.
 * --time=SECONDS       Starts the song from that point.
 * --charting           Plays it the way the chart editor does to test a chart, which is how V-Slice scripts know to skip their cutscenes.
 * --story              Plays it as if it had been picked on Story Mode (a week of this one song), which is where some cutscenes are shown.
 *                      "--story=song2,song3" are the songs of the week that come after it.
 * --volume=0.2         From 0 to 1.
 * --shots=5,12.5       Seconds after the song is opened at which a picture of the game is saved, as "directplay_(number).png"...
 * --shotdir=FOLDER     ...in this folder, the game's own if left out.
 * --quit=SECONDS       Closes the game that long after the song is opened.
 * --quitonend          Closes the game when the song is over (the game left it: the results, Freeplay...), to play songs whole.
 *                      A game over (3 seconds on its screen) ends it too.
 * --touch            The mouse counts as a finger on the menus too (dragging moves through them, a click picks), like on a phone.
 * --profileat=SECONDS  With hxcpp's profiler (vortex.py profile): it starts counting then, so only what's done from there is in it.
 * --window=WIDTHxHEIGHT  The size of the window for this run ("--window=2560x1080" is an ultrawide screen).
 * --dragat=SECONDS:LENGTH  The window is moved around for LENGTH seconds from then ("--dragat=5:3:size": resized), like with the mouse.
 * --date=YYYY-MM-DD  The day this run takes as today, for the themes of a time of the year ("--date=2026-12-25": Christmas's).
 * --pref=NAME=VALUE    One of the game's options as this run should have it ("--pref=songCredits=false", more separated by commas).
 * --menu=options       Opens the options menu instead of a song (--select=NUMBER picks which of its entries is selected, from 0).
 * --menu=main          Opens another menu instead: "main", "story", "credits", "charselect", "charselecteditor", "modconfigs" (and "freeplay", "boot", "options").
 *                      "charselecteditor:(id)" opens the Character Select editor on that player.
 * --menufirst=SECONDS  Opens the Freeplay menu first and the song from there after that long, like someone picking it: the mods' menu
 *                      scripts get to run, and the song is loaded over a menu instead of over the title screen.
 * --phoneui           V-Slice mods' scripts see a phone (`#if mobile`, `FlxG.onMobile`...), to try what they do there on a computer.
 * --nomenuscripts      The menus don't run the modules of the V-Slice mods (to see what they leave behind).
 * --cpumasks          Masked layers of texture atlases are cut on the CPU, the old way (to compare with the graphics card's way).
 * --imagesat=SECONDS That long after the song (or menu) opens, the images loaded and the memory each takes, the biggest first.
 * --perf               Every 5 seconds, how long the update and the drawing take, and what of the screen or which script takes the most.
 * --hitches=SECONDS    Each frame that took longer than that (0.05), with why: update, drawing, the slowest objects and scripts, and if
 *                      the garbage collector ran.
 * --onlineskin=FOLDER/ID  With --online: the skin this player picked (a character, and the mod it's from: "/pico" is one of the game's).
 * --onlinesilence=S  With --online: seconds without anything from the other game until the connection is taken as lost (40).
 * --onlineintro      With --online: the room's intro (the stage's lights going on) is played, which test runs skip otherwise.
 * --events             Each screen that opens and each sound that starts, with its time.
 * --slowprepare=SECONDS The first song prepared (LoadingState.prepareToSong) reads its opponent that much later, as a slow phone would.
 * --checkpng=FOLDER,FOLDER,FILE  Compares the engine's PNG decoder with lime's on every PNG of those folders, and writes it on that file.
 * --gcprobe=SECONDS   That long after the song (or menu) opens, how long a full garbage collection takes, written on the output.
 * --gccount            Every 10 seconds, how many times the garbage collector ran, and how long it held the game: without --perf and
 *                      --hitches, whose own measuring makes garbage of its own (what the game makes by itself is what this is for).
 * --firstmenu=NAME     With --menufirst: another menu to open the song from ("main", "story", "credits", "options", "psychfreeplay",
 *                      "vslicefreeplay"), to find what a menu leaves behind for the song.
 * --filechecks         How many times the storage was asked if a file is there while each screen opened ("FILECHECKS states.MainMenuState 700").
 * --phonefiles         Files are looked for the way phones do it, which tell capital letters apart (see backend.MobileStorage).
 * --nofolders          Without remembering the folders that aren't there while a screen opens, to compare.
 * --skipdialogue       Goes through a V-Slice dialogue by itself: skips it a second and a half after it shows up.
 * --menu=boot          Opens the game the usual way (the warnings, the title screen...), with the pictures and --quit counted from then.
 * --keys=3:13,6.5:40   Keys pressed by themselves: seconds, a colon and the key's code (13 is ENTER, 27 ESCAPE, 37 to 40 the arrows);
 *                      another colon and seconds holds it down for that long (5:16:2 is SHIFT held from 5 to 7 seconds).
 * --songkeys=1.2:65   The same, at a time of the song instead (seconds of the song: 1.2:65 presses A when the song is at 1.2 s),
 *                      to hit notes like someone playing (the times of the chart's notes, divided by 1000).
 * --maxtexture=4096   The biggest texture the graphics card takes, smaller for this run (a cheap phone's): bigger images are shrunk.
 * --fullscreenat=SECONDS  The window goes fullscreen then, like with ALT+ENTER; --windowedat=SECONDS leaves it (and writes the size it's left with).
 * --resizeat=SECONDS:WIDTHxHEIGHT  The window is resized then, like dragging its edge with the game open ("--resizeat=5:1578x720").
 * --scriptlog         Every message of the Lua scripts is written on the output, the ones hidden without "luaDebugMode" too.
 * --luatest          A bare Lua state runs a line when the game opens, each step written to last_steps.txt (finds where Lua breaks).
 * --crashat=SECONDS   Makes the game crash that long after the song (or menu) is opened, to try the crash screen.
 * --checkgraphics     Says what's drawn with an image that was already thrown away (which crashes the game), once for each.
 * --touchlog           Writes every finger that touches the screen to the log: where it landed and what it touched (phones).
 * --editorsave=DIR    What the editors save is written to that folder, without asking where.
 * --mouse=4:move:640:300,4.2:down,4.3:move:700:500:0.5,5:up
 *                      The mouse, used by itself: seconds, a colon and what it does. "move:X:Y" (on the game's 1280x720, and a
 *                      number of seconds to get there little by little), "down"/"up" (left button), "rdown"/"rup" (right),
 *                      "mdown"/"mup" (middle), "wheel:N" (up is positive). With "--song", "--menu=charteditor" opens the chart
 *                      editor with that song instead of playing it.
 * --updatelocal=1.0   Checks for updates as if this build were that version (test runs don't check otherwise).
 * --savefolder=NAME    A save folder of its own for this run (options, scores, key binds): a new name is the game as someone who never opened it has it.
 * --log=FILE           Writes down what every character is doing on each frame of the song: the song's time, and for each one its
 *                      animation, the frame it's on, if it's over, if it can't be interrupted and if the character is visible.
 * --watch=NAME,NAME    Added to each line of the log: sprites of the stage by their name (alpha, color, blend mode and if they're hidden),
 *                      and variables of the V-Slice stage script, written as "stage.variable".
 *
 * Nothing it changes (player, botplay, volume) is saved by it.
 */
class DirectPlay
{
	static var options:Map<String, String> = null;
	static var started:Bool = false;

	static var songOpenedAt:Float = -1;
	static var shotTimes:Array<Float> = [];
	static var shotsTaken:Int = 0;
	static var quitAfter:Float = -1;
	static var profiling:Bool = false;
	static var reachedSong:Bool = false; //(for --quitonend)
	static var leftSongAt:Float = -1;
	static var gameOverAt:Float = -1;
	static var keepingFocus:Bool = false; //(Auto Pause kept off for a test, see start()) //(for --quitonend: when the game over screen came up)

	/**
	 * If the game was opened with options of this tool: nothing is asked on the internet for a test.
	 */
	public static function isTestRun():Bool
	{
		read();
		return options.keys().hasNext();
	}

	/**
	 * "--updatelocal=1.0": the update check goes on as if this build were that version.
	 */
	public static function pretendVersion():String
	{
		read();
		return options.get('updatelocal');
	}

	static function read():Void
	{
		if(options != null) return;

		options = [];
		var args:Array<String> = Sys.args();
		#if mobile
		// (a phone can't be given these when the game is opened: they're read from "directplay.txt" in the game's folder, one per
		// line, which is then renamed so the next time the game opens normally)
		try
		{
			if(sys.FileSystem.exists('directplay.txt'))
			{
				args = args.concat([for (line in ~/[\r\n]+/g.split(sys.io.File.getContent('directplay.txt'))) StringTools.trim(line)]);
				if(sys.FileSystem.exists('directplay.used.txt')) sys.FileSystem.deleteFile('directplay.used.txt');
				sys.FileSystem.rename('directplay.txt', 'directplay.used.txt');
			}
		}
		catch(e:Dynamic) {}
		#end
		for (arg in args)
		{
			if(!arg.startsWith('--')) continue;

			var equals:Int = arg.indexOf('=');
			if(equals < 0) options.set(arg.substr(2).toLowerCase(), '');
			else options.set(arg.substring(2, equals).toLowerCase(), arg.substr(equals + 1));
		}

		// (the themes of a time of the year are by the date: see backend.Seasonal)
		if(options.exists('phonefiles')) MobileStorage.phonePaths = true;
		if(options.exists('nofolders')) MobileStorage.remembering = false;
		if(options.exists('filechecks'))
			FlxG.signals.postStateSwitch.add(function()
			{
				trace('FILECHECKS ' + Type.getClassName(Type.getClass(FlxG.state)) + ' ' + MobileStorage.checks);
				MobileStorage.checks = 0;
			});
		if(options.exists('date'))
		{
			try backend.Seasonal.fakeDate = Date.fromString(options.get('date')) catch(e:Dynamic) trace('--date: not a date (YYYY-MM-DD): ' + options.get('date'));
		}
	}

	/**
	 * With "--scriptlog", every message of a Lua script is written on the output, the ones only shown with "luaDebugMode" on too
	 * (to find what scripts of a mod fail on: most of their errors aren't shown while playing).
	 */
	/**
	 * "--nomenuscripts": the menus don't run the V-Slice mods' modules, to see what they cost.
	 */
	public static function has(option:String):Bool
	{
		read();
		return options.exists(option);
	}

	public static function option(name:String):String
	{
		read();
		return options.get(name);
	}

	public static var scriptLog(get, never):Bool;
	static function get_scriptLog():Bool
	{
		read();
		return options.exists('scriptlog');
	}

	/**
	 * If the game was started for a test (with any of these options), not by someone playing it.
	 */
	public static var testRun(get, never):Bool;
	static function get_testRun():Bool
	{
		read();
		return options.keys().hasNext();
	}

	/**
	 * With "--editorsave=FOLDER", what an editor saves goes straight to that folder instead of asking where (to test what the editors save).
	 * True if it was written there.
	 */
	public static function editorSave(fileName:String, text:String):Bool
	{
		#if sys
		read();
		if(!options.exists('editorsave')) return false;
		var folder:String = options.get('editorsave');
		if(!sys.FileSystem.exists(folder)) sys.FileSystem.createDirectory(folder);
		sys.io.File.saveContent(haxe.io.Path.join([folder, fileName]), text);
		trace('Editor saved "$fileName" to $folder');
		return true;
		#else
		return false;
		#end
	}

	/** The same, for files that aren't text (an editor's images). */
	public static function editorSaveBytes(fileName:String, bytes:haxe.io.Bytes):Bool
	{
		#if sys
		read();
		if(!options.exists('editorsave')) return false;
		var folder:String = options.get('editorsave');
		if(!sys.FileSystem.exists(folder)) sys.FileSystem.createDirectory(folder);
		sys.io.File.saveBytes(haxe.io.Path.join([folder, fileName]), bytes);
		trace('Editor saved "$fileName" to $folder');
		return true;
		#else
		return false;
		#end
	}

	/**
	 * "--editoropen=FILE": the file an editor's "open" button takes, without its dialog (null when not given).
	 */
	public static function editorOpen():String
	{
		#if sys
		read();
		return options.exists('editoropen') ? options.get('editoropen') : null;
		#else
		return null;
		#end
	}

	#if (cpp && HXCPP_PROFILER)
	static function startProfiler():Void
	{
		profiling = true;
		cpp.vm.Profiler.start(options.get('profile'));
		beforeQuit.push(function() cpp.vm.Profiler.stop());
	}
	#end

	static function number(name:String, fallback:Float):Float
	{
		var value:Float = options.exists(name) ? Std.parseFloat(options.get(name)) : Math.NaN;
		return Math.isNaN(value) ? fallback : value;
	}

	/**
	 * Called by the title screen once the game is set up, the first time it opens.
	 * Returns true if the game was started with a song, which is then being opened in the title screen's place.
	 */
	public static function start():Bool
	{
		read();

		var songName:String = options.get('song');

		// (the title screen reads the options again each time it's made before the game is all set up, the Auto Pause one included:
		// a run that nobody is looking at would stop right there, waiting for its window to be clicked on)
		if(started) FlxG.autoPause = false;
		// (and it stays off: screens put it back to the option when they're destroyed, and Freeplay is destroyed after the song it
		// opened is on, which then stopped at its first frame. Checked from the window's own frames, which come even when it's stopped)
		if(!keepingFocus && options.keys().hasNext())
		{
			keepingFocus = true;
			FlxG.stage.addEventListener(Event.ENTER_FRAME, function(_) if(FlxG.autoPause) FlxG.autoPause = false);
		}

		if(!started && options.get('menu') == 'boot')
		{
			started = true;
			applyPrefs();
			watch();
			songOpenedAt = haxe.Timer.stamp();
			if(options.exists('volume')) FlxG.sound.volume = FlxMath.bound(number('volume', 1), 0, 1);
			return false;
		}
		// (an online match against another copy of the game: "--online=host" or "--online=join:127.0.0.1", the host plays "--onlinesong")
		if(!started && options.exists('online'))
		{
			started = true;
			applyPrefs();
			watch();
			songOpenedAt = haxe.Timer.stamp();
			if(options.exists('volume')) FlxG.sound.volume = FlxMath.bound(number('volume', 1), 0, 1);
			if(FlxG.sound.music == null) FlxG.sound.playMusic(Paths.music('freakyMenu'), 0);

			NetworkManager.testLog = true;
			NetworkManager.testBotplay = options.exists('botplay');
			NetworkManager.testDelay = number('onlinedelay', 0);
			NetworkManager.testJitter = number('onlinejitter', 0);
			if(options.exists('onlinesilence')) backend.OnlineConnection.silence = number('onlinesilence', 40);
			var mode:String = options.get('online');
			if(mode == 'host') NetworkManager.hostServer();
			else if(mode.startsWith('join:')) NetworkManager.joinServer(mode.substr(5));
			states.MultiplayerMenuState.testSong = options.get('onlinesong');
			states.MultiplayerMenuState.testAcceptMods = options.exists('onlineaccept');
			var answer:String = options.get('onlineaccept');
			if(answer == 'noscripts' || answer == 'no') states.MultiplayerMenuState.testAnswer = answer;
			if(options.exists('onlinewin')) states.MultiplayerMenuState.testWinCondition = options.get('onlinewin');
			if(options.exists('time')) PlayState.startOnTime = Math.max(0, number('time', 0)) * 1000; //(both sides start the match there)
			states.MultiplayerMenuState.testDifficulty = options.get('difficulty');
			if(options.exists('onlinerole')) states.MultiplayerMenuState.testRole = options.get('onlinerole');
			states.MultiplayerMenuState.testRounds = Std.int(number('onlinerounds', 1));
			states.MultiplayerMenuState.testIntro = options.exists('onlineintro');
			if(options.exists('onlineskin'))
			{
				var skin:String = options.get('onlineskin');
				var slash:Int = skin.lastIndexOf('/');
				OnlineSkin.testSkin = {folder: skin.substr(0, Std.int(Math.max(0, slash))), id: skin.substr(slash + 1)};
			}
			MusicBeatState.switchState(new states.MultiplayerMenuState());
			return true;
		}
		if(!started && options.get('menu') == 'freeplay')
		{
			started = true;
			applyPrefs();
			watch();
			songOpenedAt = haxe.Timer.stamp(); //(`--keys` count from now)
			if(options.exists('volume')) FlxG.sound.volume = FlxMath.bound(number('volume', 1), 0, 1);
			if(FlxG.sound.music == null) FlxG.sound.playMusic(Paths.music('freakyMenu'), 0);
			if(options.exists('player')) PlayableCharacters.select(options.get('player'));
			FlxG.signals.postStateSwitch.add(function() FlxG.autoPause = false); //(the menus set it back to the option when they're made)

			// ("--song" with "--mod": the menu opens stopped on that song, as if someone scrolled to it)
			if(options.exists('song'))
			{
				@:privateAccess states.FreeplayStateVslice.rememberedSong = (options.exists('mod') ? options.get('mod') : '') + ':' + Paths.formatToSongPath(options.get('song'));
				if(options.exists('difficulty')) @:privateAccess states.FreeplayStateVslice.rememberedDifficulty = Paths.formatToSongPath(options.get('difficulty'));
			}

			if(ClientPrefs.data.freeplayStyle == 'V-Slice') MusicBeatState.switchState(new states.FreeplayStateVslice());
			else MusicBeatState.switchState(new states.FreeplayState());
			return true;
		}
		#if LUA_ALLOWED
		// "--luatest": a bare Lua state loads and runs a line, written on the output step by step (finds where Lua breaks on a platform)
		if(options.exists('luatest'))
		{
			StepLog.add('luatest: newstate');
			var state = llua.LuaL.newstate();
			StepLog.add('luatest: state ' + (state != null));
			llua.LuaL.openlibs(state);
			StepLog.add('luatest: openlibs done');
			var status:Int = llua.LuaL.loadstring(state, 'return 1 + 1');
			StepLog.add('luatest: loadstring ' + status);
			var run:Int = llua.Lua.pcall(state, 0, 1, 0);
			StepLog.add('luatest: pcall ' + run + ' gives ' + llua.Lua.tonumber(state, -1));
			llua.Lua.close(state);
			StepLog.add('luatest: closed');
		}
		#end
		// (one of the other menus, to see what the mods' scripts do on it: "main", "story", "credits", "charselect")
		// ("charselecteditor:(id)" opens the editor on that player)
		var menuName:String = options.get('menu');
		var menuArg:String = null;
		if(menuName != null && menuName.indexOf(':') > 0)
		{
			menuArg = menuName.substr(menuName.indexOf(':') + 1);
			menuName = menuName.substr(0, menuName.indexOf(':'));
		}
		var otherMenu:Void->flixel.FlxState = switch(menuName)
		{
			case 'main': () -> new states.MainMenuState();
			case 'story': () -> new states.StoryMenuState();
			case 'credits': () -> new states.CreditsState();
			case 'charselect': () -> new states.CharacterSelectState();
			case 'modconfigs': () -> funkin.ui.options.OptionsState.modConfigs(); //(V-Slice's options menu, with the mods' settings)
			case 'charselecteditor': () -> new states.editors.CharSelectEditorState(menuArg);
			case 'editors': () -> new states.editors.MasterEditorMenu();
			// ("--menu=layout:StoryMenuState": the Menu Layout editor on that screen)
			case 'layout': () -> states.editors.MenuLayoutEditor.screenFor((menuArg != null) ? menuArg : 'MainMenuState');
			case 'gallery': () -> new states.GalleryState();
			case 'mods': () -> new states.ModsMenuState(options.get('mod')); //("--mod" picks the one selected)
			#if ACHIEVEMENTS_ALLOWED
			case 'achievements': () -> new states.AchievementsMenuState();
			#end
			case 'multiplayer': () -> new states.MultiplayerMenuState();
			case 'stageeditor': () -> new states.editors.StageEditorState();
			case 'chareditor': () -> new states.editors.CharacterEditorState(options.exists('char') ? options.get('char') : objects.Character.DEFAULT_CHARACTER, false); //("--char=NAME" opens that one)
			case 'portraiteditor': () -> new states.editors.DialogueCharacterEditorState();
			case 'menucharactereditor': () -> new states.editors.MenuCharacterEditorState();
			case 'weekeditor': () -> new states.editors.WeekEditorState();
			case 'dialogueeditor': () -> new states.editors.DialogueEditorState();
			case 'splasheditor': () -> new states.editors.NoteSplashEditorState();
			// ("--menu=script:GalleryMenuState": a menu a mod's V-Slice scripts make)
			case name if(name != null && name.startsWith('script:')):
				function() {
					var made:flixel.FlxState = funkin.modding.base.ScriptedClasses.make(backend.MusicBeatState, [name.substr('script:'.length)]);
					return (made != null) ? made : new states.MainMenuState();
				};
			default: null;
		}
		if(!started && otherMenu != null)
		{
			started = true;
			applyPrefs();
			watch();
			songOpenedAt = haxe.Timer.stamp(); //(`--keys` count from now)
			if(options.exists('volume')) FlxG.sound.volume = FlxMath.bound(number('volume', 1), 0, 1);
			if(FlxG.sound.music == null) FlxG.sound.playMusic(Paths.music('freakyMenu'), 0);
			if(options.exists('player')) PlayableCharacters.select(options.get('player'));
			FlxG.signals.postStateSwitch.add(function() FlxG.autoPause = false);
			MusicBeatState.switchState(otherMenu());
			return true;
		}
		if(!started && options.get('menu') == 'options')
		{
			started = true;
			applyPrefs();
			watch();
			if(options.exists('volume')) FlxG.sound.volume = FlxMath.bound(number('volume', 1), 0, 1);
			if(FlxG.sound.music == null) FlxG.sound.playMusic(Paths.music('freakyMenu'), 0);

			@:privateAccess OptionsState.curSelected = Std.int(Math.max(0, number('select', 0)));
			MusicBeatState.switchState(new OptionsState());
			return true;
		}
		#if HSCRIPT_ALLOWED
		// (a list of imports, one per line, and where to write the ones scripts can't have)
		if(!started && options.exists('checkimports'))
		{
			started = true;
			var files:Array<String> = options.get('checkimports').split(',');
			try
			{
				var missing:Array<String> = VSliceScripts.unresolvedImports(File.getContent(files[0]).replace('\r', '').split('\n'));
				File.saveContent(files[1], missing.join('\n'));
				trace('Imports checked: ' + missing.length + ' missing');
			}
			catch(e:Dynamic) trace('Could not check the imports: $e');
			AppExit.exit(0, false);
			return true;
		}
		#end
		#if HSCRIPT_ALLOWED
		// (a list of imports, one per line, and where to write what each one is to scripts: its class and everything it has)
		if(!started && options.exists('describeimports'))
		{
			started = true;
			var files:Array<String> = options.get('describeimports').split(',');
			try
			{
				File.saveContent(files[1], VSliceScripts.describeImports(File.getContent(files[0]).replace('\r', '').split('\n')));
				trace('Imports described');
			}
			catch(e:Dynamic) trace('Could not describe the imports: $e');
			AppExit.exit(0, false);
			return true;
		}
		#end
		// (folders to read every PNG of, with lime and with `PngDecoder`, and where to write how they compare)
		if(!started && options.exists('checkpng'))
		{
			started = true;
			var parts:Array<String> = options.get('checkpng').split(',');
			comparePngs(parts.slice(0, parts.length - 1), parts[parts.length - 1]);
			return true;
		}
		if(started || songName == null || songName.length < 1) return false;
		started = true;

		if(options.exists('menufirst') && !menuShown)
		{
			menuShown = true;
			menuOpenedAt = haxe.Timer.stamp();
			FlxG.autoPause = false;
			FlxG.signals.postStateSwitch.add(function() FlxG.autoPause = false); //(the menus set it back to the option when they're left)
			if(options.exists('volume')) FlxG.sound.volume = FlxMath.bound(number('volume', 1), 0, 1);
			if(FlxG.sound.music == null) FlxG.sound.playMusic(Paths.music('freakyMenu'), 0);

			switch(options.exists('firstmenu') ? options.get('firstmenu') : '')
			{
				case 'main': MusicBeatState.switchState(new states.MainMenuState());
				case 'story': MusicBeatState.switchState(new states.StoryMenuState());
				case 'credits': MusicBeatState.switchState(new states.CreditsState());
				case 'options': MusicBeatState.switchState(new options.OptionsState());
				case 'psychfreeplay': MusicBeatState.switchState(new states.FreeplayState());
				case 'vslicefreeplay': MusicBeatState.switchState(new states.FreeplayStateVslice());
				default:
					if(ClientPrefs.data.freeplayStyle == 'V-Slice') MusicBeatState.switchState(new states.FreeplayStateVslice());
					else MusicBeatState.switchState(new states.FreeplayState());
			}
			FlxG.stage.addEventListener(Event.ENTER_FRAME, onMenuFrame);
			return true;
		}

		try
		{
			applyPrefs();
			if(options.exists('player')) PlayableCharacters.select(options.get('player'));
			if(options.exists('botplay')) ClientPrefs.data.gameplaySettings.set('botplay', true);
			ClientPrefs.data.gameplaySettings.set('practice', options.exists('practice'));
			ClientPrefs.data.gameplaySettings.set('playasopponent', options.exists('opponent'));
			// (the newer changers: off unless the run asks, like the others the user may have on)
			ClientPrefs.data.gameplaySettings.set('onlysick', options.exists('onlysick'));
			ClientPrefs.data.gameplaySettings.set('randomchart', options.exists('randomchart'));
			for (name in ['scrollswap', 'notefadein', 'notefadeout', 'randomspeed', 'hiddennotes', 'speedmiss', 'instakill'])
				ClientPrefs.data.gameplaySettings.set(name, options.exists(name));
			ClientPrefs.data.gameplaySettings.set('healthdrain', options.exists('healthdrain') ? number('healthdrain', 0.5) : 0.0);
			if(options.exists('rate')) ClientPrefs.data.gameplaySettings.set('songspeed', FlxMath.bound(number('rate', 1), 0.5, 4));
			if(options.exists('volume')) FlxG.sound.volume = FlxMath.bound(number('volume', 1), 0, 1);

			var wantedMod:String = options.get('mod');
			#if MODS_ALLOWED
			if(wantedMod == 'base') wantedMod = PolymodCompat.BASE_MOD;
			#end

			// the week that has it, like Freeplay finds its songs
			var key:String = Paths.formatToSongPath(songName);
			var week:WeekData = null;
			var weekIndex:Int = -1;
			WeekData.reloadWeekFiles(false);
			for (index => weekName in WeekData.weeksList)
			{
				var candidate:WeekData = WeekData.weeksLoaded.get(weekName);
				if(candidate == null || (wantedMod != null && candidate.folder != wantedMod)) continue;

				for (entry in candidate.songs)
				{
					if(Paths.formatToSongPath(Std.string(entry[0])) == key)
					{
						week = candidate;
						weekIndex = index;
						break;
					}
				}
				if(week != null) break;
			}
			if(week == null) throw 'no week has the song "$songName"' + ((wantedMod != null) ? ' on "$wantedMod"' : '');

			WeekData.setDirectoryFromWeek(week);
			PlayState.storyWeek = weekIndex;
			funkin.play.PlayStatePlaylist.forgetGiven();
			Difficulty.loadFromWeek();

			var wantedDifficulty:String = Paths.formatToSongPath(options.exists('difficulty') ? options.get('difficulty') : Difficulty.getDefault());
			var difficulty:Int = -1;
			for (index => name in Difficulty.list)
				if(Paths.formatToSongPath(name) == wantedDifficulty)
					difficulty = index;
			if(difficulty < 0 && !options.exists('difficulty') && Difficulty.list.length > 0) difficulty = 0; //(a song without the default one)
			if(difficulty < 0) throw 'the song has no difficulty "$wantedDifficulty", only: ' + Difficulty.list.join(', ');

			Song.loadFromJson(Highscore.formatSong(key, difficulty), key);
			if(PlayState.SONG == null) throw 'the chart could not be loaded';

			PlayState.isStoryMode = options.exists('story');
			PlayState.storyDifficulty = difficulty;
			if(PlayState.isStoryMode)
			{
				PlayState.storyPlaylist = [key];
				for (next in options.get('story').split(','))
					if(next.length > 0 && next != 'true') PlayState.storyPlaylist.push(next);
				PlayState.campaignScore = 0;
				PlayState.campaignMisses = 0;
			}
			if(options.exists('time')) PlayState.startOnTime = Math.max(0, number('time', 0)) * 1000;
			if(options.exists('charting')) PlayState.chartingMode = true;

			watch();

			// the menus leave their music behind (stopped) when a song is opened, and parts of the game count on there being one
			if(FlxG.sound.music == null)
			{
				FlxG.sound.playMusic(Paths.music('freakyMenu'), 0);
				FlxG.sound.music.stop();
			}

			// (what the Freeplay menus do before loading a song of another mod)
			@:privateAccess
			if(menuShown && PlayState._lastLoadedModDirectory != Mods.currentModDirectory) Paths.freeGraphicsFromMemory();

			if(options.get('menu') == 'charteditor')
			{
				trace('Opening "$songName" on the chart editor');
				LoadingState.loadAndSwitchState(new states.editors.ChartingState(), false);
				return true;
			}

			trace('Opening "$songName" (${Difficulty.list[difficulty]}) right away');
			backend.StepLog.add('Opening the song "$songName" (${Difficulty.list[difficulty]}) right away, as asked on the command line');
			LoadingState.prepareToSong();
			backend.StepLog.add('Direct song: its files are being looked for');
			var song:PlayState = new PlayState();
			backend.StepLog.add('Direct song: the song was made, asking for the loading screen');
			LoadingState.loadAndSwitchState(song);
			backend.StepLog.add('Direct song: waiting for the title screen to be left');
			return true;
		}
		catch(e:Dynamic)
		{
			trace('Could not open the song the game was started with: $e
' + haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
		}
		return false;
	}

	// Every PNG under some folders, read by lime and by `PngDecoder`: how many came out different, and how long each took.
	// A few files a frame: the window has to keep answering, or Windows closes the game
	static function comparePngs(folders:Array<String>, output:String):Void
	{
		var files:Array<String> = [];
		function walk(folder:String)
		{
			if(!sys.FileSystem.exists(folder)) return;
			for (name in sys.FileSystem.readDirectory(folder))
			{
				var path:String = folder + '/' + name;
				if(sys.FileSystem.isDirectory(path)) walk(path);
				else if(name.toLowerCase().endsWith('.png')) files.push(path);
			}
		}
		for (folder in folders) walk(folder);

		var lines:Array<String> = [];
		var same:Int = 0;
		var different:Int = 0;
		var leftToLime:Int = 0;
		var limeFailed:Int = 0;
		var limeTime:Float = 0;
		var ownTime:Float = 0;

		function compareOne(path:String)
		{
			var bytes:haxe.io.Bytes = sys.io.File.getBytes(path);

			var start:Float = Sys.time();
			var png:PngDecoder.PngPixels = PngDecoder.decode(bytes);
			ownTime += Sys.time() - start;

			start = Sys.time();
			var bitmap:openfl.display.BitmapData = null;
			try bitmap = openfl.display.BitmapData.fromBytes(openfl.utils.ByteArray.fromBytes(bytes)) catch(e:Dynamic) {}
			limeTime += Sys.time() - start;

			if(bitmap == null || bitmap.image == null)
			{
				limeFailed++;
				lines.push('lime could not read: $path' + (png != null ? ' (PngDecoder could)' : ''));
				return;
			}
			if(png == null)
			{
				leftToLime++;
				lines.push('left to lime: $path');
				bitmap.dispose();
				return;
			}

			var theirs:haxe.io.Bytes = bitmap.image.data.toBytes();
			var count:Int = 0;
			var first:String = null;
			var biggest:Int = 0;
			if(png.width != bitmap.width || png.height != bitmap.height || theirs.length != png.pixels.length)
				first = 'size ${png.width}x${png.height} instead of ${bitmap.width}x${bitmap.height}';
			else
			{
				for (i in 0...theirs.length)
				{
					var difference:Int = theirs.get(i) - png.pixels.get(i);
					if(difference < 0) difference = -difference;
					if(difference == 0) continue;
					count++;
					if(difference > biggest) biggest = difference;
					if(first == null) first = 'byte $i: lime ${theirs.get(i)}, PngDecoder ${png.pixels.get(i)}';
				}
			}
			bitmap.dispose();

			if(first == null) same++;
			else
			{
				different++;
				lines.push('DIFFERENT ($count bytes, by up to $biggest; $first): $path');
			}
		}

		var next:Int = 0;
		function onFrame(_)
		{
			var start:Float = Sys.time();
			while(next < files.length && Sys.time() - start < 0.1)
			{
				var path:String = files[next++];
				try compareOne(path) catch(e:Dynamic) lines.push('ERROR ($e): $path');
			}
			// written every frame: what was compared isn't lost if the game is closed before the end
			var round = (time:Float) -> FlxMath.roundDecimal(time, 2);
			var summary:String = '$next of ${files.length} images: $same the same, $different different, $leftToLime left to lime, $limeFailed lime could not read.'
				+ ' lime took ${round(limeTime)}s, PngDecoder ${round(ownTime)}s (inflating ${round(PngDecoder.inflateTime)}s, filters ${round(PngDecoder.unfilterTime)}s,'
				+ ' pixels ${round(PngDecoder.pixelsTime)}s)';
			File.saveContent(output, [summary].concat(lines).join('\n'));
			if(next >= files.length) AppExit.exit(0, false);
		}
		FlxG.stage.addEventListener(Event.ENTER_FRAME, onFrame);
	}

	static var menuShown:Bool = false;
	static var menuOpenedAt:Float = 0;

	static function onMenuFrame(_):Void
	{
		// (counted from when the menu is there: a song asked for while the screen before it is still leaving would be left out)
		if(MusicBeatState.switching || Std.isOfType(FlxG.state, states.TitleState))
		{
			menuOpenedAt = haxe.Timer.stamp();
			return;
		}
		if(haxe.Timer.stamp() - menuOpenedAt < number('menufirst', 3)) return;

		FlxG.stage.removeEventListener(Event.ENTER_FRAME, onMenuFrame);
		started = false;
		if(!start()) return;

		// The standard Freeplay goes back to the song it's stopped on whenever something that was over it closes, the fade to the
		// loading screen included: it has to be on the song that was asked for, like it is when someone picks it there
		var menu:states.FreeplayState = Std.downcast(FlxG.state, states.FreeplayState);
		if(menu == null) return;

		var key:String = Paths.formatToSongPath(options.get('song'));
		for (index => song in menu.songs)
		{
			if(Paths.formatToSongPath(song.songName) != key || song.folder != Mods.currentModDirectory) continue;

			states.FreeplayState.curSelected = index;
			break;
		}
	}

	// The pictures and the closing of the game, counted from when what was asked for is on the screen
	static function watch():Void
	{
		if(options.exists('shots'))
		{
			shotTimes = [for (text in options.get('shots').split(',')) Std.parseFloat(text)].filter((time) -> !Math.isNaN(time));
			shotTimes.sort(Reflect.compare);
		}
		quitAfter = number('quit', -1);
		for (option in ['keys', 'songkeys'])
		{
			if(!options.exists(option)) continue;
			for (pair in options.get(option).split(','))
			{
				var parts:Array<String> = pair.split(':');
				var hold:Float = (parts.length > 2) ? Std.parseFloat(parts[2]) : 0;
				if(parts.length >= 2 && !Math.isNaN(Std.parseFloat(parts[0])) && Std.parseInt(parts[1]) != null)
					keyPresses.push({time: Std.parseFloat(parts[0]), code: Std.parseInt(parts[1]), down: false, done: false, held: 0,
						hold: Math.isNaN(hold) ? 0 : hold, onSong: option == 'songkeys'});
			}
		}
		if(options.exists('mouse'))
		{
			for (entry in options.get('mouse').split(','))
			{
				var parts:Array<String> = entry.split(':');
				var time:Float = Std.parseFloat(parts[0]);
				if(parts.length < 2 || Math.isNaN(time)) continue;
				mouseActions.push({time: time, action: parts[1], values: [for (i in 2...parts.length) Std.parseFloat(parts[i])]});
			}
			mouseActions.sort((a, b) -> Reflect.compare(a.time, b.time));
		}
		if(shotTimes.length > 0 || quitAfter >= 0 || keyPresses.length > 0 || mouseActions.length > 0 || options.exists('freezeatlas') || options.exists('members') || options.exists('fullscreenat') || options.exists('windowedat') || options.exists('resizeat') || options.exists('crashat') || options.exists('quitonend') || options.exists('profileat')) FlxG.stage.addEventListener(Event.ENTER_FRAME, onFrame);

		// "--imagesat=SECONDS": that long after what was asked for is open, the images loaded (flixel's cache), the biggest first, with
		// what each one takes in memory, written on the output: what a song keeps loaded
		if(options.exists('imagesat'))
		{
			var listAt:Float = haxe.Timer.stamp() + number('imagesat', 10);
			var listed:Bool = false;
			FlxG.stage.addEventListener(Event.ENTER_FRAME, function(_)
			{
				if(listed || haxe.Timer.stamp() < listAt) return;
				listed = true;
				var images:Array<{key:String, mb:Float, size:String, uses:Int}> = [];
				var total:Float = 0;
				@:privateAccess for (key => graphic in FlxG.bitmap._cache)
				{
					if(graphic == null || graphic.bitmap == null) continue;
					var mb:Float = graphic.bitmap.width * graphic.bitmap.height * 4 / 1048576;
					total += mb;
					images.push({key: key, mb: mb, size: graphic.bitmap.width + 'x' + graphic.bitmap.height, uses: graphic.useCount});
				}
				images.sort((a, b) -> (a.mb < b.mb) ? 1 : (a.mb > b.mb) ? -1 : 0);
				say('IMAGES ' + Type.getClassName(Type.getClass(FlxG.state)) + ': ' + images.length + ' images, ' + Math.round(total) + ' MB');
				for (image in images.slice(0, 40))
					say('IMAGES   ' + (Math.round(image.mb * 10) / 10) + ' MB  ' + image.size + '  (used by ' + image.uses + ')  ' + image.key);
			});
		}

		// "--gcprobe=SECONDS": that long after what was asked for is open, how long a full garbage collection takes (three of them) and
		// the memory it keeps, written on the output: what the song stops for every time one runs while it plays
		if(options.exists('gcprobe'))
		{
			var probeAt:Float = haxe.Timer.stamp() + number('gcprobe', 10);
			var probed:Bool = false;
			FlxG.stage.addEventListener(Event.ENTER_FRAME, function(_)
			{
				if(probed || haxe.Timer.stamp() < probeAt) return;
				probed = true;
				#if cpp
				function measure(step:String):Void
				{
					cpp.vm.Gc.run(true);
					var times:Array<Int> = [];
					for (i in 0...3)
					{
						var start:Float = haxe.Timer.stamp();
						cpp.vm.Gc.run(true);
						times.push(Math.round((haxe.Timer.stamp() - start) * 1000));
					}
					say('GCPROBE ' + Type.getClassName(Type.getClass(FlxG.state)) + ' ($step): full collection ' + times.join('/') + ' ms | memory '
						+ Math.round(cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE) / 1048576) + ' MB');
				}
				measure('as it is');
				// ("--gcprobe" with "--gcstopsounds": then again without the music, and without any sound, to see what makes it longer)
				if(options.exists('gcstopsounds'))
				{
					if(FlxG.sound.music != null)
					{
						say('GCPROBE music: ' + FlxG.sound.music.length + ' ms long, playing ' + FlxG.sound.music.playing);
						FlxG.sound.music.stop();
						FlxG.sound.music.destroy();
						FlxG.sound.music = null;
					}
					measure('music gone');
					for (sound in FlxG.sound.list.members.copy()) if(sound != null) { sound.stop(); sound.destroy(); }
					FlxG.sound.list.clear();
					measure('all sounds gone');
				}
				#end
			});
		}

		// what the current state is doing, once a second (a menu that stopped updating, a substate over it...)
		if(options.exists('stateinfo'))
		{
			var lastInfo:Float = 0;
			FlxG.stage.addEventListener(Event.ENTER_FRAME, function(_)
			{
				var now:Float = haxe.Timer.stamp();
				if(now - lastInfo < 1) return;
				lastInfo = now;
				var state:flixel.FlxState = FlxG.state;
				var sub:flixel.FlxState = (state != null) ? state.subState : null;
				@:privateAccess
				say('STATE ' + Type.getClassName(Type.getClass(state)) + ' active=' + state.active + ' exists=' + state.exists
					+ ' persistentUpdate=' + state.persistentUpdate + ' sub=' + (sub != null ? Type.getClassName(Type.getClass(sub)) + ' (active=' + sub.active + ')' : 'none')
					+ ' requested=' + (FlxG.game._nextState != null) + ' paused=' + FlxG.game._lostFocus
					+ ' fullscreen=' + FlxG.fullscreen + ' window=' + FlxG.stage.window.width + 'x' + FlxG.stage.window.height);
			});
		}

		// "--checkgraphics": every frame, what's on the screen with an image that was already thrown away (drawing it crashes the
		// game, "FlxDrawQuadsItem"): said once for each, with where it is
		if(options.exists('checkgraphics'))
		{
			var told:Map<String, Bool> = [];
			function check(basic:flixel.FlxBasic, where:String):Void
			{
				if(basic == null || !basic.exists || !basic.visible) return;
				var name:String = where + ' > ' + Type.getClassName(Type.getClass(basic)).split('.').pop();
				var sprite:FlxSprite = Std.downcast(basic, FlxSprite);
				if(sprite != null && !told.exists(name))
				{
					// (its image, and the images its frames are cut from: an atlas has a few)
					var images:Array<flixel.graphics.FlxGraphic> = [sprite.graphic];
					if(sprite.frame != null) images.push(sprite.frame.parent);
					@:privateAccess if(sprite._frame != null) images.push(sprite._frame.parent); //(the copy it's drawn with)
					if(sprite.frames != null && sprite.frames.frames != null)
						for (frame in sprite.frames.frames) if(frame != null && !images.contains(frame.parent)) images.push(frame.parent);
					// (V-Slice's sprites with a texture atlas draw it, whose images are its own)
					var funkin:funkin.graphics.FunkinSprite = Std.downcast(sprite, funkin.graphics.FunkinSprite);
					if(funkin != null && funkin.atlas != null && funkin.atlas.frames != null && funkin.atlas.frames.frames != null)
						for (frame in funkin.atlas.frames.frames) if(frame != null && !images.contains(frame.parent)) images.push(frame.parent);
					// (and a shader without its image: "shader.bitmap" is null, which crashes the same way)
					var shader:flixel.system.FlxAssets.FlxShader = Std.downcast(sprite.shader, flixel.system.FlxAssets.FlxShader);
					if(sprite.shader != null && (shader == null || shader.bitmap == null))
					{
						told.set(name, true);
						say('BROKEN SHADER drawn: $name (' + Type.getClassName(Type.getClass(sprite.shader)) + '), at ${Math.round(sprite.x)},${Math.round(sprite.y)}');
					}
					for (image in images)
						if(image != null && (image.isDestroyed || image.shader == null))
						{
							told.set(name, true);
							say('THROWN-AWAY IMAGE drawn: $name, key "${image.key}", at ${Math.round(sprite.x)},${Math.round(sprite.y)}');
							break;
						}
				}
				var group:flixel.group.FlxGroup.FlxTypedGroup<Dynamic> = Std.downcast(basic, flixel.group.FlxGroup.FlxTypedGroup);
				if(group == null && Std.isOfType(basic, flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup))
					group = @:privateAccess (cast basic:flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup<Dynamic>).group;
				if(group != null) for (i => member in group.members) check(member, name + '[' + i + ']');
			}
			FlxG.signals.preDraw.add(function()
			{
				var state:flixel.FlxState = FlxG.state;
				while(state != null)
				{
					for (i => member in state.members) check(member, Type.getClassName(Type.getClass(state)).split('.').pop() + '[' + i + ']');
					state = state.subState;
				}
			});
		}

		// "--perf": how long the game's own work takes per frame (update and draw, apart from waiting for the next frame), printed
		// every 5 seconds and at the end: to compare a change's cost, the cap of the frame rate doesn't get in the way
		if(options.exists('perf')) watchPerformance();
		if(options.exists('touchlog')) TouchControls.logTouches = true;

		// "--profile=FILE": hxcpp's own sampling profiler (which functions the time went to), from when the song is on the screen
		// until the game closes. Only on a build made with "-D HXCPP_PROFILER": hxcpp leaves it out of the others
		// ("--profileat=SECONDS" starts it then instead, counted like --shots: only what happens from there, like a menu being used)
		#if (cpp && HXCPP_PROFILER)
		if(options.exists('profile') && !options.exists('profileat')) startProfiler();
		#end

		// every frame that took long (the game froze for it), on the game's output
		if(options.exists('hitches'))
		{
			var limit:Float = number('hitches', 0.05);
			TestWatch.hitches((limit > 0) ? limit : 0.05, say);
		}
		if(options.exists('events')) TestWatch.events(say);
		#if cpp
		if(options.exists('gccount')) TestWatch.countCollections(say);
		#end

		// The game pauses itself while its window isn't the one being used (an option of the game). Nobody is there to click on it
		// when it's opened like this, and whatever else is going on in the computer can leave it waiting on the title screen forever
		// (the menus set it back to the option, a song a script leaves for one of them would stop there)
		FlxG.autoPause = false;
		FlxG.signals.postStateSwitch.add(function() FlxG.autoPause = false);
	}

	// (what has to be done before "--quit" closes the game: Sys.exit() skips the application's own exit)
	static var beforeQuit:Array<Void->Void> = [];
	static var perfUpdate:Array<Float> = [];
	static var perfDraw:Array<Float> = [];
	static var perfAllUpdate:Array<Float> = [];
	static var perfAllDraw:Array<Float> = [];
	static var perfFrames:Array<Float> = [];

	static function watchPerformance():Void
	{
		var updateStart:Float = 0;
		var drawStart:Float = 0;
		var lastReport:Float = haxe.Timer.stamp();
		FrameProfile.enabled = true;
		var lastFrame:Float = -1;
		FlxG.signals.preUpdate.add(function()
		{
			updateStart = haxe.Timer.stamp();
			// (the whole time from one frame to the next: also the graphics card drawing the screen, after the game's own drawing)
			if(lastFrame >= 0) perfFrames.push((updateStart - lastFrame) * 1000);
			lastFrame = updateStart;
		});
		FlxG.signals.postUpdate.add(function() perfUpdate.push((haxe.Timer.stamp() - updateStart) * 1000));
		FlxG.signals.preDraw.add(function() drawStart = haxe.Timer.stamp());
		FlxG.signals.postDraw.add(function()
		{
			var drawTime:Float = (haxe.Timer.stamp() - drawStart) * 1000;
			perfDraw.push(drawTime);
			FrameProfile.drawEnded(drawTime);
			var now:Float = haxe.Timer.stamp();
			if(now - lastReport < 5) return;
			lastReport = now;
			if(Std.isOfType(FlxG.state, PlayState)) { perfAllUpdate = perfAllUpdate.concat(perfUpdate); perfAllDraw = perfAllDraw.concat(perfDraw); }
			say('PERF ' + Type.getClassName(Type.getClass(FlxG.state)) + ': ' + perfSummary(perfUpdate, perfDraw)
				+ ' | whole frame ' + perfStats(perfFrames) + ' ms (' + Std.int(1000 / Math.max(1, average(perfFrames))) + ' FPS)');
			say('PERF PARTS (ms per frame): ' + FrameProfile.report(perfUpdate.length));
			perfUpdate = [];
			perfDraw = [];
			perfFrames = [];
		});
		beforeQuit.push(function() {
			// (the memory only here: reading it makes the garbage collector run, a pause of its own every time)
			if(perfAllUpdate.length > 0) say('PERF SONG TOTAL: ' + perfSummary(perfAllUpdate, perfAllDraw)
				+ ' | memory ' + Math.round(openfl.system.System.totalMemory / 1048576) + ' MB');
		});
	}

	static function perfSummary(updates:Array<Float>, draws:Array<Float>):String
		return updates.length + ' frames | update ' + perfStats(updates) + ' ms | draw ' + perfStats(draws) + ' ms';

	static function perfStats(list:Array<Float>):String
	{
		if(list.length < 1) return '-';
		var sorted:Array<Float> = list.copy();
		sorted.sort(Reflect.compare);
		return 'avg ' + FlxMath.roundDecimal(average(sorted), 2) + ' p95 ' + FlxMath.roundDecimal(sorted[Std.int(sorted.length * 0.95)], 2)
			+ ' max ' + FlxMath.roundDecimal(sorted[sorted.length - 1], 1);
	}

	static function average(list:Array<Float>):Float
	{
		if(list.length < 1) return 0;
		var sum:Float = 0;
		for (value in list) sum += value;
		return sum / list.length;
	}

	/**
	 * Writes a line of what's measured on the game's output. On a phone, where there's no output to read, it goes to
	 * "directplay_output.txt" in the game's folder too.
	 */
	static function say(line:String):Void
	{
		Sys.println(line);
		#if mobile
		try
		{
			if(phoneOutput == null) phoneOutput = sys.io.File.write('directplay_output.txt', false);
			phoneOutput.writeString(line + String.fromCharCode(10));
			phoneOutput.flush();
		}
		catch(e:Dynamic) {}
		#end
	}
	#if mobile
	static var phoneOutput:sys.io.FileOutput = null;
	#end

	// Options of the game given for this run, each as the kind of value it already is
	static var chatTyped:Bool = false;

	static function applyPrefs():Void
	{
		#if flxanimate
		// (atlas symbols with a blend mode drawn the library's way, on a bitmap first: to compare with the engine's own way)
		if(options.exists('libraryblend')) flxanimate.PsychFlxAnimate.directBlendModes = false;
		#end
		// (a graphics card that takes smaller textures, like a lot of cheap phones' 4096)
		if(options.exists('maxtexture')) TextureQuality.testLimit = Std.int(number('maxtexture', 4096));
		// (the mouse as a finger on the menus too, to try them the way a phone uses them)
		if(options.exists('touch')) TouchControls.mouseIsTouch = true;
		// (a window of another shape: "--window=2560x1080" for an ultrawide screen)
		if(options.exists('window'))
		{
			var size:Array<String> = options.get('window').toLowerCase().split('x');
			var width:Null<Int> = Std.parseInt(size[0]);
			var height:Null<Int> = (size.length > 1) ? Std.parseInt(size[1]) : null;
			if(width != null && height != null && width > 0 && height > 0 && FlxG.stage != null) WindowKeeper.free(() -> FlxG.stage.window.resize(width, height));
		}
		if(!options.exists('pref')) return;

		for (pair in options.get('pref').split(','))
		{
			var equals:Int = pair.indexOf('=');
			if(equals < 1) continue;

			var name:String = pair.substr(0, equals).trim();
			var text:String = pair.substr(equals + 1).trim();
			if(!Type.getInstanceFields(Type.getClass(ClientPrefs.data)).contains(name))
			{
				trace('There is no option called "$name"');
				continue;
			}

			var current:Dynamic = Reflect.field(ClientPrefs.data, name);
			var value:Dynamic = text;
			if(Std.isOfType(current, Bool)) value = (text.toLowerCase() == 'true' || text == '1');
			// (a whole number is an Int to `Std.isOfType()` even on a Float option: "1.5" was read as 1)
			else if(Std.isOfType(current, Int) && text.indexOf('.') < 0) value = Std.parseInt(text);
			else if(Std.isOfType(current, Float)) value = Std.parseFloat(text);
			Reflect.setField(ClientPrefs.data, name, value);

			// (shown or hidden right away, like when it's changed on the options)
			if(name == 'showFPS') ClientPrefs.data.fpsCounter = ClientPrefs.data.showFPS ? 'Detailed' : 'Off';
			if(name == 'showFPS' || name == 'fpsCounter') ClientPrefs.applyFPSCounter();
			// (the phone's resolution too)
			if(name == 'renderResolution') MobileGraphics.apply();
			if(name == 'windowColor') WindowColor.apply();
			// (the texts and images of that language, like when it's picked on the options)
			if(name == 'language') Language.reloadPhrases();
			// (the window goes fullscreen or back, like when it's picked on the options)
			if(name == 'windowMode') ClientPrefs.applyWindowMode(ClientPrefs.data.windowMode);
			// (the Sharpness filter, like when it's changed on the options)
			#if !mobile
			if(name == 'sharpness') applySharpness(ClientPrefs.data.sharpness);
			#end

			// (the game goes at that speed right away, like when it's changed on the options)
			if(name == 'framerate')
			{
				var fps:Int = Std.int(FlxMath.bound(value, 30, 1000));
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
			}
			if(name == 'supersampling') Supersampling.apply(Std.string(value));
		}
	}

	static var crashed:Bool = false;

	static function onFrame(_):Void
	{
		if(songOpenedAt < 0)
		{
			// (the loading screen counts as the song: one a script keeps on waits for keys, see psychlua.StateScripts)
			if(PlayState.instance == null && !Std.isOfType(FlxG.state, OptionsState) && !Std.isOfType(FlxG.state, states.editors.ChartingState)
				&& !Std.isOfType(FlxG.state, states.LoadingState)) return;
			songOpenedAt = haxe.Timer.stamp();
		}

		var elapsed:Float = haxe.Timer.stamp() - songOpenedAt;

		#if (cpp && HXCPP_PROFILER)
		if(options.exists('profile') && options.exists('profileat') && !profiling && elapsed >= number('profileat', 0)) startProfiler();
		#end

		// an error in the middle of the game's update, like the ones that crash it (see backend.CrashHandler)
		if(options.exists('crashat') && !crashed && elapsed >= number('crashat', 5))
		{
			crashed = true;
			var fired:Bool = false;
			FlxG.signals.postUpdate.add(function()
			{
				if(fired) return;
				fired = true;
				var nothing:Dynamic = null;
				nothing.field = 1;
			});
		}

		var songTime:Float = (PlayState.instance != null && !PlayState.instance.paused) ? backend.Conductor.songPosition / 1000 : Math.NEGATIVE_INFINITY;
		for (press in keyPresses)
		{
			var now:Float = press.onSong ? songTime : elapsed;
			if(press.done || now < press.time) continue;

			// (held for a few frames, like a quick tap: let go on the very next one and the game may never see it pressed)
			if(!press.down)
			{
				press.down = true;
				press.held = 0;
				FlxG.stage.dispatchEvent(new openfl.events.KeyboardEvent(openfl.events.KeyboardEvent.KEY_DOWN, true, false, charCodeOf(press.code), press.code));
			}
			else if(++press.held >= 6 && now >= press.time + press.hold)
			{
				press.done = true;
				FlxG.stage.dispatchEvent(new openfl.events.KeyboardEvent(openfl.events.KeyboardEvent.KEY_UP, true, false, charCodeOf(press.code), press.code));
			}
		}
		runMouse(elapsed);
		// "--chattype=SECONDS:text": typed on the online chat, when it's open (the letters of a real keyboard come another way)
		if(options.exists('chattype') && !chatTyped)
		{
			var entry:String = options.get('chattype');
			var colon:Int = entry.indexOf(':');
			if(colon > 0 && elapsed >= Std.parseFloat(entry.substr(0, colon)))
			{
				chatTyped = true;
				backend.OnlineChat.testType(entry.substr(colon + 1));
			}
		}
		// "--members=SECONDS": what's on the state at that time, in its order (what covers what)
		if(options.exists('members') && !membersListed && elapsed >= number('members', 0))
		{
			membersListed = true;
			var lines:Array<String> = [];
			for (index => member in FlxG.state.members)
			{
				if(member == null) { lines.push('$index: null'); continue; }
				var line:String = '$index: ' + Type.getClassName(Type.getClass(member)) + (member.visible ? '' : ' hidden') + (member.exists ? '' : ' gone');
				var sprite:FlxSprite = Std.downcast(member, FlxSprite);
				if(sprite != null) line += ' a=' + FlxMath.roundDecimal(sprite.alpha, 2) + ' c=' + StringTools.hex(sprite.color & 0xFFFFFF, 6) + ' size ' + Math.round(sprite.width) + 'x' + Math.round(sprite.height) + ' at ' + Math.round(sprite.x) + ',' + Math.round(sprite.y);
				var funkinSprite:funkin.graphics.FunkinSprite = Std.downcast(member, funkin.graphics.FunkinSprite);
				@:privateAccess if(funkinSprite != null && funkinSprite.atlas != null) line += ' atlas[' + funkinSprite.atlas.describe() + ' playing ' + funkinSprite.getCurrentAnimation() + ' offset ' + Math.round(funkinSprite.atlas.offset.x) + ',' + Math.round(funkinSprite.atlas.offset.y) + ' stageMatrix=' + funkinSprite.atlas.applyStageMatrix + ']';
				var cams:Array<String> = [for (camera in member.cameras) (FlxG.cameras.list.indexOf(camera) + '')];
				line += ' cams=' + cams.join('/');
				lines.push(line);
			}
			// (and the song's characters: where they are, their size, the middle scripts place things from, what they're playing)
			var game:states.PlayState = states.PlayState.instance;
			if(game != null)
				for (char in [game.dad, game.gf, game.boyfriend])
				{
					if(char == null) continue;
					if(char.scale == null) { lines.push('character ' + char.curCharacter + ': destroyed'); continue; }
					var middle = char.getGraphicMidpoint();
					lines.push('character ' + char.curCharacter + ': at ' + Math.round(char.x) + ',' + Math.round(char.y) + ' size ' + Math.round(char.width) + 'x' + Math.round(char.height)
						+ ' frame ' + char.frameWidth + 'x' + char.frameHeight + ' scale ' + FlxMath.roundDecimal(char.scale.x, 3) + ' middle ' + Math.round(middle.x) + ',' + Math.round(middle.y)
						+ ' playing "' + char.getAnimationName() + '" atlas=' + char.isAnimateAtlas);
					middle.put();
				}
			if(game != null && game.camGame != null) lines.push('camGame scroll ' + Math.round(game.camGame.scroll.x) + ',' + Math.round(game.camGame.scroll.y) + ' zoom ' + FlxMath.roundDecimal(game.camGame.zoom, 3));
			trace('MEMBERS at ' + elapsed + 's (cameras: ' + [for (i => c in FlxG.cameras.list) '$i a=' + c.alpha + (c.visible ? '' : ' hidden')].join(', ') + ')\n' + lines.join('\n'));
		}
		// "--fullscreenat=SECONDS": the window goes fullscreen then, like with ALT+ENTER (not through the game's option)
		if(options.exists('fullscreenat') && !wentFullscreen && elapsed >= number('fullscreenat', 0))
		{
			wentFullscreen = true;
			FlxG.stage.window.fullscreen = true;
			say('DIRECTPLAY: the window went fullscreen');
		}

		// "--resizeat=SECONDS:WIDTHxHEIGHT": the window gets that size then, like dragging its edge
		if(options.exists('resizeat') && !resized)
		{
			var parts:Array<String> = options.get('resizeat').split(':');
			var size:Array<String> = (parts.length > 1) ? parts[1].toLowerCase().split('x') : [];
			if(size.length == 2 && elapsed >= Std.parseFloat(parts[0]))
			{
				resized = true;
				WindowKeeper.free(() -> FlxG.stage.window.resize(Std.parseInt(size[0]), Std.parseInt(size[1])));
				say('DIRECTPLAY: the window was resized to ' + size[0] + 'x' + size[1]);
			}
		}

		// "--dragat=SECONDS:LENGTH" (":size" after it: its edge): the window is dragged from then, for that long
		#if (cpp && windows)
		if(options.exists('dragat'))
		{
			var parts:Array<String> = options.get('dragat').split(':');
			var start:Float = Std.parseFloat(parts[0]);
			var length:Float = (parts.length > 1) ? Std.parseFloat(parts[1]) : 2;
			if(!dragged && elapsed >= start)
			{
				dragged = true;
				WindowDrag.test(parts[2] == 'size', length);
			}
			else if(!dragTold && elapsed >= start + length + 1)
			{
				dragTold = true;
				say('DIRECTPLAY: the window was dragged, ' + WindowDrag.frames + ' frames meanwhile, now ' + FlxG.stage.window.width + 'x' + FlxG.stage.window.height);
			}
		}
		#end

		// "--windowedat=SECONDS": back to a window then, like with ALT+ENTER again (the size it's left with is written down)
		if(options.exists('windowedat') && !wentWindowed && elapsed >= number('windowedat', 0))
		{
			wentWindowed = true;
			FlxG.stage.window.fullscreen = false;
			haxe.Timer.delay(function() {
				var window = FlxG.stage.window;
				say('DIRECTPLAY: the window left fullscreen: ' + window.x + ',' + window.y + ' ' + window.width + 'x' + window.height);
			}, 1000);
		}

		// "--freezeatlas=SECONDS": every texture atlas on the screen stops on the first frame of what it's playing then
		// (to compare one with V-Slice on the very same frame)
		if(options.exists('freezeatlas') && !atlasesFrozen && elapsed >= number('freezeatlas', 0))
		{
			atlasesFrozen = true;
			freezeAtlases(FlxG.state);
		}
		if(options.exists('log')) logCharacters(elapsed);
		if(options.exists('skipdialogue') && PlayState.instance != null)
		{
			@:privateAccess
			var talk = PlayState.instance.conversation;
			if(talk == null) dialogueSeenAt = -1;
			else if(dialogueSeenAt < 0) dialogueSeenAt = elapsed;
			else if(elapsed - dialogueSeenAt > 1.5)
			{
				dialogueSeenAt = elapsed + 1000; //(once)
				talk.skip();
			}
		}
		while(shotsTaken < shotTimes.length && elapsed >= shotTimes[shotsTaken])
		{
			shotsTaken++;
			takeShot(shotsTaken);
		}

		// (the song is over when the game leaves it, after having been on it: a couple of seconds to see what comes next)
		var songEnded:Bool = false;
		if(options.exists('quitonend'))
		{
			var onSong:Bool = Std.isOfType(FlxG.state, PlayState);
			if(onSong && Std.isOfType(FlxG.state.subState, substates.GameOverSubstate))
			{
				// (lost: a song with a mechanic Bot Play doesn't do. Over too, the game over screen would loop until --quit)
				if(gameOverAt < 0) gameOverAt = haxe.Timer.stamp();
				else if(haxe.Timer.stamp() - gameOverAt >= 3)
				{
					songEnded = true;
					say('Song over after ' + Std.int(elapsed) + ' s (game over)');
				}
			}
			else if(onSong)
			{
				reachedSong = true;
				leftSongAt = -1;
				gameOverAt = -1;
			}
			else if(reachedSong)
			{
				if(leftSongAt < 0) leftSongAt = haxe.Timer.stamp();
				else if(haxe.Timer.stamp() - leftSongAt >= 2)
				{
					songEnded = true;
					say('Song over after ' + Std.int(elapsed) + ' s (now on ' + Type.getClassName(Type.getClass(FlxG.state)) + ')');
				}
			}
		}

		if(songEnded || (quitAfter >= 0 && elapsed >= quitAfter && shotsTaken >= shotTimes.length))
		{
			FlxG.stage.removeEventListener(Event.ENTER_FRAME, onFrame);
			// (what was playing: a run can't be listened to)
			var music:flixel.sound.FlxSound = FlxG.sound.music;
			if(music != null)
				say('Music when closed: ' + (music.playing ? 'playing' : 'not playing') + ' at ' + Std.int(music.time) + ' of ' + Std.int(music.length)
					+ ' ms, volume ' + FlxMath.roundDecimal(music.volume, 2));
			for (task in beforeQuit) task();
			AppExit.exit(0, false);
		}
	}

	static var atlasesFrozen:Bool = false;
	static var membersListed:Bool = false;
	static function freezeAtlases(group:flixel.group.FlxGroup.FlxTypedGroup<flixel.FlxBasic>):Void
	{
		if(group == null) return;
		for (member in group.members)
		{
			var atlas:flxanimate.FlxAnimate = Std.downcast(member, flxanimate.FlxAnimate);
			if(atlas != null && atlas.anim != null)
			{
				atlas.anim.curFrame = Std.int(number('freezeframe', 0)); //(--freezeframe=N: that frame of it instead of the first)
				atlas.anim.pause();
				continue;
			}
			var inner:flixel.group.FlxGroup.FlxTypedGroup<flixel.FlxBasic> = Std.downcast(member, flixel.group.FlxGroup.FlxTypedGroup);
			if(inner != null) freezeAtlases(inner);
			else if(Std.isOfType(member, flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup))
			{
				var spriteGroup:Dynamic = member;
				freezeAtlases(cast spriteGroup.group);
			}
		}
	}

	static var wentFullscreen:Bool = false;
	static var wentWindowed:Bool = false;
	static var resized:Bool = false;
	static var dragged:Bool = false;
	static var dragTold:Bool = false;
	static var mouseActions:Array<{time:Float, action:String, values:Array<Float>}> = [];
	static var mouseX:Float = 640;
	static var mouseY:Float = 360;
	static var mouseMove:{fromX:Float, fromY:Float, toX:Float, toY:Float, start:Float, length:Float} = null;

	// The mouse, as if it was the real one: through the window, the way the system's events get to the game
	static function runMouse(elapsed:Float):Void
	{
		#if lime
		var window = FlxG.stage.window;
		if(window == null) return;

		if(mouseMove != null)
		{
			var progress:Float = (mouseMove.length > 0) ? Math.min(1, (elapsed - mouseMove.start) / mouseMove.length) : 1;
			mouseX = FlxMath.lerp(mouseMove.fromX, mouseMove.toX, progress);
			mouseY = FlxMath.lerp(mouseMove.fromY, mouseMove.toY, progress);
			window.onMouseMove.dispatch(windowX(mouseX), windowY(mouseY));
			if(progress >= 1) mouseMove = null;
		}

		// (one at a time: a press and a release on the same frame would be seen as neither)
		if(mouseActions.length < 1 || elapsed < mouseActions[0].time) return;
		var next = mouseActions.shift();
		var x:Float = windowX(mouseX), y:Float = windowY(mouseY);
		switch(next.action)
		{
			case 'move':
				var length:Float = (next.values.length > 2 && !Math.isNaN(next.values[2])) ? next.values[2] : 0;
				mouseMove = {fromX: mouseX, fromY: mouseY, toX: next.values[0], toY: next.values[1], start: elapsed, length: length};
				if(length <= 0)
				{
					mouseX = next.values[0];
					mouseY = next.values[1];
					mouseMove = null;
					window.onMouseMove.dispatch(windowX(mouseX), windowY(mouseY));
				}
			case 'down': window.onMouseDown.dispatch(x, y, lime.ui.MouseButton.LEFT);
			case 'up': window.onMouseUp.dispatch(x, y, lime.ui.MouseButton.LEFT);
			case 'rdown': window.onMouseDown.dispatch(x, y, lime.ui.MouseButton.RIGHT);
			case 'rup': window.onMouseUp.dispatch(x, y, lime.ui.MouseButton.RIGHT);
			case 'mdown': window.onMouseDown.dispatch(x, y, lime.ui.MouseButton.MIDDLE);
			case 'mup': window.onMouseUp.dispatch(x, y, lime.ui.MouseButton.MIDDLE);
			case 'wheel': window.onMouseWheel.dispatch(0, next.values[0], lime.ui.MouseWheelMode.LINES);
			default: trace('Unknown mouse action "${next.action}"');
		}
		#end
	}

	static inline function windowX(gameX:Float):Float
		return FlxG.game.x + gameX * FlxG.scaleMode.scale.x;
	static inline function windowY(gameY:Float):Float
		return FlxG.game.y + gameY * FlxG.scaleMode.scale.y;

	static var dialogueSeenAt:Float = -1;
	static var keyPresses:Array<{time:Float, code:Int, down:Bool, done:Bool, held:Int, hold:Float, onSong:Bool}> = [];
	static var logLines:Array<String> = [];
	static var logWritten:Float = 0;

	// (flixel reads the letters and numbers of the native keyboard by their character too: without it "E" is no key at all, "Q" is F2)
	static function charCodeOf(keyCode:Int):Int
	{
		if(keyCode >= 65 && keyCode <= 90) return keyCode + 32;
		if(keyCode >= 48 && keyCode <= 57) return keyCode;
		return 0;
	}

	static function logCharacters(elapsed:Float):Void
	{
		var game:PlayState = PlayState.instance;
		if(game == null || game.boyfriend == null) return;

		var line:String = Std.string(Math.round(elapsed * 100) / 100) + 's song ' + Math.round(Conductor.songPosition) + ':'
			+ ' music ' + ((FlxG.sound.music != null) ? Std.string(Math.round(FlxG.sound.music.time)) : '-')
			+ ' heard ' + ((PlayState.instance != null) ? Std.string(Math.round(PlayState.instance.musicTime())) : '-')
			+ ' clock ' + Math.round(haxe.Timer.stamp() * 1000) + ' zoom ' + FlxMath.roundDecimal(FlxG.camera.zoom, 3)
			#if cpp + ' gcmem ' + Math.round(cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE) / 1048576) #end + ' |';
		if(logLines.length < 1 && game.vocals != null && game.opponentVocals != null)
			line += ' | voices: player ' + Math.round(game.vocals.length) + ' ms, opponent ' + Math.round(game.opponentVocals.length) + ' ms';
		// what plays and what the player sees: the vocal tracks (P = player's, O = opponent's), the HUD, and how many of the receptors
		// and notes being played are showing
		if(game.vocals != null && game.opponentVocals != null)
			line += ' | vox ' + (game.vocals.playing ? 'P' : '-') + (game.opponentVocals.playing ? 'O' : '-');
		if(game.camHUD != null)
			line += ' | hud ' + (game.camHUD.visible ? Std.string(Math.round(game.camHUD.alpha * 100) / 100) : 'hidden')
				+ (@:privateAccess game.hudGuard > 0 ? ' shown ' + Std.string(Math.round(@:privateAccess game.hudGuard * 100) / 100) : '');
		if(game.playableStrums != null)
		{
			var shown:Int = 0;
			for (strum in game.playableStrums.members)
				if(strum != null && strum.visible && strum.alpha > 0.05) shown++;
			var notes:Int = 0, notesShown:Int = 0;
			if(game.notes != null)
				for (note in game.notes.members)
					if(note != null && note.alive && note.playable && !note.isSustainNote && note.y > -100 && note.y < FlxG.height + 100)
					{
						notes++;
						if(note.visible && note.alpha > 0.05) notesShown++;
					}
			// (and how many of them are lit up: pressed or hit)
			var lit:Int = 0;
			for (strum in game.playableStrums.members)
				if(strum != null && strum.animation.curAnim != null && strum.animation.curAnim.name != 'static') lit++;
			line += ' | played receptors ' + shown + '/' + game.playableStrums.length + ' notes ' + notesShown + '/' + notes + ' lit ' + lit;
		}
		// (a V-Slice dialogue being shown: which line, who says it, and its music)
		if(game.conversation != null)
		{
			@:privateAccess var talk = game.conversation;
			@:privateAccess var music = talk.music;
			line += ' | talk ' + talk.currentDialogueEntry + ' ' + ((talk.currentSpeaker != null) ? talk.currentSpeaker.id : '-') + ' ' + talk.state
				+ ' music ' + ((music != null) ? (music.playing ? 'playing ' : 'paused ') + FlxMath.roundDecimal(music.volume, 2) : '-');
		}
		var everyone:Array<objects.Character> = [game.boyfriend, game.dad, game.gf];
		#if HSCRIPT_ALLOWED
		everyone = backend.VSliceScripts.stageCharacters();
		#end
		for (char in everyone)
		{
			if(char == null) continue;
			if(char.animation == null || char.scale == null) { line += ' | ' + char.curCharacter + ' destroyed'; continue; }

			var frame:Int = -1;
			try
			{
				frame = char.isAnimateAtlas ? char.atlas.anim.curFrame : ((char.animation.curAnim != null) ? char.animation.curAnim.curFrame : -1);
			}
			catch(e:Dynamic) {}
			line += ' | ' + char.curCharacter + ' ' + char.getAnimationName() + '#' + frame
				+ (char.isAnimationFinished() ? ' over' : '') + (char.specialAnim ? ' special' : '') + (char.visible ? '' : ' hidden');
			if(options.exists('places'))
				line += ' at ' + Math.round(char.x) + ',' + Math.round(char.y) + ' size ' + Math.round(char.width) + 'x' + Math.round(char.height) + ' a=' + char.alpha
					+ ' scale=' + char.scale.x + ' order=' + drawOrder(game, char) + ' image=' + ((char.graphic != null) ? Std.string(char.graphic.key) : 'none')
					#if flxanimate + (char.isAnimateAtlas && char.atlas != null ? ' atlas ' + Math.round(char.atlas.x) + ',' + Math.round(char.atlas.y) + ' off ' + Math.round(char.offset.x) + ',' + Math.round(char.offset.y) : '') #end;
		}
		if(options.exists('places'))
			line += ' | camera ' + Math.round(FlxG.camera.scroll.x) + ',' + Math.round(FlxG.camera.scroll.y) + ' zoom ' + (Math.round(FlxG.camera.zoom * 100) / 100);
		if(options.exists('watch'))
		{
			for (name in options.get('watch').split(','))
			{
				name = name.trim();
				if(name.length < 1) continue;

				#if HSCRIPT_ALLOWED
				if(name.startsWith('stage.'))
				{
					@:privateAccess
					var stage = backend.VSliceScripts.stageScript;
					line += ' | $name=' + ((stage != null) ? Std.string(stage.getField(name.substr(6))) : 'no stage script');
					continue;
				}
				#end

				var sprite:FlxSprite = Std.downcast(game.variables.get(name), FlxSprite);
				if(sprite == null) line += ' | $name missing';
				else line += ' | $name a=' + (Math.round(sprite.alpha * 100) / 100) + ' c=' + StringTools.hex(sprite.color & 0xFFFFFF, 6) + ' b=' + Std.string(sprite.blend)
					+ (sprite.visible ? '' : ' hidden') + ((sprite.shader != null) ? ' shader' : '')
					+ (options.exists('places') ? ' at ' + Math.round(sprite.x) + ',' + Math.round(sprite.y) + ' size ' + Math.round(sprite.width) + 'x' + Math.round(sprite.height)
						+ ' order=' + drawOrder(game, sprite) + ' image=' + ((sprite.graphic != null) ? Std.string(sprite.graphic.key) : 'none') : '');
			}
		}
		logLines.push(line);

		// (written every second, the game can be closed from outside at any time)
		if(elapsed - logWritten >= 1)
		{
			logWritten = elapsed;
			try
			{
				File.saveContent(options.get('log'), logLines.join('\n') + '\n');
			}
			catch(e:Dynamic) {}
		}
	}

	// Where something is on the order the song draws its things (the higher the more on front), -1 if it isn't one of them
	static function drawOrder(game:PlayState, object:flixel.FlxBasic):Int
	{
		for (index => member in game.members)
		{
			if(member == object) return index;

			var group:flixel.group.FlxSpriteGroup = Std.downcast(member, flixel.group.FlxSpriteGroup);
			if(group != null && group.members.contains(cast object)) return index;
		}
		return -1;
	}

	static function takeShot(index:Int):Void
	{
		TestWatch.picture();
		try
		{
			var folder:String = options.exists('shotdir') ? options.get('shotdir') : '';
			if(folder.length > 0)
			{
				folder = folder.replace('\\', '/');
				if(!folder.endsWith('/')) folder += '/';
				if(!FileSystem.exists(folder)) FileSystem.createDirectory(folder);
			}

			// (the window's own picture: something drawn into an image off the screen can leave that image's framebuffer bound,
			// and the picture was of it, upside down)
			var bound:Dynamic = null;
			try
			{
				bound = lime.graphics.opengl.GL.getParameter(lime.graphics.opengl.GL.FRAMEBUFFER_BINDING);
				lime.graphics.opengl.GL.bindFramebuffer(lime.graphics.opengl.GL.FRAMEBUFFER, null);
			}
			catch(e:Dynamic) {}
			var bitmap:BitmapData = BitmapData.fromImage(FlxG.stage.window.readPixels());
			if(bound != null) try { lime.graphics.opengl.GL.bindFramebuffer(lime.graphics.opengl.GL.FRAMEBUFFER, bound); } catch(e:Dynamic) {}
			if(bound != null) trace('Picture $index: a framebuffer other than the one of the window was bound');
			trace('Picture $index: on ' + Type.getClassName(Type.getClass(FlxG.state)) + ((FlxG.state.subState != null) ? ', under ' + Type.getClassName(Type.getClass(FlxG.state.subState)) : ''));
			File.saveBytes(folder + 'directplay_$index.png', bitmap.encode(bitmap.rect, new PNGEncoderOptions()));
			bitmap.dispose();
		}
		catch(e:Dynamic)
		{
			trace('Could not save the picture: $e');
		}
	}
}
#end
