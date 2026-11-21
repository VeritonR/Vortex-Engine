package shaders;

using StringTools;

/**
 * Phones compile shaders by the rules of GLSL ES 1.00, which are stricter than what a computer's graphics card takes (NVIDIA's most
 * of all, which is what most mods were made on), so a shader that works on a computer can fail on a phone, and the sprite that has it
 * isn't drawn. When a shader doesn't compile, OpenFL tries again with what `fix` gives (see "fixes/openfl-9.3.3"): the same shader,
 * with what GLSL ES asks for written the way it wants. First with the small changes only, then with all of them. If it still doesn't
 * compile, the first error is the one shown, as before. What compiles as it is is never changed.
 *
 * Small changes:
 * - `fwidth`, `dFdx`, `dFdy`: GLSL ES has them only with "#extension GL_OES_standard_derivatives : enable" before any code, and the
 *   shader can't write it there itself (OpenFL puts its own code first). V-Slice's drop shadow (the Erect stages) is one of them.
 * - Newer names a computer takes: `mat2x2` (`mat2`), `texture()` (`texture2D()`), and the `#version` line (which can't go after
 *   OpenFL's code anyway).
 * - Uniforms given a value where they're declared (`uniform float size = 2.0;`): declared alone. On computers that value was never
 *   used either (OpenFL sends 0 for every uniform nothing set), so the shader does the same as there.
 *
 * All of them, the small ones and:
 * - Whole numbers where a decimal one is expected (`x * 2`, `float a = 1;`): GLSL ES never turns one into the other by itself.
 *   They're written as decimals (`2.0`), except where a whole number is what's meant (array sizes and indexes, `int` variables).
 *   The same for whole-number defines ("#define WIDTH 2") never used as whole numbers.
 * - Global variables set to something that isn't a constant (`float time2 = iTime * 2.0;`): they're set at the start of `main`.
 */
