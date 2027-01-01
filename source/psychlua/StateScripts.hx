package psychlua;

#if HSCRIPT_ALLOWED
import crowplexus.iris.Iris;
import crowplexus.hscript.Expr.Error as IrisError;
import crowplexus.hscript.Printer;
import psychlua.HScript.HScriptInfos;
#end
import flixel.FlxState;
import flixel.FlxSubState;
import backend.MenuLayout;

/**
 * Vortex Engine: scripts of the game's screens ("states"), apart from the songs' ones.
 *
 * A mod puts them in a "states" folder (mods/My-Mod/states/, or mods/states/ for every mod), named after the screen they're for:
 * "MainMenuState.hx", "TitleState.hx", "LoadingState.hx", "FreeplayStateVslice.hx"... and "Global.hx" for every screen.
 * They're HScript (.hx), with the screen as `game` (its things are reached by their names, and add(), insert(), remove() work).
 *
 * Callbacks: onCreate() (before the screen makes its things), onCreatePost() (after), onUpdate(elapsed), onUpdatePost(elapsed),
 * onStepHit(), onBeatHit(), onOpenSubState(name), onCloseSubState(), onDestroy(). The loading screen also has
 * onLoadingProgress(loaded, total, percent) and onFinishedLoading() (return Function_Stop to keep it on the screen, then call
 * finishLoading() to go on). See section 11 of scripts.txt.
 *
 * What opens over a screen or a song goes by its class's name too ("PauseSubState.hx", "OptionsMenu.hx", "GameOverSubstate.hx"),
 * with onCreatePost(), onUpdate(elapsed), onUpdatePost(elapsed) and onDestroy(). "states/<screen>.json" places a screen's things
 * with no script: see backend.MenuLayout.
 *
 * Songs (PlayState) aren't here: they have their own scripts (scripts/, data/<song>/, stages/...).
 */
class StateScripts
{
	public static final FOLDER:String = 'states/';
	public static final GLOBAL_NAME:String = 'Global';

	#if HSCRIPT_ALLOWED
	public static var scripts(default, null):Array<HScript> = [];
	static var standalone:HScript;
	static var running:Bool = false;
	static var failedUpdates:Map<HScript, Array<String>> = [];
	// The scripts of what's open over the screen (the pause menu, the options...)
	static var overlays:Array<{sub:FlxSubState, scripts:Array<HScript>}> = [];
	// (what isn't a menu, or has scripts of its own)
	static final NOT_MENUS:Array<String> = ['FlxSubState', 'CustomFadeTransition', 'StickerBlocker', 'CustomSubstate', 'MenuLayoutEditor'];
	#end
	static var state:FlxState = null;
	static var started:Bool = false;

	/**
	 * The menus the mod they're of (the first one, or the "Menus From" option's) can replace with one of its own (a file with `create()`), by their classes, and their files' names.
	 * Not the Mods menu: it's where a mod is turned off. The title screen runs its own way, see states.TitleState.
	 */
	static final REPLACEABLE:Map<String, Array<String>> = [
		'states.MainMenuState' => ['MainMenuState'],
		'states.FreeplayState' => ['FreeplayState'],
		'states.FreeplayStateVslice' => ['FreeplayStateVslice', 'FreeplayState'],
		'states.StoryMenuState' => ['StoryMenuState'],
		'states.CreditsState' => ['CreditsState'],
		'states.CharacterSelectState' => ['CharacterSelectState'],
		'states.AchievementsMenuState' => ['AchievementsMenuState'],
		'states.GalleryState' => ['GalleryState'],
		'states.MultiplayerMenuState' => ['MultiplayerMenuState'],
		'funkin.play.ResultState' => ['ResultsState'],
		'options.OptionsState' => ['OptionsState']
	];

	/**
	 * The main menu is open as the engine made it, without what mods do to it (`engineMenu()`).
	 */
	public static var plain(default, null):Bool = false;
	static var plainNext:Bool = false;

	/**
	 * Things scripts keep from one screen to the next (a state script and the song's scripts, for example):
	 * `sharedData.myThing = 1;` in HScript, getPropertyFromClass('psychlua.StateScripts', 'sharedData.myThing') in Lua.
	 */
	public static var sharedData:Dynamic = {};

