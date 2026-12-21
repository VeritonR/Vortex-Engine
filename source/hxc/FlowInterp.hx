package hxc;

import crowplexus.hscript.Expr;
import crowplexus.hscript.Interp;
import crowplexus.hscript.Tools;

/**
 * The script interpreter (the one of HScript and of V-Slice's scripts) with `return`, `break` and `continue` done without exceptions.
 *
 * The library throws one for each of them, and catches it where it's handled (the function, the loop). On a computer that's quick,
 * on a phone it isn't: an exception there goes back through every function of the interpreter one by one, a third of a second for a
 * `return` on a slow phone. A script that returns from a function called every frame (V-Slice's characters do) left the game at a
 * few frames a second. Here they leave a mark instead (`flow`), and each block, loop and function stops at it and hands it up,
 * until the one it's for.
 *
 * The same goes for loops over a range (`for (i in 0...10)`): the library asks every value for its iterator in a try, and a range
 * has none, so every one of those loops threw an exception before it began.
 */
class FlowInterp extends Interp
{
	// What a return, break or continue reached left to do (0: nothing, the code goes on)
	var flow:Int = 0;
	static inline final BREAK:Int = 1;
	static inline final CONTINUE:Int = 2;
	static inline final RETURN:Int = 3;

	/**
	 * The empty map a declaration with a Map type starts with when it's given `[]` (`var list:Map<String, Int> = [];`), as Haxe and
	 * Polymod do (its `exprWithType`): Int keys make an IntMap, String keys a StringMap, the others an ObjectMap. Null when it isn't one
	 * (then `[]` is an empty array, as without the type).
	 */
	public static function typedEmptyMap(value:Expr, type:CType):Dynamic
	{
		if(value == null || type == null) return null;
		switch(Tools.expr(value))
		{
			case EArrayDecl(items) if(items.length == 0):
			default: return null;
		}
		switch(type)
		{
			case CTPath(path) if(path.name == 'Map' || path.sub == 'Map'):
				var key:String = null;
				if(path.params != null && path.params.length > 0)
					switch(path.params[0])
					{
						case CTPath(keyPath): key = keyPath.name;
						default:
					}
				return switch(key)
				{
					case 'Int': new Map<Int, Dynamic>();
					case 'String': new Map<String, Dynamic>();
					default: new haxe.ds.ObjectMap<Dynamic, Dynamic>();
				}
			default:
				return null;
		}
	}

