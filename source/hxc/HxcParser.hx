package hxc;

#if HSCRIPT_ALLOWED
import crowplexus.hscript.Expr;
import crowplexus.hscript.Parser;
import hxc.ScriptParser;
import crowplexus.hscript.Tools;

/**
 * Parser for V-Slice script files (.hxc), which are whole Haxe modules instead of loose statements.
 * The library already reads classes, imports and typedefs, this adds what else can be at the top of a file.
 */
class HxcParser extends ScriptParser
{
	public var usings:Array<String> = [];

	/**
	 * Things declared outside of the classes that have to run when the file is loaded, like enums.
	 */
	public var moduleExprs:Array<Expr> = [];

	/** The lines with a "=<" that was read as "<=" (see parseExprNext()). */
	public var swappedLines:Array<Int> = [];

	/**
	 * What `#if` sees in scripts: what V-Slice's own release build for computers has (`project.hxp`), so a script takes the same
	 * branch it takes there. Not the ones for libraries the engine doesn't have (Newgrounds, HaxeUI) nor its debug builds'.
	 */
	public static final DEFINES:Array<String> = ['sys', 'cpp', 'desktop', #if windows 'windows', #end #if mac 'mac', #end #if linux 'linux', #end
		#if hxvlc 'hxvlc', #end
		#if (cpp && scriptable) 'FEATURE_CPPIA', 'POLYMOD_CPPIA', #end
		'FEATURE_FUNKVIS', 'FEATURE_LOG_TRACE', 'FEATURE_NAUGHTYNESS', 'FEATURE_OPEN_URL', 'FEATURE_PARTIAL_SOUNDS', 'FEATURE_POLYMOD_MODS',
		'FEATURE_VIDEO_PLAYBACK', 'FEATURE_VIDEO_SUBTITLES', 'FEATURE_DISCORD_RPC', 'FEATURE_LOST_FOCUS_VOLUME', 'FEATURE_DEBUG_MENU',
		'FEATURE_CHART_EDITOR', 'FEATURE_STAGE_EDITOR', 'FEATURE_ANIMATION_EDITOR', 'FEATURE_LAG_ADJUSTMENT', 'FEATURE_SCREENSHOTS',
		'FEATURE_FILE_DROP', 'FEATURE_DEBUG_DISPLAY'];

