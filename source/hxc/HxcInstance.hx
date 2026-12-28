package hxc;

#if HSCRIPT_ALLOWED
import crowplexus.hscript.Expr;
import hxc.HxcRuntime;

/**
 * An object made out of a script class.
 */
class HxcInstance
{
	public var cls(default, null):HxcClass;

	/**
	 * The object of the engine's class the script extends, null until the script calls `super()`
	 * and for classes that don't extend anything from the engine.
	 */
	public var base(default, null):Dynamic = null;
	// A skipped cutscene may still have timers holding methods of its discarded UI.
	@:allow(funkin.graphics.ScriptedSpriteGroup)
	public var groupDestroyed(default, null):Bool = false;

	/**
	 * What `this` is for the script: the base when there's one, so the engine can be given it.
	 */
	public var self(get, never):Dynamic;
	inline function get_self():Dynamic
		return (base != null) ? base : this;

	/**
	 * For scripts attached to an object that isn't of the class they extend: an object of that class, which has the rest of what the script expects.
	 * See `IHxcMixin`.
	 */
	public var mixin(default, null):Dynamic = null;

	public var interp(default, null):HxcInterp;
	public var superProxy(default, null):HxcSuper;

	var chain:Array<HxcClass>; //the class and the script classes it extends, starting from the class itself
	var fields:Map<String, Dynamic> = [];
	var properties:Map<String, VarDecl> = []; //variables with a getter or a setter
	var methods:Array<Map<String, Dynamic>> = []; //for each class of the chain
	var presetBase:Dynamic;
	var withMixin:Bool;
	var baseFields:Map<String, Bool> = null;
	var baseFieldsKnown:Bool = false;
	static var classFields:Map<String, Map<String, Bool>> = []; //(the `baseFields` of each class, never changed once made)
	var mixinFields:Map<String, Bool> = null;
	var inAccessor:Map<String, Bool> = [];

	@:allow(hxc.HxcRuntime)
	@:allow(hxc.HxcInterp)
	function new(cls:HxcClass, args:Array<Dynamic>, ?presetBase:Dynamic, withMixin:Bool = false)
	{
		this.cls = cls;
		this.presetBase = presetBase;
		this.withMixin = withMixin;
		chain = cls.getChain();
		interp = new HxcInterp(cls, this);
		superProxy = new HxcSuper(this);

		for (level => curClass in chain)
		{
			var levelMethods:Map<String, Dynamic> = [];
			methods.push(levelMethods);

			for (field in curClass.decl.fields)
			{
				if(field.access.contains(AStatic)) continue;

				switch(field.kind)
				{
					case KFunction(func):
						levelMethods.set(field.name, interp.makeFunction(func, level, field.name));
					case KVar(decl):
						if(decl.get == 'get' || decl.set == 'set') properties.set(field.name, decl);
				}
			}
		}

		// Variables get their starting values before the constructor runs, the ones of the classes it extends first
		var level:Int = chain.length - 1;
		while(level >= 0)
		{
			for (field in chain[level].decl.fields)
			{
				if(field.access.contains(AStatic)) continue;

				switch(field.kind)
				{
					case KVar(decl):
						interp.level = level;
						var empty:Dynamic = FlowInterp.typedEmptyMap(decl.expr, decl.type); //(`var list:Map<String, Int> = [];`)
						fields.set(field.name, (empty != null) ? empty : ((decl.expr != null) ? interp.evaluate(decl.expr) : null));
					default:
				}
			}
			level--;
		}
		interp.level = 0;

		if(!callConstructor(0, args)) constructBase(args);
		if(base == null) constructBase(args); //its constructor never called super()
	}

	// Runs the first constructor found from a class of the chain on, returns false if there's none
	function callConstructor(fromLevel:Int, args:Array<Dynamic>):Bool
	{
		for (level in fromLevel...chain.length)
		{
			var constructor:Dynamic = methods[level].get('new');
			if(constructor == null) continue;

			Reflect.callMethod(null, constructor, args);
			return true;
		}
		return false;
	}

	@:allow(backend.VSliceScripts)
	function releaseDestroyedSongSprites(added:haxe.ds.ObjectMap<Dynamic, Bool>):Void
	{
		for (name => value in fields)
		{
			var sprite = Std.downcast(value, flixel.FlxSprite);
			// (destroyed: it has no `scale` anymore. Not `colorTransform`, which flixel 6 keeps)
			if(sprite != null && sprite.scale == null && added.exists(sprite))
				fields.set(name, null);
		}
	}

