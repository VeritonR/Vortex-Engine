package funkin.ui.charSelect;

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

import flixel.FlxG;

/**
 * Utility class for handling the atlases loaded by CharSelect & co. in an efficient way.
 * TODO: Maybe this should be a general utility class instead?
 */
class CharSelectAtlasHandler
{
  // VORTEX ENGINE: the engine's texture atlases are flxanimate's, loaded by `FunkinSprite.loadTextureAtlas()`: an atlas here is its
  // folder, null if it isn't there (V-Slice's are flixel-animate's frames)
  static final framesCache:Map<String, String> = [];

  public static function loadAtlas(path:String, ?settings:Dynamic):Null<String>
  {
    if (framesCache.exists(path)) return framesCache.get(path);

    var folder:String = Paths.animateAtlas(path);
    if (!Assets.exists('images/' + folder + '/Animation.json') && !Assets.exists(folder + '/Animation.json'))
    {
      FlxG.log.error('Failed to load atlas at path $path!');
      return null;
    }
    framesCache.set(path, path);
    return path;
  }

  public static function clearAtlasCache():Void
  {
    framesCache.clear();
  }
}
