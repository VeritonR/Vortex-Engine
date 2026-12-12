package funkin.external.apple;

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

#if ((ios || macos) && cpp)
/**
 * A utility class to get information about the mem usage.
 */
// Use the same Mach query as V-Slice without requiring its separate Objective-C project.
@:cppFileCode('#include <mach/mach.h>')
@:unreflective
class MemoryUtil
{
  /**
   * Retrieves the current process's resident set size (RSS) in bytes on Apple platforms.
   *
   * @return The resident set size (RSS) in bytes if successful; otherwise, returns 0 on failure.
   */
  @:functionCode('
    mach_task_basic_info_data_t stats;
    mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
    kern_return_t status = task_info(mach_task_self(), MACH_TASK_BASIC_INFO, reinterpret_cast<task_info_t>(&stats), &count);
    return status == KERN_SUCCESS ? stats.resident_size : 0;
  ')
  public static function getCurrentProcessRss():cpp.SizeT return 0;
}
#end