	/**
	 * Starts listening to the screens being made and changed (once, when the game starts).
	 */
	public static function init():Void
	{
		#if HSCRIPT_ALLOWED
		if(started) return;
		started = true;
		Iris.proxyImports.set('states.editors.EditorPickerSubstate', states.editors.MasterEditorMenu.EditorPickerSubstate);

		FlxG.signals.preStateSwitch.add(unload);
		FlxG.signals.preStateCreate.add(load);
		FlxG.signals.postStateSwitch.add(function()
		{
			creating = false;
			for (line in pending) print(line.text, line.color);
			pending = [];
			if(state == null) return;
			shareObjects();
			if(!plain && !Std.isOfType(state, PlayState)) MenuLayout.start(state, nameOf(state), foldersFor(nameOf(state)));
			call('onCreatePost');
			if(Std.isOfType(state, ScriptMenuState) && nameOf(state) == 'MainMenuState') tellWayOut();
			states.editors.MenuLayoutEditor.screenMade(state);
		});
		FlxG.signals.preUpdate.add(function()
		{
			MenuLayout.lower();
			if(state == null || state != FlxG.state) return;
			menuKeys();
			call('onUpdate', [FlxG.elapsed]);
			updateOverlays('onUpdate');
		});
		FlxG.signals.postUpdate.add(function()
		{
			if(state == null || state != FlxG.state) return;
			MenuLayout.keep();
			call('onUpdatePost', [FlxG.elapsed]);
			updateOverlays('onUpdatePost');
			MenuLayout.raise();
		});
		#end
	}

	/**
	 * The name scripts of a screen go by: its class's ("MainMenuState").
	 */
	public static function nameOf(state:FlxState):String
	{
		if(state == null) return '';
		#if HSCRIPT_ALLOWED
		if(Std.isOfType(state, ScriptMenuState)) return (cast state:ScriptMenuState).menuName;
		#end
		if(Std.isOfType(state, states.ResultsState)) return 'ResultsState'; //(the one that opens is V-Slice's ResultState, made from it)
		var name:String = Type.getClassName(Type.getClass(state));
		return name.substr(name.lastIndexOf('.') + 1);
	}

	static function load(newState:FlxState):Void
	{
		#if HSCRIPT_ALLOWED
		unload();
		state = newState;
		creating = true; //(what's printed now is shown once the screen is made: it starts its cameras over)
		pending = carried;
		carried = [];
		// (a song shows its own)
		if(Std.isOfType(newState, PlayState)) lasting = [];
		for (line in lasting)
			if(!Lambda.exists(pending, other -> other.text == line.text)) pending.push({text: line.text, color: line.color});
		if(newState == null) return;

		var name:String = nameOf(newState);
		if(lastMenusFrom == null) lastMenusFrom = ClientPrefs.data.menusFrom;
		plain = plainNext && name == 'MainMenuState';
		plainNext = false;
		if(plain) return;

		watch(newState);
		if(Std.isOfType(newState, states.PlayState)) return;

		var replacement = Std.isOfType(newState, ScriptMenuState);
		#if MODS_ALLOWED
		if(replacement || name == 'TitleState') Mods.loadTopMod();
		// (a screen of a mod that isn't the one the menus are of: its pictures and sounds are its own)
		var owner:String = ownerOf(newState);
		if(owner != null) Mods.currentModDirectory = owner;
		if(name == 'MainMenuState') followMenuMod();
		#end
		// (the results screen told its scripts the name of V-Slice's class until 1.8.2: files made with it still run)
		var fileNames:Array<String> = (name == 'ResultsState') ? [GLOBAL_NAME, 'ResultState', name] : [GLOBAL_NAME, name];
		for (fileName in fileNames)
		{
			for (folder in foldersFor(name))
			{
				var path:String = folder + fileName + '.hx';
				var script:HScript = runFile(path, newState, name);
				if(script == null) continue;
				scripts.push(script);
				if(fileName != GLOBAL_NAME && script.exists('create') && !script.exists('onCreate') && !script.exists('onCreatePost')
					&& (replacement ? path == (cast newState:ScriptMenuState).file : name == 'TitleState' && path == menuPath(name)))
					standalone = script;
			}
		}
		if(scripts.length < 1) return;

		newState.subStateOpened.add(function(sub:FlxSubState) if(state == newState) call('onOpenSubState', [nameOf(sub)]));
		newState.subStateClosed.add(function(_) if(state == newState) call('onCloseSubState'));
		call('onCreate');
		#end
	}

