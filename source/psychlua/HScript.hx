package psychlua;

import flixel.FlxBasic;
import objects.Character;
import psychlua.LuaUtils;
import psychlua.CustomSubstate;

#if LUA_ALLOWED
import psychlua.FunkinLua;
#end

#if HSCRIPT_ALLOWED
import crowplexus.iris.Iris;
import crowplexus.iris.IrisConfig;
import crowplexus.hscript.Expr.Error as IrisError;
import crowplexus.hscript.Printer;
import crowplexus.hscript.Tools;
import crowplexus.hscript.Expr;

import flixel.util.FlxSignal.IFlxSignal;

typedef HScriptInfos = {
	> haxe.PosInfos,
	var ?funcName:String;
	var ?showLine:Null<Bool>;
	#if LUA_ALLOWED
	var ?isLua:Null<Bool>;
	#end
}

class HScript extends Iris
{
	public var filePath:String;
	public var modFolder:String;
	public var returnValue:Dynamic;

	#if LUA_ALLOWED
	public var parentLua:FunkinLua;
	public static function initHaxeModule(parent:FunkinLua)
	{
		if(parent.hscript == null)
		{
			trace('initializing haxe interp for: ${parent.scriptName}');
			parent.hscript = new HScript(parent);
		}
	}

	// An error of the code a Lua script ran: said once for each different one. Code that runs on every frame (a mod's timer text, with a
	// class it never imported) covered the screen with the same error, over and over
	var shownErrors:Array<String> = null;
	static function luaCodeError(hs:HScript, parent:FunkinLua, message:String):Void
	{
		hs.returnValue = null;
		var pos:HScriptInfos = cast hs.interp.posInfos();
		pos.isLua = true;
		if(parent.lastCalledFunction != '') pos.funcName = parent.lastCalledFunction;

		var key:String = pos.funcName + ':' + message;
		if(hs.shownErrors == null) hs.shownErrors = [];
		if(hs.shownErrors.contains(key)) return;
		hs.shownErrors.push(key);
		// (a script made for Psych 0.6, which said these only with `luaDebugMode` on, like its other errors: see LegacyCompat.isOldLuaScript())
		if(parent.madeForOldPsych)
		{
			FunkinLua.luaTrace(parent.scriptName + ':' + parent.lastCalledFunction + ' - ' + message, false, false, FlxColor.RED);
			return;
		}
		Iris.error(message, pos);
	}

	public static function initHaxeModuleCode(parent:FunkinLua, code:String, ?varsToBring:Any = null)
	{
		var hs:HScript = try parent.hscript catch (e) null;
		if(hs == null)
		{
			// (made empty first and kept, then given the code: code that ran into an error of the game ("Null Object Reference") left it
			// unmade, so it was made again on every call. A script that calls `runHaxeCode` on every frame made one each time, and each
			// one gave the Lua script its functions again while one of them was running: the game closed by itself after a few seconds)
			trace('initializing haxe interp for: ${parent.scriptName}');
			try {
				parent.hscript = hs = new HScript(parent);
			}
			catch(e:IrisError) {
				var pos:HScriptInfos = cast {fileName: parent.scriptName, isLua: true};
				if(parent.lastCalledFunction != '') pos.funcName = parent.lastCalledFunction;
				Iris.error(Printer.errorToString(e, false), pos);
				parent.hscript = null;
				return;
			}
		}
		{
			try
			{
				hs.scriptCode = code;
				hs.varsToBring = varsToBring;
				hs.parse(true);
				var ret:Dynamic = hs.execute();
				hs.returnValue = ret;
			}
			catch(e:IrisError)
			{
				luaCodeError(hs, parent, Printer.errorToString(e, false));
			}
			catch(e:Dynamic)
			{
				// (an error of the game the code ran into, "Null Object Reference": said like the others, like Psych 0.7 did. It went on to the
				// Lua script as an error of `runHaxeCode` itself, on every frame for code that runs on every frame, see CallbackHandler)
				luaCodeError(hs, parent, Std.string(e));
			}
		}
	}
	#end