	/**
	 * Puts, where the object keeps one of `swap`'s keys (its fields, and the arrays and maps in them), the value that key has. What it
	 * replaced is added to `undo`, to put it back.
	 */
	@:allow(backend.VSliceScripts)
	function swapKept(swap:haxe.ds.ObjectMap<Dynamic, Dynamic>, undo:Array<Void->Void>):Void
	{
		for (name in fields.keys())
		{
			var value:Dynamic = fields.get(name);
			if(value == null) continue;
			if(swap.exists(value))
			{
				fields.set(name, swap.get(value));
				undo.push(() -> fields.set(name, value));
			}
			else swapKeptIn(value, swap, undo, 2);
		}
	}

	static function swapKeptIn(holder:Dynamic, swap:haxe.ds.ObjectMap<Dynamic, Dynamic>, undo:Array<Void->Void>, depth:Int):Void
	{
		if(depth < 0 || holder == null) return;
		if(Std.isOfType(holder, Array))
		{
			var list:Array<Dynamic> = cast holder;
			for (i in 0...list.length)
			{
				var value:Dynamic = list[i];
				if(value == null) continue;
				if(swap.exists(value))
				{
					list[i] = swap.get(value);
					undo.push(() -> list[i] = value);
				}
				else swapKeptIn(value, swap, undo, depth - 1);
			}
		}
		else if(Std.isOfType(holder, haxe.Constraints.IMap))
		{
			var map:haxe.Constraints.IMap<Dynamic, Dynamic> = cast holder;
			for (key in [for (key in map.keys()) key])
			{
				var value:Dynamic = map.get(key);
				if(value == null) continue;
				if(swap.exists(value))
				{
					map.set(key, swap.get(value));
					undo.push(() -> map.set(key, value));
				}
				else swapKeptIn(value, swap, undo, depth - 1);
			}
		}
	}

	// Functions of the object the script is running through `super`, see inSuperCall()
	var superCalls:Array<String> = [];

	/**
	 * If the object's own version of a function is being run because the script asked for it (`super.thing()`).
	 * Objects that send their functions to the script check this, to not send it there again.
	 */
	public inline function inSuperCall(name:String):Bool
	{
		return superCalls.length > 0 && superCalls.contains(name);
	}

	@:noCompletion
	public function callSuper(target:Dynamic, func:Dynamic, name:String, args:Array<Dynamic>):Dynamic
	{
		superCalls.push(name);

		var result:Dynamic = null;
		try
		{
			result = Reflect.callMethod(target, func, args);
		}
		catch(error:haxe.Exception)
		{
			superCalls.pop();
			throw error;
		}
		superCalls.pop();
		return result;
	}

	/**
	 * The class at a position of the chain: 0 is the object's own, the rest are the script classes it extends.
	 */
	public function getClassAt(level:Int):HxcClass
	{
		return (level >= 0 && level < chain.length) ? chain[level] : cls;
	}

	/**
	 * `super(...)` called by the constructor of one of the chain's classes.
	 */
	public function callSuperConstructor(level:Int, args:Array<Dynamic>):Void
	{
		if(!callConstructor(level + 1, args)) constructBase(args);
	}

	function constructBase(args:Array<Dynamic>):Void
	{
		if(base != null) return;

		if(presetBase != null)
		{
			base = presetBase;
			if(withMixin) makeMixin(args);
		}
		else
		{
			var native:Class<Dynamic> = cls.getNativeSuper();
			if(native == null)
			{
				var root:HxcClass = chain[chain.length - 1];
				if(root.superName != null) throw 'The class "${root.superName}" that "${root.name}" extends does not exist on this engine';
				return;
			}
			var scripted:Class<Dynamic> = HxcRuntime.scriptedBases.get(Type.getClassName(native));
			base = HxcInterp.smoothByDefault(() -> Type.createInstance((scripted != null) ? scripted : native, args));
		}

		if(base != null) HxcRuntime.attach(base, this);
	}

	function makeMixin(args:Array<Dynamic>):Void
	{
		var native:Class<Dynamic> = cls.getNativeSuper();
		if(native == null || Std.isOfType(presetBase, native)) return;

		var created:Dynamic = Type.createInstance(native, args);
		if(!Std.isOfType(created, IHxcMixin)) return;

		mixin = created;
		cast(created, IHxcMixin).attachTo(presetBase);
		if(Std.isOfType(created, IHxcScripted)) cast(created, IHxcScripted).__hxc = this; //what it calls on itself goes through the script
	}

