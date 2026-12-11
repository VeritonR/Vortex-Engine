package funkin.graphics.shaders;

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

import flixel.system.FlxAssets.FlxShader;

/**
 * Cuts out the top or bottom half of a sprite.
 */
class VerticalCutShader extends FlxShader
{
  /**
   * The type of cut to apply.
   */
  public var cutType(default, set):VerticalCutType;

  function set_cutType(value:VerticalCutType):VerticalCutType
  {
    if (value == cutType) return value;

    cutType = value;

    switch (value)
    {
      case TOP:
        cutTop.value = [true];
      case BOTTOM:
        cutTop.value = [false];
    }

    return value;
  }

  @:glFragmentSource('
    #pragma header

    uniform bool cutTop;

    void main()
    {
      if (cutTop && openfl_TextureCoordv.y < 0.5)
      {
        gl_FragColor = vec4(0.0, 0.0, 0.0, 0.0);
      }
      else if (!cutTop && openfl_TextureCoordv.y > 0.5)
      {
        gl_FragColor = vec4(0.0, 0.0, 0.0, 0.0);
      }
      else
      {
        gl_FragColor = flixel_texture2D(bitmap, openfl_TextureCoordv);
      }
    }
')
  public function new(type:VerticalCutType)
  {
    super();

    cutType = type;
  }
}

enum VerticalCutType
{
  TOP;
  BOTTOM;
}