	public var origin:String;
	var custom:CustomInterp;
	override public function new(?parent:Dynamic, ?file:String, ?varsToBring:Any = null, ?manualRun:Bool = false)
	{
		if (file == null)
			file = '';

		filePath = file;
		if (filePath != null && filePath.length > 0)
		{
			this.origin = filePath;
			#if MODS_ALLOWED
			var myFolder:Array<String> = filePath.split('/');
			if(myFolder[0] + '/' == Paths.mods() && (Mods.currentModDirectory == myFolder[1] || Mods.getGlobalMods().contains(myFolder[1]))) //is inside mods folder
				this.modFolder = myFolder[1];
			#end
		}
		var scriptThing:String = file;
		var scriptName:String = null;
		if(parent == null && file != null)
		{
			var f:String = file.replace('\\', '/');
			if(f.contains('/') && !f.contains('\n')) {
				scriptThing = File.getContent(f);
				scriptName = f;
			}
		}
		#if LUA_ALLOWED
		if (scriptName == null && parent != null)
			scriptName = parent.scriptName;
		#end
		LegacyCompat.addHScriptImports(); //(the classes of older Psych versions by their old names)
		super(scriptThing, new IrisConfig(scriptName, false, false));
		this.parser = new hxc.ScriptParser();
		var customInterp:CustomInterp = new CustomInterp();
		custom = customInterp;
		customInterp.parentInstance = FlxG.state;
		customInterp.showPosOnLog = false;
		this.interp = customInterp;
		#if LUA_ALLOWED
		parentLua = parent;
		if (parent != null)
		{
			this.origin = parent.scriptName;
			this.modFolder = parent.modFolder;
		}
		#end
		preset();
		this.varsToBring = varsToBring;
		if (!manualRun) {
			try {
				var ret:Dynamic = execute();
				returnValue = ret;
			} catch(e:Dynamic) {
				returnValue = null;
				var line:Int = customInterp.posInfos().lineNumber;
				this.destroy();
				// (an error of the game, in the code at the top of the file, is told like the script's own: it closed the game)
				if(Std.isOfType(e, IrisError)) throw e;
				throw new IrisError(ECustom(errorText(e)), 0, 0, scriptName, line);
			}
		}
	}

	/** What an error says, of the script or of the game. */
	public static function errorText(e:Dynamic):String
		return Std.isOfType(e, IrisError) ? Printer.errorToString(e, false) : (Std.isOfType(e, haxe.Exception) ? (e:haxe.Exception).message : Std.string(e));

	/** Says that a file couldn't be run, with the line of the error: a letter missing somewhere in the file is hard to find without it. */
	public static function tellBrokenFile(file:String, e:Dynamic, line:Int = 0):Void
	{
		if(Std.isOfType(e, IrisError)) line = (e:IrisError).line;
		var pos:HScriptInfos = cast {fileName: file, lineNumber: line, showLine: line > 0};
		Iris.error(errorText(e), pos);
	}

