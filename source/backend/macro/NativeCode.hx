package backend.macro;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

/**
 * Puts C++ files of the project in the C++ of a class (`@:build(backend.macro.NativeCode.include([...]))`), as its `@:cppFileCode`:
 * code too long to keep inside of a Haxe string, kept as it is (backslashes, quotes...) in its own files, found on the class paths
 * like the Haxe ones ("backend/native/file.cpp" is in `source/`). The class is built again when one of them changes.
 */
class NativeCode
{
	public static macro function include(files:Array<String>):Array<Field>
	{
		var code:Array<String> = [];
		for (file in files)
		{
			var path:String = Context.resolvePath(file);
			code.push(sys.io.File.getContent(path));
			Context.registerModuleDependency(Context.getLocalModule(), path);
		}

		var local = Context.getLocalClass().get();
		local.meta.add(':cppFileCode', [macro $v{code.join('\n')}], Context.currentPos());
		return null;
	}
}
#end