	override public function expr(e:Expr):Dynamic
	{
		switch(Tools.expr(e))
		{
			// `var list:Map<String, Int> = [];` (see `typedEmptyMap()`)
			case EVar(name, type, value, isConst) if(type != null && value != null && Tools.expr(value).match(EArrayDecl([]))):
				var empty:Dynamic = typedEmptyMap(value, type);
				if(empty == null) return super.expr(e);
				declared.push({n: name, old: locals.get(name)});
				locals.set(name, {r: empty, const: (isConst == true)});
				return null;

			case EReturn(value):
				#if hscriptPos curExpr = e; #end
				var result:Dynamic = (value == null) ? null : expr(value);
				if(flow != 0) return null; //(something in the value itself stopped already)
				returnValue = result;
				flow = RETURN;
				return null;

			case EBreak:
				flow = BREAK;
				return null;

			case EContinue:
				flow = CONTINUE;
				return null;

			case EBlock(exprs):
				#if hscriptPos curExpr = e; #end
				var old:Int = declared.length;
				var result:Dynamic = null;
				for (item in exprs)
				{
					result = expr(item);
					if(flow != 0) break;
				}
				restore(old);
				return result;

			case EIf(econd, e1, e2):
				#if hscriptPos curExpr = e; #end
				var condition:Dynamic = expr(econd);
				if(flow != 0) return null;
				return (condition == true) ? expr(e1) : ((e2 == null) ? null : expr(e2));

			case ETernary(econd, e1, e2):
				#if hscriptPos curExpr = e; #end
				var condition:Dynamic = expr(econd);
				if(flow != 0) return null;
				return (condition == true) ? expr(e1) : expr(e2);

			case ESwitch(value, cases, def):
				#if hscriptPos curExpr = e; #end
				var val:Dynamic = expr(value);
				if(flow != 0) return null;
				var old:Int = declared.length;
				for (c in cases)
				{
					for (v in c.values)
					{
						var mark:Int = boundNames.length;
						if(!caseMatches(v, val))
						{
							boundNames.resize(mark);
							boundValues.resize(mark);
							continue;
						}
						// what the pattern took (`case Green(amount)`) is a variable of the case, the guard (`if (...)`) sees it too
						for (index in mark...boundNames.length)
						{
							declared.push({n: boundNames[index], old: locals.get(boundNames[index])});
							locals.set(boundNames[index], {r: boundValues[index], const: false});
						}
						boundNames.resize(mark);
						boundValues.resize(mark);
						if(c.ifExpr != null && expr(c.ifExpr) != true)
						{
							restore(old);
							continue;
						}
						var result:Dynamic = expr(c.expr);
						restore(old);
						return result;
					}
				}
				return (def == null) ? null : expr(def);

			// `static var` inside of a function (see HxcParser): the same variable every time it's reached, for every object of the class
			case EMeta(name, _, declaration) if(name == STATIC_LOCAL):
				switch(Tools.expr(declaration))
				{
					case EVar(name, type, value, isConst):
						var shared:LocalVar = staticLocals.get(declaration);
						if(shared == null)
						{
							var empty:Dynamic = typedEmptyMap(value, type);
							shared = {r: (empty != null) ? empty : ((value == null) ? null : expr(value)), const: (isConst == true)};
							staticLocals.set(declaration, shared);
						}
						declared.push({n: name, old: locals.get(name)});
						locals.set(name, shared);
						return null;
					default:
				}

			case ETry(body, name, _, ecatch):
				#if hscriptPos curExpr = e; #end
				var old:Int = declared.length;
				var oldTry:Bool = inTry;
				try
				{
					inTry = true;
					var result:Dynamic = expr(body);
					restore(old);
					inTry = oldTry;
					return result;
				}
				catch(err:Dynamic)
				{
					backend.FrameProfile.count('caught by a try of a script: ' + Std.string(err).substr(0, 120));
					restore(old);
					inTry = oldTry;
					flow = 0; //(what was going on in the try was left by the error)
					declared.push({n: name, old: locals.get(name)});
					locals.set(name, {r: err, const: false});
					var result:Dynamic = expr(ecatch);
					restore(old);
					return result;
				}

			default:
		}
		return super.expr(e);
	}

