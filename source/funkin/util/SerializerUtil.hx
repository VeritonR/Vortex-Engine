package funkin.util;

import haxe.Json;
import haxe.io.Bytes;

/**
 * Functions dedicated to serializing and deserializing data.
 * NOTE: Use `json2object` wherever possible, it's way more efficient.
 */
@:nullSafety
class SerializerUtil
{
  static final INDENT_CHAR:String = '\t';

  /**
   * Convert a Haxe object to a JSON string.
   * NOTE: Use `json2object.JsonWriter<T>` WHEREVER POSSIBLE. Do not use this one unless you ABSOLUTELY HAVE TO it's SLOW!
   * And don't even THINK about using `haxe.Json.stringify` without the replacer!
   *
   * @param input The object to serialize to JSON.
   * @param pretty Whether to format the output with indentation.
   * @return The JSON string representation of the input object.
   */
  public static function toJSON(input:Dynamic, pretty:Bool = true, ?params:Dynamic):String
  {
    // (0.9: an object with a serializer of its own writes itself, with the writer's options)
    if (Std.isOfType(input, funkin.util.tools.ISerializable)) return (input : funkin.util.tools.ISerializable).serialize(pretty, params);
    return Json.stringify(input, replacer, pretty ? INDENT_CHAR : null);
  }

  /**
   * The `ignoreNullOptionals` of the options a `serialize()` is given (0.9's json2object `JsonWriterParams`), or what it does
   * without them. (The json2object of the engine has no `ignoreDefaults`: fields with their default value are always written.)
   */
  public static function ignoresNulls(params:Dynamic, fallback:Bool):Bool
  {
    var given:Dynamic = (params != null) ? Reflect.field(params, 'ignoreNullOptionals') : null;
    return (given != null) ? (given == true) : fallback;
  }

  /**
   * Convert a JSON string to a Haxe object.
   *
   * @param input The JSON string to parse.
   * @return The parsed object, or null if parsing fails.
   */
  public static function fromJSON(input:String):Dynamic
  {
    input = sanitizeJSON(input);

    try
    {
      return Json.parse(input);
    }
    catch (e)
    {
      trace('An error occurred while parsing JSON from string data');
      trace(e);
      return null;
    }
  }

  /**
   * Convert a JSON byte array to a Haxe object.
   *
   * @param input The JSON byte array to parse.
   * @return The parsed object, or null if parsing fails.
   */
  public static function fromJSONBytes(input:Bytes):Null<Dynamic>
  {
    try
    {
      return Json.parse(input.toString());
    }
    catch (e:Dynamic)
    {
      trace('An error occurred while parsing JSON from byte data');
      trace(e);
      return null;
    }
  }

  /**
   * Customize how certain types are serialized when converting to JSON.
   */
  static function replacer(key:Dynamic, value:Dynamic):Dynamic
  {
    // Hacky because you can't use `isOfType` on a struct.
    if (key == 'version')
    {
      if (Std.isOfType(value, String)) return value;

      // Stringify Version objects.
      return serializeVersion(cast value);
    }

    // Else, return the value as-is.
    return value;
  }

  static inline function serializeVersion(value:thx.semver.Version):String
  {
    // (the engine's version of the library writes itself out the same way)
    return Std.string(value);
  }

  /**
   * Trims garbage data that may accompany JSON strings converted from bytes.
   */
  static function sanitizeJSON(data:String):String
  {
    var startIndex:Int = -1;
    var closeChar:String = '';
    for (i => c in data)
    {
      if (c == '{'.code || c == '['.code)
      {
        startIndex = i;
        closeChar = (c == '{'.code) ? '}' : ']';
        break;
      }
    }
    if (startIndex == -1) return data;

    var endIndex = data.lastIndexOf(closeChar);
    if (endIndex == -1) endIndex = data.length - 1;

    return data.substring(startIndex, endIndex + 1);
  }
}
