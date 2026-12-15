package hxc;

import openfl.display.BlendMode;

// What scripts get in place of what they can't use as it is: abstracts and inline functions (which aren't there when the
// game runs), and Polymod's marks. Each one keeps its own name (`hxc.ScriptBlendMode`...), this is only the file they're in.

/**
 * What a script gets for importing something that's only a type (a typedef of a structure: V-Slice's `SongMetadata`, `StageData`...).
 * Scripts only name types with those, which they don't check: there's nothing to do with one, and the import isn't a missing one.
 */
@:keep
class TypeOnly {}

/**
 * Polymod's mark of the objects made from scripts (`Std.isOfType(thing, HScriptedClass)`). Nothing is made of it:
 * `HxcRuntime.isOfType()` answers for it with whether the object comes from a script.
 */
interface HScriptedClass {}

#if HSCRIPT_ALLOWED
/**
 * `haxe.Json` for the scripts. The functions of the real one are put right where they're used when the game is built,
 * so there's nothing of them left to be found by name while it runs: `Json.parse()` wouldn't exist for a script.
 */
class HxcJson
{
	public static function parse(text:String):Dynamic
	{
		return haxe.Json.parse(text);
	}

	public static function stringify(value:Dynamic, ?replacer:(key:Dynamic, value:Dynamic) -> Dynamic, ?space:String):String
	{
		return haxe.Json.stringify(value, replacer, space);
	}
}
#end

/**
 * `openfl.display.BlendMode` for scripts (`import openfl.display.BlendMode;`, `sprite.blend = BlendMode.ADD`). It's an abstract,
 * which scripts can't import as it is: these are its values, the same ones the game uses.
 */
@:keep
class ScriptBlendMode
{
	public static var ADD:BlendMode = BlendMode.ADD;
	public static var ALPHA:BlendMode = BlendMode.ALPHA;
	public static var DARKEN:BlendMode = BlendMode.DARKEN;
	public static var DIFFERENCE:BlendMode = BlendMode.DIFFERENCE;
	public static var ERASE:BlendMode = BlendMode.ERASE;
	public static var HARDLIGHT:BlendMode = BlendMode.HARDLIGHT;
	public static var INVERT:BlendMode = BlendMode.INVERT;
	public static var LAYER:BlendMode = BlendMode.LAYER;
	public static var LIGHTEN:BlendMode = BlendMode.LIGHTEN;
	public static var MULTIPLY:BlendMode = BlendMode.MULTIPLY;
	public static var NORMAL:BlendMode = BlendMode.NORMAL;
	public static var OVERLAY:BlendMode = BlendMode.OVERLAY;
	public static var SCREEN:BlendMode = BlendMode.SCREEN;
	public static var SHADER:BlendMode = BlendMode.SHADER;
	public static var SUBTRACT:BlendMode = BlendMode.SUBTRACT;

	// V-Slice's version of OpenFL has these too (done by the cameras here, like on V-Slice: see backend.CameraBlend)
	public static var COLORDODGE:BlendMode = cast 15;
	public static var COLORBURN:BlendMode = cast 16;
	public static var SOFTLIGHT:BlendMode = cast 17;
	public static var EXCLUSION:BlendMode = cast 18;
	public static var HUE:BlendMode = cast 19;
	public static var SATURATION:BlendMode = cast 20;
	public static var COLOR:BlendMode = cast 21;
	public static var LUMINOSITY:BlendMode = cast 22;

	public static function fromString(value:String):BlendMode
		return psychlua.LuaUtils.blendModeFromString(value);
}

/**
 * flixel's kinds of tweens (`FlxTweenType.PINGPONG`) for scripts: an enum of numbers, which scripts can't import as it is.
 */
class ScriptTweenType
{
	public static var PERSIST:Int = 1;
	public static var LOOPING:Int = 2;
	public static var PINGPONG:Int = 4;
	public static var ONESHOT:Int = 8;
	public static var BACKWARD:Int = 16;
}

/**
 * Haxe's `StringTools` as scripts get it (`StringTools.contains(text, "a")`, or `text.contains("a")` with `using StringTools`).
 * Some of Haxe's are inline, which only exist where the game's code uses them: scripts can't call those. Here all of them are real.
 */
class ScriptStringTools
{
	// On V-Slice `Paths.image()` gives the image's path, here the image itself (scripts load it right away): text functions given one
	// work with its path ("images/thing.png"), like a script that looks for the ".json" beside it does (SKYREBORN's gallery).
	// Nothing found is no text at all, where V-Slice would have given a path that isn't there
	static function text(s:Dynamic):String
	{
		if(s == null) return '';
		if(Std.isOfType(s, flixel.graphics.FlxGraphic)) return cast(s, flixel.graphics.FlxGraphic).key;
		return Std.string(s);
	}

	public static function urlEncode(s:Dynamic):String return StringTools.urlEncode(text(s));
	public static function urlDecode(s:Dynamic):String return StringTools.urlDecode(text(s));
	public static function htmlEscape(s:Dynamic, ?quotes:Bool):String return StringTools.htmlEscape(text(s), quotes);
	public static function htmlUnescape(s:Dynamic):String return StringTools.htmlUnescape(text(s));
	public static function contains(s:Dynamic, value:String):Bool return text(s) != null && value != null && text(s).indexOf(value) != -1;
	public static function startsWith(s:Dynamic, start:String):Bool return StringTools.startsWith(text(s), start);
	public static function endsWith(s:Dynamic, end:String):Bool return StringTools.endsWith(text(s), end);
	public static function isSpace(s:Dynamic, pos:Int):Bool return StringTools.isSpace(text(s), pos);
	public static function ltrim(s:Dynamic):String return StringTools.ltrim(text(s));
	public static function rtrim(s:Dynamic):String return StringTools.rtrim(text(s));
	public static function trim(s:Dynamic):String return StringTools.trim(text(s));
	public static function lpad(s:Dynamic, c:String, l:Int):String return StringTools.lpad(text(s), c, l);
	public static function rpad(s:Dynamic, c:String, l:Int):String return StringTools.rpad(text(s), c, l);
	public static function replace(s:Dynamic, sub:String, by:String):String return StringTools.replace(text(s), sub, by);
	public static function hex(n:Int, ?digits:Int):String return StringTools.hex(n, digits);
	public static function fastCodeAt(s:Dynamic, index:Int):Int return StringTools.fastCodeAt(text(s), index);
	public static function unsafeCodeAt(s:Dynamic, index:Int):Int return StringTools.unsafeCodeAt(text(s), index);
	public static function iterator(s:Dynamic):Iterator<Int> return new haxe.iterators.StringIterator(text(s));
	public static function keyValueIterator(s:Dynamic):KeyValueIterator<Int, Int> return new haxe.iterators.StringKeyValueIterator(text(s));
	public static function isEof(c:Int):Bool return StringTools.isEof(c);
	public static function quoteUnixArg(argument:String):String return haxe.SysTools.quoteUnixArg(argument);
	public static function quoteWinArg(argument:String, escapeMetaCharacters:Bool):String return haxe.SysTools.quoteWinArg(argument, escapeMetaCharacters);
}