	var varsToBring(default, set):Any = null;
	override function preset() {
		super.preset();

		// Some very commonly used classes
		set('Type', Type);
		#if sys
		set('File', File);
		set('FileSystem', FileSystem);
		#end
		set('FlxG', flixel.FlxG);
		set('FlxMath', flixel.math.FlxMath);
		set('FlxSprite', flixel.FlxSprite);
		set('FlxText', flixel.text.FlxText);
		set('FlxCamera', flixel.FlxCamera);
		set('PsychCamera', backend.PsychCamera);
		set('FlxTimer', flixel.util.FlxTimer);
		set('FlxTween', flixel.tweens.FlxTween);
		set('FlxEase', flixel.tweens.FlxEase);
		set('FlxColor', CustomFlxColor);
		set('Countdown', backend.BaseStage.Countdown);
		set('PlayState', PlayState);
		set('Paths', Paths);
		set('DynamicHitbox', backend.DynamicHitbox); //(DynamicHitbox.useDynamicHitbox(sprite, true): see backend.DynamicHitbox)
		set('Conductor', Conductor);
		set('ClientPrefs', ClientPrefs);
		#if ACHIEVEMENTS_ALLOWED
		set('Achievements', Achievements);
		#end
		set('Character', Character);
		set('Alphabet', Alphabet);
		set('VortexEngine', true);
		set('onlinePlay', backend.NetworkManager.connected);
		set('onlineHost', backend.NetworkManager.connected && backend.NetworkManager.isHost);
		set('Note', objects.Note);
		set('CustomSubstate', CustomSubstate);
		#if (!flash && sys)
		set('FlxRuntimeShader', flixel.addons.display.FlxRuntimeShader);
		set('ErrorHandledRuntimeShader', shaders.ErrorHandledShader.ErrorHandledRuntimeShader);
		#end
		set('ShaderFilter', openfl.filters.ShaderFilter);
		set('StringTools', StringTools);
		#if flxanimate
		set('FlxAnimate', FlxAnimate);
		#end

		// Functions & Variables
		set('setVar', function(name:String, value:Dynamic) {
			MusicBeatState.setVariable(name, value);
			return value;
		});
		set('getVar', function(name:String) {
			return MusicBeatState.getVariable(name);
		});
		set('removeVar', function(name:String)
		{
			return MusicBeatState.removeVariable(name);
		});
		set('debugPrint', function(value:Dynamic, ?color:FlxColor = null) {
			var text:String = Std.string(value); //(nothing at all, `null`, can't be a text)
			if(color == null) color = FlxColor.WHITE;
			// (out of a song, like the scripts of the menus: see psychlua.StateScripts)
			if(PlayState.instance != null && FlxG.state == PlayState.instance) PlayState.instance.addTextToDebug(text, color);
			else StateScripts.print(text, color);
		});
		set('getModSetting', function(saveTag:String, ?modName:String = null) {
			if(modName == null)
			{
				if(this.modFolder == null)
				{
					Iris.error('getModSetting: Argument #2 is null and script is not inside a packed Mod folder!', this.interp.posInfos());
					return null;
				}
				modName = this.modFolder;
			}
			return LuaUtils.getModSetting(saveTag, modName);
		});

		// Keyboard & Gamepads
		set('keyboardJustPressed', function(name:String) return Reflect.getProperty(FlxG.keys.justPressed, name));
		set('keyboardPressed', function(name:String) return Reflect.getProperty(FlxG.keys.pressed, name));
		set('keyboardReleased', function(name:String) return Reflect.getProperty(FlxG.keys.justReleased, name));

		set('anyGamepadJustPressed', function(name:String) return FlxG.gamepads.anyJustPressed(name));
		set('anyGamepadPressed', function(name:String) return FlxG.gamepads.anyPressed(name));
		set('anyGamepadReleased', function(name:String) return FlxG.gamepads.anyJustReleased(name));

		set('gamepadAnalogX', function(id:Int, ?leftStick:Bool = true)
		{
			var controller = FlxG.gamepads.getByID(id);
			if (controller == null) return 0.0;

			return controller.getXAxis(leftStick ? LEFT_ANALOG_STICK : RIGHT_ANALOG_STICK);
		});
		set('gamepadAnalogY', function(id:Int, ?leftStick:Bool = true)
		{
			var controller = FlxG.gamepads.getByID(id);
			if (controller == null) return 0.0;

			return controller.getYAxis(leftStick ? LEFT_ANALOG_STICK : RIGHT_ANALOG_STICK);
		});
		set('gamepadJustPressed', function(id:Int, name:String)
		{
			var controller = FlxG.gamepads.getByID(id);
			if (controller == null) return false;

			return Reflect.getProperty(controller.justPressed, name) == true;
		});
		set('gamepadPressed', function(id:Int, name:String)
		{
			var controller = FlxG.gamepads.getByID(id);
			if (controller == null) return false;

			return Reflect.getProperty(controller.pressed, name) == true;
		});
		set('gamepadReleased', function(id:Int, name:String)
		{
			var controller = FlxG.gamepads.getByID(id);
			if (controller == null) return false;

			return Reflect.getProperty(controller.justReleased, name) == true;
		});

		set('keyJustPressed', function(name:String = '') {
			name = name.toLowerCase();
			switch(name) {
				case 'left': return Controls.instance.NOTE_LEFT_P;
				case 'down': return Controls.instance.NOTE_DOWN_P;
				case 'up': return Controls.instance.NOTE_UP_P;
				case 'right': return Controls.instance.NOTE_RIGHT_P;
				default: return Controls.instance.justPressed(name);
			}
			return false;
		});
		set('keyPressed', function(name:String = '') {
			name = name.toLowerCase();
			switch(name) {
				case 'left': return Controls.instance.NOTE_LEFT;
				case 'down': return Controls.instance.NOTE_DOWN;
				case 'up': return Controls.instance.NOTE_UP;
				case 'right': return Controls.instance.NOTE_RIGHT;
				default: return Controls.instance.pressed(name);
			}
			return false;
		});
		set('keyReleased', function(name:String = '') {
			name = name.toLowerCase();
			switch(name) {
				case 'left': return Controls.instance.NOTE_LEFT_R;
				case 'down': return Controls.instance.NOTE_DOWN_R;
				case 'up': return Controls.instance.NOTE_UP_R;
				case 'right': return Controls.instance.NOTE_RIGHT_R;
				default: return Controls.instance.justReleased(name);
			}
			return false;
		});

		// For adding your own callbacks
		// not very tested but should work
		#if LUA_ALLOWED
		set('createGlobalCallback', function(name:String, func:Dynamic)
		{
			if(PlayState.instance != null && PlayState.instance.luaArray != null) for (script in PlayState.instance.luaArray)
				if(script != null && script.lua != null && !script.closed)
					Lua_helper.add_callback(script.lua, name, func);

			FunkinLua.customFunctions.set(name, func);
		});

		// this one was tested
		set('createCallback', function(name:String, func:Dynamic, ?funk:FunkinLua = null)
		{
			if(funk == null) funk = parentLua;
			
			if(funk != null) funk.addLocalCallback(name, func);
			else Iris.error('createCallback ($name): 3rd argument is null', this.interp.posInfos());
		});
		#end

		set('addHaxeLibrary', function(libName:String, ?libPackage:String = '') {
			try {
				var str:String = '';
				if(libPackage.length > 0)
					str = libPackage + '.';

				// (by the names of older versions too: addHaxeLibrary('FlxSound', 'flixel.system'), addHaxeLibrary('ClientPrefs'))
				var found:Dynamic = LegacyCompat.resolveClass(str + libName);
				if(found == null && libPackage.length > 0) found = LegacyCompat.resolveClass(libName);
				set(libName, found);
			}
			catch (e:IrisError) {
				Iris.error(Printer.errorToString(e, false), this.interp.posInfos());
			}
		});
		#if LUA_ALLOWED
		set('parentLua', parentLua);
		#else
		set('parentLua', null);
		#end
		set('this', this);
		set('game', FlxG.state);
		set('controls', Controls.instance);

		set('buildTarget', LuaUtils.getBuildTarget());
		set('customSubstate', CustomSubstate.instance);
		set('customSubstateName', CustomSubstate.name);

		set('Function_Stop', LuaUtils.Function_Stop);
		set('Function_Continue', LuaUtils.Function_Continue);
		set('Function_StopLua', LuaUtils.Function_StopLua); //doesnt do much cuz HScript has a lower priority than Lua
		set('Function_StopHScript', LuaUtils.Function_StopHScript);
		set('Function_StopAll', LuaUtils.Function_StopAll);
	}

