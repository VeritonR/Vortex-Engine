package polymod.hscript;

#if HSCRIPT_ALLOWED
import hxc.HxcInstance;
import hxc.HxcRuntime;
import hxc.HxcRuntime.HxcClass;

/** Entry points emitted by Polymod's base class macro into compiled mod classes. */
@:keep
class PolymodScriptBridge
{
	static function instance(asc:Dynamic):HxcInstance
		return Std.isOfType(asc, HxcInstance) ? cast asc : HxcRuntime.getInstance(asc);

	static function scriptClass(name:String):HxcClass
	{
		if(name == null) return null;
		var cls = HxcRuntime.classes.get(name.substr(name.lastIndexOf('.') + 1));
		return cls != null && (cls.fullName == name || cls.name == name) ? cls : null;
	}

	public static function findScript(asc:Dynamic, funcName:String):Dynamic
	{
		var obj = instance(asc);
		return obj != null && obj.hasMethod(funcName) ? obj : null;
	}

	public static function findOverride(asc:Dynamic, skipAscFrom:Array<String>, funcName:String):Dynamic
	{
		if(skipAscFrom != null && skipAscFrom.contains(funcName)) return null;
		var obj = instance(asc);
		return obj != null && !obj.inSuperCall(funcName) && obj.hasMethod(funcName) ? obj : null;
	}

	public static function callOn(asc:Dynamic, funcName:String, funcArgs:Array<Dynamic>):Dynamic
		return callFunction(asc, funcName, funcArgs);

	public static function getScriptClassName(asc:Dynamic):String
	{
		var obj = instance(asc);
		return obj == null ? null : obj.cls.fullName;
	}

	public static function fieldExists(asc:Dynamic, name:String, onlyInScripts:Bool = false):Bool
	{
		var obj = instance(asc);
		return obj != null && (onlyInScripts ? obj.hasScriptMember(name) : obj.hasMember(name));
	}

	public static function fieldRead(asc:Dynamic, name:String, onlyInScripts:Bool = false):Dynamic
		return fieldExists(asc, name, onlyInScripts) ? instance(asc).getField(name) : null;

	public static function fieldWrite(asc:Dynamic, name:String, value:Dynamic, onlyInScripts:Bool = false):Dynamic
	{
		var obj = instance(asc);
		return obj == null || (onlyInScripts && !obj.hasScriptMember(name)) ? null : obj.setField(name, value);
	}

	public static function callFunction(asc:Dynamic, funcName:String, args:Array<Dynamic>):Dynamic
	{
		var obj = instance(asc);
		return obj == null ? null : obj.call(funcName, args);
	}

	public static function callSuperFunction(target:Dynamic, funcName:String, ?args:Array<Dynamic>):Dynamic
	{
		if(target == null) return null;
		var fn = Reflect.field(target, funcName);
		if(!Reflect.isFunction(fn)) return null;
		var obj = instance(target);
		if(args == null) args = [];
		return obj == null ? Reflect.callMethod(target, fn, args) : obj.callSuper(target, fn, funcName, args);
	}

	public static function listExtending(clsPath:String):Array<String>
	{
		var base:Class<Dynamic> = HxcRuntime.resolveImport(clsPath);
		var parent = scriptClass(clsPath);
		return [for(cls in HxcRuntime.classes)
			if((parent != null && cls != parent && cls.getChain().contains(parent))
				|| (base != null && Std.isOfType(base, Class) && cls.isSubclassOf(base))) cls.fullName];
	}

	public static function instantiate(clsName:String, underlyingClass:String, args:Array<Dynamic>):Dynamic
	{
		var cls = scriptClass(clsName);
		var obj = cls == null ? null : HxcRuntime.instantiate(cls, args);
		return obj == null ? null : obj.self;
	}

	public static function staticHas(clsName:String, name:String):Bool
	{
		var cls = scriptClass(clsName);
		return cls != null && cls.hasStatic(name);
	}

	public static function staticGet(clsName:String, name:String):Dynamic
		return staticHas(clsName, name) ? scriptClass(clsName).getStatic(name) : null;

	public static function staticSet(clsName:String, name:String, value:Dynamic):Dynamic
	{
		if(!staticHas(clsName, name)) return null;
		scriptClass(clsName).setStatic(name, value);
		return value;
	}

	public static function staticHasFunc(clsName:String, name:String):Bool
		return Reflect.isFunction(staticGet(clsName, name));

	public static function staticCall(clsName:String, name:String, args:Array<Dynamic>):Dynamic
	{
		var fn = staticGet(clsName, name);
		return Reflect.isFunction(fn) ? Reflect.callMethod(null, fn, args == null ? [] : args) : null;
	}
}
#end