class GLSLCompat
{
	static final DERIVATIVES:EReg = ~/\b(fwidth|dFdx|dFdy)\s*\(/;
	static final TYPES:String = '(?:(?:highp|mediump|lowp)\\s+)?(?:float|int|bool|vec[234]|ivec[234]|bvec[234]|mat[234])';

	/**
	 * The shader's code with GLSL ES's rules followed, or null if nothing in it was changed. `all` false: only the small changes.
	 */
	public static function fix(source:String, fragment:Bool, all:Bool = true):String
	{
		if (source == null) return null;
		var code:String = source.replace('\r\n', '\n');
		var head:String = '';

		code = ~/^[ \t]*#version[^\n]*$/gm.replace(code, '');
		if (fragment && DERIVATIVES.match(code))
		{
			code = ~/^[ \t]*#extension[ \t]+GL_OES_standard_derivatives[^\n]*$/gm.replace(code, '');
			head += '#ifdef GL_ES\n#extension GL_OES_standard_derivatives : enable\n#endif\n';
		}
		code = ~/\bmat([234])x\1\b/g.replace(code, 'mat$1');
		if (!~/\b(?:sampler2D|float|vec[234]|int)\s+texture\b/.match(code))
			code = ~/\btexture\s*\(/g.replace(code, 'texture2D(');
		code = uniformsWithoutValues(code);
		if (all)
		{
			code = decimalNumbers(code);
			code = decimalDefines(code);
			code = globalsSetInMain(code);
		}

		code = head + code;
		return (code == source.replace('\r\n', '\n')) ? null : code;
	}

	// "uniform float size = 2.0;" made "uniform float size;"
	static function uniformsWithoutValues(code:String):String
	{
		var uniform:EReg = ~/\buniform(\s+(?:(?:highp|mediump|lowp)\s+)?\w+\s+(\w+))\s*=\s*([^;]+);/;
		var out:StringBuf = new StringBuf();
		var rest:String = code;
		while (uniform.match(rest))
		{
			out.add(uniform.matchedLeft());
			out.add('uniform' + uniform.matched(1) + ';');
			rest = uniform.matchedRight();
		}
		out.add(rest);
		return out.toString();
	}

	/**
	 * Whole numbers written as decimals, where a decimal is what's expected.
	 */
	static function decimalNumbers(code:String):String
	{
		// (what's a whole number in the shader: its int variables and parameters)
		var ints:Map<String, Bool> = intNames(code);

		var out:StringBuf = new StringBuf();
		var length:Int = code.length;
		var i:Int = 0;
		var brackets:Int = 0; //(inside [ ], an array's size or index)
		// (the calls being read, innermost last: which argument is being read, and the depth of their parentheses)
		var calls:Array<{name:String, depth:Int, arg:Int}> = [];
		var intParams:Map<String, Array<Int>> = intParameters(code);
		var parens:Int = 0;
		var statementStart:Int = 0;

		while (i < length)
		{
			var c:String = code.charAt(i);

			// comments and preprocessor lines stay as they are
			if (c == '/' && code.charAt(i + 1) == '/')
			{
				var end:Int = code.indexOf('\n', i);
				if (end < 0) end = length;
				out.add(code.substring(i, end));
				i = end;
				continue;
			}
			if (c == '/' && code.charAt(i + 1) == '*')
			{
				var end:Int = code.indexOf('*/', i + 2);
				end = (end < 0) ? length : end + 2;
				out.add(code.substring(i, end));
				i = end;
				continue;
			}
			if (c == '#' && isLineStart(code, i))
			{
				var end:Int = code.indexOf('\n', i);
				if (end < 0) end = length;
				out.add(code.substring(i, end));
				i = end;
				continue;
			}

			if (isWordChar(c) && !isDigit(c))
			{
				var end:Int = i;
				while (end < length && isWordChar(code.charAt(end))) end++;
				var word:String = code.substring(i, end);
				out.add(word);
				i = end;
				var next:Int = skipSpaces(code, i);
				if (code.charAt(next) == '(') calls.push({name: word, depth: parens + 1, arg: 0});
				continue;
			}

			if (isDigit(c) || (c == '.' && isDigit(code.charAt(i + 1))))
			{
				var end:Int = i;
				while (end < length && (isWordChar(code.charAt(end)) || code.charAt(end) == '.'
					|| ((code.charAt(end) == '+' || code.charAt(end) == '-') && (code.charAt(end - 1) == 'e' || code.charAt(end - 1) == 'E'))))
					end++;
				var number:String = code.substring(i, end);
				var whole:Bool = true;
				for (k in 0...number.length) if (!isDigit(number.charAt(k))) whole = false;
				var call = (calls.length > 0 && calls[calls.length - 1].depth == parens) ? calls[calls.length - 1] : null;
				var intArgument:Bool = call != null && (call.name == 'int' || call.name.startsWith('ivec')
					|| (intParams.exists(call.name) && intParams.get(call.name).contains(call.arg)));
				if (whole && brackets == 0 && !intArgument && !nextToInt(code, i, end, ints)
					&& !inIntStatement(code.substring(statementStart, i), ints))
					out.add(number + '.0');
				else
					out.add(number);
				i = end;
				continue;
			}

			switch (c)
			{
				case '[': brackets++;
				case ']': if (brackets > 0) brackets--;
				case '(': parens++;
				case ')':
					if (calls.length > 0 && calls[calls.length - 1].depth == parens) calls.pop();
					parens--;
				case ',':
					if (calls.length > 0 && calls[calls.length - 1].depth == parens) calls[calls.length - 1].arg++;
				case ';', '{', '}':
					statementStart = i + 1;
			}
			out.add(c);
			i++;
		}
		return out.toString();
	}

	/**
	 * "#define WIDTH 2" written as "2.0" when WIDTH is never used where a whole number is meant (array sizes and indexes, a loop's
	 * end, with an int variable).
	 */
	static function decimalDefines(code:String):String
	{
		var ints:Map<String, Bool> = intNames(code);
		var define:EReg = ~/^([ \t]*#define[ \t]+(\w+)[ \t]+)([0-9]+)([ \t]*(?:\/\/[^\n]*)?)$/m;
		var out:StringBuf = new StringBuf();
		var rest:String = code;
		while (define.match(rest))
		{
			var name:String = define.matched(2);
			var asInt:Bool = ints.exists(name) || new EReg('\\[[^\\]]*\\b' + name + '\\b', '').match(code)
				|| new EReg('\\b(?:int|ivec[234])\\s*\\(\\s*' + name + '\\b', '').match(code)
				|| new EReg('\\b(?:int|ivec[234])\\s+\\w+\\s*=\\s*' + name + '\\b', '').match(code)
				|| new EReg('^[ \\t]*#[ \\t]*(?:if|elif)\\b[^\\n]*\\b' + name + '\\b', 'm').match(code);
			if (!asInt)
			{
				for (variable in ints.keys())
				{
					if (new EReg('\\b' + variable + '\\s*[-+*/%<>=!]+\\s*' + name + '\\b', '').match(code)
						|| new EReg('\\b' + name + '\\s*[-+*/%<>=!]+\\s*' + variable + '\\b', '').match(code))
					{
						asInt = true;
						break;
					}
				}
			}
			out.add(define.matchedLeft());
			out.add(define.matched(1) + define.matched(3) + (asInt ? '' : '.0') + define.matched(4));
			rest = define.matchedRight();
		}
		out.add(rest);
		return out.toString();
	}

	// The shader's own functions that take an int, and where it goes among their arguments (from 0)
	static function intParameters(code:String):Map<String, Array<Int>>
	{
		var found:Map<String, Array<Int>> = [];
		var function_:EReg = ~/\b\w+\s+(\w+)\s*\(([^()]*)\)\s*\{/g;
		var rest:String = code;
		while (function_.match(rest))
		{
			var params:Array<String> = function_.matched(2).split(',');
			for (index in 0...params.length)
			{
				if (!~/\b(?:int|ivec[234])\s+\w+/.match(params[index])) continue;
				if (!found.exists(function_.matched(1))) found.set(function_.matched(1), []);
				found.get(function_.matched(1)).push(index);
			}
			rest = function_.matchedRight();
		}
		return found;
	}

	// The names of the shader's int variables and parameters
	static function intNames(code:String):Map<String, Bool>
	{
		var ints:Map<String, Bool> = [];
		var declared:EReg = ~/\b(?:int|ivec[234])\s+(\w+)/g;
		var rest:String = code;
		while (declared.match(rest))
		{
			ints.set(declared.matched(1), true);
			rest = declared.matchedRight();
		}
		return ints;
	}

	// A number right next to an int variable, with only an operator between them (i < 10, 2 * i)
	static function nextToInt(code:String, start:Int, end:Int, ints:Map<String, Bool>):Bool
	{
		var before:Int = start - 1;
		while (before >= 0 && isSpace(code.charAt(before))) before--;
		if (before >= 0 && isOperator(code.charAt(before)))
		{
			while (before >= 0 && isOperator(code.charAt(before))) before--;
			while (before >= 0 && isSpace(code.charAt(before))) before--;
			var wordEnd:Int = before + 1;
			while (before >= 0 && isWordChar(code.charAt(before))) before--;
			if (ints.exists(code.substring(before + 1, wordEnd))) return true;
		}
		var after:Int = skipSpaces(code, end);
		if (after < code.length && isOperator(code.charAt(after)))
		{
			while (after < code.length && isOperator(code.charAt(after))) after++;
			after = skipSpaces(code, after);
			var wordStart:Int = after;
			while (after < code.length && isWordChar(code.charAt(after))) after++;
			if (ints.exists(code.substring(wordStart, after))) return true;
		}
		return false;
	}

	// The number is part of a statement that makes or sets an int (int i = 0, a for loop's first part)
	static function inIntStatement(statement:String, ints:Map<String, Bool>):Bool
	{
		var declaring:EReg = ~/\b(?:int|ivec[234]|bool|bvec[234])\s+\w+\s*(?:=|$)/;
		if (declaring.match(statement)) return true;
		var setting:EReg = ~/(\w+)\s*(?:\[[^\]]*\])?\s*[-+*\/]?=(?!=)/;
		if (setting.match(statement) && ints.exists(setting.matched(1))) return true;
		return false;
	}

	/**
	 * Global variables set to what isn't a constant: declared alone, and set at the start of `main` instead, in the same order.
	 */
	static function globalsSetInMain(code:String):String
	{
		// (Shadertoy shaders made into these often name it through a define: "#define mainImage main", then "void mainImage()")
		var names:Array<String> = ['main'];
		var alias:EReg = ~/^[ \t]*#define[ \t]+(\w+)[ \t]+main[ \t]*$/m;
		if (alias.match(code)) names.push(alias.matched(1));
		var mainStart:EReg = new EReg('\\bvoid\\s+(?:' + names.join('|') + ')\\s*\\(\\s*(?:void)?\\s*\\)\\s*\\{', '');
		if (!mainStart.match(code)) return code;

		var declaration:EReg = new EReg('^(\\s*)(' + TYPES + ')\\s+(\\w+)\\s*=\\s*([\\s\\S]+)$', '');
		var out:StringBuf = new StringBuf();
		var moved:Array<String> = [];
		var copied:Int = 0; //(how much of the code was put on the output)
		var depth:Int = 0;
		var statementStart:Int = 0;
		var i:Int = 0;
		var length:Int = code.length;

		while (i < length)
		{
			var c:String = code.charAt(i);
			if (c == '/' && code.charAt(i + 1) == '/')
			{
				var end:Int = code.indexOf('\n', i);
				i = (end < 0) ? length : end;
				continue;
			}
			if (c == '/' && code.charAt(i + 1) == '*')
			{
				var end:Int = code.indexOf('*/', i + 2);
				i = (end < 0) ? length : end + 2;
				continue;
			}
			if (c == '#' && isLineStart(code, i))
			{
				var end:Int = code.indexOf('\n', i);
				i = (end < 0) ? length : end;
				statementStart = i;
				continue;
			}
			if (c == '{') depth++;
			else if (c == '}')
			{
				depth--;
				if (depth == 0) statementStart = i + 1;
			}
			else if (c == ';' && depth == 0)
			{
				var statement:String = code.substring(statementStart, i);
				if (declaration.match(statement) && !~/[,]/.match(withoutParens(declaration.matched(4))))
				{
					out.add(code.substring(copied, statementStart));
					out.add(declaration.matched(1) + declaration.matched(2) + ' ' + declaration.matched(3) + ';');
					moved.push(declaration.matched(3) + ' = ' + declaration.matched(4).trim() + ';');
					copied = i + 1;
				}
				statementStart = i + 1;
			}
			i++;
		}
		if (moved.length == 0) return code;
		out.add(code.substring(copied, length));

		var result:String = out.toString();
		if (!mainStart.match(result)) return code;
		return mainStart.matchedLeft() + mainStart.matched(0) + '\n\t' + moved.join('\n\t') + mainStart.matchedRight();
	}

	static function withoutParens(text:String):String
	{
		var out:StringBuf = new StringBuf();
		var depth:Int = 0;
		for (k in 0...text.length)
		{
			var c:String = text.charAt(k);
			if (c == '(') depth++;
			else if (c == ')') depth--;
			else if (depth == 0) out.add(c);
		}
		return out.toString();
	}

	static function isLineStart(code:String, i:Int):Bool
	{
		var k:Int = i - 1;
		while (k >= 0 && (code.charAt(k) == ' ' || code.charAt(k) == '\t')) k--;
		return k < 0 || code.charAt(k) == '\n';
	}

	static function skipSpaces(code:String, i:Int):Int
	{
		while (i < code.length && isSpace(code.charAt(i))) i++;
		return i;
	}

	static inline function isSpace(c:String):Bool return c == ' ' || c == '\t' || c == '\n' || c == '\r';
	static inline function isDigit(c:String):Bool return c >= '0' && c <= '9' && c.length == 1;
	static inline function isOperator(c:String):Bool return c == '<' || c == '>' || c == '=' || c == '!' || c == '+' || c == '-' || c == '*' || c == '/' || c == '%';

	static function isWordChar(c:String):Bool
	{
		if (c == null || c.length != 1) return false;
		return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_';
	}
}