	#if LUA_ALLOWED
	static function runCode(funk:FunkinLua, code:String, varsToBring:Any, funcToRun:String, funcArgs:Array<Dynamic>):Dynamic
	{
		initHaxeModuleCode(funk, code, varsToBring);
		if (funk.hscript == null) return null;

		final retVal:IrisCall = funk.hscript.call(funcToRun, funcArgs);
		final value:Dynamic = (retVal != null) ? retVal.returnValue : funk.hscript.returnValue;
		return LuaUtils.isLuaReadable(value) ? value : null;
	}

	public static function implement(funk:FunkinLua) {
		funk.addLocalCallback("runHaxeCode", function(codeToRun:String, ?varsToBring:Any = null, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null):Dynamic {
			// (code that calls something of the same script that runs code too: what the first one was given is still its own after)
			var outer:HScript = (funk.hscript != null && funk.hscript.custom != null && funk.hscript.custom.running > 0) ? funk.hscript : null;
			if (outer != null)
			{
				var given:Any = outer.varsToBring;
				var value:Dynamic = runCode(funk, codeToRun, varsToBring, funcToRun, funcArgs);
				if (funk.hscript == outer) outer.varsToBring = given;
				return value;
			}
			return runCode(funk, codeToRun, varsToBring, funcToRun, funcArgs);
		});

		funk.addLocalCallback("runHaxeFunction", function(funcToRun:String, ?funcArgs:Array<Dynamic> = null) {
			if (funk.hscript != null)
			{
				final retVal:IrisCall = funk.hscript.call(funcToRun, funcArgs);
				if (retVal != null)
				{
					return (LuaUtils.isLuaReadable(retVal.returnValue)) ? retVal.returnValue : null;
				}
			}
			else
			{
				var pos:HScriptInfos = cast {fileName: funk.scriptName, showLine: false};
				if (funk.lastCalledFunction != '') pos.funcName = funk.lastCalledFunction;
				Iris.error("runHaxeFunction: HScript has not been initialized yet! Use \"runHaxeCode\" to initialize it", pos);
			}
			return null;
		});
		// This function is unnecessary because import already exists in HScript as a native feature
		funk.addLocalCallback("addHaxeLibrary", function(libName:String, ?libPackage:String = '') {
			var str:String = '';
			if (libPackage.length > 0)
				str = libPackage + '.';
			else if (libName == null)
				libName = '';

			// (by the names of older versions too: addHaxeLibrary('FlxSound', 'flixel.system'), addHaxeLibrary('ClientPrefs'))
			var c:Dynamic = LegacyCompat.resolveClass(str + libName);
			if (c == null)
				c = Type.resolveEnum(str + libName);
			if (c == null && libPackage.length > 0)
				c = LegacyCompat.resolveClass(libName);

			if (funk.hscript == null)
				initHaxeModule(funk);

			var pos:HScriptInfos = cast funk.hscript.interp.posInfos();
			pos.showLine = false;
			if (funk.lastCalledFunction != '')
				 pos.funcName = funk.lastCalledFunction;

			try {
				if (c != null)
					funk.hscript.set(libName, c);
			}
			catch (e:IrisError) {
				Iris.error(Printer.errorToString(e, false), pos);
			}
			FunkinLua.lastCalledScript = funk;
			if (FunkinLua.getBool('luaDebugMode') && FunkinLua.getBool('luaDeprecatedWarnings'))
				Iris.warn("addHaxeLibrary is deprecated! Import classes through \"import\" in HScript!", pos);
		});
	}
	#end

	override function call(funcToRun:String, ?args:Array<Dynamic>):IrisCall {
		if (funcToRun == null || interp == null) return null;

		// (kept apart: a script that closes itself has no `interp` anymore when the function it did it on fails)
		final interp:CustomInterp = custom;
		final origin:String = this.origin;
		#if LUA_ALLOWED final parentLua:FunkinLua = this.parentLua; #end
		if (!exists(funcToRun)) {
			Iris.error('No function named: $funcToRun', interp.posInfos());
			return null;
		}
		#if mobile
		if (failingFunctions != null && failingFunctions.get(funcToRun) == FAIL_LIMIT) return null;
		#end

		try {
			var func:Dynamic = interp.variables.get(funcToRun); // function signature
			final began:Float = backend.FrameProfile.enabled ? haxe.Timer.stamp() : 0;
			final ret = interp.run(func, args ?? []);
			if (backend.FrameProfile.enabled) backend.FrameProfile.since('      ' + origin + ': ' + funcToRun, began); //(which script costs)
			#if mobile
			if (failingFunctions != null && failingFunctions.exists(funcToRun)) failingFunctions.remove(funcToRun); //(only the ones that fail every time in a row)
			#end
			return {funName: funcToRun, signature: func, returnValue: ret};
		}
		catch(e:Dynamic) {
			var pos:HScriptInfos = cast interp.posInfos();
			pos.funcName = funcToRun;
			#if LUA_ALLOWED
			if (parentLua != null)
			{
				pos.isLua = true;
				if (parentLua.lastCalledFunction != '') pos.funcName = parentLua.lastCalledFunction;
			}
			#end
			Iris.error(errorText(e), pos);
		}
		backend.FrameProfile.count('hscript error in ' + funcToRun + ' (' + origin + ')');
		#if mobile
		countFailure(funcToRun);
		#end
		return null;
	}

