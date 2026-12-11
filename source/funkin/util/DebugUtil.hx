package funkin.util;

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
 * Utility functions for debugging.
 */
class DebugUtil
{
  /**
   * Print the current call stack.
   */
  public static function printCallStack():Void
  {
    var callStack:Array<haxe.CallStack.StackItem> = haxe.CallStack.callStack();
    var result:String = '';

    for (stackItem in callStack)
    {
      switch (stackItem)
      {
        case FilePos(innerStackItem, file, line, column):
          result += ' in ${file}#${line}';
          if (column != null) result += ':${column}';
        case CFunction:
          result += '[Function] ';
        case Module(m):
          result += '[Module(${m})] ';
        case Method(classname, method):
          result += '[Function(${classname}.${method})] ';
        case LocalFunction(v):
          result += '[LocalFunction(${v})] ';
      }
      result += '\n';
    }

    trace(result);
  }
}