	// Fields the class the script extends has in its own way where the engine's object it's attached to has one of the same name, which
	// is the class' then (its static `MIXIN_OWN`, see `IHxcMixin`): a V-Slice character's `animOffsets` are two numbers, Psych's are
	// all of its animations' (a script that set them to `[0, 0]` left the character without any, which crashed the game)
	function mixinOwns(name:String):Bool
	{
		if(mixin == null) return false;
		if(mixinOwnFields == null)
		{
			// (static: on the class that has it, which the mixin's class may extend)
			var own:Array<String> = null;
			var cls:Class<Dynamic> = Type.getClass(mixin);
			while(own == null && cls != null)
			{
				own = Reflect.field(cls, 'MIXIN_OWN');
				cls = Type.getSuperClass(cls);
			}
			mixinOwnFields = (own != null) ? own : [];
		}
		return mixinOwnFields.contains(name);
	}
	var mixinOwnFields:Array<String> = null;

	function hasMixinField(name:String):Bool
	{
		if(mixin == null) return false;

		if(mixinFields == null)
		{
			mixinFields = [];
			for (field in Type.getInstanceFields(Type.getClass(mixin)))
			{
				mixinFields.set(field, true);
				if(StringTools.startsWith(field, 'get_')) mixinFields.set(field.substr(4), true);
			}
		}
		return mixinFields.exists(name);
	}

	// ------------------------------------------------------------------------------------------
	// Members
	// ------------------------------------------------------------------------------------------

	/**
	 * The script's own function with that name, looking from a class of the chain on. Null if none of them has it.
	 */
	public function findMethod(name:String, fromLevel:Int = 0):Dynamic
	{
		for(level in fromLevel...methods.length)
		{
			if(adopted != null)
			{
				var levelMethods = adopted.get(level);

				if(levelMethods != null)
				{
					var given:Dynamic = levelMethods.get(name);

					if(given != null)
						return given;
				}
			}

			var method:Dynamic = methods[level].get(name);

			if(method != null)
				return method;
		}

		return null;
	}

	/**
	 * The object of the same module made after this one, when the scripts of a menu are loaded again for the next one (see
	 * `backend.VSliceScripts.startMenu()`): on V-Slice a module is one object for the whole game. Its functions run on that one
	 * from then on, see `passTo()`.
	 */
	public var successor(default, null):HxcInstance = null;
	var adopted:Map<Int, Map<String, Dynamic>> = null; //(by "level|name": the functions older objects of this module gave out)

	/**
	 * This module's object is replaced by `next` (the same module, with its variables, see `VSliceScripts.recallModule()`). On
	 * V-Slice it's the same object: what this one gave out (a function given to `FlxG.signals.preUpdate`, a timer's) runs on `next`
	 * from now on, and `next` gives out those same functions, so a signal it takes one out of finds it. VS Fliqpy's title screen
	 * hooked itself to `preUpdate`, was replaced before it was told the title was left, and took every ENTER from the menus.
	 */
	public function passTo(next:HxcInstance):Void
	{
		if(next == null || next == this ||
			next.cls == null || cls == null ||
			next.cls.name != cls.name)
			return;

		successor = next;

		for(level in 0...methods.length)
		{
			var oldLevel = adopted != null
				? adopted.get(level) : null;

			for(name => method in methods[level])
			{
				if(name == 'new') continue;

				var given:Dynamic =
					oldLevel != null && oldLevel.exists(name)
					? oldLevel.get(name) : method;

				if(level < next.methods.length &&
					next.methods[level].exists(name))
				{
					if(next.adopted == null)
						next.adopted = [];

					var nextLevel = next.adopted.get(level);

					if(nextLevel == null)
					{
						nextLevel = new Map<String, Dynamic>();
						next.adopted.set(level, nextLevel);
					}

					nextLevel.set(name, given);
				}
			}
		}

		adopted = null;
	}

	/**
	 * The newest object of this module (see `passTo()`), which its functions run on.
	 */
	public function newest():HxcInstance
	{
		var target:HxcInstance = this;
		while(target.successor != null) target = target.successor;
		return target;
	}

