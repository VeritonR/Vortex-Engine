package hxc;

#if HSCRIPT_ALLOWED
import funkin.play.notes.Strumline;
import crowplexus.hscript.Expr;
import crowplexus.hscript.Interp;
import crowplexus.hscript.Tools;
import hxc.HxcInstance.HxcSuper;
import hxc.HxcRuntime;

/**
 * Runs the code of a script class, each object made out of one has its own.
 *
 * What changes from regular HScript is where the names come from: the object's variables and functions,
 * then what the class it extends has, then the class' static ones (see `HxcScope`). `this` and `super` exist as well.
 */
class HxcInterp extends FlowInterp
{
	/**
	 * An error the game threw while a script was running ("Null Object Reference"...), with the line of the script it happened on:
	 * those don't say where they come from. The script's own errors already have it.
	 */
	public function withLine(error:Dynamic):Dynamic
	{
		if(Std.isOfType(error, crowplexus.hscript.Expr.Error) || curExpr == null) return error;
		// (and where in the engine it came from, the first few places of it that aren't the script interpreter: the ones of where it was
		// thrown, which the interpreter loses when it throws it on to the function that called, see `noteOrigin()`)
		var places:Array<String> = (sameOrigin(error) && originPlaces != null) ? originPlaces : enginePlaces();
		return Std.string(error) + ' (line ' + curExpr.line + ')' + ((places.length > 0) ? ' at ' + places.join(' < ') : '');
	}

	// The error last seen coming from the game, the frame it was seen on, and where in the game it happened
	static var originError:Dynamic = null;
	static var originFrame:Int = -1;
	static var originPlaces:Array<String> = null;

	// (errors like "Null Object Reference" are only their text, so it's the same one if it's the same text on the same frame: an error
	// goes through the functions of the script that called each other all at once)
	static inline function sameOrigin(error:Dynamic):Bool
		return error == originError && originFrame == FlxG.game.ticks;

	// Called where an error is caught: the first time one is seen, the places of the game it was thrown from are kept
	static function noteOrigin(error:Dynamic):Void
	{
		if(sameOrigin(error) || Std.isOfType(error, crowplexus.hscript.Expr.Error)) return;
		originError = error;
		originFrame = FlxG.game.ticks;
		originPlaces = enginePlaces();
	}

	static function enginePlaces():Array<String>
	{
		var places:Array<String> = [];
		for (item in haxe.CallStack.exceptionStack())
		{
			switch(item)
			{
				case FilePos(_, file, line, _):
					if(file.indexOf('hscript') < 0 && file.indexOf('hxc/') < 0 && file.indexOf('Reflect') < 0) places.push(file.split('/').pop() + ':' + line);
				default:
			}
			if(places.length >= 3) break;
		}
		return places;
	}

	public var cls(default, null):HxcClass;
	public var instance(default, null):HxcInstance;

	/**
	 * The script put receptors of its own on the screen (V-Slice's `StrumlineNote`, small ones for more characters...): it works out
	 * where they go from where the song's are, so with Middlescroll those are for it where V-Slice has them. The side that isn't played
	 * is split in two by that option, and the script's receptors ended up spread out over each other.
	 */
	public var ownReceptors:Bool = false;

	/**
	 * Class of the object's chain that has the function being run, `super` is relative to it.
	 */
	public var level:Int = 0;

	/**
	 * Where the names that aren't local variables come from.
	 */
	public var scope(default, null):HxcScope;

	public function new(cls:HxcClass, instance:HxcInstance)
	{
		super();
		this.cls = cls;
		this.instance = instance;

		scope = new HxcScope(this);
		imports = cls.module.imports;

		// `for (i in a...b)` takes what V-Slice's takes: a value that isn't there counts as 0 and decimals are cut, where the library
		// stops the script ("null should be Int")
		var me:HxcInterp = this;
		binops.set('...', function(e1, e2) return new HxcRange(rangeBound(me.expr(e1)), rangeBound(me.expr(e2))));

		// only set by execute(), which is never used here
		depth = 0;
		inTry = false;

		// (the ones of the files of the classes it extends as well: their code runs here too)
		for (curClass in cls.getChain())
		{
			for (name in curClass.module.usings)
			{
				try
				{
					useUsing(name);
				}
				catch(e:Dynamic) {}
			}
		}
	}

	static function rangeBound(value:Dynamic):Int
	{
		if(value == null) return 0;
		if(Std.isOfType(value, Int)) return value;
		if(Std.isOfType(value, Float)) return Std.int(value);
		var parsed:Null<Int> = Std.parseInt(Std.string(value));
		return (parsed != null) ? parsed : 0;
	}

	// What's imported by the file of the class whose code is being run. A script class can extend one of another file,
	// the functions it gets from that one use what their own file imports and declares
	function getImports():Map<String, Dynamic>
	{
		return (instance != null && level > 0) ? instance.getClassAt(level).module.imports : imports;
	}

	/**
	 * Runs an expression of the class outside of any function, like a variable's starting value.
	 */
	public function evaluate(e:Expr):Dynamic
	{
		var oldLocals = locals;
		var oldDepth:Int = depth;
		var oldDeclared = declared;

		locals = new Map();
		declared = [];
		depth = 1; //functions declared in there aren't global ones

		var value:Dynamic = null;
		try
		{
			value = expr(e);
		}
		catch(error:Dynamic)
		{
			noteOrigin(error);
			locals = oldLocals;
			depth = oldDepth;
			declared = oldDeclared;
			throw error;
		}

		locals = oldLocals;
		depth = oldDepth;
		declared = oldDeclared;
		return value;
	}

	/**
	 * Makes a callable function out of one of the class.
	 *
	 * @param level 	Position on the object's chain of the class that has it.
	 */
	public function makeFunction(func:FunctionDecl, level:Int, name:String):Dynamic
	{
		var body:Expr = (func.expr != null) ? func.expr : makeExpr(EBlock([]), null);
		// (a class's function called with fewer values than it takes gets null for the rest, or their default, like V-Slice's scripts:
		// Twinsomnia's characters declare `playAnimation(name, restart, ignoreOther)` and call `playAnimation(name)`)
		for (arg in func.args) arg.opt = true;
		var oldLocals = locals;
		locals = new Map(); //class functions don't capture anything
		var raw:Dynamic = withRest(func.args, super.expr(makeExpr(EFunction(func.args, withDefaults(func.args, body), null, func.ret), body)));
		locals = oldLocals;

		var me = this;

		// (a constructor that fails means there's no object: whoever asked for one has to know)
		if(name == 'new') return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return me.run(raw, args, level, func.args));