	#if mobile
	/*
	 * On phones an error is slow (unwinding it takes a lot longer than on computers), and a function of a script that fails every frame
	 * takes the game down to a few frames per second. One that failed this many times in a row stops being called for the rest of the
	 * song, and that's said in the log. Computers keep calling it, like Psych does. (The same as the Lua scripts, in FunkinLua.)
	 */
	static inline final FAIL_LIMIT:Int = 30;
	var failingFunctions:Map<String, Int> = null;

	function countFailure(func:String):Void
	{
		if (failingFunctions == null) failingFunctions = [];
		var times:Int = (failingFunctions.exists(func) ? failingFunctions.get(func) : 0) + 1;
		failingFunctions.set(func, times);
		if (times == FAIL_LIMIT)
			Iris.warn('$origin: $func() failed every time it was called, it was stopped for the rest of the song (on phones each error is slow)', custom.posInfos());
	}
	#end

	override public function destroy()
	{
		if(interp != null && Std.isOfType(interp, CustomInterp))
		{
			var custom:CustomInterp = cast interp;
			custom.disposeCallbacks();
		}

		origin = null;

		#if LUA_ALLOWED
		parentLua = null;
		#end

		super.destroy();
	}

	function set_varsToBring(values:Any) {
		if (varsToBring != null)
			for (key in Reflect.fields(varsToBring))
				if (exists(key.trim()))
					interp.variables.remove(key.trim());

		if (values != null)
		{
			for (key in Reflect.fields(values))
			{
				key = key.trim();
				set(key, Reflect.field(values, key));
			}
		}

		return varsToBring = values;
	}
}

class CustomFlxColor {
	public static var TRANSPARENT(default, null):Int = FlxColor.TRANSPARENT;
	public static var BLACK(default, null):Int = FlxColor.BLACK;
	public static var WHITE(default, null):Int = FlxColor.WHITE;
	public static var GRAY(default, null):Int = FlxColor.GRAY;

	public static var GREEN(default, null):Int = FlxColor.GREEN;
	public static var LIME(default, null):Int = FlxColor.LIME;
	public static var YELLOW(default, null):Int = FlxColor.YELLOW;
	public static var ORANGE(default, null):Int = FlxColor.ORANGE;
	public static var RED(default, null):Int = FlxColor.RED;
	public static var PURPLE(default, null):Int = FlxColor.PURPLE;
	public static var BLUE(default, null):Int = FlxColor.BLUE;
	public static var BROWN(default, null):Int = FlxColor.BROWN;
	public static var PINK(default, null):Int = FlxColor.PINK;
	public static var MAGENTA(default, null):Int = FlxColor.MAGENTA;
	public static var CYAN(default, null):Int = FlxColor.CYAN;

	public static function fromInt(Value:Int):Int 
		return cast FlxColor.fromInt(Value);

	public static function fromRGB(Red:Int, Green:Int, Blue:Int, Alpha:Int = 255):Int
		return cast FlxColor.fromRGB(Red, Green, Blue, Alpha);

	public static function fromRGBFloat(Red:Float, Green:Float, Blue:Float, Alpha:Float = 1):Int
		return cast FlxColor.fromRGBFloat(Red, Green, Blue, Alpha);

	public static inline function fromCMYK(Cyan:Float, Magenta:Float, Yellow:Float, Black:Float, Alpha:Float = 1):Int
		return cast FlxColor.fromCMYK(Cyan, Magenta, Yellow, Black, Alpha);

	public static function fromHSB(Hue:Float, Sat:Float, Brt:Float, Alpha:Float = 1):Int
		return cast FlxColor.fromHSB(Hue, Sat, Brt, Alpha);

	public static function fromHSL(Hue:Float, Sat:Float, Light:Float, Alpha:Float = 1):Int
		return cast FlxColor.fromHSL(Hue, Sat, Light, Alpha);

	public static function fromString(str:String):Int
	{
		// "0xAARRGGBB", "#RRGGBB" and the like are read here: flixel's own gives 0x7FFFFFFF for anything with an alpha of 80 or more,
		// as the number doesn't fit what it reads it with (the lights of V-Slice's stages came out white)
		if(str != null)
		{
			var text:String = StringTools.trim(str);
			var digits:String = null;
			if(text.startsWith('0x') || text.startsWith('0X')) digits = text.substr(2);
			else if(text.startsWith('#')) digits = text.substr(1);

			if(digits != null && (digits.length == 6 || digits.length == 8))
			{
				var value:Int = 0;
				var valid:Bool = true;
				for (i in 0...digits.length)
				{
					var digit:Int = '0123456789ABCDEF'.indexOf(digits.charAt(i).toUpperCase());
					if(digit < 0)
					{
						valid = false;
						break;
					}
					value = (value << 4) | digit;
				}
				if(valid) return (digits.length == 6) ? (value | 0xFF000000) : value;
			}
		}
		return cast FlxColor.fromString(str);
	}

