package funkin.util.tasks;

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

class ScriptLock
{
  #if (sys && FEATURE_MULTITHREADING)
  static final mutex:sys.thread.Mutex = new sys.thread.Mutex();
  #end

  /**
   * Run `fn` while holding the lock and hand back its result.
   */
  public static function run<T>(fn:Void->T):T
  {
    #if (sys && FEATURE_MULTITHREADING)
    mutex.acquire();
    try
    {
      var result:T = fn();
      mutex.release();
      return result;
    }
    catch (e:Dynamic)
    {
      mutex.release();
      throw e;
    }
    #else
    return fn();
    #end
  }
}