	/**
	 * If a value of a `case` is the value of the switch. `case 'bf' | 'boyfriend':` is one of a few: the library read it as the bits
	 * of both put together (no text ever matched it, and `case 1 | 2:` matched 3).
	 */
	function caseMatches(pattern:Expr, value:Dynamic):Bool
	{
		switch(Tools.expr(pattern))
		{
			case EIdent("_"):
				return true; //(anything: the library also makes it the default)
			case EBinop("|", first, second):
				var mark:Int = boundNames.length;
				if(caseMatches(first, value)) return true;
				boundNames.resize(mark);
				boundValues.resize(mark);
				return caseMatches(second, value);
			case EParent(inner):
				return caseMatches(inner, value);

			// The patterns of Haxe, which Polymod reads since V-Slice 0.9: what they take out of the value is kept in `boundNames` and
			// `boundValues`, and becomes variables of the case when it matches (see ESwitch)

			// `case amount:` (or `case var amount:`) is anything, with its value in that variable. A name the script already has
			// (`case maxScore:`) is still that name's value, the way it was before: scripts were written for that
			case EVar(name, _, _, _):
				bind(name, value);
				return true;
			case EIdent(name) if(isCapture(name)):
				bind(name, value);
				return true;

			// `case Green(amount):` and `case Red:`, the constructor of an enum, by its name: a script's enums and the engine's
			case ECall(constructor, params) if(isEnumValue(value)):
				var name:String = switch(Tools.expr(constructor))
				{
					case EIdent(id): id;
					case EField(_, f, _): f;
					default: null;
				}
				if(name == null || name != enumName(value)) return false;
				var args:Array<Dynamic> = enumArgs(value);
				if(args.length != params.length) return false;
				for (index in 0...params.length)
					if(!caseMatches(params[index], args[index])) return false;
				return true;
			case EIdent(name) if(isEnumValue(value) && name.charCodeAt(0) >= 'A'.code && name.charCodeAt(0) <= 'Z'.code && !isKnownName(name)):
				return name == enumName(value) && enumArgs(value).length == 0;

			// `case [first, 2]:`, an array of that many values, each matching its pattern
			case EArrayDecl(items):
				if(value == null || !Std.isOfType(value, Array)) return false;
				var array:Array<Dynamic> = value;
				if(array.length != items.length) return false;
				for (index in 0...items.length)
					if(!caseMatches(items[index], array[index])) return false;
				return true;

			// `case {name: 'bf', x: x}:`, an object with those fields
			case EObject(fields):
				if(value == null || !Reflect.isObject(value) || Std.isOfType(value, String)) return false;
				for (field in fields)
					if(!caseMatches(field.e, get(value, field.name))) return false;
				return true;

			// `case value.length => 3:`, the value given to something, and what that gives matching a pattern (`_` is the value)
			case EBinop("=>", extractor, result):
				var old:Int = declared.length;
				declared.push({n: '_', old: locals.get('_')});
				locals.set('_', {r: value, const: true});
				var extracted:Dynamic = expr(extractor);
				restore(old);
				return caseMatches(result, extracted);

			default:
				return sameValue(expr(pattern), value);
		}
	}

	// The variables the patterns of a case took (see caseMatches())
	var boundNames:Array<String> = [];
	var boundValues:Array<Dynamic> = [];

	inline function bind(name:String, value:Dynamic):Void
	{
		boundNames.push(name);
		boundValues.push(value);
	}

	// If a name in a pattern takes the value (a new variable), not one the script has: it starts with a small letter, like on Haxe
	function isCapture(name:String):Bool
	{
		if(name == 'null' || name == 'true' || name == 'false' || name == 'this' || name == 'super') return false;
		var first:Int = name.charCodeAt(0);
		if(!((first >= 'a'.code && first <= 'z'.code) || first == '_'.code)) return false;
		return !isKnownName(name);
	}

	/** If the script has something by this name, for the patterns of a switch (see isCapture()). */
	// (a local variable that's gone stays on the map with nothing: the library puts back what there was before it)
	function isKnownName(name:String):Bool
		return locals.get(name) != null || variables.exists(name);

	static inline function isEnumValue(value:Dynamic):Bool
		return value != null && (Reflect.isEnumValue(value) || Std.isOfType(value, crowplexus.hscript.Tools.EnumValue));

	static function enumName(value:Dynamic):String
	{
		if(Std.isOfType(value, crowplexus.hscript.Tools.EnumValue)) return (value:crowplexus.hscript.Tools.EnumValue).name;
		return Type.enumConstructor(value);
	}

	static function enumArgs(value:Dynamic):Array<Dynamic>
	{
		if(Std.isOfType(value, crowplexus.hscript.Tools.EnumValue)) return (value:crowplexus.hscript.Tools.EnumValue).getConstructorArgs();
		return Type.enumParameters(value);
	}

	// Two values the same for a case: the enum values of scripts are objects, two of the same constructor with the same values are equal
	static function sameValue(a:Dynamic, b:Dynamic):Bool
	{
		if(a == b) return true;
		if(a == null || b == null) return false;
		if(Std.isOfType(a, crowplexus.hscript.Tools.EnumValue) && Std.isOfType(b, crowplexus.hscript.Tools.EnumValue))
			return (a:crowplexus.hscript.Tools.EnumValue).compare(b);
		if(Reflect.isEnumValue(a) && Reflect.isEnumValue(b)) return Type.enumEq(a, b);
		return false;
	}