	// Runs this object's own version of a function (what an older object's version of it does, see HxcInterp.makeFunction())
	@:allow(hxc.HxcInterp)
	function callOwn(level:Int, name:String, args:Array<Dynamic>):Dynamic
	{
		var method:Dynamic = (level < methods.length) ? methods[level].get(name) : null;
		return (method != null) ? Reflect.callMethod(null, method, args) : null;
	}

	public inline function hasMethod(name:String):Bool
	{
		return findMethod(name) != null;
	}

	/**
	 * If the compiled class (.cppia) this one stands for has its own version of a function: one it adds, or one it replaces (see
	 * `HxcClass.compiled`). Those aren't the script's (`hasMethod()`): what the engine sends to the script of a character, which goes to
	 * the character's own when the script doesn't have it, asks this too (`hasOwn()`).
	 * (hxcpp names the functions of the engine's classes by their names, "onNoteMiss", and the compiled ones "function")
	 */
	public function compiledHas(name:String):Bool
	{
		if(cls.compiled == null) return false;
		var target:Dynamic = (mixin != null) ? mixin : base;
		if(target == null) return false;
		if(compiledFunctions == null) compiledFunctions = [];
		var known:Null<Bool> = compiledFunctions.get(name);
		if(known == null)
		{
			var func:Dynamic = Reflect.field(target, name);
			known = Reflect.isFunction(func) && Std.string(func) == 'function';
			compiledFunctions.set(name, known);
		}
		return known;
	}
	var compiledFunctions:Map<String, Bool> = null;

	/**
	 * If the script has its own version of a function: its script's, or its compiled class' (`compiledHas()`).
	 */
	public inline function hasOwn(name:String):Bool
		return hasMethod(name) || compiledHas(name);

	public function hasBaseField(name:String):Bool
	{
		if(base == null) return false;

		if(baseFields == null)
		{
			baseFields = [];
			baseFieldsKnown = false;
			var baseClass:Class<Dynamic> = Type.getClass(base);
			var className:String = (baseClass != null) ? Type.getClassName(baseClass) : null;
			var known:Map<String, Bool> = (className != null) ? classFields.get(className) : null;
			if(known != null)
			{
				baseFields = known;
				baseFieldsKnown = true;
			}
			else if(baseClass != null)
			{
				for (field in Type.getInstanceFields(baseClass))
				{
					baseFields.set(field, true);
					// (a property without a variable of its own only has its getter: it's here by its name as well. Making the text
					// "get_name" to look for it on every name a script used was most of what reading one took)
					if(StringTools.startsWith(field, 'get_')) baseFields.set(field.substr(4), true);
					baseFieldsKnown = true;
				}

				// (and what the engine gives objects of its class that they don't have, see `HxcRuntime.memberGetters`: a script
				// asks for it by its name alone too, `_data` of a character)
				var names:Array<String> = [];
				var cls:Class<Dynamic> = baseClass;
				while(cls != null)
				{
					names.push(Type.getClassName(cls));
					cls = Type.getSuperClass(cls);
				}
				for (name => byClass in HxcRuntime.memberGetters)
					for (className in names)
						if(byClass.exists(className))
						{
							baseFields.set(name, true);
							break;
						}
				// (the same for every object of the class: a script that makes sprites during a song went through hundreds of names for
				// each one. A compiled script's class can be another one with that name the next time)
				if(baseFieldsKnown && !funkin.modding.CppiaScripts.exists(className)) classFields.set(className, baseFields);
			}
		}

		// (a base with no class fields known, an anonymous object, is asked directly. That's known once: asking the map if it was
		// empty on every lookup made a list of all its names each time, the most time scripts took in a song)
		return baseFields.exists(name) || (!baseFieldsKnown && Reflect.hasField(base, name));
	}

	/**
	 * If the script or its base have something with that name.
	 */
	/**
	 * The variables of the object that have a plain value on them (a number, a text, true or false), by their names.
	 */
	public function plainFields():Map<String, Dynamic>
	{
		var found:Map<String, Dynamic> = [];
		for (name => value in fields)
		{
			if(properties.exists(name)) continue;
			if(Std.isOfType(value, Bool) || Std.isOfType(value, Float) || Std.isOfType(value, String)) found.set(name, value);
		}
		return found;
	}

	/**
	 * Gives the object's variables the values they're given here, the ones it has.
	 */
	public function restoreFields(values:Map<String, Dynamic>):Void
	{
		for (name => value in values)
			if(fields.exists(name) && !properties.exists(name))
				fields.set(name, value);
	}

