package backend;

#if (cpp && (windows || android || linux || mac))
@:build(backend.macro.NativeCode.include(['backend/native/script_directory.cpp']))
#end
class ScriptDirectory
{
	/** Script candidates and subfolders, in the same order as readDirectory. */
	public static function entries(prefix:String):Array<String>
	{
		#if (cpp && (windows || android || linux || mac))
		var entries:Array<String> = untyped __cpp__('vortex_scripts::list({0})', prefix);
		if(entries != null) return entries;
		#end
		#if sys
		if(sys.FileSystem.exists(prefix) && sys.FileSystem.isDirectory(prefix))
			return [for(file in sys.FileSystem.readDirectory(prefix))
				sys.FileSystem.isDirectory(prefix + file) ? file + '/' : file];
		#end
		return [];
	}
}
