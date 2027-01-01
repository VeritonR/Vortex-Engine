package hxc;

#if HSCRIPT_ALLOWED
import crowplexus.hscript.Expr;
import crowplexus.hscript.Tools;

using StringTools;

/**
 * Script files that change another script instead of replacing it (Polymod's, V-Slice 0.9): "_merge/gameplay/characters/bf/bf.hxc" is
 * for the "gameplay/characters/bf/bf.hxc" of the game or of another mod. Its classes say what they do with a metadata:
 *
 * - `@:merge_combine`: its fields go on the class with that name, each with a metadata of its own: `@:merge_insert(index)` puts the
 *   function's code inside of the one there's, before its statement of that index, `@:merge_override` takes its place and
 *   `@:merge_add` is for the ones it doesn't have.
 * - `@:merge_add`: a class it doesn't have.
 * - `@:merge_override`: takes the place of the class.
 *
 * What has none of them is left out, like on Polymod. A file nothing is found for does nothing.
 *
 * The base game's scripts are V-Slice 0.8's here, in the folders of 0.8: a file for one of them is told by its classes.
 */
class HxcMerge
{
	static final COMBINE:Array<String> = [':merge_combine', ':Combine', ':combine'];
	static final ADD:Array<String> = [':merge_add', ':Unique', ':Add', ':add'];
	static final OVERRIDE:Array<String> = [':merge_override', ':Overwrite', ':override'];
	static final INSERT:Array<String> = [':merge_insert', ':Inject', ':insert'];

	/** The files of the mods whose scripts are being used, in the order of the mods. Set before loading the scripts. */
	public static var files:Array<ScriptChange> = [];

	static var results:Map<String, {base:ParsedScript, changes:Array<ParsedScript>, result:ParsedScript}> = [];

	/** The script of a file with what the mods change on it, the same when there's nothing. The one given isn't changed. */
	public static function apply(origin:String, base:ParsedScript, read:String->ParsedScript):ParsedScript
	{
		#if MODS_ALLOWED
		if(files.length < 1 || base == null || base.decls == null) return base;

		var path:String = origin.replace('\\', '/');
		var key:String = backend.PolymodMerge.getKey(path).toLowerCase();
		var isBase:Bool = path.startsWith(backend.PolymodCompat.BASE_FOLDER + '/');
		var names:Array<String> = isBase ? classNames(base) : null;

		var changes:Array<ParsedScript> = [];
		for (file in files)
		{
			var sameFile:Bool = file.keys.contains(key);
			if(!sameFile && !isBase) continue;
			var change:ParsedScript = read(file.path);
			if(change == null) continue;
			if(!sameFile)
			{
				var shared:Bool = false;
				for (name in classNames(change)) if(names.contains(name)) shared = true;
				if(!shared) continue;
			}
			changes.push(change);
		}
		if(changes.length < 1) return base;

		var known = results.get(origin);
		if(known != null && known.base == base && known.changes.length == changes.length)
		{
			var same:Bool = true;
			for (index => change in changes) if(known.changes[index] != change) same = false;
			if(same) return known.result;
		}

		var result:ParsedScript = base;
		for (change in changes) result = merge(result, change, origin);
		results.set(origin, {base: base, changes: changes, result: result});
		return result;
		#else
		return base;
		#end
	}

	/** Lets go of the scripts put together. */
	public static function clear():Void
	{
		files = [];
		results = [];
	}

	static function classNames(script:ParsedScript):Array<String>
	{
		var names:Array<String> = [];
		for (decl in script.decls)
			switch(decl)
			{
				case DClass(cls): names.push(cls.name);
				default:
			}
		return names;
	}