	public function hasScriptMember(name:String):Bool return fields.exists(name) || properties.exists(name) || hasMethod(name);

	public function hasMember(name:String):Bool
	{
		return fields.exists(name) || findMethod(name) != null || hasBaseField(name) || hasMixinField(name);
	}

	/**
	 * What a variable of the script has when it's a plain one (no getter), most of what scripts read. Null for everything else.
	 */
	public function plainField(name:String):Dynamic
	{
		var own:Dynamic = fields.get(name);
		return (own != null && !properties.exists(name)) ? own : null;
	}

	public function getField(name:String):Dynamic
	{
		var own:Dynamic = plainField(name);
		if(own != null) return own;

		var property:VarDecl = properties.get(name);
		if(property != null && property.get == 'get' && !inAccessor.exists(name))
		{
			var getter:Dynamic = findMethod('get_$name');
			if(getter != null)
			{
				inAccessor.set(name, true);
				var value:Dynamic = null;
				try
				{
					value = Reflect.callMethod(null, getter, []);
				}
				catch(e:Dynamic)
				{
					inAccessor.remove(name);
					throw e;
				}
				inAccessor.remove(name);
				return value;
			}
		}

		if(fields.exists(name)) return fields.get(name);

		var method:Dynamic = findMethod(name);
		if(method != null) return method;

		// What Polymod gives to every scripted object, for scripts to reach each other's things
		switch(name)
		{
			case 'scriptGet': return function(field:String):Dynamic return getField(field);
			case 'scriptSet': return function(field:String, value:Dynamic):Dynamic return setField(field, value);
			case 'scriptCall': return function(func:String, ?args:Array<Dynamic>):Dynamic return call(func, args);
			case 'scriptHas': return function(field:String):Bool return hasMember(field) || findMethod(field) != null;

			// (the object of the class being extended: on Polymod the script's own `this` isn't one the game can take)
			case 'superClass': return base;
		}

		if(base == null) return null;
		if(mixinOwns(name)) return Reflect.getProperty(mixin, name);

		var value:Dynamic = HxcRuntime.readMember(base, name);
		if(value == null) value = HxcRuntime.getExtra(base, name);
		if(value == null && mixin != null && !hasBaseField(name) && hasMixinField(name)) value = Reflect.getProperty(mixin, name);
		return (value != null) ? value : HxcRuntime.getLibraryExtra(base, name);
	}

	public function setField(name:String, value:Dynamic):Dynamic
	{
		var property:VarDecl = properties.get(name);
		if(property != null && property.set == 'set' && !inAccessor.exists(name))
		{
			var setter:Dynamic = findMethod('set_$name');
			if(setter != null)
			{
				inAccessor.set(name, true);
				var result:Dynamic = null;
				try
				{
					result = Reflect.callMethod(null, setter, [value]);
				}
				catch(e:Dynamic)
				{
					inAccessor.remove(name);
					throw e;
				}
				inAccessor.remove(name);
				return result;
			}
		}

		if(fields.exists(name) || base == null) fields.set(name, value);
		else if(mixinOwns(name)) Reflect.setProperty(mixin, name, value);
		else if(hasBaseField(name))
		{
			try Reflect.setProperty(base, name, value)
			catch(e:Dynamic)
			{
				// (something the engine's class only gives, which V-Slice's doesn't have: a stage's script that writes `game = ...` with no
				// `var` stopped there. It's a variable of the script from now on, so this only fails once)
				if(!baseFields.exists('get_' + name) || baseFields.exists('set_' + name)) throw e;
				fields.set(name, value);
			}
		}
		else if(hasMixinField(name)) Reflect.setProperty(mixin, name, value);
		else
		{
			// not declared by the script and not something its base has: kept where the engine can find it too (Stage.add() reads "zIndex")
			fields.set(name, value);
			HxcRuntime.setExtra(base, name, value);
		}
		return value;
	}

	/** If a function is being run by `call()`: the engine asking for it, not something that kept the function (see `HxcRuntime.resting`). */
	public static var asked(default, null):Bool = false;