	/**
	 * On a phone, V-Slice's own build for phones (`mobile`, `android`, its touch controls and vibration, no editors or dropped
	 * files): mods have things of their own for phones there (other places for things, buttons to touch), as on V-Slice. With the
	 * Computer Interface option, a computer's like everywhere else.
	 */
	public static function currentDefines():Array<String>
	{
		if(!backend.TouchControls.phoneInterface()) return DEFINES;
		var flags:Array<String> = [for (flag in DEFINES) if(flag != 'desktop' && flag != 'FEATURE_DEBUG_MENU' && flag != 'FEATURE_CHART_EDITOR'
			&& flag != 'FEATURE_STAGE_EDITOR' && flag != 'FEATURE_ANIMATION_EDITOR' && flag != 'FEATURE_FILE_DROP') flag];
		for (flag in ['mobile', #if android 'android', #end #if ios 'ios', #end 'FEATURE_TOUCH_CONTROLS', 'FEATURE_HAPTICS']) flags.push(flag);
		return flags;
	}

	/**
	 * The flags of `currentDefines()` as one text: a script read with others has to be read again (see HxcRuntime.loadSource()).
	 */
	public static function definesKey():String return currentDefines().join(',');

	public function new()
	{
		super();
		for (flag in currentDefines()) preprocesorValues.set(flag, true);
	}

	/**
	 * A field of a class: the library's, with what else Polymod reads there (V-Slice 0.9). `final function` (one that can't be
	 * overridden) and `dynamic function` (one that can be replaced: any function of a script can, here) are functions like the others,
	 * and a function can have a ";" after it.
	 */
	override function parseField():FieldDecl
	{
		var meta = parseMetadata();
		var access:Array<FieldAccess> = [];
		while(true)
		{
			var id:String = getIdent();
			switch(id)
			{
				case 'override': access.push(AOverride);
				case 'public': access.push(APublic);
				case 'private': access.push(APrivate);
				case 'inline': access.push(AInline);
				case 'static': access.push(AStatic);
				case 'macro': access.push(AMacro);
				case 'dynamic', 'extern', 'overload':
				case 'final' if(nextIs('function')):
				case 'function':
					var name:String = getIdent();
					var inf = parseFunctionDecl();
					maybe(TSemicolon);
					return {name: name, meta: meta, access: access, kind: KFunction({args: inf.args, expr: inf.body, ret: inf.ret})};
				case 'var', 'final':
					var name:String = getIdent();
					var get:String = null, set:String = null;
					if(maybe(TPOpen))
					{
						get = getIdent();
						ensure(TComma);
						set = getIdent();
						ensure(TPClose);
					}
					var type:CType = maybe(TDoubleDot) ? parseType() : null;
					var value:Expr = maybe(TOp('=')) ? parseExpr() : null;
					if(value != null)
					{
						if(isBlock(value)) maybe(TSemicolon);
						else ensure(TSemicolon);
					}
					else if(type != null && type.match(CTAnon(_))) maybe(TSemicolon);
					else ensure(TSemicolon);
					return {name: name, meta: meta, access: access, kind: KVar({get: get, set: set, type: type, expr: value})};
				default:
					unexpected(TId(id));
					break;
			}
		}
		return null;
	}

	// If the next token is this word (it's left there)
	function nextIs(word:String):Bool
	{
		var tk = token();
		push(tk);
		return switch(tk)
		{
			case TId(id): id == word;
			default: false;
		}
	}

	/**
	 * The parameters of a function, with the rest one of Haxe 4.2 (`function sum(...values:Int)`), which takes whatever is left of what
	 * the function is given as an array. It's kept as a parameter of type `haxe.Rest` (what Haxe makes it), see HxcInterp.withRest().
	 */
	override function parseFunctionArgs()
	{
		var args:Array<Argument> = [];
		var tk = token();
		if(tk == TPClose) return args;
		while(true)
		{
			var optional:Bool = false;
			var rest:Bool = false;
			if(tk == TQuestion)
			{
				optional = true;
				tk = token();
			}
			switch(tk)
			{
				case TOp('...'):
					rest = true;
					tk = token();
				default:
			}
			var name:String = switch(tk)
			{
				case TId(id): id;
				default: unexpected(tk); null;
			}
			var arg:Argument = {name: name};
			if(optional) arg.opt = true;
			if(maybe(TDoubleDot)) arg.t = parseType();
			if(maybe(TOp('='))) arg.value = parseExpr();
			if(rest)
			{
				arg.t = CTPath({pack: ['haxe'], name: 'Rest', params: (arg.t != null) ? [arg.t] : null, sub: null});
				arg.opt = true;
			}
			args.push(arg);

			tk = token();
			switch(tk)
			{
				case TComma: tk = token();
				case TPClose: break;
				default: unexpected(tk); break;
			}
		}
		return args;
	}

	/** If a parameter is the rest one (`...values`, or written as `values:haxe.Rest<Int>`). */
	public static function isRest(arg:Argument):Bool
	{
		if(arg == null || arg.t == null) return false;
		return switch(arg.t)
		{
			case CTPath(path): path.name == 'Rest' && (path.pack.length == 0 || path.pack.join('.') == 'haxe');
			default: false;
		}
	}

	/** What a map comprehension (`[for (i in list) i => i * 2]`) puts each entry with, see HxcInterp. */
	public static inline var MAP_PUT:String = '__hxc_mapPut';

	// A map comprehension: the library makes every comprehension an array, with each value pushed to it. A `key => value` is put on a
	// map instead, which takes the array's place the first time
	override function mapCompr(tmp:String, e:Expr):Expr
	{
		if(e != null)
		{
			switch(Tools.expr(e))
			{
				case EBinop('=>', key, value):
					var put:Expr = mk(ECall(mk(EIdent(MAP_PUT), pmin(e), pmax(e)), [mk(EIdent(tmp), pmin(e), pmax(e)), key, value]), pmin(e), pmax(e));
					return mk(EBinop('=', mk(EIdent(tmp), pmin(e), pmax(e)), put), pmin(e), pmax(e));
				// (a block gives its last value, the library only looks inside of the ones with a single thing)
				case EBlock(list) if(list.length > 1):
					var inside:Array<Expr> = list.copy();
					inside.push(mapCompr(tmp, inside.pop()));
					return mk(EBlock(inside), pmin(e), pmax(e));
				default:
			}
		}
		return super.mapCompr(tmp, e);
	}

	// `for (key => value in map)`, Haxe 4's loop over keys and values, which the library doesn't read: made into the loop it stands for,
	// over `keyValueIterator()` (what Haxe does with it too)
	var keyValueLoops:Int = 0;

	// Anonymous structure types, with the optional fields the library doesn't read (`?script:Bool`, in YOURSELF's typedef of a
	// character change); the rest of the types are the library's
	override function parseType():CType
	{
		var open = token();
		if(open != TBrOpen)
		{
			push(open);
			return super.parseType();
		}

		var fields:Array<Dynamic> = [];
		var tps:Array<Dynamic> = [];
		var meta:Array<Dynamic> = null;
		while(true)
		{
			var t = token();
			var optional:Bool = false;
			if(t == TQuestion)
			{
				optional = true;
				t = token();
			}
			switch(t)
			{
				case TBrClose:
					break;
				case TId('var') | TId('final'):
					if(maybe(TQuestion)) optional = true;
					var name = getIdent();
					ensure(TDoubleDot);
					var type = parseType();
					fields.push({name: name, t: optional ? CTOpt(type) : type, meta: meta});
					meta = null;
					ensure(TSemicolon);
				case TId(name):
					ensure(TDoubleDot);
					var type = parseType();
					fields.push({name: name, t: optional ? CTOpt(type) : type, meta: meta});
					meta = null;
					var next = token();
					switch(next)
					{
						case TComma | TSemicolon:
						case TBrClose: break;
						default: unexpected(next);
					}
				case TMeta(name):
					if(meta == null) meta = [];
					meta.push({name: name, params: parseMetaArgs()});
				case TOp('>'):
					var tp = parseType();
					switch(tp)
					{
						case CTPath(path): tps.push(path);
						default: unexpected(t);
					}
					var next = token();
					switch(next)
					{
						case TComma:
						case TBrClose: break;
						default: unexpected(next);
					}
				default:
					unexpected(t);
					break;
			}
		}
		return parseTypeNext(tps.length == 0 ? CTAnon(cast fields) : CTExtend(cast tps, cast fields));
	}

	override function parseStructure(id:String)
	{
		// A try with more than one catch, and a catch without a type (`catch (e)`): the library reads only one, typed. Like Polymod, the
		// first catch takes the error, and if it throws one itself the next one takes that (each is the try of the one after it)
		if(id == 'try')
		{
			var body:Expr = parseExpr();
			var result:Expr = body;
			var count:Int = 0;
			while(true)
			{
				var tk = token();
				var isCatch:Bool = switch(tk)
				{
					case TId('catch'): true;
					default: false;
				}
				if(!isCatch)
				{
					push(tk);
					break;
				}
				ensure(TPOpen);
				var name:String = getIdent();
				var type:CType = maybe(TDoubleDot) ? parseType() : null;
				ensure(TPClose);
				var handler:Expr = parseExpr();
				result = mk(ETry(result, name, type, handler), pmin(body), pmax(handler));
				count++;
			}
			if(count == 0) unexpected(token());
			return result;
		}

		// `new StringMap<String>()`: the library doesn't read what a type is made of there (V-Slice's Polymod does), and the whole file was
		// left out. It's only read, nothing in a script checks it
		if(id == 'new')
		{
			var start:Int = #if hscriptPos tokenMin #else 0 #end;
			var path:Array<String> = [getIdent()];
			while(true)
			{
				var tk = token();
				switch(tk)
				{
					case TDot:
						path.push(getIdent());
						continue;
					case TOp('<'):
						do parseType() while(maybe(TComma));
						ensureToken(TOp('>'));
						ensure(TPOpen);
					case TPOpen:
					default:
						unexpected(tk);
				}
				break;
			}
			return mk(ENew(path.join('.'), parseExprList(TPClose)), start);
		}

		// `static var` inside of a function: one variable for every call of it (and every object of the class), see FlowInterp
		if(id == 'static')
		{
			var tk = token();
			switch(tk)
			{
				case TId(kind) if(kind == 'var' || kind == 'final'):
					var declared:Expr = super.parseStructure(kind);
					return mk(EMeta(FlowInterp.STATIC_LOCAL, [], declared), pmin(declared), pmax(declared));
				default:
					push(tk);
			}
		}

		// `cast(value, Type)` and `cast value`, which the library doesn't know (it's a variable to it): the value itself, the type is only read
		if(id == 'cast')
		{
			var open = token();
			if(open == TPOpen)
			{
				var value:Expr = parseExpr();
				var next = token();
				if(next == TComma)
				{
					parseType();
					next = token();
				}
				if(next != TPClose) unexpected(next);
				return mk(EParent(value));
			}
			push(open);
			return parseExpr();
		}

		if(id == 'for')
		{
			var open = token();
			switch(open)
			{
				case TPOpen:
					var first = token();
					var arrow = token();
					switch([first, arrow])
					{
						case [TId(keyName), TOp('=>')]:
							return parseKeyValueLoop(keyName);
						default:
					}
					push(arrow);
					push(first);
				default:
			}
			push(open);
		}
		return super.parseStructure(id);
	}

	function parseKeyValueLoop(keyName:String):Expr
	{
		var valueName:String = getIdent();
		ensureToken(TId('in'));
		var iterable:Expr = parseExpr();
		ensure(TPClose);
		var body:Expr = parseExpr();

		var entryName:String = '__hxc_kv' + (keyValueLoops++);
		var iterator:Expr = mk(ECall(mk(EField(iterable, 'keyValueIterator', false)), []));
		var key:Expr = mk(EVar(keyName, null, mk(EField(mk(EIdent(entryName)), 'key', false))));
		var value:Expr = mk(EVar(valueName, null, mk(EField(mk(EIdent(entryName)), 'value', false))));
		// (a `for`: what makes a list of a loop, `[for (key => value in map) key]`, only knows the loops)
		return mk(EFor(entryName, iterator, mk(EBlock([key, value, body]))));
	}

	// The library's, but the last thing of a block can go without its ";" (`() -> {thing.dispatch()}`), like on V-Slice's scripts
	override function parseFullExpr(exprs:Array<Expr>)
	{
		var e = parseExpr();
		if (!expr(e).match(EIgnore(_)))
			exprs.push(e);

		var tk = token();
		while (tk == TComma && e != null && expr(e).match(EVar(_)))
		{
			e = parseStructure("var");
			if (!expr(e).match(EIgnore(_)))
				exprs.push(e);
			tk = token();
		}

		if (tk != TSemicolon && tk != TEof)
		{
			// Some scripts end a statement with a block callback followed by
			// the closing parenthesis, without a semicolon after the call.
			var callbackBlock = switch (expr(e))
			{
				case ECall(_, args) if (args.length > 0):
					var last = args[args.length - 1];
					expr(last).match(EFunction(_, _, _, _)) && isBlock(last);
				default: false;
			}
			if (isBlock(e) || tk == TBrClose || callbackBlock)
				push(tk);
			else
				unexpected(tk);
		}
	}

	override function parseModuleDecl():ModuleDecl
	{
		var tk = token();
		switch(tk)
		{
			case TId('using'):
				var path:Array<String> = parsePath();
				ensure(TSemicolon);
				usings.push(path.join('.'));
				return DPackage([]);

			case TId('enum'):
				push(tk);
				moduleExprs.push(parseExpr());
				maybe(TSemicolon);
				return DPackage([]);

			case TId('final'): //"final class", there's no inheritance to forbid here
				return parseModuleDecl();

			case TId('abstract') if(nextIs('class')): //"abstract class" (Haxe 4.2): one for others to extend, a class like any other here
				return parseModuleDecl();

			// An interface (V-Slice 0.9's scripts can declare them): what it asks of a class is only checked by the compiler, there's
			// nothing of it to run. The classes that implement it are still read
			case TId('interface'):
				getIdent();
				var next = token();
				while(next != TBrOpen)
				{
					if(next == TEof) unexpected(next);
					next = token();
				}
				var depth:Int = 1;
				while(depth > 0)
				{
					next = token();
					switch(next)
					{
						case TBrOpen: depth++;
						case TBrClose: depth--;
						case TEof: unexpected(next);
						default:
					}
				}
				maybe(TSemicolon);
				return DPackage([]);

			case TId('typedef'): //(with the ";" Haxe allows after it)
				push(tk);
				var decl:ModuleDecl = super.parseModuleDecl();
				maybe(TSemicolon);
				return decl;

			case TId('import'):
				// with what Haxe has that the library doesn't read here: `import a.b.Thing as Other;` (or `in Other`)
				var path:Array<String> = [getIdent()];
				var everything:Bool = false;
				while(true)
				{
					var next = token();
					if(next != TDot)
					{
						push(next);
						break;
					}
					next = token();
					switch(next)
					{
						case TId(name): path.push(name);
						case TOp('*'): everything = true;
						default: unexpected(next);
					}
				}

				var alias:String = null;
				var next = token();
				switch(next)
				{
					case TId('as'), TId('in'): alias = getIdent();
					default: push(next);
				}
				ensure(TSemicolon);
				return DImport(path, everything, alias);

			case TMeta(_):
				// (a metadata before something else than a class, `@:merge_add enum Mood`: the library only reads them before classes)
				push(tk);
				var meta:Metadata = parseMetadata();
				if(nextIs('enum') || nextIs('interface') || nextIs('typedef')) return parseModuleDecl();
				var decl:ModuleDecl = parseModuleDecl();
				switch(decl)
				{
					case DClass(cls): cls.meta = meta;
					default:
				}
				return decl;

			default:
				push(tk);
				return super.parseModuleDecl();
		}
	}

	// ------------------------------------------------------------------------------------------
	// The "is" operator
	// ------------------------------------------------------------------------------------------

	/**
	 * `value is Type`, which V-Slice scripts can write without the parentheses Haxe itself asks for. It's read as a call to
	 * `HxcRuntime.isOfType()`, and before the operators around it: `state is TitleState == false` is the check first, compared after.
	 */
	override function parseExprNext(e1:Expr)
	{
		var tk = token();
		switch(tk)
		{
			case TId('is'):
				var path:Array<String> = parsePath();
				var type:Expr = mk(EIdent(path[0]), pmin(e1));
				for (index in 1...path.length)
					type = mk(EField(type, path[index], false), pmin(e1));
				return parseExprNext(mk(ECall(mk(EIdent(IS_FUNCTION), pmin(e1)), [e1, type]), pmin(e1)));

			// "=<", which is "<=" mistyped: it means nothing on Haxe, so nothing else can be meant by it ("=>" can't be taken for ">="
			// the same way, it's what maps are written with). V-Slice doesn't read the file, and whoever made it is told so
			case TOp('=') if(char == '<'.code):
				var at:Int = line;
				var next = token();
				if(next.match(TOp('<')))
				{
					if(!swappedLines.contains(at)) swappedLines.push(at);
					return makeBinop('<=', e1, parseExpr());
				}
				push(next);
				push(tk);
				return super.parseExprNext(e1);

			default:
				push(tk);
				return super.parseExprNext(e1);
		}
	}

	public static inline var IS_FUNCTION:String = '__hxc_is';

	// A unary operator before an "is" goes on its value, the way Haxe reads it: `!state is Thing` is `(!state) is Thing`, always false.
	// Spooky Mix's menu writes that and counts on it being false; read as `!(state is Thing)` it went on with no substate there
	override function makeUnop(op:String, e:Expr):Expr
	{
		if(e != null)
		{
			switch(Tools.expr(e))
			{
				case ECall(call, args) if(args.length == 2):
					switch(Tools.expr(call))
					{
						case EIdent(IS_FUNCTION):
							return mk(ECall(call, [makeUnop(op, args[0]), args[1]]), pmin(e), pmax(e));
						default:
					}
				default:
			}
		}
		return super.makeUnop(op, e);
	}

	// ------------------------------------------------------------------------------------------
	// String interpolation
	// ------------------------------------------------------------------------------------------

	/**
	 * Turns the texts with values in the middle of them ('Hello $name, you have ${count + 1} things') into what they mean:
	 * the pieces of text added to the values. The library reads those texts as they're written, without it they'd say "$name" itself.
	 *
	 * It's done on the code as a whole before it's parsed, without adding or taking lines so errors still point to the right one.
	 */
	public static function expandStrings(code:String):String
	{
		if(code.indexOf("'") < 0) return code;

		var out:StringBuf = new StringBuf();
		var length:Int = code.length;
		var i:Int = 0;
		while(i < length)
		{
			var char:Int = StringTools.fastCodeAt(code, i);
			var next:Int = (i + 1 < length) ? StringTools.fastCodeAt(code, i + 1) : 0;

			if(char == '/'.code && next == '/'.code)
			{
				var end:Int = code.indexOf('\n', i);
				if(end < 0) end = length;
				out.add(code.substring(i, end));
				i = end;
			}
			else if(char == '/'.code && next == '*'.code)
			{
				var end:Int = code.indexOf('*/', i + 2);
				end = (end < 0) ? length : end + 2;
				out.add(code.substring(i, end));
				i = end;
			}
			else if(char == '~'.code && next == '/'.code)
			{
				// a regular expression, whatever it has inside isn't code
				var end:Int = i + 2;
				while(end < length)
				{
					var inside:Int = StringTools.fastCodeAt(code, end);
					if(inside == '\\'.code) end += 2;
					else if(inside == '/'.code || inside == '\n'.code) break;
					else end++;
				}
				end = (end < length) ? end + 1 : length;
				out.add(code.substring(i, end));
				i = end;
			}
			else if(char == '"'.code)
			{
				var end:Int = skipString(code, i);
				out.add(code.substring(i, end));
				i = end;
			}
			else if(char == "'".code)
			{
				i = expandString(code, i, out);
			}
			else
			{
				out.addChar(char);
				i++;
			}
		}
		return out.toString();
	}

	// Where a text between double quotes ends, right after its closing quote
	static function skipString(code:String, start:Int):Int
	{
		var i:Int = start + 1;
		while(i < code.length)
		{
			var char:Int = StringTools.fastCodeAt(code, i);
			if(char == '\\'.code) i += 2;
			else if(char == '"'.code) return i + 1;
			else i++;
		}
		return code.length;
	}

	static inline function isNameStart(char:Int):Bool
	{
		return (char >= 'a'.code && char <= 'z'.code) || (char >= 'A'.code && char <= 'Z'.code) || char == '_'.code;
	}

	// Writes a text between single quotes with its values taken out of it, returns where it ends
	static function expandString(code:String, start:Int, out:StringBuf):Int
	{
		var pieces:Array<String> = [];
		var hasValues:Bool = false;
		var text:StringBuf = new StringBuf();
		var textLength:Int = 0;

		function endText():Void
		{
			if(textLength > 0) pieces.push("'" + text.toString() + "'");
			text = new StringBuf();
			textLength = 0;
		}

		var length:Int = code.length;
		var i:Int = start + 1;
		var closed:Bool = false;
		while(i < length)
		{
			var char:Int = StringTools.fastCodeAt(code, i);
			if(char == '\\'.code)
			{
				text.add(code.substr(i, 2));
				textLength += 2;
				i += 2;
			}
			else if(char == "'".code)
			{
				closed = true;
				i++;
				break;
			}
			else if(char == "$".code)
			{
				var next:Int = (i + 1 < length) ? StringTools.fastCodeAt(code, i + 1) : 0;
				if(next == "$".code)
				{
					// "$$" is how a single one is written
					text.addChar("$".code);
					textLength++;
					i += 2;
				}
				else if(next == '{'.code)
				{
					// up to the brace that closes it, texts inside of the value can have braces and values of their own
					var depth:Int = 1;
					var end:Int = i + 2;
					while(end < length)
					{
						var inside:Int = StringTools.fastCodeAt(code, end);
						if(inside == '"'.code)
						{
							end = skipString(code, end);
							continue;
						}
						if(inside == "'".code)
						{
							end = expandString(code, end, new StringBuf());
							continue;
						}

						if(inside == '{'.code) depth++;
						else if(inside == '}'.code)
						{
							depth--;
							if(depth == 0) break;
						}
						end++;
					}
					if(end >= length) break; //never closed, the parser is the one to complain about it

					endText();
					pieces.push('(' + expandStrings(code.substring(i + 2, end)) + ')');
					hasValues = true;
					i = end + 1;
				}
				else if(isNameStart(next))
				{
					var end:Int = i + 2;
					while(end < length)
					{
						var inside:Int = StringTools.fastCodeAt(code, end);
						if(isNameStart(inside) || (inside >= '0'.code && inside <= '9'.code)) end++;
						else break;
					}

					endText();
					pieces.push(code.substring(i + 1, end));
					hasValues = true;
					i = end;
				}
				else
				{
					text.addChar(char);
					textLength++;
					i++;
				}
			}
			else
			{
				text.addChar(char);
				textLength++;
				i++;
			}
		}

		if(!closed || !hasValues)
		{
			// nothing to take out of it (or it's broken): it stays as it was written
			if(!closed) i = length;
			out.add(code.substring(start, i));
			return i;
		}

		endText();

		// it has to be a text even when it starts with a value that isn't one
		if(!StringTools.startsWith(pieces[0], "'")) pieces.unshift("''");
		out.add('(' + pieces.join(' + ') + ')');
		return i;
	}
}
#end