	static function merge(base:ParsedScript, change:ParsedScript, origin:String):ParsedScript
	{
		var decls:Array<ModuleDecl> = base.decls.copy();
		for (decl in change.decls)
		{
			switch(decl)
			{
				case DImport(_, _, _): decls.push(decl);
				case DClass(cls):
					var at:Int = -1;
					var there:ClassDecl = null;
					for (index => other in decls)
						switch(other)
						{
							case DClass(otherClass) if(otherClass.name == cls.name):
								at = index;
								there = otherClass;
							default:
						}

					if(find(cls.meta, COMBINE) != null)
					{
						if(there == null) decls.push(decl);
						else decls[at] = DClass(combine(there, cls, origin));
					}
					else if(find(cls.meta, ADD) != null)
					{
						if(there == null) decls.push(decl);
						else trace('[HXC] The class "${cls.name}" to add to "$origin" is there already');
					}
					else if(find(cls.meta, OVERRIDE) != null)
					{
						if(there == null) decls.push(decl);
						else decls[at] = decl;
					}
					else trace('[HXC] The class "${cls.name}" to merge into "$origin" does not say how (@:merge_combine, @:merge_add or @:merge_override)');

				default: //(its package: the file's own stays)
			}
		}

		var usings:Array<String> = base.usings.copy();
		for (name in change.usings) if(!usings.contains(name)) usings.push(name);
		return {code: base.code + '\n' + change.code, decls: decls, usings: usings, moduleExprs: base.moduleExprs.concat(change.moduleExprs), defines: base.defines};
	}

	static function combine(base:ClassDecl, change:ClassDecl, origin:String):ClassDecl
	{
		var fields:Array<FieldDecl> = base.fields.copy();
		for (field in change.fields)
		{
			var at:Int = -1;
			for (index => other in fields) if(other.name == field.name) at = index;
			var name:String = '${change.name}.${field.name}';

			var insert = find(field.meta, INSERT);
			if(insert != null)
			{
				var added:FunctionDecl = functionOf(field);
				var there:FunctionDecl = (at > -1) ? functionOf(fields[at]) : null;
				if(added == null || there == null || insert.params == null || insert.params.length < 1)
				{
					trace('[HXC] "$name" can not be inserted in "$origin": ' + ((insert.params == null || insert.params.length < 1) ? 'it does not say where' : 'there is no function with that name'));
					continue;
				}
				var index:Int = switch(Tools.expr(insert.params[0]))
				{
					case EConst(CInt(value)): value;
					default: 0;
				}
				var statements:Array<Expr> = switch(Tools.expr(there.expr))
				{
					case EBlock(list): list.copy();
					default: [there.expr];
				}
				statements.insert(index, added.expr);
				var body:Expr = blockAt(statements, there.expr);
				fields[at] = {name: fields[at].name, meta: fields[at].meta, access: fields[at].access,
					kind: KFunction({args: there.args, expr: body, ret: there.ret})};
			}
			else if(find(field.meta, OVERRIDE) != null)
			{
				if(at > -1) fields.splice(at, 1);
				fields.push(field);
			}
			else if(find(field.meta, ADD) != null)
			{
				if(at < 0) fields.push(field);
				else trace('[HXC] "$name" to add to "$origin" is there already');
			}
			else trace('[HXC] "$name" to merge into "$origin" does not say how (@:merge_insert, @:merge_add or @:merge_override)');
		}
		return {name: base.name, params: base.params, meta: base.meta, isPrivate: base.isPrivate, extend: base.extend, implement: base.implement,
			fields: fields, isExtern: base.isExtern};
	}

	// (with the line of the code it's put around, for the errors)
	static function blockAt(statements:Array<Expr>, at:Expr):Expr
	{
		#if hscriptPos
		return {e: EBlock(statements), pmin: at.pmin, pmax: at.pmax, origin: at.origin, line: at.line};
		#else
		return EBlock(statements);
		#end
	}

	static function functionOf(field:FieldDecl):FunctionDecl
	{
		return switch(field.kind)
		{
			case KFunction(func): func;
			default: null;
		}
	}

	static function find(metas:Metadata, names:Array<String>):{name:String, params:Array<Expr>}
	{
		if(metas != null) for (meta in metas) if(names.contains(meta.name)) return meta;
		return null;
	}
}

/** What a script file was read into. */
typedef ParsedScript = {code:String, decls:Array<ModuleDecl>, usings:Array<String>, moduleExprs:Array<Expr>, defines:String, ?swapped:Array<Int>};

/** A file that changes a script, with the places the script can be at ("scripts/characters/bf.hxc"). */
typedef ScriptChange = {path:String, keys:Array<String>};
#end
