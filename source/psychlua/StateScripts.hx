package psychlua;

#if HSCRIPT_ALLOWED
import crowplexus.iris.Iris;
import crowplexus.hscript.Expr.Error as IrisError;
import crowplexus.hscript.Printer;
import psychlua.HScript.HScriptInfos;
#end
import flixel.FlxState;
import flixel.FlxSubState;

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
	#end
	static var state:FlxState = null;
	static var started:Bool = false;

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
			shareObjects();
			call('onCreatePost');
		});
		FlxG.signals.preUpdate.add(function() if(state == FlxG.state) call('onUpdate', [FlxG.elapsed]));
		FlxG.signals.postUpdate.add(function() if(state == FlxG.state) call('onUpdatePost', [FlxG.elapsed]));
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
		var name:String = Type.getClassName(Type.getClass(state));
		return name.substr(name.lastIndexOf('.') + 1);
	}

	static function load(newState:FlxState):Void
	{
		#if HSCRIPT_ALLOWED
		unload();
		state = newState;
		creating = true; //(what's printed now is shown once the screen is made: it starts its cameras over)
		if(newState == null || Std.isOfType(newState, states.PlayState)) return;

		var name:String = nameOf(newState);
		var replacement = Std.isOfType(newState, ScriptMenuState);
		#if MODS_ALLOWED
		if(replacement || name == 'TitleState') Mods.loadTopMod();
		#end
		var folders:Array<String> = Mods.directoriesWithFile(Paths.getSharedPath(), FOLDER);
		#if MODS_ALLOWED
		// The menus are the top mod's (they go back to it, Mods.loadTopMod(), but in their create(), after this): the screen left
		// behind may have left another mod as the current one (Credits, Achievements, a song...), and the top mod's custom menu
		// was missing when coming back from it. The loading screen stays the song's mod's only
		if(name != 'LoadingState')
		{
			var top:String = Mods.parseList().enabled[0];
			var folder:String = (top != null && top.length > 0) ? Paths.mods(top + '/' + FOLDER) : null;
			if(folder != null && !folders.contains(folder) && FileSystem.exists(folder)) folders.push(folder);
		}
		#end
		for (fileName in [GLOBAL_NAME, name])
		{
			for (folder in folders)
			{
				var path:String = folder + fileName + '.hx';
				if(!FileSystem.exists(path)) continue;

				var script:HScript = null;
				try
				{
					// Top-level initializers can refer to sharedData, stateName and helpers.
					script = new HScript(null, path, null, true);
					preset(script);
					script.execute();
					scripts.push(script);
					if(fileName != GLOBAL_NAME && script.exists('create') && !script.exists('onCreate') && !script.exists('onCreatePost')
						&& (replacement || name == 'TitleState') && path == menuPath(name))
						standalone = script;
				}
				catch(e:Dynamic)
				{
					if(script != null) script.destroy();
					var pos:HScriptInfos = cast {fileName: path, showLine: false};
					Iris.error(Std.isOfType(e, IrisError) ? Printer.errorToString(e, false) : Std.string(e), pos);
				}
			}
		}
		if(scripts.length < 1) return;

		newState.subStateOpened.add(function(sub:FlxSubState) if(state == newState) call('onOpenSubState', [nameOf(sub)]));
		newState.subStateClosed.add(function(_) if(state == newState) call('onCloseSubState'));
		call('onCreate');
		#end
	}

	static function unload():Void
	{
		#if HSCRIPT_ALLOWED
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

	// A complete menu belongs to the top mod. Global scripts can still decorate
	// it, but an unrelated globally enabled mod must not take over navigation.
	static function menuPath(name:String):String
	{
		if(!~/^[A-Za-z_][A-Za-z_0-9]*$/.match(name) || name == GLOBAL_NAME) return null;
		var file = FOLDER + name + '.hx';
		#if MODS_ALLOWED
		var top = Mods.parseList().enabled[0];
		if(top != null && top.length > 0)
		{
			var local = Paths.mods(top + '/' + file);
			if(FileSystem.exists(local)) return local;
		}
		var shared = Paths.mods(file);
		if(FileSystem.exists(shared)) return shared;
		#end
		return null;
	}

	static function replacementFor(name:String):FlxState
	{
		var path = menuPath(name);
		if(path == null) return null;
		try
		{
			// Parse declarations without running any code on the outgoing screen.
			var parser = new crowplexus.hscript.Parser();
			parser.allowTypes = parser.allowMetadata = parser.allowJSON = true;
			var expr = parser.parseString(File.getContent(path), path);
			var entries = switch(expr.e) { case EBlock(block): block; default: [expr]; };
			var creates = false;
			for(entry in entries) switch(entry.e)
			{
				case EFunction(_, _, 'onCreate' | 'onCreatePost', _): return null;
				case EFunction(_, _, 'create', _): creates = true;
				default:
			}
			if(creates) return new ScriptMenuState(name);
		}
		catch(e:Dynamic) trace('Could not inspect $path: $e');
		return null;
	}

	public static function menuFor(next:FlxState):FlxState
	{
		if(next == null || Std.isOfType(next, ScriptMenuState)) return next;
		var name = Type.getClassName(Type.getClass(next));
		var menu = switch(name)
		{
			case 'states.FreeplayStateVslice': replacementFor('FreeplayStateVslice') ?? replacementFor('FreeplayState');
			case 'states.MainMenuState', 'states.FreeplayState', 'states.StoryMenuState', 'states.CreditsState', 'options.OptionsState':
				replacementFor(nameOf(next));
			default: null;
		}
		return menu ?? next;
	}

	public static function startMenu():Bool
	{
		if(standalone == null) return false;
		running = invoke(standalone, 'create') != null;
		return running;
	}

	public static function updateMenu(elapsed:Float):Void
	{
		if(running && standalone.exists('update') && invoke(standalone, 'update', [elapsed]) == null)
		{
			// Bypass replacement once so a broken menu cannot trap the player.
			FlxG.switchState(() -> new states.MainMenuState());
		}
	}

	static function invoke(script:HScript, func:String, ?args:Array<Dynamic>):crowplexus.iris.Iris.IrisCall
	{
		try return script.call(func, args)
		catch(e:Dynamic) print('ERROR: ($func) ${script.filePath}: $e', FlxColor.RED);
		return null;
	}

	// What every state script has besides what any HScript has
	static function preset(script:HScript):Void
	{
		script.set('game', state);
		script.set('state', state);
		script.set('stateName', nameOf(state));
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
			var next:FlxState = Std.isOfType(target, FlxState) ? target : makeState(Std.string(target), args);
			if(next == null)
			{
				print('switchState: there is no screen named "$target"', FlxColor.RED);
				return false;
			}
			MusicBeatState.switchState(next);
			return true;
		});
		script.set('resetState', function() MusicBeatState.resetState());

		// the loading screen
		if(Std.isOfType(state, states.LoadingState))
		{
			var loading:states.LoadingState = cast state;
			script.set('finishLoading', function() loading.finishLoading());
			script.set('hideLoadingScreen', function(?bar:Bool = false) loading.hideDefaultScreen(bar));
		}
	}
	#end

	public static function makeState(name:String, ?args:Array<Dynamic>):FlxState
	{
		if(name == null || name.length < 1) return null;
		var cls:Class<Dynamic> = Type.resolveClass(name);
		if(cls == null) cls = Type.resolveClass('states.' + name);
		if(cls == null) cls = Type.resolveClass('options.' + name);
		if(cls == null) cls = Type.resolveClass('states.editors.' + name);
		#if HSCRIPT_ALLOWED
		if(cls == null) return replacementFor(name);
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
	{
		var result:Dynamic = LuaUtils.Function_Continue;
		#if HSCRIPT_ALLOWED
		if(scripts.length < 1) return result;

		for (script in scripts.copy())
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
		#end
		return result;
	}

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

	/**
	 * Shows a line on the screen for a few seconds, over everything: debugPrint and the scripts' errors, in menus.
	 */
	public static function print(text:String, color:FlxColor = FlxColor.WHITE):Void
	{
		var current:FlxState = FlxG.state;
		if(creating || current == null)
		{
			pending.push({text: text, color: color});
			return;
		}
		trace(text);

		if(printCamera == null || !FlxG.cameras.list.contains(printCamera))
		{
			printCamera = new FlxCamera();
			printCamera.bgColor = FlxColor.TRANSPARENT;
			FlxG.cameras.add(printCamera, false);
			printed = [];
		}

		for (line in printed) line.y += 20;
		var line:FlxText = new FlxText(10, 10, FlxG.width - 20, text, 16);
		line.setFormat(Paths.font('vcr.ttf'), 16, color, LEFT, OUTLINE, FlxColor.BLACK);
		line.scrollFactor.set();
		line.cameras = [printCamera];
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
	public function new(name:String)
	{
		super();
		menuName = name;
	}

	override function create():Void
	{
		// Flixel's default reset calls the class with no arguments.
		var name = menuName;
		@:privateAccess this._constructor = () -> new ScriptMenuState(name);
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
		StateScripts.updateMenu(elapsed);
		super.update(elapsed);
	}
}
#end

/**
 * A screen with things the state scripts reach by a simple name (see StateScripts.shareObjects()).
 */
interface NamedObjects
{
	function scriptObjects():Map<String, Dynamic>;
}