	/**
	 * Calls a function of the object: the script's if it has it, the base's otherwise.
	 * Errors are reported instead of thrown, in that case it returns null.
	 */
	public function call(name:String, ?args:Array<Dynamic>):Dynamic
	{
		if(args == null) args = [];
		#if mobile
		if(failing != null && failing.get(name) == FAIL_LIMIT)
		{
			// (it fails every time on this screen: left alone until the next one, see below)
			if(FlxG.state == failingOn) return null;
			failing.remove(name);
		}
		#end

		var result:Dynamic = null;
		var wasAsked:Bool = asked;
		asked = true;
		try
		{
			var method:Dynamic = findMethod(name);
			if(method != null) result = Reflect.callMethod(null, method, args);
			// (a compiled character's own functions are on the object along with the engine's character, which has them too: see `mixin`)
			else if(mixin != null && compiledHas(name)) result = Reflect.callMethod(mixin, Reflect.field(mixin, name), args);
			else
			{
				var func:Dynamic = (base != null) ? Reflect.field(base, name) : null;
				if(Reflect.isFunction(func)) result = Reflect.callMethod(base, func, args);
				else
				{
					func = (mixin != null) ? Reflect.field(mixin, name) : null;
					if(Reflect.isFunction(func)) result = Reflect.callMethod(mixin, func, args);
				}
			}
		}
		catch(e:Dynamic)
		{
			asked = wasAsked;
			HxcRuntime.reportError(cls.name, name, e);
			#if mobile
			countFailure(name);
			#end
			return null;
		}
		asked = wasAsked;
		#if mobile
		if(failing != null && failing.exists(name)) failing.remove(name); //(only the ones that fail every time in a row)
		#end
		return result;
	}

	#if mobile
	/*
	 * On phones an error is slow (the C++ exception behind it takes hundreds of ms to go through the interpreter), and a function of a
	 * script that fails every frame (a menu module's `onUpdate()` reading something the engine's screen doesn't have) takes the game down
	 * to a few frames per second. One that failed this many times in a row is not called again until the screen changes, and that's
	 * written down among the warnings. Computers aren't slowed down by it: there it keeps being called, like on V-Slice.
	 */
	static inline final FAIL_LIMIT:Int = 30;
	var failing:Map<String, Int> = null;
	var failingOn:flixel.FlxState = null;

	function countFailure(name:String):Void
	{
		if(failing == null) failing = [];
		if(failingOn != FlxG.state)
		{
			failingOn = FlxG.state;
			failing.clear();
		}
		var times:Int = (failing.exists(name) ? failing.get(name) : 0) + 1;
		failing.set(name, times);
		if(times == FAIL_LIMIT)
		{
			var message:String = '${cls.name}.$name() failed on every frame, it was stopped until the next screen (on phones each error is slow)';
			trace(message);
			#if HSCRIPT_ALLOWED
			backend.VSliceScripts.warn(message);
			#end
		}
	}
	#end

	public function toString():String
	{
		return 'HxcInstance(${cls.name})';
	}
}

/**
 * What `super` is inside of a script: `super.something()` runs what the class being extended has, skipping the script's own.
 */
class HxcSuper
{
	public var instance(default, null):HxcInstance;

	public function new(instance:HxcInstance)
	{
		this.instance = instance;
	}

	// ("__super_update" for "update": the same few on every frame)
	static var superNames:Map<String, String> = [];
	static function superName(name:String):String
	{
		var known:String = superNames.get(name);
		if(known == null) superNames.set(name, known = '__super_$name');
		return known;
	}

	/**
	 * A member of what the class at a level of the chain extends.
	 */
	public function getField(name:String, level:Int):Dynamic
	{
		var method:Dynamic = instance.findMethod(name, level + 1);
		if(method != null) return method;

		var base:Dynamic = instance.base;
		if(base == null) return null;

		// Classes of the engine that send their own functions to the script have a "__super_(name)" with what the function really does,
		// calling the function itself from the script would run the script again
		var func:Dynamic = Reflect.field(base, superName(name));
		if(!Reflect.isFunction(func)) func = Reflect.getProperty(base, name);
		if(Reflect.isFunction(func))
		{
			var me:HxcInstance = instance;
			return Reflect.makeVarArgs(function(args:Array<Dynamic>) return me.callSuper(base, func, name, args));
		}

		// what the object the script is attached to doesn't have is on the object of the class the script really extends
		var mixin:Dynamic = instance.mixin;
		if(func != null || mixin == null) return func;

		var mixinFunc:Dynamic = Reflect.getProperty(mixin, name);
		if(!Reflect.isFunction(mixinFunc)) return mixinFunc;

		return Reflect.makeVarArgs(function(args:Array<Dynamic>) return Reflect.callMethod(mixin, mixinFunc, args));
	}
}
#end