	#if HSCRIPT_ALLOWED
	// The "states" folders a screen's files are looked for in, the last ones go over the first
	static function foldersFor(name:String):Array<String>
	{
		var folders:Array<String> = Mods.directoriesWithFile(Paths.getSharedPath(), FOLDER);
		#if MODS_ALLOWED
		// The menus are the top mod's (they go back to it, Mods.loadTopMod(), but in their create(), after this): the screen left
		// behind may have left another mod as the current one (Credits, Achievements, a song...), and the top mod's custom menu
		// was missing when coming back from it. The loading screen stays the song's mod's only
		if(name != 'LoadingState' && !Std.isOfType(state, states.PlayState))
		{
			var top:String = Mods.menuMod();
			var current:String = Mods.currentModDirectory;
			// (with a mod chosen for the menus, the one left behind has nothing to do with them)
			if(ClientPrefs.data.menusFrom != Mods.FIRST_MOD && current != null && current.length > 0 && current != top && current != ownerOf(state)
				&& !Mods.getGlobalMods().contains(current)) folders.remove(Paths.mods(current + '/' + FOLDER));
			var folder:String = (top != null && top.length > 0) ? Paths.mods(top + '/' + FOLDER) : null;
			if(folder != null && !folders.contains(folder) && FileSystem.exists(folder)) folders.push(folder);
		}
		#end
		return folders;
	}

	static var lastMenusFrom:String = null;

	#if MODS_ALLOWED
	// The mod a file of a "states" folder is of, null for the loose ones (mods/states/)
	static function modOf(path:String):String
	{
		var mods:String = Paths.mods();
		if(path == null || !path.startsWith(mods)) return null;
		var parts:Array<String> = path.substr(mods.length).split('/');
		return (parts.length > 2 && parts[1] + '/' == FOLDER) ? parts[0] : null;
	}

	// The mod a screen made by a script is of, null for any other screen
	static function ownerOf(screen:FlxState):String
		return Std.isOfType(screen, ScriptMenuState) ? modOf((cast screen:ScriptMenuState).file) : null;

	// The "Menus From" option was changed: the music of the menus is the new mod's too
	static function followMenuMod():Void
	{
		var before:String = lastMenusFrom;
		lastMenusFrom = ClientPrefs.data.menusFrom;
		if(before == lastMenusFrom) return;
		Mods.loadTopMod();
		Mods.pushGlobalMods();
		FlxG.sound.playMusic(Paths.music('freakyMenu'), 0.7);
	}
	#end

	// Runs a file with a screen (or what's open over it) as its `game`, null if there's none or it has an error
	static function runFile(path:String, owner:FlxState, name:String):HScript
	{
		if(!FileSystem.exists(path)) return null;

		var script:HScript = null;
		try
		{
			// Top-level initializers can refer to sharedData, stateName and helpers.
			script = new HScript(null, path, null, true);
			preset(script, owner, name);
			script.execute();
			return script;
		}
		catch(e:Dynamic)
		{
			var line:Int = 0;
			if(script != null)
			{
				@:privateAccess line = script.interp.posInfos().lineNumber;
				script.destroy();
			}
			HScript.tellBrokenFile(path, e, line);
		}
		return null;
	}

	// ------------------------------------------------------------------------------------------
	// What opens over a screen or a song: "states/PauseSubState.hx"
	// ------------------------------------------------------------------------------------------

	static function watch(parent:FlxState):Void
	{
		parent.subStateOpened.add(overlayOpened);
		parent.subStateClosed.add(overlayClosed);
	}

	static function overlayOpened(sub:FlxSubState):Void
	{
		if(sub == null || state == null) return;
		var name:String = nameOf(sub);
		if(NOT_MENUS.contains(name)) return;
		watch(sub); //(the options have menus of their own over them)
		// (both players' songs go the same way online)
		if(backend.NetworkManager.connected && Std.isOfType(state, states.PlayState)) return;

		var folders:Array<String> = foldersFor(name);
		var found:Array<HScript> = [];
		for (folder in folders)
		{
			var script:HScript = runFile(folder + name + '.hx', sub, name);
			if(script != null) found.push(script);
		}
		MenuLayout.start(sub, name, folders);
		if(found.length < 1) return;
		overlays.push({sub: sub, scripts: found});
		callOn(found, 'onCreatePost');
	}