	// A color between two others: 0 is the first one, 1 the second
	public static function interpolate(Color1:Int, Color2:Int, Factor:Float = 0.5):Int
		return cast FlxColor.interpolate(Color1, Color2, Factor);

	public static function gradient(Color1:Int, Color2:Int, Steps:Int, ?Ease:Float->Float):Array<Int>
		return cast FlxColor.gradient(Color1, Color2, Steps, Ease);

	public static function multiply(lhs:Int, rhs:Int):Int
		return cast FlxColor.multiply(lhs, rhs);

	public static function add(lhs:Int, rhs:Int):Int
		return cast FlxColor.add(lhs, rhs);

	public static function subtract(lhs:Int, rhs:Int):Int
		return cast FlxColor.subtract(lhs, rhs);
}

class CustomInterp extends hxc.FlowInterp
{
	public var disposed:Bool = false;

	var signalListeners:Array<{signal:IFlxSignal<Dynamic>, listener:Dynamic, cleanup:Dynamic}> = [];

	function forgetListeners(signal:IFlxSignal<Dynamic>, ?listener:Dynamic):Void
	{
		var i = signalListeners.length;
		while(i > 0)
		{
			var entry = signalListeners[--i];
			if(entry.signal != signal || (listener != null && !Reflect.compareMethods(entry.listener, listener))) continue;
			if(listener != null && entry.cleanup != null) signal.remove(entry.cleanup);
			signalListeners.splice(i, 1);
		}
	}

	public function disposeCallbacks():Void
	{
		if(disposed) return;

		disposed = true;

		var listeners = signalListeners;
		signalListeners = [];

		for(entry in listeners)
		{
			try
			{
				entry.signal.remove(entry.listener);
				if(entry.cleanup != null) entry.signal.remove(entry.cleanup);
			}
			catch(e:Dynamic)
			{
				trace('Could not remove script signal: $e');
			}
		}
	}

	override public function getOrImportClass(name:String):Dynamic
	{
		var value = super.getOrImportClass(name);
		// Flixel abstracts such as FlxAxes (and OpenFL's BlendMode) have no runtime class. The engine
		// already generates their script equivalents for the HXC interpreter.
		if(value == null && (name.startsWith('flixel.') || name.startsWith('openfl.')))
		{
			var type = @:privateAccess hxc.HxcRuntime.builtType(name);
			if(type != hxc.ScriptStandIns.TypeOnly) value = type;
		}
		return value;
	}

	public var parentInstance(default, set):Dynamic = [];
	private var _instanceFields:Map<String, Bool>;
	// (the same for every script: a list of hundreds of names was gone through for each thing of the game a script names, on every frame)
	static var fieldsOf:Map<String, Map<String, Bool>> = [];
	function set_parentInstance(inst:Dynamic):Dynamic
	{
		parentInstance = inst;
		if(parentInstance == null)
		{
			_instanceFields = new Map<String, Bool>();
			return inst;
		}
		var type:Class<Dynamic> = Type.getClass(inst);
		var name:String = Type.getClassName(type);
		_instanceFields = fieldsOf.get(name);
		if(_instanceFields == null)
		{
			_instanceFields = [for (field in Type.getInstanceFields(type)) field => true];
			fieldsOf.set(name, _instanceFields);
		}
		return inst;
	}

	public function new()
	{
		super();
	}

	/**
	 * The variables made at the top of the file, by their names: only the functions of the script know them once it was run (for
	 * backend.MenuLayout, which places what they have).
	 */
	public var topLocals(default, null):Map<String, {r:Dynamic}> = [];
	var executing:Bool = false;

	/** How many of the script's functions are running, one inside of the other. 0: the game is on its own. */
	public var running(default, null):Int = 0;

	override public function execute(e:Expr):Dynamic
	{
		// (code run by something the code of the same script called, `runHaxeCode` in a Lua function: the library starts the variables
		// over, and the first one lost the ones it had)
		var oldLocals = locals;
		var oldDepth:Int = depth;
		var oldDeclared = declared;
		var oldLength:Int = declared.length;
		var oldExecuting:Bool = executing;
		var nested:Bool = running > 0;

		executing = true;
		running++;
		var failed:Bool = false;
		var problem:Dynamic = null;
		var result:Dynamic = null;
		try result = super.execute(e)
		catch(error:Dynamic)
		{
			failed = true;
			problem = error;
		}
		running--;
		executing = oldExecuting;
		if(nested)
		{
			locals = oldLocals;
			depth = oldDepth;
			declared = oldDeclared;
			while(declared.length > oldLength) declared.pop();
		}
		if(failed)
		{
			flow = 0;
			throw problem;
		}
		return result;
	}

