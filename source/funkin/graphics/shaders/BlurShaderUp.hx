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

class BlurShaderUp extends FlxShader
{
  @:glFragmentSource('
    #pragma header

		// slightly edited Dual Kawase implementation taken from https://blog.frost.kiwi/dual-kawase/
		// this is the up-sample part of the effect.

		// blur strength (distance of samples)
		uniform float offset;
		// scale of current image
		uniform float scale;

		void main()
		{
			vec2 uv = openfl_TextureCoordv / scale;
			vec2 rcp = vec2(1.0 / (openfl_TextureSize.x/scale), 1.0 / (openfl_TextureSize.y/scale));

			vec2 halfpixel = rcp * 0.5;
			vec2 o = halfpixel * (offset / scale);

			vec4 color = vec4(0.0, 0.0, 0.0, 0.0);

			color += flixel_texture2D(bitmap, uv + vec2(-o.x * 2.0, 0.0));
			color += flixel_texture2D(bitmap, uv + vec2( o.x * 2.0, 0.0));
			color += flixel_texture2D(bitmap, uv + vec2(0.0, -o.y * 2.0));
			color += flixel_texture2D(bitmap, uv + vec2(0.0,  o.y * 2.0));

			color += flixel_texture2D(bitmap, uv + vec2(-o.x,  o.y)) * 2.0;
			color += flixel_texture2D(bitmap, uv + vec2( o.x,  o.y)) * 2.0;
			color += flixel_texture2D(bitmap, uv + vec2(-o.x, -o.y)) * 2.0;
			color += flixel_texture2D(bitmap, uv + vec2( o.x, -o.y)) * 2.0;

			gl_FragColor = color / 12.0;
		}
  ')
  public function new(_scale:Float = 1, _offset:Float = 1)
  {
    super();
    offset.value = [_offset];
    scale.value = [_scale];
  }
}