	static function overlayClosed(sub:FlxSubState):Void
	{
		MenuLayout.stop(sub);
		for (overlay in overlays.copy())
		{
			if(overlay.sub != sub) continue;
			overlays.remove(overlay);
			closeOverlay(overlay);
		}
	}

	static function closeOverlay(overlay:{sub:FlxSubState, scripts:Array<HScript>}):Void
	{
		callOn(overlay.scripts, 'onDestroy');
		for (script in overlay.scripts)
		{
			failedUpdates.remove(script);
			script.destroy();
		}
	}

	static function updateOverlays(func:String):Void
	{
		if(overlays.length < 1) return;
		for (overlay in overlays.copy())
			if(overlays.contains(overlay) && (overlay.sub.subState == null || overlay.sub.persistentUpdate))
				callOn(overlay.scripts, func, [FlxG.elapsed]);
	}

	// ------------------------------------------------------------------------------------------
	// F4 (or holding the back button on a phone): the engine's own main menu, F5: the menu's files are read again
	// ------------------------------------------------------------------------------------------

	static var toldWayOut:Bool = false;

	// A main menu made by a mod may not have a way to the Mods menu, where it's turned off
	static function tellWayOut():Void
	{
		if(toldWayOut || states.editors.MenuLayoutEditor.wanted != null) return;
		toldWayOut = true;
		if(backend.TouchControls.menusTouched()) print(Language.getPhrase('custom_menu_way_out_touch', 'Hold the back button to open the main menu without mods'));
		else print(Language.getPhrase('custom_menu_way_out', 'F4: opens the main menu without mods'));
	}

	static function menuKeys():Void
	{
		var held:Bool = backend.TouchControls.TouchMenus.backHeld;
		if(!held && (FlxG.keys == null || (!FlxG.keys.justPressed.F4 && !FlxG.keys.justPressed.F5))) return;
		if(MusicBeatState.switching || backend.NetworkManager.connected || backend.ui.PsychUIInputText.focusOn != null
			|| backend.OnlineChat.typing || Std.isOfType(state, states.PlayState)) return;
		for (overlay in overlayChain()) if(Std.isOfType(overlay, states.editors.MenuLayoutEditor)) return;

		var made:Bool = Std.isOfType(state, ScriptMenuState);
		var menu:Bool = made || Std.isOfType(state, states.TitleState) || Std.isOfType(state, states.ModsMenuState)
			|| REPLACEABLE.exists(Type.getClassName(Type.getClass(state)));
		if(held || (FlxG.keys.justPressed.F4 && !FlxG.keys.pressed.ALT))
		{
			if(plain) return;
			if(made || Std.isOfType(state, funkin.ui.ScriptedState) || Std.isOfType(state, states.MainMenuState) || (menu && scripts.length > 0))
				engineMenu();
		}
		else if(FlxG.keys.justPressed.F5 && menu && !Std.isOfType(state, states.ResultsState) && nameOf(state) != 'ResultsState'
			&& hasFiles(nameOf(state))) reload();
	}

	static function overlayChain():Array<FlxState>
	{
		var chain:Array<FlxState> = [];
		var current:FlxState = state;
		while(current != null)
		{
			chain.push(current);
			current = current.subState;
		}
		return chain;
	}

	/**
	 * Opens the engine's main menu with nothing of the mods on it, once: from there the player can go to the Mods menu.
	 */
	public static function engineMenu():Void
	{
		backend.StepLog.add('The main menu without mods was asked for');
		plainNext = true;
		FlxG.switchState(() -> new states.MainMenuState());
	}

	// Opens the menu again with its files as they are now (one with an error had left the engine's own in its place)
	static function reload():Void
	{
		FlxTransitionableState.skipNextTransIn = true;
		FlxTransitionableState.skipNextTransOut = true;
		var custom:FlxState = Std.isOfType(state, ScriptMenuState) ? null : menuFor(state);
		if(custom != null && custom != state) MusicBeatState.switchState(custom);
		else MusicBeatState.resetState();
	}