	/**
	 * Runs a function of the script. If an error comes out of it, the script's variables are left the way they were before.
	 */
	public function run(f:Dynamic, args:Array<Dynamic>):Dynamic
	{
		var oldLocals = locals;
		var oldDepth:Int = depth;
		var oldDeclared = declared;
		var oldLength:Int = declared.length;
		running++;
		try
		{
			var result:Dynamic = Reflect.callMethod(null, f, args);
			running--;
			return result;
		}
		catch(error:Dynamic)
		{
			running--;
			flow = 0;
			declared = oldDeclared;
			while(declared.length > oldLength) declared.pop();
			locals = oldLocals;
			depth = oldDepth;
			throw error;
		}
	}

	override function restore(old:Int):Void
	{
		// (the last time it goes back to nothing while the file runs is the end of the file)
		if(executing && old == 0)
			topLocals = [for (made in declared) if(locals.get(made.n) != null) made.n => cast locals.get(made.n)];
		super.restore(old);
	}

	/**
	 * A function a script makes and gives to the game (`animation.finishCallback = function(name) {...}`, a tween's or a timer's end)
	 * is called by the game later, outside of the script: an error in it went up to the game and closed it. It's told like the
	 * script's other errors instead, and the script goes on.
	 */
	override public function expr(e:Expr):Dynamic
	{
		switch(Tools.expr(e))
		{
			case EFunction(params, body, name, ret):
				// (`function move(x, speed = 2)`: the library read the value and never gave it)
				var full:Expr = @:privateAccess hxc.HxcInterp.withDefaults(params, body, defaults);
				var made:Dynamic = super.expr((full == body) ? e : @:privateAccess hxc.HxcInterp.makeExpr(EFunction(params, full, name, ret), e));
				if(name == null) return guarded(made);

				// (one with a name can be given to the game too: `{onComplete: done}`)
				var safe:Dynamic = guardedByName(made);
				var local = locals.get(name);
				if(local != null && local.r == made) local.r = safe;
				else if(variables.get(name) == made) variables.set(name, safe);
				return safe;

			// `thing?.doIt()` with nothing on the thing: the library went on and tried to call it
			case ECall(target, params):
				switch(Tools.expr(target))
				{
					case EField(object, field, true):
						#if hscriptPos curExpr = e; #end
						var owner:Dynamic = expr(object);
						if(owner == null) return null;
						return fcall(owner, field, [for (param in params) expr(param)]);
					default:
				}

			// `import a.Thing; import b.Thing as Other;`: the library left `Other` out, for having a "Thing" already
			case EImport(path, as):
				var name:String = Tools.last(path.split('.'));
				if(imports.exists(name) && (as != null ? !imports.exists(as) : aliased.exists(name)) && !Iris.blocklistImports.contains(path))
				{
					var type:Dynamic = getOrImportClass(path);
					if(type == null) return warn(ECustom('Import of class $path could not be added'));
					imports.set((as != null) ? as : name, type);
					if(as == null) aliased.remove(name);
					return null;
				}
				else if(as != null && !imports.exists(name)) aliased.set(name, true);

			default:
		}
		return super.expr(e);
	}

	// The functions with values of their own for what they aren't given, and the classes that were only asked for by another name
	var defaults:haxe.ds.ObjectMap<Dynamic, Expr> = new haxe.ds.ObjectMap();
	var aliased:Map<String, Bool> = [];