		// A function with no "return" of a value gives null, like on V-Slice: the library gives back the value of its last line, which
		// a script then takes for what it asked for (Whitty's dialogue box set its sound to the path of the sound's file, and the game
		// closed when it was played). One declared ":Void" that returns something still gives it, as V-Slice doesn't look at the type
		// (SKYREBORN's main menu button)
		// Untyped predicate helpers can be just a comparison in a block.
		// Keep its Boolean value without leaking assignments or calls from void handlers.
		var predicate = func.ret == null && switch(Tools.expr(body))
		{
			case EBlock([only]): switch(Tools.expr(only))
			{
				case EBinop("==" | "!=" | "<" | ">" | "<=" | ">=" | "&&" | "||", _, _): true;
				default: false;
			}
			default: false;
		};
		var givesNothing:Bool = !predicate && !returnsValue(body);
		if(givesNothing)
			return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
			{
				// (an object replaced by a newer one of the same module: it's that one's turn, see HxcInstance.passTo())
				if(me.instance != null && me.instance.successor != null) return me.instance.newest().callOwn(level, name, args);
				if(me.rests()) return null;
				var fromScript:Bool = (running > 0);
				try
				{
					me.run(raw, args, level, func.args);
				}
				catch(error:Dynamic)
				{
					noteOrigin(error);
					if(fromScript && !Std.isOfType(error, Error)) throw error;
					HxcRuntime.reportError(me.cls.name, name, me.withLine(error));
				}
				return null;
			});

		// On Polymod (V-Slice) an error stays inside of the function it happened on: it's reported, the function gives nothing back
		// and whoever called it goes on. That goes for the engine too, which calls these when they're given to a signal or a timer
		return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
		{
			if(me.instance != null && me.instance.successor != null) return me.instance.newest().callOwn(level, name, args);
			if(me.rests()) return null;
			var fromScript:Bool = (running > 0);
			try
			{
				return me.run(raw, args, level, func.args);
			}
			catch(error:Dynamic)
			{
				noteOrigin(error);
				// (what the function threw by itself, or got from the game, is for the script that called it to catch)
				if(fromScript && !Std.isOfType(error, Error)) throw error;
				HxcRuntime.reportError(me.cls.name, name, me.withLine(error));
			}
			return null;
		});
	}

	// If a function's body has a "return" of a value (not counting the functions inside of it)
	static function returnsValue(body:Expr):Bool
	{
		var found:Bool = false;
		function look(e:Expr):Void
		{
			if(found || e == null) return;
			switch(Tools.expr(e))
			{
				case EReturn(value):
					if(value != null) found = true;
				case EFunction(_, _, _, _):
					return;
				default:
			}
			if(!found) Tools.iter(e, look);
		}
		// (the library's walk through the code doesn't expect everything it can find: when it can't go through it all, the function
		// is taken as one that gives something back, the way it was before)
		try look(body) catch(e:Dynamic) return true;
		return found;
	}

	// How many functions of scripts are being run, of any object
	static var running:Int = 0;

	// If the game is running a function it kept from a script that's left out of this song (see `HxcRuntime.resting`). Not one that
	// another script calls, nor an event of the engine
	inline function rests():Bool
		return HxcRuntime.resting != null && running == 0 && !HxcInstance.asked && HxcRuntime.resting.exists(cls.module.path);

	// The parameters of the class functions that are being run and what each was given, the innermost last: see resolve()
	var callNames:Array<Array<Argument>> = [];
	var callValues:Array<Array<Dynamic>> = [];

	/**
	 * Runs a function of the script as one of a class of the object's chain. If an error comes out of it, the interpreter is left the way it was:
	 * the library only does that for what's called inside of a `try`. Without it everything from then on would look like it was
	 * being called by the script itself (see `protect()`), and the next error of a timer or a tween would close the game.
	 */
	function run(func:Dynamic, args:Array<Dynamic>, atLevel:Int, ?names:Array<Argument>):Dynamic
	{
		// Let destroy() finish its own cleanup, but don't re-enter a disposed
		// sprite group through a later method call from a cutscene or timer.
		if(instance != null && instance.groupDestroyed && depth == 0 && names != null) return null;
		var oldLevel:Int = level;
		var oldDepth:Int = depth;
		var oldLocals = locals;
		var oldDeclared:Int = declared.length;
		var oldTry:Bool = inTry;
		var oldCalls:Int = callNames.length;
		level = atLevel;
		running++;
		if(names != null)
		{
			callNames.push(names);
			callValues.push(args);
		}

		var result:Dynamic = null;
		try
		{
			result = Reflect.callMethod(null, func, args);
		}
		catch(error:Dynamic)
		{
			noteOrigin(error);
			level = oldLevel;
			depth = oldDepth;
			locals = oldLocals;
			inTry = oldTry;
			if(declared.length > oldDeclared) declared.resize(oldDeclared);
			if(callNames.length > oldCalls)
			{
				callNames.resize(oldCalls);
				callValues.resize(oldCalls);
			}
			running--;
			throw error;
		}
		level = oldLevel;
		running--;
		if(callNames.length > oldCalls)
		{
			callNames.resize(oldCalls);
			callValues.resize(oldCalls);
		}
		return result;
	}

	// Bodies of the functions that have parameters with a default value, by their list of parameters: see withDefaults()
	static var defaultsDone:haxe.ds.ObjectMap<{}, Expr> = new haxe.ds.ObjectMap();

	/**
	 * Lets go of the bodies made by `withDefaults()`, when the scripts are loaded again: kept by the code they were made from, they
	 * kept the code of every script read until then (each visit to a menu read every mod's again, and they added up). Made again
	 * when they're needed, the same way.
	 */
	public static function forgetDefaults():Void
	{
		defaultsDone = new haxe.ds.ObjectMap();
		FlowInterp.forgetStaticLocals();
		pathTypes = [];
	}

	/**
	 * A parameter with a default value ("force:Bool = false") can be left out when calling the function. The library only knows that
	 * about the ones written as "?force", asking for all of the others, and never gives any of them its value.
	 * This marks those parameters as optional and returns what the function does with their values being set first.
	 */
	static function withDefaults(args:Array<Argument>, body:Expr, ?made:haxe.ds.ObjectMap<Dynamic, Expr>):Expr
	{
		if(made == null) made = defaultsDone; //(another list for the scripts that keep their own, see HScript.CustomInterp)
		var hasDefaults:Bool = false;
		for (arg in args)
		{
			if(arg.value != null)
			{
				hasDefaults = true;
				break;
			}
		}
		if(!hasDefaults) return body;

		var done:Expr = made.get(args);
		if(done != null) return done;

		var steps:Array<Expr> = [];
		for (arg in args)
		{
			if(arg.value == null) continue;

			// if(force == null) force = false;
			arg.opt = true;
			var isMissing:Expr = makeExpr(EBinop('==', makeExpr(EIdent(arg.name), body), makeExpr(EIdent('null'), body)), body);
			var setIt:Expr = makeExpr(EBinop('=', makeExpr(EIdent(arg.name), body), arg.value), body);
			steps.push(makeExpr(EIf(isMissing, setIt, null), body));
		}
		steps.push(body);

		done = makeExpr(EBlock(steps), body);
		made.set(args, done);
		return done;
	}

	static function makeExpr(def:ExprDef, like:Expr):Expr
	{
		#if hscriptPos
		return {
			e: def,
			pmin: (like != null) ? like.pmin : 0,
			pmax: (like != null) ? like.pmax : 0,
			origin: (like != null) ? like.origin : 'hxc',
			line: (like != null) ? like.line : 0
		};
		#else
		return def;
		#end
	}

	// (see `expr()`)
	static final AHEAD_OF_TIME:Array<String> = ['cacheTexture', 'permanentCacheTexture', 'cacheSound', 'permanentCacheSound', 'cacheSparrow', 'cachePacker'];

	override public function expr(e:Expr):Dynamic
	{
		switch(Tools.expr(e))
		{
			case ECall(target, params):
				// super(...) on a constructor
				switch(Tools.expr(target))
				{
					case EIdent('super'):
						if(instance == null) return null;

						#if hscriptPos
						curExpr = e;
						#end
						var args:Array<Dynamic> = [for (param in params) expr(param)];
						instance.callSuperConstructor(level, args);
						return null;

					// "thing?.doIt()": with nothing on the thing the library goes on and tries to call it anyway
					case EField(object, field, true):
						#if hscriptPos
						curExpr = e;
						#end
						var target:Dynamic = expr(object);
						if(target == null) return null;

						var args:Array<Dynamic> = [for (param in params) expr(param)];
						return fcall(target, field, args);

					// `function.bind(_, 10)`: a function made of another with some of its values given, `_` being the ones left for the call
					// (and `.bind()` on any function: the engine finds no fields on those)
					case EField(object, 'bind', false):
						#if hscriptPos
						curExpr = e;
						#end
						var func:Dynamic = expr(object);
						if(Reflect.isFunction(func))
						{
							var given:Array<Dynamic> = [];
							var holes:Array<Bool> = [];
							for (param in params)
							{
								var hole:Bool = Tools.expr(param).match(EIdent('_'));
								holes.push(hole);
								given.push(hole ? null : expr(param));
							}
							return bound(func, given, holes);
						}
						var args:Array<Dynamic> = [for (param in params) expr(param)];
						return fcall(func, 'bind', args);

					// V-Slice's loading ahead of time, away from a song: nothing is done, what it's given isn't even worked out (see funkin.FunkinMemory).
					// `FunkinMemory.cacheTexture(Paths.image('characters/GF_Dead'))`: V-Slice's `Paths.image()` is only the file's path, the engine's
					// loads it, so the 8192 x 4096 sheet was loaded anyway every time a menu made the module again
					case EField(object, field, _) if(!Std.isOfType(FlxG.state, states.PlayState) && AHEAD_OF_TIME.contains(field)):
						#if hscriptPos
						curExpr = e;
						#end
						var target:Dynamic = expr(object);
						if(target == funkin.FunkinMemory || target == funkin.graphics.FunkinSprite) return null;
						if(target == null) return super.expr(e); //(the library's own error)
						var args:Array<Dynamic> = [for (param in params) expr(param)];
						return fcall(target, field, args);
					default:
				}

			case EFunction(args, body, name, ret):
				var full:Expr = withDefaults(args, body);
				return protect(withRest(args, super.expr((full == body) ? e : makeExpr(EFunction(args, full, name, ret), e))));

			// (a new variable with the name of the one that was going through the substates)
			case EVar(name, _, _, _) if(walkedMenu != null && walkedMenu == name):
				walkedMenu = null;

			case EConst(c):
				#if hscriptPos curExpr = e; #end
				return switch(c)
				{
					case CInt(v): v;
					case CFloat(v): v;
					case CString(v): v;
				}

			// A type by its whole path, without importing it (`flixel.FlxObject`, `funkin.play.PlayState.instance`)
			case EField(object, field, _):
				// (something of a variable the script has, most of what's read: it can't be the path of a type)
				switch(Tools.expr(object))
				{
					case EIdent(id):
						var known:Dynamic = quick(id);
						if(known != null)
						{
							#if hscriptPos curExpr = e; #end
							if(walkedMenu != null && field == 'subState' && walkedMenu == id && isOwnSubState(known)) return (cast known:flixel.FlxState).subState;
							return get(known, field);
						}
					default:
				}
				var found:Dynamic = byPath(e);
				if(found != NOT_A_PATH) return found;
				return readFields(e);

			case EIdent(id):
				#if hscriptPos curExpr = e; #end
				return resolve(id);

			// `{x: strumline.x + 50}`, where a tween takes it (see `strumlineSum()`)
			case EObject(fields) if(ClientPrefs.data.middleScroll):
				var object:Dynamic = {};
				for (field in fields)
					set(object, field.name, (field.name == 'x') ? strumlineSum(field.e) : expr(field.e));
				return object;

			// Keep short-circuiting and the same dynamic comparisons as Iris,
			// without looking up and calling an operator closure for each item.
			case EBinop(op, left, right):
				#if hscriptPos curExpr = e; #end
				switch(op)
				{
					case '==': return sameThing(left, right);
					case '!=': return !sameThing(left, right);
					case '&&': return expr(left) == true && expr(right) == true;
					case '||': return expr(left) == true || expr(right) == true;
					default:
				}

			default:
		}
		return super.expr(e);
	}

	// A loop of a script that never ends would freeze the game for good (a "while" that waits for something that never happens).
	// One that is still going after LOOP_SECONDS is stopped with an error, the way a script's crash is: the game goes on
	static inline final LOOP_SECONDS:Float = 5;
	static inline final LOOP_GUARD:String = '__hxcLoopGuard';
	var loopGuards:Array<Dynamic->Dynamic> = [];

	// The loop's condition, looked at through a check of how long it has been going (every so many times, not to slow it down)
	function guardedCondition(econd:Expr):Expr
	{
		var started:Float = haxe.Timer.stamp();
		var count:Int = 0;
		loopGuards.push(function(value:Dynamic):Dynamic
		{
			if(++count % 4096 == 0 && haxe.Timer.stamp() - started > LOOP_SECONDS)
				throw 'A loop was still going after $LOOP_SECONDS seconds ($count times), it was stopped so the game does not freeze';
			return value;
		});
		return makeExpr(ECall(makeExpr(EIdent(LOOP_GUARD), econd), [econd]), econd);
	}

	override function whileLoop(econd:Expr, e:Expr)
	{
		var guarded:Expr = guardedCondition(econd);
		var walkedBefore:String = walkedMenu;
		walkedMenu = null;
		try
		{
			super.whileLoop(guarded, e);
		}
		catch(err:Dynamic)
		{
			noteOrigin(err);
			loopGuards.pop();
			walkedMenu = walkedBefore;
			throw err;
		}
		loopGuards.pop();
		walkedMenu = walkedBefore;
	}

	override function doWhileLoop(econd:Expr, e:Expr)
	{
		var guarded:Expr = guardedCondition(econd);
		var walkedBefore:String = walkedMenu;
		walkedMenu = null;
		try
		{
			super.doWhileLoop(guarded, e);
		}
		catch(err:Dynamic)
		{
			noteOrigin(err);
			loopGuards.pop();
			walkedMenu = walkedBefore;
			throw err;
		}
		loopGuards.pop();
		walkedMenu = walkedBefore;
	}

	// Freeplay and Character Select are their own `subState` to scripts (see `scriptSubState()`), so a loop that goes through what's open
	// (`while (sub != null) sub = sub.subState;`) would never get to the end. Once `sub = sub.subState` has given the menu itself,
	// the next one of that variable, until the loop ends, is what's really open over the menu
	var walkedMenu:String = null;

	static inline function isOwnSubState(o:Dynamic):Bool
		return Std.isOfType(o, states.FreeplayStateVslice) || Std.isOfType(o, states.CharacterSelectState);

	// A local variable's value or a plain variable's of the object, null for everything else (or when there's nothing on it)
	inline function quick(id:String):Dynamic
	{
		var local = locals.get(id);
		return (local != null) ? local.r : ((instance != null) ? instance.plainField(id) : null);
	}

	override function resolve(id:String):Dynamic
	{
		var local = locals.get(id);
		if(local != null) return local.r;
		if(id == 'null') return null;
		if(id == 'true') return true;
		if(id == 'false') return false;
		if(id == LOOP_GUARD && loopGuards.length > 0) return loopGuards[loopGuards.length - 1];
		if(id == HxcParser.MAP_PUT) return mapPut;

		// (each place is asked once: the names a script reads are looked for hundreds of times on every frame)
		if(instance != null)
		{
			if(id == 'this') return instance.self;
			if(id == 'super') return instance.superProxy;
			var own:Dynamic = instance.plainField(id);
			if(own != null) return own;
			if(instance.hasMember(id)) return instance.getField(id);
		}

		// (what the script imported comes before the engine's own version of a name: `import funkin.util.tools.StringTools;` is V-Slice's
		// StringTools, with its `stripSuffix()`, not Haxe's)
		var current:Map<String, Dynamic> = getImports();
		if(HxcRuntime.globals.exists(id))
		{
			if(current.exists(id)) return current.get(id);
			if(imports.exists(id)) return imports.get(id);
		}

		var known:Dynamic = scope.find(id);
		if(known != HxcScope.NOT_FOUND) return known;

		if(current.exists(id)) return current.get(id);
		if(imports.exists(id)) return imports.get(id);
		if(HxcRuntime.fallbacks.exists(id)) return HxcRuntime.fallbacks.get(id);

		// On Polymod (V-Slice) the parameters of a function stay within reach of the functions it calls, and scripts ended up counting on it:
		// what a function was never given can be what the one that called it was (the base game's Nene reads `event` like that)
		var index:Int = callNames.length - 2; //the last one is the function being run, its own are local variables
		while(index >= 0)
		{
			var names:Array<Argument> = callNames[index];
			for (position in 0...names.length)
				if(names[position].name == id)
					return callValues[index][position];
			index--;
		}

		var wild:Dynamic = fromWildcards(id);
		if(wild != null) return wild;

		var constructor:Dynamic = fromImportedEnums(id);
		if(constructor != null) return constructor;

		error(EUnknownVariable(id));
		return null;
	}

	override function isKnownName(name:String):Bool
	{
		if(super.isKnownName(name) || scope.exists(name) || imports.exists(name) || getImports().exists(name) || HxcRuntime.fallbacks.exists(name)) return true;
		var index:Int = callNames.length - 2;
		while(index >= 0)
		{
			for (arg in callNames[index]) if(arg.name == name) return true;
			index--;
		}
		return false;
	}

	// A constructor of an enum the file imported, by its name alone, like Haxe has them (`import Transition.TransitionType;` then
	// `transition: Throbber`). Put with its imports once found, null if none of them has it
	function fromImportedEnums(id:String):Dynamic
	{
		var module:HxcModule = (instance != null && level > 0) ? instance.getClassAt(level).module : cls.module;
		if(module == null) return null;
		for (imported in module.imports)
		{
			if(!Std.isOfType(imported, Enum)) continue;
			var type:Enum<Dynamic> = cast imported;
			if(!Type.getEnumConstructs(type).contains(id)) continue;
			var found:Dynamic = Reflect.field(type, id);
			if(found == null) continue;
			module.imports.set(id, found);
			return found;
		}
		return null;
	}

	// What the file's `import some.pack.*;` has by this name (put with its imports once found), null if none of them has it
	function fromWildcards(id:String):Dynamic
	{
		var module:HxcModule = (instance != null && level > 0) ? instance.getClassAt(level).module : cls.module;
		if(module == null || module.wildcards.length == 0) return null;
		for (pack in module.wildcards)
		{
			var found:Dynamic = HxcRuntime.importWildcard(pack, id);
			if(found != null)
			{
				module.imports.set(id, found);
				return found;
			}
		}
		return null;
	}

	// byPath has already checked all prefixes of this chain. Evaluate it
	// once from the root, without checking each shorter path all over again.
	function readFields(e:Expr):Dynamic
	{
		switch(Tools.expr(e))
		{
			case EField(object, field, safe):
				#if hscriptPos curExpr = e; #end
				var target:Dynamic = readFields(object);
				if(safe && target == null) return null;
				// (Freeplay is its own `subState` to scripts, see `scriptSubState()`: the one of that is what's open over it)
				if(field == 'subState' && Tools.expr(object).match(EField(_, 'subState', _)) && isOwnSubState(target))
					return (cast target:flixel.FlxState).subState;
				return get(target, field);
			case EIdent(id):
				#if hscriptPos curExpr = e; #end
				return resolve(id);
			default:
				return expr(e);
		}
	}

	// The value of a field chain that is the whole path of a type (`flixel.FlxObject`), with what comes after it (`.new`, `.instance`).
	// NOT_A_PATH when it isn't one: it starts with a name the script has, or no type is found
	static final NOT_A_PATH:Dynamic = {};
	static var pathTypes:Map<String, Dynamic> = [];

	function byPath(e:Expr):Dynamic
	{
		var current:Expr = e;
		while(true)
		{
			switch(Tools.expr(current))
			{
				case EField(inner, _, _): current = inner;
				case EIdent(root):
					var first:Int = root.charCodeAt(0);
					if(first < 'a'.code || first > 'z'.code || root == 'this' || root == 'super' || isKnownName(root)) return NOT_A_PATH;
					break;
				default:
					return NOT_A_PATH;
			}
		}

		// Only allocate the parts for a potential package name. Ordinary reads
		// like item.data.id account for most field chains inside script loops.
		var names:Array<String> = [];
		current = e;
		while(true)
		{
			switch(Tools.expr(current))
			{
				case EField(inner, name, _):
					names.push(name);
					current = inner;
				case EIdent(root):
					names.push(root);
					break;
				default: return NOT_A_PATH;
			}
		}
		names.reverse();
		// the shortest part of it that is a type: what's after it are its fields
		var path:String = names[0];
		for (index in 1...names.length)
		{
			path += '.' + names[index];
			var type:Dynamic = pathTypes.get(path);
			if(type == null && !pathTypes.exists(path))
			{
				type = HxcRuntime.resolveImport(path);
				if(type == null) type = HxcRuntime.scriptTypeByPath(path);
				pathTypes.set(path, type);
			}
			if(type == null) continue;

			#if hscriptPos
			curExpr = e;
			#end
			var value:Dynamic = type;
			for (rest in (index + 1)...names.length) value = get(value, names[rest]);
			return value;
		}
		return NOT_A_PATH;
	}

	// A function with some of its values given ahead (see `bind`)
	static function bound(func:Dynamic, given:Array<Dynamic>, holes:Array<Bool>):Dynamic
	{
		return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
		{
			var full:Array<Dynamic> = [];
			var next:Int = 0;
			for (index in 0...given.length) full.push(holes[index] ? args[next++] : given[index]);
			while(next < args.length) full.push(args[next++]);
			return Reflect.callMethod(null, func, full);
		});
	}

	/**
	 * A function with a rest parameter (`...values`, see HxcParser.parseFunctionArgs()): what it's given past the others goes to it as
	 * an array. Like Polymod, an array given there is that array.
	 */
	static function withRest(args:Array<Argument>, func:Dynamic):Dynamic
	{
		if(args.length == 0 || !HxcParser.isRest(args[args.length - 1])) return func;
		var fixed:Int = args.length - 1;
		return Reflect.makeVarArgs(function(given:Array<Dynamic>):Dynamic
		{
			var call:Array<Dynamic> = given.slice(0, fixed);
			while(call.length < fixed) call.push(null);
			var rest:Array<Dynamic> = (given.length > fixed) ? given.slice(fixed) : [];
			if(rest.length == 1 && Std.isOfType(rest[0], Array)) rest = rest[0];
			call.push(rest);
			return Reflect.callMethod(null, func, call);
		});
	}

	// Puts an entry of a map comprehension (see HxcParser.mapCompr()): the first one makes the map, of the kind its key asks for
	static final mapPut:Dynamic = Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
	{
		var map:Dynamic = args[0];
		var key:Dynamic = args[1];
		if(!Std.isOfType(map, haxe.Constraints.IMap))
		{
			if(Std.isOfType(key, Int)) map = new haxe.ds.IntMap<Dynamic>();
			else if(Std.isOfType(key, String)) map = new haxe.ds.StringMap<Dynamic>();
			else if(Reflect.isEnumValue(key)) map = new haxe.ds.EnumValueMap<Dynamic, Dynamic>();
			else map = new haxe.ds.ObjectMap<Dynamic, Dynamic>();
		}
		(map:haxe.Constraints.IMap<Dynamic, Dynamic>).set(key, args[2]);
		return map;
	});

	// The three ways of changing a variable, when it isn't a local one it goes to the scope instead of to HScript's globals

	override function assign(e1:Expr, e2:Expr):Dynamic
	{
		// (see `walkedMenu`)
		if(loopGuards.length > 0) switch(Tools.expr(e1))
		{
			case EIdent(id):
				switch(Tools.expr(e2))
				{
					case EField(object, 'subState', _) if(walkedMenu != id && Tools.expr(object).match(EIdent(_ == id => true))):
						var value:Dynamic = assignValue(e1, e2);
						if(value != null && isOwnSubState(value)) walkedMenu = id;
						return value;
					default:
				}
				var value:Dynamic = assignValue(e1, e2);
				if(walkedMenu == id) walkedMenu = null;
				return value;
			default:
		}
		return assignValue(e1, e2);
	}

	function assignValue(e1:Expr, e2:Expr):Dynamic
	{
		switch(Tools.expr(e1))
		{
			case EIdent(id) if(!locals.exists(id)):
				var value:Dynamic = expr(e2);
				scope.set(id, value);
				return value;
			case EField(inner, 'x', _) if(ClientPrefs.data.middleScroll):
				var object:Dynamic = expr(inner);
				if(object != null) return set(object, 'x', Std.isOfType(object, Strumline) ? strumlineSum(e2) : expr(e2));
			default:
		}
		return super.assign(e1, e2);
	}

	// With Middlescroll the sums a script does to move a strumline are V-Slice's, with the places it has there (see Strumline.vsliceX)
	function strumlineSum(e:Expr):Dynamic
	{
		var before:Bool = Strumline.scriptSum;
		Strumline.scriptSum = true;
		try
		{
			var value:Dynamic = expr(e);
			Strumline.scriptSum = before;
			return value;
		}
		catch(error:Dynamic)
		{
			Strumline.scriptSum = before;
			throw error;
		}
	}

	// (`if(strumline.x == whereIPutIt)`: where it is on the screen or where the script put it)
	function sameThing(left:Expr, right:Expr):Bool
	{
		var first:Dynamic = expr(left);
		var second:Dynamic = expr(right);
		if(HxcRuntime.isSame(first, second)) return true;
		if(!ClientPrefs.data.middleScroll) return false;
		var asked:Null<Float> = askedPlace(left);
		if(asked != null) return asked == second;
		asked = askedPlace(right);
		return asked != null && asked == first;
	}

	function askedPlace(e:Expr):Null<Float>
	{
		switch(Tools.expr(e))
		{
			case EField(inner, 'x', _):
				var line:Strumline = Std.downcast(expr(inner), Strumline);
				return (line != null && line.usesMiddlescroll) ? line.vsliceX : null;
			default:
		}
		return null;
	}

	override function evalAssignOp(op:String, fop:Dynamic->Dynamic->Dynamic, e1:Expr, e2:Expr):Dynamic
	{
		switch(Tools.expr(e1))
		{
			case EIdent(id) if(!locals.exists(id)):
				var value:Dynamic = fop(expr(e1), expr(e2));
				scope.set(id, value);
				return value;
			case EField(inner, 'x', _) if(ClientPrefs.data.middleScroll):
				var object:Dynamic = expr(inner);
				var line:Strumline = Std.downcast(object, Strumline);
				if(line != null && line.usesMiddlescroll)
				{
					Strumline.readInSum = false;
					var change:Dynamic = strumlineSum(e2);
					var place:Float = fop(line.vsliceX, change);
					// (a sum without the strumline's own place in it can come from where its receptors are on the screen)
					if(!Strumline.readInSum) place = line.vsliceMoved(place - line.vsliceX);
					return set(line, 'x', place);
				}
				if(object != null) return set(object, 'x', fop(get(object, 'x'), expr(e2)));
			default:
		}
		return super.evalAssignOp(op, fop, e1, e2);
	}

	override function increment(e:Expr, prefix:Bool, delta:Int):Dynamic
	{
		switch(Tools.expr(e))
		{
			case EIdent(id):
				#if hscriptPos
				curExpr = e;
				#end

				// the library's own version of this never changes local variables
				var local = locals.get(id);
				var value:Dynamic = (local != null) ? local.r : resolve(id);
				var newValue:Dynamic = value + delta;

				if(local == null) scope.set(id, newValue);
				else if(local.const != true) local.r = newValue;
				else error(ECustom('Cannot reassign final, for constant expression -> ' + id));

				return prefix ? newValue : value;
			default:
		}
		return super.increment(e, prefix, delta);
	}

	// Functions made by a script get called by the engine later (tweens, timers, signals...), an error in there would crash the game.
	// They also keep which class of the object's chain they were written on, to find the same names when they run
	function protect(func:Dynamic):Dynamic
	{
		var me = this;
		var madeAt:Int = level;
		return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
		{
			if(me.depth > 0) return me.run(func, args, madeAt); //called from the script itself, which can catch what it throws
			if(me.rests()) return null;

			try
			{
				return me.run(func, args, madeAt);
			}
			catch(error:Dynamic)
			{
				noteOrigin(error);
				HxcRuntime.reportError(me.cls.name, '(function)', me.withLine(error));
			}
			return null;
		});
	}

	// (the names `get()` has something of its own for)
	static final WATCHED_FIELDS:Map<String, Bool> = [for (name in ['state', 'instance', 'subState', 'members', 'grpCapsules', 'freeplayData', 'newText',
		'ranking', 'blurredRanking', 'favIcon', 'favIconBlurred', 'songText', 'weekText', 'bpmText', 'difficultyText', 'sparkle', 'data', 'playerStrumline', 'opponentStrumline']) name => true];

	// The receptors of a side of the song, for a mod that goes by the chart's sides with Play as Opponent (see HxcRuntime.chartLaneMods)
	inline function chartSides(o:Dynamic):Bool
		return HxcRuntime.chartLaneMods.exists(cls.module.mod) && Std.isOfType(o, funkin.play.PlayState);

	override function get(o:Dynamic, f:String):Dynamic
	{
		if(o == null) error(ECustom('Invalid access to field $f (of something that is null)'));

		// (scripts read hundreds of these on every frame: what only a few names or kinds of things need is asked of those alone.
		// `Std.isOfType(o, Int)` on its own took a tenth of it, it's two casts by name for anything that isn't a number)
		var kind:Int = HxcRuntime.kindOf(o);

		// These are native Freeplay fields, read in tight loops. Read the live
		// values each time, including a replaced list or a cleared freeplayData.
		if(WATCHED_FIELDS.exists(f)) switch(f)
		{
			case 'state' if(o == (flixel.FlxG:Dynamic)): return FlxG.state;
			case 'instance' if(backend.VSliceScripts.playUnderResults != null && o == (funkin.play.PlayState:Dynamic)):
				return backend.VSliceScripts.playUnderResults;
			case 'subState' if(Std.isOfType(o, states.FreeplayStateVslice)):
				return (cast o:states.FreeplayStateVslice).scriptSubState();
			case 'members' if(Type.getClass(o) == flixel.group.FlxGroup.FlxTypedGroup):
				return (cast o:flixel.group.FlxGroup.FlxTypedGroup<flixel.FlxBasic>).members;
			case 'grpCapsules' if(Std.isOfType(o, states.FreeplayStateVslice)):
				return cast(o, states.FreeplayStateVslice).grpCapsules;
			case 'freeplayData' if(Std.isOfType(o, objects.freeplay.FreeplayCapsule)):
				return cast(o, objects.freeplay.FreeplayCapsule).freeplayData;
			// (the capsules out of sight aren't made until they're needed, and a script wants to change this one: V-Slice has them all)
			// (not for "pixelIcon", which they have from the start: scripts look at the one of every song to find theirs)
			case 'newText' | 'ranking' | 'blurredRanking' | 'favIcon' | 'favIconBlurred' | 'songText' | 'weekText' | 'bpmText'
				| 'difficultyText' | 'sparkle' if(Std.isOfType(o, objects.freeplay.FreeplayCapsule)):
				var capsule:objects.freeplay.FreeplayCapsule = cast o;
				if(capsule.loadDisplay != null) capsule.loadDisplay();
			case 'playerStrumline' if(chartSides(o)): return (cast o:funkin.play.PlayState).chartPlayerStrumline;
			case 'opponentStrumline' if(chartSides(o)): return (cast o:funkin.play.PlayState).chartOpponentStrumline;
			case 'data' if(Std.isOfType(o, objects.freeplay.FreeplaySong)):
				return cast(o, objects.freeplay.FreeplaySong).data;
			default:
		}

		if(kind == HxcRuntime.KIND_OBJECT && Std.isOfType(o, HxcSuper)) return cast(o, HxcSuper).getField(f, level);
		// `Type.new`, the constructor as a function (Haxe 4)
		if(f == 'new' && (Std.isOfType(o, HxcClass) || Std.isOfType(o, Class)))
		{
			var me:HxcInterp = this;
			return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return me.construct(o, args));
		}
		if(kind == HxcRuntime.KIND_OBJECT && Std.isOfType(o, HxcClass)) return cast(o, HxcClass).getStatic(f);

		var scripted:HxcInstance = HxcRuntime.getInstance(o);
		if(scripted != null) return scripted.getField(f);

		if(ownReceptors && f == 'x' && ClientPrefs.data.middleScroll)
		{
			if(Std.isOfType(o, objects.StrumNote)) return (cast o:objects.StrumNote).x - Strumline.middlescrolled(o);
			var line:Strumline = Std.downcast(o, Strumline);
			if(line != null && !Strumline.scriptSum && line.usesMiddlescroll) return line.ownReceptorsX;
		}

		if(backend.TouchControls.watchingKeys && Std.isOfType(o, flixel.input.FlxBaseKeyList)) backend.TouchControls.askedKey(f);
		// (a phone with the Computer Interface option is a computer to scripts, see backend.TouchControls.phoneInterface())
		if(f == 'onMobile' && o == (flixel.FlxG:Dynamic)) return backend.TouchControls.phoneInterface();
		// V-Slice's `NoteDirection` is a number with these (`NoteDirection.LEFT.name`, `note.direction.colorName`), numbers have nothing else
		if((kind == HxcRuntime.KIND_INT || kind == HxcRuntime.KIND_FLOAT) && Std.isOfType(o, Int))
		{
			var direction:Int = o;
			switch(f)
			{
				case 'name': return funkin.play.notes.NoteDirection.getName(direction);
				case 'nameUpper': return funkin.play.notes.NoteDirection.getNameUpper(direction);
				case 'colorName': return funkin.play.notes.NoteDirection.getColorName(direction);
				case 'color': return funkin.util.Constants.COLOR_NOTES[funkin.play.notes.NoteDirection.fromInt(direction)];
				default:
			}
		}
		// (and its `ScoringRank` is a name with these)
		if(kind == HxcRuntime.KIND_STRING && funkin.play.scoring.Scoring.ScoringRank.METHODS.contains(f))
			return funkin.play.scoring.Scoring.ScoringRank.method(o, f);
		// (what Polymod puts in the place of V-Slice's libraries keeps the files mods add to each in `b.modLibraries`. Here the mods' files
		// aren't put in the game's libraries: there are none for a script to go through or take out)
		if(f == 'b' && Std.isOfType(o, lime.utils.AssetLibrary)) return {modLibraries: new Map<String, Dynamic>()};
		var value:Dynamic = HxcRuntime.readMember(o, f);
		if(value == null) value = HxcRuntime.getExtra(o, f);
		if(value == null)
		{
			var real:Dynamic = HxcRuntime.getStoodFor(o, f);
			if(real != null) return HxcRuntime.readMember(real, f);
		}
		return (value != null) ? value : HxcRuntime.getLibraryExtra(o, f);
	}

	// The library tries what a "using" adds before what the object has: on Haxe it's the other way around,
	// and a "using" made out of a whole class would take over any function with the name of one of the class'
	override function fcall(o:Dynamic, f:String, args:Array<Dynamic>):Dynamic
	{
		if(HxcPatches.any)
		{
			// (a function of the game another script has something to run around, see `HxcPatches`)
			var slot:HxcPatches.PatchSlot = HxcPatches.ofCall(o, f);
			if(slot != null)
			{
				var instance:Dynamic = Std.isOfType(o, Class) ? null : (Std.isOfType(o, HxcSuper) ? cast(o, HxcSuper).instance.base : o);
				return HxcPatches.run(slot, instance, args, given -> callFunction(o, f, given));
			}
		}
		return callFunction(o, f, args);
	}

	function callFunction(o:Dynamic, f:String, args:Array<Dynamic>):Dynamic
	{
		if(f == 'toLowerCase' && args.length == 0 && Std.isOfType(o, String)) return (o:String).toLowerCase();
		var replacement:Dynamic = HxcRuntime.getReplacement(o, f);
		if(replacement != null) return Reflect.callMethod(null, replacement, [o].concat(args));

		var func:Dynamic = get(o, f);

		// The getter or the setter of a property called by its name (`PlayState.instance.get_currentChart()`): on Haxe they're
		// functions of their own, here the engine's version of the class can have it as a plain variable
		if(func == null && f.length > 4 && !Std.isOfType(o, HxcSuper))
		{
			if(f.startsWith('get_') && args.length == 0) return get(o, f.substr(4));
			if(f.startsWith('set_') && args.length == 1) return set(o, f.substr(4), args[0]);
		}

		// A plain object (`var functions = {}`) gone through like a map: scripts use them as maps of names to things
		if(func == null && args.length == 0 && Type.typeof(o) == TObject && !Std.isOfType(o, Class))
		{
			switch(f)
			{
				case 'iterator': return [for (name in Reflect.fields(o)) Reflect.field(o, name)].iterator();
				case 'keys': return Reflect.fields(o).iterator();
				case 'keyValueIterator': return [for (name in Reflect.fields(o)) {key: name, value: Reflect.field(o, name)}].iterator();
			}
		}

		if(func == null && usings.length > 0 && !Std.isOfType(o, HxcSuper))
		{
			for (entry in usings)
			{
				var value:Dynamic = entry.call(o, f, args);
				if(value != null) return value;
			}
			// (it was there and gave nothing back: `list.find(...)` with nothing to find, `list.iter(...)`)
			for (entry in usings)
			{
				var from:Dynamic = Type.resolveClass(entry.name);
				if(from != null && Reflect.isFunction(Reflect.field(from, f))) return null;
			}
		}
		// (which function, and of what: "a function that does not exist" alone doesn't say what a mod is missing)
		if(func == null && !Std.isOfType(o, HxcSuper)) error(ECustom('Tried to call a function that does not exist: "$f" of ' + describeValue(o)));
		return call(o, func, args);
	}

	/**
	 * What something a script has is, for the errors: "a String", "an object of funkin.play.PlayState", "the class X"...
	 */
	public static function describeValue(value:Dynamic):String
	{
		if(value == null) return 'null';
		if(Std.isOfType(value, HxcClass)) return 'the script class ' + cast(value, HxcClass).name;
		if(Std.isOfType(value, Class)) return 'the class ' + Type.getClassName(value);
		var scripted:HxcInstance = HxcRuntime.getInstance(value);
		if(scripted != null && scripted.cls != null) return 'an object of the script class ' + scripted.cls.name;
		return switch(Type.typeof(value))
		{
			case TInt | TFloat: 'a number';
			case TBool: 'a Bool';
			case TObject: 'a structure';
			case TFunction: 'a function';
			case TEnum(e): 'a value of ' + Type.getEnumName(e);
			case TClass(c): (c == String) ? 'a String' : ((c == Array) ? 'an Array' : 'an object of ' + Type.getClassName(c));
			default: Std.string(Type.typeof(value));
		}
	}

	override function set(o:Dynamic, f:String, v:Dynamic):Dynamic
	{
		if(o == null) error(EInvalidAccess(f));
		if(f == 'shader') v = ClientPrefs.allowedShader(v); //(the Shaders option off: no effects from scripts)
		if((f == 'playerStrumline' || f == 'opponentStrumline') && chartSides(o))
		{
			var before:Bool = funkin.play.PlayState.noteSides;
			funkin.play.PlayState.noteSides = true;
			Reflect.setProperty(o, f, v);
			funkin.play.PlayState.noteSides = before;
			return v;
		}

		if(Std.isOfType(o, HxcSuper))
		{
			var base:Dynamic = cast(o, HxcSuper).instance.base;
			if(base != null) Reflect.setProperty(base, f, v);
			return v;
		}
		if(Std.isOfType(o, HxcClass))
		{
			cast(o, HxcClass).setStatic(f, v);
			return v;
		}
		if(Std.isOfType(o, Class))
		{
			var setters:Map<String, Dynamic->Void> = HxcRuntime.staticSetters.get(Type.getClassName(o));
			if(setters != null && setters.exists(f))
			{
				setters.get(f)(v);
				return v;
			}
		}

		var scripted:HxcInstance = HxcRuntime.getInstance(o);
		if(scripted != null) return scripted.setField(f, v);

		if(ownReceptors && f == 'x' && ClientPrefs.data.middleScroll && Std.isOfType(o, objects.StrumNote))
		{
			(cast o:objects.StrumNote).x = v + Strumline.middlescrolled(o);
			return v;
		}

		// things V-Slice has on every object and the engine's classes don't ("zIndex" and such) are kept on the side
		if(!HxcRuntime.hasNativeField(o, f))
		{
			var real:Dynamic = HxcRuntime.getStoodFor(o, f);
			if(real != null)
			{
				Reflect.setProperty(real, f, v);
				return v;
			}

			HxcRuntime.setExtra(o, f, v);
			// (on C++ setting a variable a class doesn't have always throws: one exception for every one of these, which on phones is
			// a stutter of a few hundred milliseconds. Vs Impostor sets a sprite's "zIndex" on every double note. Kept on the side only)
			#if !cpp
			try
			{
				Reflect.setProperty(o, f, v);
			}
			catch(e:Dynamic) {}
			#end
			return v;
		}

		Reflect.setProperty(o, f, v);
		return v;
	}

	override function call(o:Dynamic, f:Dynamic, args:Array<Dynamic>):Dynamic
	{
		if(f == null)
		{
			// what's being extended doesn't have it: fine, there's nothing more to do there
			if(Std.isOfType(o, HxcSuper)) return null;
			error(ECustom('Tried to call a function that does not exist'));
		}

		// functions of a script don't need an object, and "super" isn't one the function could be called on
		if(Std.isOfType(o, HxcSuper) || Std.isOfType(o, HxcClass) || Std.isOfType(o, HxcInstance)) o = null;
		return Reflect.callMethod(o, f, plainArgs(args));
	}

	// `super` given to a function as a value ("FlxFlicker.flicker(super, ...)") is the object the class extends, like on Polymod
	static function plainArgs(args:Array<Dynamic>):Array<Dynamic>
	{
		for (index in 0...args.length)
			if(Std.isOfType(args[index], HxcSuper))
				args[index] = cast(args[index], HxcSuper).instance.base;
		return args;
	}

	override function cnew(cl:String, args:Array<Dynamic>):Dynamic
	{
		var current:Map<String, Dynamic> = getImports();
		var type:Dynamic = scope.exists(cl) ? scope.get(cl) : (current.exists(cl) ? current.get(cl) : (imports.exists(cl) ? imports.get(cl) : null));
		if(type == null) type = HxcRuntime.fallbacks.get(cl);
		if(type == null) type = HxcRuntime.resolveImport(cl);
		if(type == null) type = fromWildcards(cl);
		if(type == null) error(ECustom('The class "$cl" does not exist on this engine'));
		return construct(type, args);
	}

	/** A new object of a class: a script's or the engine's. */
	public function construct(type:Dynamic, args:Array<Dynamic>):Dynamic
	{
		if(Std.isOfType(type, HxcClass))
		{
			var created:HxcInstance = new HxcInstance(cast type, args);
			return created.self;
		}

		var maker:Array<Dynamic>->Dynamic = Std.isOfType(type, Class) ? HxcRuntime.constructors.get(Type.getClassName(type)) : null;
		if(maker != null)
		{
			var module:HxcModule = (instance != null && level > 0) ? instance.getClassAt(level).module : (cls != null ? cls.module : null);
			var before:String = HxcRuntime.constructingMod;
			HxcRuntime.constructingMod = (module != null) ? HxcRuntime.modOfPath(module.path) : '';
			var made:Dynamic = null;
			try made = maker(plainArgs(args)) catch(e:Dynamic) { HxcRuntime.constructingMod = before; throw e; }
			HxcRuntime.constructingMod = before;
			if(Std.isOfType(made, funkin.play.notes.StrumlineNote)) (cast made:funkin.play.notes.StrumlineNote).maker = this;
			if(made != null) return made;
		}
		var made:Dynamic = smoothByDefault(() -> Type.createInstance(type, plainArgs(args)));
		if(args.length > 2 && Std.isOfType(made, flixel.FlxSprite)) funkin.graphics.FunkinSprite.fitMenuPicture(made); //(`new FlxSprite(x, y, picture)`)
		return made;
	}

	/**
	 * V-Slice's sprites are smoothed unless they're told not to (its `FlxSprite.defaultAntialiasing`), and its scripts count on it.
	 * Psych's aren't, so it's only for what's made by a V-Slice script.
	 */
	public static function smoothByDefault(make:Void->Dynamic):Dynamic
	{
		var before:Bool = flixel.FlxSprite.defaultAntialiasing;
		flixel.FlxSprite.defaultAntialiasing = backend.ClientPrefs.data.antialiasing;
		var made:Dynamic = null;
		try made = make() catch(e:Dynamic) { flixel.FlxSprite.defaultAntialiasing = before; throw e; }
		flixel.FlxSprite.defaultAntialiasing = before;
		return made;
	}
}