	/**
	 * If a mod has a file for a screen (a script or a layout), or for every screen with `global`.
	 */
	public static function hasFiles(name:String, global:Bool = true):Bool
	{
		for (folder in foldersFor(name))
			for (file in [name + '.hx', name + '.json', GLOBAL_NAME + '.hx'])
				if((global || !file.startsWith(GLOBAL_NAME)) && FileSystem.exists(folder + file)) return true;
		return false;
	}

	/**
	 * The variables of the scripts of a screen, or of what's open over it (for backend.MenuLayout).
	 */
	public static function variables(screen:FlxState):Map<String, Dynamic>
	{
		var all:Map<String, Dynamic> = [];
		for (script in scriptsOf(screen))
		{
			// (the ones made with `var` at the top of the file, not what's given to every script: `game`, the buttons by their names)
			for (name => value in topLocals(script))
				if(value.r != null && value.r != screen && Std.isOfType(value.r, flixel.FlxBasic) && !all.exists(name)) all.set(name, value.r);
		}
		return all;
	}

	public static function variable(screen:FlxState, name:String):Dynamic
	{
		for (script in scriptsOf(screen))
		{
			var value = topLocals(script).get(name);
			if(value != null && value.r != null) return value.r;
		}
		return null;
	}

	static inline function topLocals(script:HScript):Map<String, {r:Dynamic}>
		return (cast @:privateAccess script.interp:psychlua.HScript.CustomInterp).topLocals;

	static function scriptsOf(screen:FlxState):Array<HScript>
	{
		if(screen == state) return scripts;
		for (overlay in overlays) if(overlay.sub == screen) return overlay.scripts;
		return [];
	}
	#end

	static function unload():Void
	{
		#if HSCRIPT_ALLOWED
		for (overlay in overlays) closeOverlay(overlay);
		overlays = [];
		MenuLayout.stop();
		if(running && standalone != null && standalone.exists('destroy')) invoke(standalone, 'destroy');
		standalone = null;
		running = false;
		failedUpdates.clear();
		if(scripts.length > 0)
		{
			call('onDestroy');
			for (script in scripts)
				if(script != null) script.destroy();
			scripts = [];
		}
		state = null;
		printed = [];
		printCamera = null;
		pending = [];
		lasting = lasting.filter(line -> line.since < 0 || haxe.Timer.stamp() - line.since < READ_TIME);
		recentErrors = [];
		creating = false;
		#end
	}

	#if HSCRIPT_ALLOWED
	// The screen's things a script reaches by a simple name (the main menu's buttons: `freeplay.x = 100;`), unless the script has
	// something by that name of its own
	static function shareObjects():Void
	{
		if(scripts.length < 1 || !Std.isOfType(state, NamedObjects)) return;
		var objects:Map<String, Dynamic> = null;
		try objects = (cast state:NamedObjects).scriptObjects()
		catch(e:Dynamic) trace('Could not name the screen\'s things: $e');
		if(objects == null) return;
		for (script in scripts)
			for (name => object in objects)
				if(script != null && !script.exists(name)) script.set(name, object);
	}

	// A complete menu belongs to the mod the menus are of (Mods.menuMod()). Global scripts can still decorate
	// it, but an unrelated globally enabled mod must not take over navigation. A screen of a mod's own ("ExtrasState")
	// takes nothing's place: it's the mod's that asks for it (`own`), and global mods have theirs too.
	static function menuPath(name:String, ?own:String):String
	{
		if(!~/^[A-Za-z_][A-Za-z_0-9]*$/.match(name) || name == GLOBAL_NAME) return null;
		var file = FOLDER + name + '.hx';
		#if MODS_ALLOWED
		var extra:Bool = !isEngineMenu(name);
		if(!extra && ClientPrefs.data.menusFrom == Mods.NO_MOD) return null;
		if(extra && own != null)
		{
			var mine = Paths.mods(own + '/' + file);
			if(FileSystem.exists(mine)) return mine;
		}
		var top = Mods.menuMod();
		if(top != null && top.length > 0)
		{
			var local = Paths.mods(top + '/' + file);
			if(FileSystem.exists(local)) return local;
		}
		var shared = Paths.mods(file);
		if(FileSystem.exists(shared)) return shared;
		if(extra) for (mod in Mods.getGlobalMods())
		{
			var global = Paths.mods(mod + '/' + file);
			if(FileSystem.exists(global)) return global;
		}
		#end
		return null;
	}