	/** The mark of a `static var` inside of a function (see HxcParser). */
	public static inline final STATIC_LOCAL:String = ':hxcStaticLocal';

	// The `static var`s of functions, by their declaration: the same for every object of the class, until the scripts are loaded again
	static var staticLocals:haxe.ds.ObjectMap<Dynamic, LocalVar> = new haxe.ds.ObjectMap();

	/** Lets go of the `static var`s of functions, when the scripts are loaded again. */
	public static function forgetStaticLocals():Void
		staticLocals = new haxe.ds.ObjectMap();

	// `i++` on a local variable: the library's own version never changes those (only the others), so `while(i < 10) i++;` never ended
	override function increment(e:Expr, prefix:Bool, delta:Int):Dynamic
	{
		switch(Tools.expr(e))
		{
			case EIdent(id):
				var local = locals.get(id);
				if(local == null) return super.increment(e, prefix, delta);
				#if hscriptPos curExpr = e; #end
				var value:Dynamic = local.r;
				var newValue:Dynamic = value + delta;
				if(local.const != true) local.r = newValue;
				else error(ECustom('Cannot reassign final, for constant expression -> ' + id));
				return prefix ? newValue : value;
			default:
		}
		return super.increment(e, prefix, delta);
	}

	// A function's body (and the script's own code): a return stops here, with its value
	override function exprReturn(e:Expr):Dynamic
	{
		var result:Dynamic = expr(e);
		var reached:Int = flow;
		flow = 0;
		switch(reached)
		{
			case RETURN:
				result = returnValue;
				returnValue = null;
			case BREAK:
				throw "Invalid break";
			case CONTINUE:
				throw "Invalid continue";
			default:
		}
		return result;
	}

	// (true if the loop has to end: a break, or a return that goes on up)
	inline function loopEnds():Bool
	{
		if(flow == 0) return false;
		if(flow == CONTINUE)
		{
			flow = 0;
			return false;
		}
		if(flow == BREAK) flow = 0;
		return true;
	}

	override function whileLoop(econd:Expr, e:Expr)
	{
		var old:Int = declared.length;
		while(expr(econd) == true)
		{
			expr(e);
			if(loopEnds()) break;
		}
		restore(old);
	}

	override function doWhileLoop(econd:Expr, e:Expr)
	{
		var old:Int = declared.length;
		do
		{
			expr(e);
			if(loopEnds()) break;
		}
		while(expr(econd) == true);
		restore(old);
	}

	override function forLoop(n:String, it:Expr, e:Expr)
	{
		var old:Int = declared.length;
		declared.push({n: n, old: locals.get(n)});
		var iterator:Iterator<Dynamic> = makeIterator(expr(it));
		while(iterator.hasNext())
		{
			locals.set(n, {r: iterator.next(), const: false});
			expr(e);
			if(loopEnds()) break;
		}
		restore(old);
	}

	// A value's iterator, or the value itself when it is one (a range, `0...10`): asked without a try, which threw for those
	override function makeIterator(v:Dynamic):Iterator<Dynamic>
	{
		if(v != null)
		{
			var getIterator:Dynamic = (Std.isOfType(v, Array) || Std.isOfType(v, haxe.Constraints.IMap)) ? null : Reflect.field(v, 'iterator');
			if(Std.isOfType(v, Array)) v = (v:Array<Dynamic>).iterator();
			else if(Std.isOfType(v, haxe.Constraints.IMap)) v = (v:haxe.Constraints.IMap<Dynamic, Dynamic>).iterator();
			else if(getIterator != null && Reflect.isFunction(getIterator)) v = Reflect.callMethod(v, getIterator, []);
		}
		if(v == null || v.hasNext == null || v.next == null)
			error(EInvalidIterator(v));
		return v;
	}
}
