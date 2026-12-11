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

import flixel.graphics.tile.FlxGraphicsShader;
import openfl.display.BitmapData;

class ImageMaskShader extends FlxGraphicsShader
{
  public var maskImage(default, set):BitmapData;

  /*
    Loads an image for the mask.
    While you *could* directly set the value of the mask, this function works for both HTML5 and native targets.
   */
  public function loadMask(path:String)
  {
    #if html5
    BitmapData.loadFromFile(path).onComplete(function(bmp:BitmapData)
    {
      maskImage = bmp;
    });
    #else
    maskImage = Assets.getBitmapData(path, false);
    #end
  }

  function set_maskImage(_bitmapData:BitmapData):BitmapData
  {
    image.input = _bitmapData;

    return _bitmapData;
  }

  @:glFragmentSource('
        #pragma header

        uniform sampler2D image;

        void main()
        {
            vec4 originalTexture = flixel_texture2D(bitmap, openfl_TextureCoordv);
            vec4 maskTexture = flixel_texture2D(image, openfl_TextureCoordv);

            vec4 color = vec4(originalTexture.r * maskTexture.a, originalTexture.g * maskTexture.a, originalTexture.b * maskTexture.a, maskTexture.a);
            gl_FragColor = color;
        }
    ')
  public function new()
  {
    super();
  }
}
