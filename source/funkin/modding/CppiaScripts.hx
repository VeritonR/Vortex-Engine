package funkin.modding;

/** Classes exported by the manifests of the compiled mods participating in the current state. */
@:keep
#if (cpp && scriptable && MODS_ALLOWED)
@:build(backend.macro.CppiaRuntime.build())
@:cppFileCode('namespace hx { bool vortexCppiaExportActive(hx::Class cls) { return ::funkin::modding::CppiaScripts_obj::exportActive(cls); }
hx::Object *vortexCppiaScriptValue(hx::Object *value) { return (value && value->_hx_isInstanceOf(::objects::Character_obj::_hx_ClassId)) ? ::funkin::modding::CppiaScripts_obj::scriptValue(value).mPtr : value; }
hx::Object *vortexCppiaHostValue(hx::Object *value) { return (value && value->_hx_isInstanceOf(::funkin::play::character::BaseCharacter_obj::_hx_ClassId)) ? ::funkin::modding::CppiaScripts_obj::hostValue(value).mPtr : value; }
int vortexCppiaRequiredArgs(::String owner, ::String field) { return ::funkin::modding::CppiaScripts_obj::requiredArgs(owner, field); } }')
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
	/**
	 * How many arguments a function of the game needs, for a module that passes fewer than it has (one compiled with a V-Slice whose
	 * version of the function has fewer, see `adaptOptionalArgument` in the live-classes patch): the ones after those are optional
	 * and get their default. -1 when every one is needed or the function isn't known. Looked for up the classes it extends.
	 */
	@:noCompletion public static function requiredArgs(owner:String, field:String):Int
	{
		#if HSCRIPT_ALLOWED
		if(optionalTable == null)
		{
			optionalTable = [];
			// (made after the game is typed, see hxc.ScriptTypesMacro)
			var types:Dynamic = Type.resolveClass('hxc.ScriptTypes');
			var listed:String = (types != null) ? Reflect.callMethod(types, Reflect.field(types, 'optionalArgs'), []) : null;
			if(listed != null) for(entry in listed.split(';'))
			{
				var colon:Int = entry.lastIndexOf(':');
				if(colon > 0) optionalTable.set(entry.substr(0, colon), Std.parseInt(entry.substr(colon + 1)));
			}
		}
		var cls:Class<Dynamic> = Type.resolveClass(owner);
		var name:String = owner;
		while(name != null)
		{
			var needed:Null<Int> = optionalTable.get(name + '.' + field);
			if(needed != null) return needed;
			if(cls == null) break;
			cls = Type.getSuperClass(cls);
			name = (cls != null) ? Type.getClassName(cls) : null;
		}
		#end
		return -1;
	}
	static var optionalTable:Map<String, Int> = null;

	#if (cpp && scriptable && MODS_ALLOWED)
	/*
	 * hxcpp keeps linked modules alive (this one can't unload them: the old code stays until the game closes). A module is used again
	 * across menus and retries while its file and the modules it uses are the same (V-Slice 0.9's Polymod: its content, then the
	 * modules it uses); a changed one is linked again and its classes replace the old ones.
	 */
	static var loaded:Map<String, LoadedModule> = [];
	// (a module that failed isn't tried again until its file changes)
	static var failures:Map<String, {stamp:String, error:String}> = [];
	static var linkCount:Int = 0;

	// The script API compiled modules are made for (V-Slice's `funkin_script`): the ones made for another only get a warning
	static inline final SCRIPT_VERSION_MIN:String = '0.8.0';
	static inline final SCRIPT_VERSION:String = '0.9.0';
	static inline final STAMP_PREFIX:String = 'polymod-cppia-stamp:';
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
		// (the size and date tell a file that didn't change without reading it)
		var stat = sys.FileSystem.stat(path);
		var stamp:String = stat.size + ':' + stat.mtime.getTime();
		var failed = failures.get(path);
		if(failed != null && failed.stamp == stamp) throw failed.error;
		failures.remove(path);

		var module:LoadedModule = loaded.get(path);
		var bytes:haxe.io.Bytes = null;
		if(module != null && module.stamp != stamp)
		{
			// (saved again: the same content is the same module)
			bytes = sys.io.File.getBytes(path);
			if(signatureOf(bytes) == module.signature) module.stamp = stamp;
		}
		if(module == null || module.stamp != stamp || !dependenciesUnchanged(module))
		{
			try
			{
				if(bytes == null) bytes = sys.io.File.getBytes(path);
				if(module != null) trace('[cppia] "$path" or a module it uses changed since it was linked, it is linked again');
				module = link(path, bytes, stamp);
			}
			catch(e:Dynamic)
			{
				failures.set(path, {stamp: stamp, error: Std.string(e)});
				throw e;
			}
		}
		for(name => cls in module.exports)
		{
			// (two modules giving the same class: the last one wins, as in V-Slice, but it is told)
			var other:String = origins.get(name);
			if(other != null && other != path)
				backend.VSliceScripts.warn('Compiled class "$name" is in both "$other" and "$path", the one from "$path" is used', true);
			active.set(name, cls);
			origins.set(name, path);
			provided.set(name, true);
		}
		#end
	}

	#if (cpp && scriptable && MODS_ALLOWED)
	static function link(path:String, bytes:haxe.io.Bytes, stamp:String):LoadedModule
	{
		if(bytes.length == 0) throw 'The file is empty, rebuild it with the current build command';
		var start = haxe.Timer.stamp();
		var data = backend.CppiaText.forHost(bytes);
		var parsed = haxe.Timer.stamp();
		var module = cpp.cppia.Module.fromData(data.getData());
		var linked = haxe.Timer.stamp();
		if(module == null) throw 'hxcpp could not link the module';
		var manifest = module.resolveClass('PolymodCppiaManifest');
		if(manifest == null) throw 'PolymodCppiaManifest is missing';
		module.boot();
		checkVersion(path, manifest);

		var names:Array<String> = Reflect.field(manifest, 'classes');
		var refs:Array<Class<Dynamic>> = Reflect.field(manifest, 'classRefs');
		if(names == null || refs == null || names.length != refs.length) throw 'Invalid manifest';
		// (nothing of a module is used unless all of it is right)
		var exports:Map<String, Class<Dynamic>> = [];
		for(i in 0...names.length)
		{
			if(names[i] == null || refs[i] == null) throw 'Missing class at manifest index $i';
			// (a class is known by its own name, the one its code and `exportActive` use)
			var name:String = Type.getClassName(refs[i]);
			if(name == null) throw 'The class at manifest index $i has no name';
			if(name != names[i]) backend.VSliceScripts.warn('Compiled script "$path" lists "${names[i]}" but gives "$name"', true);
			exports.set(name, refs[i]);
		}

		var made:LoadedModule = {
			stamp: stamp,
			signature: signatureOf(bytes),
			exports: exports,
			serial: ++linkCount,
			dependencies: dependenciesOf(path, bytes, exports)
		};
		loaded.set(path, made);
		if(backend.DirectPlay.has('perf'))
			trace('MODTIME $path adapt=${Std.int(1000*(parsed-start))}ms link=${Std.int(1000*(linked-parsed))}ms boot=${Std.int(1000*(haxe.Timer.stamp()-linked))}ms');
		return made;
	}

	static function signatureOf(bytes:haxe.io.Bytes):String
		return bytes.length + ':' + haxe.crypto.Crc32.make(bytes);

	// The modules linked before this one whose classes it names: when one of them is linked again, this one is too
	static function dependenciesOf(path:String, bytes:haxe.io.Bytes, own:Map<String, Class<Dynamic>>):Map<String, Int>
	{
		var found:Map<String, Int> = [];
		var text:String = bytes.getString(0, bytes.length, RawNative);
		for(otherPath => other in loaded)
		{
			if(otherPath == path) continue;
			for(name in other.exports.keys())
			{
				if(own.exists(name) || text.indexOf(name) < 0) continue;
				found.set(otherPath, other.serial);
				break;
			}
		}
		return found;
	}

	static function dependenciesUnchanged(module:LoadedModule):Bool
	{
		for(path => serial in module.dependencies)
		{
			var now:LoadedModule = loaded.get(path);
			if(now == null || now.serial != serial) return false;
		}
		return true;
	}

	// (V-Slice 0.9 only warns too: the module still loads)
	static function checkVersion(path:String, manifest:Class<Dynamic>):Void
	{
		var stamp:String = Reflect.field(manifest, 'scriptStamp');
		var version:String = (stamp != null && StringTools.startsWith(stamp, STAMP_PREFIX)) ? stamp.substr(STAMP_PREFIX.length) : Reflect.field(manifest, 'gameVersion');
		// (modules made before the stamp existed have neither)
		if(version == null) return;
		if(compareVersions(version, SCRIPT_VERSION_MIN) < 0 || compareVersions(version, SCRIPT_VERSION) > 0)
			backend.VSliceScripts.warn('Compiled script "$path" was made for the script API $version, this game takes $SCRIPT_VERSION_MIN to $SCRIPT_VERSION. '
				+ 'It will try to load, but might not work properly', true);
	}

	// Compares "major.minor.patch" (what comes after a "-" or "+" doesn't count)
	static function compareVersions(a:String, b:String):Int
	{
		var left:Array<String> = a.split('-')[0].split('+')[0].split('.');
		var right:Array<String> = b.split('-')[0].split('+')[0].split('.');
		for(i in 0...3)
		{
			var x:Null<Int> = Std.parseInt(i < left.length ? left[i] : '0');
			var y:Null<Int> = Std.parseInt(i < right.length ? right[i] : '0');
			if(x == null) x = 0;
			if(y == null) y = 0;
			if(x != y) return x < y ? -1 : 1;
		}
		return 0;
	}
	#end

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

#if (cpp && scriptable && MODS_ALLOWED)
private typedef LoadedModule =
{
	// Size and date of the file when it was read, and its size and checksum
	var stamp:String;
	var signature:String;
	var exports:Map<String, Class<Dynamic>>;
	// Which link this was, and the one of each module it uses (path => serial)
	var serial:Int;
	var dependencies:Map<String, Int>;
}
#end
