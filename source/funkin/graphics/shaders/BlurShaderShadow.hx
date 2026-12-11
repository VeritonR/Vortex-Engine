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
import openfl.display.BitmapData;
import flixel.util.FlxColor;

class BlurShaderShadow extends FlxShader
{
  @:glFragmentSource('
    #pragma header
    // literally just offsets the image and colors it
    // used as the last step in the DropShadowLayer

    // x offset of drop shadow
    uniform float offsetX;
    // y offset of drop shadow
    uniform float offsetY;

    // color of shadow
    uniform vec4 shadowCol;

    void main()
    {
      vec2 imageRatio = vec2(1.0 / openfl_TextureSize.x, 1.0 / openfl_TextureSize.y);
      vec4 color = texture2D(bitmap, vec2(openfl_TextureCoordv.x - (offsetX*imageRatio.x),openfl_TextureCoordv.y - (offsetY*imageRatio.y)));

      gl_FragColor = vec4(shadowCol * color.a);
    }
  ')
  public function new(_shadowColor:FlxColor = 0xFF000000, _distX:Float = 5, _distY:Float = 5)
  {
    super();

    shadowCol.value = [_shadowColor.redFloat, _shadowColor.greenFloat, _shadowColor.blueFloat, _shadowColor.alphaFloat];
    offsetX.value = [_distX];
    offsetY.value = [_distY];
  }
}
