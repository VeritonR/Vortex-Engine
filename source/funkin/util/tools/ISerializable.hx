package funkin.util.tools;

// (V-Slice's own imports, from its funkin/import.hx: this file is V-Slice's)
#if !macro
import funkin.util.Constants;
import funkin.Assets;
import funkin.Paths;
import funkin.Preferences;
import flixel.FlxG;
import haxe.ds.Option;

using Lambda;
using StringTools;
using thx.Arrays;
using funkin.util.tools.ArraySortTools;
using funkin.util.tools.ArrayTools;
using funkin.util.tools.FloatTools;
using funkin.util.tools.Int64Tools;
using funkin.util.tools.IntTools;
using funkin.util.tools.IteratorTools;
using funkin.util.tools.MapTools;
using funkin.util.tools.SongEventDataArrayTools;
using funkin.util.tools.SongNoteDataArrayTools;
using funkin.util.tools.StringTools;
using funkin.util.AnsiUtil;
#end

/**
 * Implement this on a class to specify a custom function for serializing its objects into JSON.
 * NOTE: Objects that don't implement this can still be serialized!
 * This just provides a custom implementation that's usually faster or reduces incompatibility.
 */
@:nullSafety
interface ISerializable
{
  /**
   * Serialize this object into a JSON string.
   *
   * @param pretty Whether to use pretty formatting on the output.
   * @param params Optionally use specific options when serializing.
   * @return This object, converted into a JSON string.
   */
  public function serialize(pretty:Bool = true, ?params:Dynamic):String;
}