/**
 * The names a script can use besides its local variables, this takes the place of HScript's global variables.
 */
class HxcScope
{
	var interp:HxcInterp;
	var extras:Map<String, Dynamic> = []; //things assigned without being declared anywhere

	public function new(interp:HxcInterp)
	{
		this.interp = interp;
	}

	function findStatic(name:String):HxcClass
	{
		var cls:HxcClass = interp.cls;
		while(cls != null)
		{
			if(cls.hasStatic(name)) return cls;
			cls = cls.getParent();
		}
		return null;
	}

	public function exists(name:String):Bool
	{
		var instance:HxcInstance = interp.instance;
		if(instance != null && (name == 'this' || name == 'super' || instance.hasMember(name))) return true;
		return extras.exists(name) || findStatic(name) != null || HxcRuntime.classes.exists(name) || HxcRuntime.globals.exists(name) || fromOwnWorld(name) != null;
	}

	// A class of the scripts there were when the running one was loaded, which aren't loaded anymore (see HxcModule.world)
	function fromOwnWorld(name:String):HxcClass
	{
		var cls:HxcClass = interp.cls;
		if(cls == null || cls.module == null || cls.module.world == null || cls.module.world == HxcRuntime.classes) return null;
		return cls.module.world.get(name);
	}

	public function get(name:String):Dynamic
	{
		var instance:HxcInstance = interp.instance;
		if(instance != null)
		{
			if(name == 'this') return instance.self;
			if(name == 'super') return instance.superProxy;
			if(instance.hasMember(name)) return instance.getField(name);
		}
		var found:Dynamic = find(name);
		return (found != NOT_FOUND) ? found : null;
	}

