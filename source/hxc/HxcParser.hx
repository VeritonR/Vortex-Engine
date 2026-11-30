package hxc;

#if HSCRIPT_ALLOWED
import crowplexus.hscript.Expr;
import crowplexus.hscript.Parser;
import crowplexus.hscript.Tools;

/**
 * Parser for V-Slice script files (.hxc), which are whole Haxe modules instead of loose statements.
 * The library already reads classes, imports and typedefs, this adds what else can be at the top of a file.
 */
class HxcParser extends Parser
{
	public var usings:Array<String> = [];

	/**
	 * Things declared outside of the classes that have to run when the file is loaded, like enums.
	 */
	public var moduleExprs:Array<Expr> = [];

	/**
	 * What `#if` sees in scripts: what V-Slice's own release build for computers has (`project.hxp`), so a script takes the same
	 * branch it takes there. Not the ones for libraries the engine doesn't have (Newgrounds, HaxeUI) nor its debug builds'.
	 */
	public static final DEFINES:Array<String> = ['sys', 'cpp', 'desktop', #if windows 'windows', #end #if mac 'mac', #end #if linux 'linux', #end
		#if hxvlc 'hxvlc', #end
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
		allowTypes = true;
		allowJSON = true;
		allowMetadata = true;
		for (flag in currentDefines()) preprocesorValues.set(flag, true);
	}

	override function parseField():FieldDecl
	{
		var field = super.parseField();

		if(field != null)
		{
			switch(field.kind)
			{
				case KFunction(_):
					maybe(TSemicolon);

				default:
			}
		}

		return field;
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

		var iterName:String = '__hxc_kv' + (keyValueLoops++);
		var entryName:String = iterName + '_e';
		var iterator:Expr = mk(EVar(iterName, null, mk(ECall(mk(EField(iterable, 'keyValueIterator', false)), []))));
		var entry:Expr = mk(EVar(entryName, null, mk(ECall(mk(EField(mk(EIdent(iterName)), 'next', false)), []))));
		var key:Expr = mk(EVar(keyName, null, mk(EField(mk(EIdent(entryName)), 'key', false))));
		var value:Expr = mk(EVar(valueName, null, mk(EField(mk(EIdent(entryName)), 'value', false))));
		var hasNext:Expr = mk(ECall(mk(EField(mk(EIdent(iterName)), 'hasNext', false)), []));
		return mk(EBlock([iterator, mk(EWhile(hasNext, mk(EBlock([entry, key, value, body]))))]));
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
			if (isBlock(e) || tk == TBrClose)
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