	static function isEngineMenu(name:String):Bool
	{
		if(name == 'TitleState') return true;
		for (files in REPLACEABLE) if(files.contains(name)) return true;
		return false;
	}

	// Why the last file looked at couldn't be a menu, null if it was fine or there was none
	static var lastProblem:String = null;

	static function replacementFor(name:String, ?args:Array<Dynamic>, ?own:String):FlxState
	{
		lastProblem = null;
		var path = menuPath(name, own);
		if(path == null) return null;
		try
		{
			// Parse declarations without running any code on the outgoing screen.
			var parser = new hxc.ScriptParser();
			var expr = parser.parseString(File.getContent(path), path);
			var entries = switch(expr.e) { case EBlock(block): block; default: [expr]; };
			var creates = false;
			for(entry in entries) switch(entry.e)
			{
				case EFunction(_, _, 'onCreate' | 'onCreatePost', _): return null;
				case EFunction(_, _, 'create', _): creates = true;
				default:
			}
			if(creates) return new ScriptMenuState(name, args, path);
			lastProblem = '$path has no create()';
		}
		catch(e:Dynamic)
		{
			lastProblem = Std.isOfType(e, IrisError) ? Printer.errorToString(e, true) : '$path: $e';
			trace('Could not inspect $path: $lastProblem');
		}
		return null;
	}

	public static function menuFor(next:FlxState):FlxState
	{
		if(next == null || Std.isOfType(next, ScriptMenuState)) return next;
		var files:Array<String> = REPLACEABLE.get(Type.getClassName(Type.getClass(next)));
		if(files == null) return next;
		// (the menu with the players connected is their room's way in and out)
		if(backend.NetworkManager.connected && Std.isOfType(next, states.MultiplayerMenuState)) return next;
		// (what was just played, for a results screen of the mod's own: `stateArgs[0]`)
		var args:Array<Dynamic> = Std.isOfType(next, states.ResultsState) ? [(cast next:states.ResultsState).params] : null;
		for (file in files)
		{
			var menu:FlxState = replacementFor(file, args);
			if(menu != null) return menu;
		}
		return next;
	}

	/**
	 * If a mod has a menu of its own in the place of one of the engine's.
	 */
	public static function isReplaced(menu:Class<FlxState>):Bool
	{
		var files:Array<String> = REPLACEABLE.get(Type.getClassName(menu));
		if(files != null) for (file in files) if(replacementFor(file) != null) return true;
		return false;
	}

	public static function startMenu():Bool
	{
		if(standalone == null) return false;
		running = invoke(standalone, 'create') != null;
		if(!running) carryErrors();
		return running;
	}

	public static function updateMenu(elapsed:Float):Void
	{
		if(running && standalone.exists('update') && invoke(standalone, 'update', [elapsed]) == null)
		{
			// Bypass replacement once so a broken menu cannot trap the player.
			carryErrors();
			FlxG.switchState(() -> new states.MainMenuState());
		}
	}

	// The menu that failed is left at once: what went wrong is told on the one that opens in its place
	static function carryErrors():Void
		carried = recentErrors.copy();

	// The function a custom menu has for touches, or the item of its list that was touched (backend.TouchControls)
	public static function menuCall(func:String, args:Array<Dynamic>):Dynamic
	{
		if(!running || standalone == null || !standalone.exists(func)) return null;
		var called = invoke(standalone, func, args);
		return (called != null) ? called.returnValue : null;
	}

	static function invoke(script:HScript, func:String, ?args:Array<Dynamic>):crowplexus.iris.Iris.IrisCall
	{
		try return script.call(func, args)
		catch(e:Dynamic) print('ERROR: ($func) ${script.filePath}: $e', FlxColor.RED);
		return null;
	}

