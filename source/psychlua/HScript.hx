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

import haxe.ValueException;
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
		var customInterp:CustomInterp = new CustomInterp();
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
			} catch(e:IrisError) {
				returnValue = null;
				this.destroy();
				throw e;
			}
		}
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
		set('debugPrint', function(text:String, ?color:FlxColor = null) {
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
		set('anyGamepadPressed', function(name:String) FlxG.gamepads.anyPressed(name));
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
			for (script in PlayState.instance.luaArray)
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
	public static function implement(funk:FunkinLua) {
		funk.addLocalCallback("runHaxeCode", function(codeToRun:String, ?varsToBring:Any = null, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null):Dynamic {
			initHaxeModuleCode(funk, codeToRun, varsToBring);
			if (funk.hscript != null)
			{
				final retVal:IrisCall = funk.hscript.call(funcToRun, funcArgs);
				if (retVal != null)
				{
					return (LuaUtils.isLuaReadable(retVal.returnValue)) ? retVal.returnValue : null;
				}
				else if (funk.hscript.returnValue != null)
				{
					return LuaUtils.isLuaReadable(funk.hscript.returnValue) ? funk.hscript.returnValue : null;
				}
			}
			return null;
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

		if (!exists(funcToRun)) {
			Iris.error('No function named: $funcToRun', this.interp.posInfos());
			return null;
		}
		#if mobile
		if (failingFunctions != null && failingFunctions.get(funcToRun) == FAIL_LIMIT) return null;
		#end

		try {
			var func:Dynamic = interp.variables.get(funcToRun); // function signature
			final began:Float = backend.FrameProfile.enabled ? haxe.Timer.stamp() : 0;
			final ret = Reflect.callMethod(null, func, args ?? []);
			if (backend.FrameProfile.enabled) backend.FrameProfile.since('      ' + origin + ': ' + funcToRun, began); //(which script costs)
			#if mobile
			if (failingFunctions != null && failingFunctions.exists(funcToRun)) failingFunctions.remove(funcToRun); //(only the ones that fail every time in a row)
			#end
			return {funName: funcToRun, signature: func, returnValue: ret};
		}
		catch(e:IrisError) {
			var pos:HScriptInfos = cast this.interp.posInfos();
			pos.funcName = funcToRun;
			#if LUA_ALLOWED
			if (parentLua != null)
			{
				pos.isLua = true;
				if (parentLua.lastCalledFunction != '') pos.funcName = parentLua.lastCalledFunction;
			}
			#end
			Iris.error(Printer.errorToString(e, false), pos);
		}
		catch (e:ValueException) {
			var pos:HScriptInfos = cast this.interp.posInfos();
			pos.funcName = funcToRun;
			#if LUA_ALLOWED
			if (parentLua != null)
			{
				pos.isLua = true;
				if (parentLua.lastCalledFunction != '') pos.funcName = parentLua.lastCalledFunction;
			}
			#end
			Iris.error('$e', pos);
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
			Iris.warn('$origin: $func() failed every time it was called, it was stopped for the rest of the song (on phones each error is slow)', this.interp.posInfos());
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
		// Flixel abstracts such as FlxAxes have no runtime class. The engine
		// already generates their script equivalents for the HXC interpreter.
		if(value == null && name.startsWith('flixel.'))
		{
			var type = @:privateAccess hxc.HxcRuntime.builtType(name);
			if(type != hxc.ScriptStandIns.TypeOnly) value = type;
		}
		return value;
	}

	public var parentInstance(default, set):Dynamic = [];
	private var _instanceFields:Array<String>;
	function set_parentInstance(inst:Dynamic):Dynamic
	{
		parentInstance = inst;
		if(parentInstance == null)
		{
			_instanceFields = [];
			return inst;
		}
		_instanceFields = Type.getInstanceFields(Type.getClass(inst));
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

	override public function execute(e:crowplexus.hscript.Expr):Dynamic
	{
		executing = true;
		try
		{
			var result:Dynamic = super.execute(e);
			executing = false;
			return result;
		}
		catch(error:Dynamic)
		{
			executing = false;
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
	 * A function a script makes without a name and gives to the game (`animation.finishCallback = function(name) {...}`, a tween's
	 * or a timer's end) is called by the game later, outside of the script: an error in it went up to the game and closed it. It's
	 * told like the script's other errors instead, and the script goes on.
	 */
	override public function expr(e:crowplexus.hscript.Expr):Dynamic
	{
		var result:Dynamic = super.expr(e);
		switch(e.e)
		{
			case EFunction(_, _, name, _) if(name == null && result != null && Reflect.isFunction(result)):
				return guarded(result);
			default:
		}
		return result;
	}

	function guarded(f:Dynamic):Dynamic
	{
		var me = this;
		return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
			if(me.disposed) return null;
			var oldLocals = me.locals;
			var oldDepth:Int = me.depth;
			var oldDeclared:Int = me.declared.length;
			try
			{
				return Reflect.callMethod(null, f, args);
			}
			catch(error:Dynamic)
			{
				if(me.inTry) throw error; //(called in a "try" of the script's own: the script catches it)
				// (put back as it was before the call: the function's own variables are left there when it fails)
				while(me.declared.length > oldDeclared) me.declared.pop();
				me.locals = oldLocals;
				me.depth = oldDepth;
				var message:String = Std.isOfType(error, IrisError) ? Printer.errorToString(error, false) : Std.string(error);
				Iris.error(message, posInfos());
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
		for (_using in usings) {
			var v = _using.call(o, funcToRun, args);
			if (v != null)
				return v;
		}

		var f = get(o, funcToRun);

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

	override function resolve(id: String): Dynamic {
		if (locals.exists(id)) {
			var l = locals.get(id);
			return l.r;
		}

		if (variables.exists(id)) {
			var v = variables.get(id);
			return v;
		}

		if (imports.exists(id)) {
			var v = imports.get(id);
			return v;
		}

		if(parentInstance != null && _instanceFields.contains(id)) {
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
