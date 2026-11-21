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

import flixel.util.FlxColor;
import funkin.graphics.FunkinSprite;
import flixel.FlxCamera;
import flixel.math.FlxPoint;

@:nullSafety
class Lock extends FunkinSprite
{
  var colors:Array<FlxColor> = [
    0xFF31F2A5, 0xFF20ECCD, 0xFF24D9E8,
    0xFF20ECCD, 0xFF20C8D4, 0xFF209BDD,
    0xFF209BDD, 0xFF2362C9, 0xFF243FB9
  ];

  public function new(x:Float = 0, y:Float = 0, index:Int, settings:AtlasSpriteSettings)
  {
    var tint:FlxColor = colors[index];

    super(x, y);

    // VORTEX ENGINE: V-Slice colors the "color" layer of the lock's texture atlas, which the engine's atlases (flxanimate) can't do:
    // the lock is the engine's sheet of Character Select's locks, one color per slot (the same colors), with the same animations
    if (Assets.exists(Paths.image('charSelect/locks')))
    {
      var lockIndex:Int = (index >= 4) ? index - 2 : Std.int(Math.min(index + 1, 3));
      frames = Paths.getSparrowAtlas('charSelect/locks');
      animation.addByIndices('idle', 'LOCK FULL $lockIndex instance 1', [0], '', 24);
      animation.addByIndices('selected', 'LOCK FULL $lockIndex instance 1', [3, 4, 5], '', 24, false);
      animation.addByIndices('clicked', 'LOCK FULL $lockIndex instance 1', [9, 10, 11, 12, 13, 14, 15], '', 24, false);
      animation.play('idle');
      return;
    }

    loadTextureAtlas("charSelect/lock", null, {swfMode: settings.swfMode, uniqueInCache: settings.uniqueInCache});
    anim.play("idle");
    offset.set(230, 110);
  }
}