	// What every state script has besides what any HScript has
	static function preset(script:HScript, owner:FlxState, name:String):Void
	{
		(cast @:privateAccess script.interp:psychlua.HScript.CustomInterp).parentInstance = owner;
		script.set('game', owner);
		script.set('state', owner);
		script.set('stateName', name);
		// (what the screen was opened with: `switchState('ExtrasState', ['page 2'])`)
		script.set('stateArgs', Std.isOfType(owner, ScriptMenuState) ? (cast owner:ScriptMenuState).menuArgs : []);
		script.set('Date', Date);
		script.set('FlxTextBorderStyle', flixel.text.FlxText.FlxTextBorderStyle);
		script.set('sharedData', sharedData);
		// (haxe.Json can't be imported by scripts)
		script.set('parseJson', function(text:String):Dynamic {
			try { return tjson.TJSON.parse(text); }
			catch(e:Dynamic) { return null; }
		});
		script.set('debugPrint', function(text:Dynamic, ?color:FlxColor = null) print(Std.string(text), (color != null) ? color : FlxColor.WHITE));

		// goes to another screen, by its name ("MainMenuState", "options.OptionsState") or a screen made by the script
		script.set('switchState', function(target:Dynamic, ?args:Array<Dynamic>) {
			var next:FlxState = Std.isOfType(target, FlxState) ? target : makeState(Std.string(target), args #if MODS_ALLOWED, modOf(script.filePath) #end);
			if(next == null)
			{
				print((lastProblem != null) ? 'switchState: $lastProblem' : 'switchState: there is no screen named "$target"', FlxColor.RED);
				return false;
			}
			MusicBeatState.switchState(next);
			return true;
		});
		script.set('resetState', function() MusicBeatState.resetState());

		// the loading screen
		if(Std.isOfType(owner, states.LoadingState))
		{
			var loading:states.LoadingState = cast owner;
			script.set('finishLoading', function() loading.finishLoading());
			script.set('hideLoadingScreen', function(?bar:Bool = false) loading.hideDefaultScreen(bar));
		}
	}
	#end

	public static function makeState(name:String, ?args:Array<Dynamic>, ?own:String):FlxState
	{
		#if HSCRIPT_ALLOWED lastProblem = null; #end
		if(name == null || name.length < 1) return null;
		var cls:Class<Dynamic> = Type.resolveClass(name);
		if(cls == null) cls = Type.resolveClass('states.' + name);
		if(cls == null) cls = Type.resolveClass('options.' + name);
		if(cls == null) cls = Type.resolveClass('states.editors.' + name);
		#if HSCRIPT_ALLOWED
		#if MODS_ALLOWED if(own == null) own = ownerOf(FlxG.state); #end //(`MusicBeatState.switchStateByName()` doesn't say who asks)
		if(cls == null) return replacementFor(name, args, own);
		#else
		if(cls == null) return null;
		#end
		var parent = cls;
		while(parent != null && parent != FlxState) parent = Type.getSuperClass(parent);
		if(parent == null) return null;
		try
		{
			var made:Dynamic = Type.createInstance(cls, (args != null) ? args : []);
			return Std.isOfType(made, FlxState) ? made : null;
		}
		catch(e:Dynamic) {}
		return null;
	}

	/**
	 * Calls a function on the scripts of the screen, returning what they returned (Function_Continue if nothing).
	 */
	public static function call(func:String, ?args:Array<Dynamic>):Dynamic
		return #if HSCRIPT_ALLOWED callOn(scripts, func, args) #else LuaUtils.Function_Continue #end;

	#if HSCRIPT_ALLOWED
	static function callOn(list:Array<HScript>, func:String, ?args:Array<Dynamic>):Dynamic
	{
		var result:Dynamic = LuaUtils.Function_Continue;
		if(list.length < 1) return result;

		for (script in list.copy())
		{
			if(script == null || !script.exists(func)) continue;
			var failed = failedUpdates.get(script);
			if(failed != null && failed.contains(func)) continue;
			var called = invoke(script, func, args);
			if(called == null && (func == 'onUpdate' || func == 'onUpdatePost'))
			{
				// Avoid allocating a text and a tween every frame for the same error.
				if(failed == null) failedUpdates.set(script, [func]);
				else failed.push(func);
			}
			else if(called != null && called.returnValue != null && called.returnValue != LuaUtils.Function_Continue)
				result = called.returnValue;
		}
		return result;
	}
	#end

	/**
	 * Sets a variable on the scripts of the screen.
	 */
	public static function set(name:String, value:Dynamic):Void
	{
		#if HSCRIPT_ALLOWED
		for (script in scripts)
			if(script != null) script.set(name, value);
		#end
	}

	public static var hasScripts(get, never):Bool;
	static function get_hasScripts():Bool
		return #if HSCRIPT_ALLOWED scripts.length > 0 #else false #end;

	// ------------------------------------------------------------------------------------------
	// Messages of the scripts on the screen (debugPrint and errors), out of songs
	// ------------------------------------------------------------------------------------------

	static var printed:Array<FlxText> = [];
	static var printCamera:FlxCamera = null;
	static var creating:Bool = false;
	static var pending:Array<{text:String, color:FlxColor}> = [];
	static var recentErrors:Array<{text:String, color:FlxColor}> = [];
	static var carried:Array<{text:String, color:FlxColor}> = [];
	// (the ones that go on to the next screen until there was time to read them, with the time each was first seen)
	static var lasting:Array<{text:String, color:FlxColor, since:Float}> = [];
	static inline final READ_TIME:Float = 5;

	/**
	 * `print()` for what's only told once: a screen that's gone right after (the title's, skipped) doesn't take it along.
	 */
	public static function printOnce(text:String, color:FlxColor):Void
	{
		lasting.push({text: text, color: color, since: -1});
		print(text, color);
	}

	/**
	 * Shows a line on the screen for a few seconds, over everything: debugPrint and the scripts' errors, in menus.
	 */
	public static function print(text:String, color:FlxColor = FlxColor.WHITE):Void
	{
		var current:FlxState = FlxG.state;
		if(color == FlxColor.RED && recentErrors.length < 6) recentErrors.push({text: text, color: color});
		if(creating || current == null)
		{
			pending.push({text: text, color: color});
			return;
		}
		trace(text);
		for (line in lasting)
			if(line.text == text && line.since < 0) line.since = haxe.Timer.stamp();

		if(printCamera == null || !FlxG.cameras.list.contains(printCamera))
		{
			printCamera = new FlxCamera();
			printCamera.bgColor = FlxColor.TRANSPARENT;
			FlxG.cameras.add(printCamera, false);
			printed = [];
		}

		var line:FlxText = new FlxText(10, 10, FlxG.width - 20, text, 16);
		line.setFormat(Paths.font('vcr.ttf'), 16, color, LEFT, OUTLINE, FlxColor.BLACK);
		line.scrollFactor.set();
		line.cameras = [printCamera];
		// (a long one takes more than a line)
		for (other in printed) other.y += Math.max(20, line.height + 2);
		current.add(line);
		printed.push(line);
		FlxTween.tween(line, {alpha: 0}, 1, {startDelay: 5, onComplete: function(_)
		{
			printed.remove(line);
			if(line.exists) current.remove(line, true);
			line.destroy();
		}});
	}
}

#if HSCRIPT_ALLOWED
class ScriptMenuState extends MusicBeatState
{
	public final menuName:String;
	/** What it was opened with, `stateArgs` for its script. */
	public final menuArgs:Array<Dynamic>;
	/** The script's file. */
	public final file:String;
	public function new(name:String, ?args:Array<Dynamic>, ?file:String)
	{
		super();
		menuName = name;
		this.file = file;
		menuArgs = (args != null) ? args : [];
	}

