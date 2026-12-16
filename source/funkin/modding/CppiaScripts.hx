package funkin.modding;

/** Classes exported by the manifests of the compiled mods participating in the current state. */
@:keep
#if (cpp && scriptable && MODS_ALLOWED)
@:build(backend.macro.CppiaRuntime.build())
@:cppFileCode('namespace hx { bool vortexCppiaExportActive(hx::Class cls) { return ::funkin::modding::CppiaScripts_obj::exportActive(cls); }
hx::Object *vortexCppiaScriptValue(hx::Object *value) { return (value && value->_hx_isInstanceOf(::objects::Character_obj::_hx_ClassId)) ? ::funkin::modding::CppiaScripts_obj::scriptValue(value).mPtr : value; }
hx::Object *vortexCppiaHostValue(hx::Object *value) { return (value && value->_hx_isInstanceOf(::funkin::play::character::BaseCharacter_obj::_hx_ClassId)) ? ::funkin::modding::CppiaScripts_obj::hostValue(value).mPtr : value; } }')
#end
class CppiaScripts
{
	static var active:Map<String, Class<Dynamic>> = [];
	static var origins:Map<String, String> = [];
	static var provided:Map<String, Bool> = [];
	@:noCompletion public static function exportActive(cls:Class<Dynamic>):Bool
		return cls != null && active.get(Type.getClassName(cls)) == cls;

	/**
	 * What compiled code and the game give each other where they don't have the same thing: a character is V-Slice's `BaseCharacter`
	 * for compiled code, typed by it (what it reads and calls on one goes straight to that class), and the game's own `Character` here.
	 * hxcpp calls these on what goes to the game's functions and comes back from them (only for those, see the live-classes patch).
	 */
	@:noCompletion public static function scriptValue(char:objects.Character):Dynamic
		return funkin.play.character.BaseCharacter.of(char);

	@:noCompletion public static function hostValue(facade:funkin.play.character.BaseCharacter):Dynamic
		return (facade.character != null) ? facade.character : facade;
	#if (cpp && scriptable && MODS_ALLOWED)
	// hxcpp keeps linked modules alive. Reuse their manifests across menus and retries.
	static var loaded:Map<String, Map<String, Class<Dynamic>>> = [];
	static var failures:Map<String, String> = [];
	#end

	@:allow(backend.VSliceScripts)
	static function reset():Void
	{
		active.clear();
		origins.clear();
	}

	@:allow(backend.VSliceScripts)
	@:allow(hxc.HxcRuntime)
	static function origin(name:String):String return origins.get(name);

	@:allow(backend.VSliceScripts)
	static function load(path:String):Void
	{
		#if (cpp && scriptable && MODS_ALLOWED)
		if(failures.exists(path)) throw failures[path];
		var exports = loaded[path];
		if(exports == null)
		{
			var bytes = sys.io.File.getBytes(path);
			try
			{
				var start = haxe.Timer.stamp();
				var data = backend.CppiaText.forHost(bytes);
				var parsed = haxe.Timer.stamp();
				var module = cpp.cppia.Module.fromData(data.getData());
				var linked = haxe.Timer.stamp();
				if(module == null) throw 'hxcpp could not link the module';
				var manifest = module.resolveClass('PolymodCppiaManifest');
				if(manifest == null) throw 'PolymodCppiaManifest is missing';
				module.boot();
				var names:Array<String> = Reflect.field(manifest, 'classes');
				var refs:Array<Class<Dynamic>> = Reflect.field(manifest, 'classRefs');
				if(names == null || refs == null || names.length != refs.length) throw 'Invalid manifest';
				exports = [];
				for(i in 0...names.length)
				{
					if(names[i] == null || refs[i] == null) throw 'Missing class at manifest index $i';
					exports.set(names[i], refs[i]);
				}
				loaded.set(path, exports);
				if(backend.DirectPlay.has('perf'))
					trace('MODTIME $path adapt=${Std.int(1000*(parsed-start))}ms link=${Std.int(1000*(linked-parsed))}ms boot=${Std.int(1000*(haxe.Timer.stamp()-linked))}ms');
			}
			catch(e:Dynamic)
			{
				failures.set(path, Std.string(e));
				throw e;
			}
		}
		for(name => cls in exports)
		{
			active.set(name, cls);
			origins.set(name, path);
			provided.set(name, true);
		}
		#end
	}

	@:allow(hxc.HxcRuntime)
	static function managed(name:String):Bool return provided.exists(name);

	public static function exists(clsName:String):Bool return active.exists(clsName);
	@:allow(funkin.play.PlayState)
	static function hasActiveClasses():Bool return active.iterator().hasNext();
	public static function list():Array<String> return [for(name in active.keys()) name];
	public static function resolve(clsName:String):Class<Dynamic> return active.get(clsName);

	public static function listExtending(clsPath:String):Array<String>
	{
		var result = [];
		for(name => cls in active)
		{
			var base = Type.getSuperClass(cls);
			while(base != null)
			{
				if(Type.getClassName(base) == clsPath)
				{
					result.push(name);
					break;
				}
				base = Type.getSuperClass(base);
			}
		}
		return result;
	}

	public static function create(clsName:String, ?args:Array<Dynamic>):Dynamic
	{
		var cls = resolve(clsName);
		if(cls != null)
			try return Type.createInstance(cls, args == null ? [] : args)
			catch(e:Dynamic) backend.VSliceScripts.warn('Could not construct $clsName: $e');
		return null;
	}

	public static function call(clsName:String, funcName:String, ?args:Array<Dynamic>):Dynamic
	{
		var cls = resolve(clsName);
		if(cls == null) return null;
		var func = Reflect.field(cls, funcName);
		return func == null ? null : Reflect.callMethod(cls, func, args == null ? [] : args);
	}

	public static function getField(clsName:String, fieldName:String):Dynamic
	{
		var cls = resolve(clsName);
		return cls == null ? null : Reflect.getProperty(cls, fieldName);
	}

	public static function setField(clsName:String, fieldName:String, value:Dynamic):Dynamic
	{
		var cls = resolve(clsName);
		if(cls == null) return null;
		Reflect.setProperty(cls, fieldName, value);
		return value;
	}
}