	public static final NOT_FOUND:Dynamic = {};

	/**
	 * What there is by a name besides what the object has, `NOT_FOUND` when there's nothing by it.
	 */
	public function find(name:String):Dynamic
	{
		if(extras.exists(name)) return extras.get(name);

		var owner:HxcClass = findStatic(name);
		if(owner != null) return owner.getStatic(name);

		var localClass = fromOwnWorld(name);
		if(localClass != null) return localClass;
		if(HxcRuntime.classes.exists(name)) return HxcRuntime.classes.get(name);
		return HxcRuntime.globals.exists(name) ? HxcRuntime.globals.get(name) : NOT_FOUND;
	}

	public function set(name:String, value:Dynamic):Void
	{
		var instance:HxcInstance = interp.instance;
		if(instance != null && instance.hasMember(name))
		{
			instance.setField(name, value);
			return;
		}

		var owner:HxcClass = findStatic(name);
		if(owner != null) owner.setStatic(name, value);
		else extras.set(name, value);
	}
}

/**
 * The numbers of `a...b` for scripts. Haxe's own `IntIterator` can't be used: its functions are inlined, so there's nothing to call at runtime.
 */
@:keep
class HxcRange
{
	var current:Int;
	var end:Int;

	public function new(start:Int, end:Int)
	{
		current = start;
		this.end = end;
	}

	public function hasNext():Bool return current < end;
	public function next():Int return current++;
}
#end