	override function create():Void
	{
		// Flixel's default reset calls the class with no arguments.
		var name = menuName, args = menuArgs, path = file;
		@:privateAccess this._constructor = () -> new ScriptMenuState(name, args, path);
		if(name == 'MainMenuState')
		{
			PlayState.isStoryMode = false;
			Conductor.bpmChangeMap = [];
			Conductor.bpm = states.TitleState.menuMusicBPM;
			#if MODS_ALLOWED Mods.pushGlobalMods(); #end
		}
		super.create();
		if(!StateScripts.startMenu()) FlxG.switchState(() -> new states.MainMenuState());
	}

	override function update(elapsed:Float):Void
	{
		// (the music's beats, like on the engine's menus: onStepHit() and onBeatHit() are called by them)
		if(FlxG.sound.music != null && FlxG.sound.music.playing) Conductor.songPosition = FlxG.sound.music.time;
		StateScripts.updateMenu(elapsed);
		super.update(elapsed);
	}

	// A touch on a phone: the script's own `onTouchTap(x, y)`, true if it did something with it
	@:keep public function onTouchTap(x:Float, y:Float):Bool
		return StateScripts.menuCall('onTouchTap', [x, y]) == true;
}
#end

/**
 * A screen with things the state scripts reach by a simple name (see StateScripts.shareObjects()).
 */
interface NamedObjects
{
	function scriptObjects():Map<String, Dynamic>;
}
