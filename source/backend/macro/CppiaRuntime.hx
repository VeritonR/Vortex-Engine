package backend.macro;

#if macro
import haxe.io.Path;
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;
import sys.FileSystem;
import sys.io.File;

/** Build the script host with the project's live-class patch, leaving the installed hxcpp untouched. */
class CppiaRuntime
{
	public static macro function build():Array<Field>
	{
		if(Context.defined('no-output') || Context.defined('display')) return null;
		var original = Path.directory(Context.resolvePath('src/hx/cppia/Cppia.h'));
		var patch = Path.normalize(Path.directory(Context.resolvePath('backend/macro/CppiaRuntime.hx')) + '/../../../fixes/hxcpp-4.3.2/live-classes.patch');
		Context.registerModuleDependency(Context.getLocalModule(), patch);
		var sources = applyPatch(original, File.getContent(patch));
		var target = FileSystem.absolutePath(Compiler.getOutput() + '/vortex-cppia');
		FileSystem.createDirectory(target);
		for(name in FileSystem.readDirectory(original))
		{
			if(FileSystem.isDirectory(original + '/' + name)) continue;
			var content = sources.exists(name) ? sources[name] : File.getContent(original + '/' + name);
			var output = target + '/' + name;
			if(!FileSystem.exists(output) || File.getContent(output) != content) File.saveContent(output, content);
		}

		// Keep the official compiler flags, JIT selection and object list for this target.
		var config = Xml.parse(File.getContent(original + '/../../../toolchain/haxe-target.xml')).firstElement();
		for(group in config.elementsNamed('files'))
		{
			if(group.get('id') != 'cppia') continue;
			group.set('replace', 'true');
			group.set('dir', target);
			for(file in group.elementsNamed('file')) file.set('name', Path.withoutDirectory(file.get('name')));
			for(dep in group.elementsNamed('depend'))
				if(dep.exists('name')) dep.set('name', target + '/' + Path.withoutDirectory(dep.get('name')));
			for(cache in group.elementsNamed('cache')) cache.set('project', 'vortex-cppia');
			var include = Xml.createElement('compilerflag');
			include.set('value', '-I' + original);
			group.addChild(include);
			Context.getLocalClass().get().meta.add(':buildXml', [macro $v{group.toString()}], Context.currentPos());
			return null;
		}
		throw 'Could not find the cppia file group in hxcpp';
	}

	// Apply unified hunks at their exact original lines. Fail the build if the installed source differs.
	static function applyPatch(folder:String, patch:String):Map<String, String>
	{
		var result:Map<String, String> = [];
		var file:String = null;
		var original:Array<String> = [];
		var output:Array<String> = [];
		var at = 0;
		var header = ~/^@@ -([0-9]+)/;
		function finish()
		{
			if(file != null) result.set(file, output.concat(original.slice(at)).join('\n'));
		}
		for(line in StringTools.replace(patch, '\r\n', '\n').split('\n'))
		{
			if(StringTools.startsWith(line, '--- a/'))
			{
				finish();
				file = line.substr(6);
				original = StringTools.replace(File.getContent(folder + '/' + file), '\r\n', '\n').split('\n');
				output = [];
				at = 0;
			}
			else if(header.match(line))
			{
				var start = Std.parseInt(header.matched(1)) - 1;
				while(at < start) output.push(original[at++]);
			}
			else if(line != '' && !StringTools.startsWith(line, '+++ b/'))
			{
				var op = line.charAt(0);
				var value = line.substr(1);
				if(op != '+' && original[at++] != value) throw 'Unexpected hxcpp source in $file at line $at (expected 4.3.2)';
				if(op != '-') output.push(value);
			}
		}
		finish();
		return result;
	}
}
#end