	function guardedByName(f:Dynamic):Dynamic
	{
		var me = this;
		return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
			if(me.running > 0) return Reflect.callMethod(null, f, args); //(called by the script: whoever called it is told)
			if(me.disposed) return null;
			try return me.run(f, args)
			catch(error:Dynamic) Iris.error(HScript.errorText(error), me.posInfos());
			return null;
		});
	}

	function guarded(f:Dynamic):Dynamic
	{
		var me = this;
		return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
			if(me.disposed) return null;
			try return me.run(f, args)
			catch(error:Dynamic)
			{
				if(me.inTry) throw error; //(called in a "try" of the script's own: the script catches it)
				Iris.error(HScript.errorText(error), me.posInfos());
			}
			return null;
		});
	}

	override function get(o:Dynamic, f:String):Dynamic {
		if(o == MusicBeatState && (f == 'skipNextTransIn' || f == 'skipNextTransOut')) o = FlxTransitionableState;
		if(backend.TouchControls.watchingKeys && o != null && Std.isOfType(o, flixel.input.FlxBaseKeyList)) backend.TouchControls.askedKey(f);
		return super.get(o, f);
	}

	override function set(o:Dynamic, f:String, v:Dynamic):Dynamic {
		if(o == MusicBeatState && (f == 'skipNextTransIn' || f == 'skipNextTransOut')) o = FlxTransitionableState;
		return super.set(o, f, v);
	}

	override function fcall(o:Dynamic, funcToRun:String, args:Array<Dynamic>):Dynamic {
		if(backend.TouchControls.watchingKeys && o != null && args != null && args.length > 0 && Std.isOfType(o, flixel.input.keyboard.FlxKeyboard) && Std.isOfType(args[0], Array))
			for (key in (args[0]:Array<Dynamic>)) backend.TouchControls.askedKey(key);
		// FlxTween.tween(...) of something without that property, or that's gone, closed the game when the tween began
		if(o == FlxTween && args != null && args.length > 1 && (funcToRun == 'tween' || (funcToRun == 'color' && args.length > 3)))
		{
			var pos = posInfos();
			var given:Dynamic = args[(funcToRun == 'color') ? 1 : 2];
			var duration:Float = (given != null) ? given : 1.0;
			if(funcToRun == 'color') return LuaTween.color(args[0], duration, args[2], args[3], args[4]);
			return LuaTween.tween(null, args[0], args[1], duration, args[3], function(message:String) Iris.error(message, pos));
		}

		var f = get(o, funcToRun);

		// (what the object has comes before what "using" adds to it, like on Haxe: with `using Lambda;`, a map's `exists(key)` looked for
		// the key with Lambda's, which takes a function)
		if(usings.length > 0 && !Reflect.isFunction(f))
		{
			var called:Bool = false;
			for (_using in usings) {
				var v = _using.call(o, funcToRun, args);
				if (v != null)
					return v;
				if(f == null && answered(_using.name, o, funcToRun)) called = true;
			}
			if(called) return null; //(`list.find(...)` that found nothing)
		}

		if (f == null) {
			Iris.error('Tried to call null function $funcToRun', posInfos());
			return null;
		}

		// Track Flixel signal listeners registered by this script.
		if((funcToRun == 'removeAll' || funcToRun == 'destroy') && Std.isOfType(o, IFlxSignal))
		{
			var result = Reflect.callMethod(o, f, args);
			forgetListeners(cast o);
			return result;
		}
		if((funcToRun == 'add' ||
			funcToRun == 'addOnce' ||
			funcToRun == 'remove') &&
			Std.isOfType(o, IFlxSignal) &&
			args != null &&
			args.length > 0 &&
			Reflect.isFunction(args[0]))
		{
			var signal:IFlxSignal<Dynamic> = cast o;
			var listener:Dynamic = args[0];

			if(funcToRun == 'remove')
			{
				var result:Dynamic = Reflect.callMethod(o, f, args);

				forgetListeners(signal, listener);
				return result;
			}

			if(disposed) return null;

			var alreadyRegistered:Bool = signal.has(listener);

			var result:Dynamic = Reflect.callMethod(o, f, args);

			if(!alreadyRegistered)
			{
				var entry = {signal: signal, listener: listener, cleanup: (null:Dynamic)};
				signalListeners.push(entry);
				if(funcToRun == 'addOnce')
				{
					// Keep the original function registered so has/remove also work
					// outside this interpreter. Flixel removes both after dispatch.
					entry.cleanup = Reflect.makeVarArgs(function(_):Dynamic {
						signalListeners.remove(entry);
						return null;
					});
					signal.addOnce(entry.cleanup);
				}
			}

			return result;
		}

		return Reflect.callMethod(o, f, args);
	}

	// If a "using" has that function, so what it gave back (nothing) is the answer
	static function answered(name:String, o:Dynamic, field:String):Bool
	{
		if(name == 'Lambda') return Reflect.hasField(Lambda, field) && Tools.isIterable(o);
		var type:Class<Dynamic> = Type.resolveClass(name);
		if(type == null || name == 'StringTools' || Reflect.hasField(type, '__irisUsing_' + name.replace('.', '_'))) return false;
		return Reflect.isFunction(Reflect.field(type, field));
	}

	override function resolve(id: String): Dynamic {
		// (a name that was a variable of a block or a loop before is still there with nothing: it's not a variable anymore)
		var local = locals.get(id);
		if (local != null) return local.r;

		if (variables.exists(id)) {
			var v = variables.get(id);
			return v;
		}

		if (imports.exists(id)) {
			var v = imports.get(id);
			return v;
		}

		if(parentInstance != null && _instanceFields.exists(id)) {
			var v = Reflect.getProperty(parentInstance, id);
			return v;
		}

		error(EUnknownVariable(id));

		return null;
	}
}
#else
class HScript
{
	#if LUA_ALLOWED
	public static function implement(funk:FunkinLua) {
		funk.addLocalCallback("runHaxeCode", function(codeToRun:String, ?varsToBring:Any = null, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null):Dynamic {
			PlayState.instance.addTextToDebug('HScript is not supported on this platform!', FlxColor.RED);
			return null;
		});
		funk.addLocalCallback("runHaxeFunction", function(funcToRun:String, ?funcArgs:Array<Dynamic> = null) {
			PlayState.instance.addTextToDebug('HScript is not supported on this platform!', FlxColor.RED);
			return null;
		});
		funk.addLocalCallback("addHaxeLibrary", function(libName:String, ?libPackage:String = '') {
			PlayState.instance.addTextToDebug('HScript is not supported on this platform!', FlxColor.RED);
			return null;
		});
	}
	#end
}
#end
