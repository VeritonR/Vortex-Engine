package flxanimate;

import openfl.display.BitmapData;
import openfl.display.GraphicsShader;

/**
 * Cuts a masked layer of a texture atlas by its mask on the graphics card (V-Slice's way, flixel-animate's `MaskShader`): what's
 * drawn keeps the mask's transparency at each pixel, and nothing where the mask has nothing. See `PsychFlxAnimate.renderFilter()`.
 */
class AtlasMaskShader extends GraphicsShader
{
	@:glFragmentSource('
		#pragma header

		uniform sampler2D maskBitmap;
		uniform vec2 maskUVOffset;
		uniform vec2 maskUVScale;

		void main()
		{
			vec2 maskCoord = (openfl_TextureCoordv * maskUVScale) + maskUVOffset;
			if (maskCoord.x < 0.0 || maskCoord.y < 0.0 || maskCoord.x > 1.0 || maskCoord.y > 1.0)
			{
				gl_FragColor = vec4(0.0);
				return;
			}
			float maskAlpha = texture2D(maskBitmap, maskCoord).a;
			if (maskAlpha <= 0.0)
			{
				gl_FragColor = vec4(0.0);
				return;
			}
			gl_FragColor = texture2D(bitmap, openfl_TextureCoordv) * maskAlpha;
		}
	')
	public function new()
	{
		super();
		maskUVOffset.value = [0, 0];
		maskUVScale.value = [1, 1];
	}

	/**
	 * For `content` (the masked layer's bitmap) cut by `mask`, whose top left corner is `offsetX`, `offsetY` pixels up and left of
	 * the content's.
	 */
	public function setup(content:BitmapData, mask:BitmapData, offsetX:Float, offsetY:Float):AtlasMaskShader
	{
		maskBitmap.input = mask;
		maskBitmap.filter = NEAREST;
		maskUVOffset.value[0] = offsetX / mask.width;
		maskUVOffset.value[1] = offsetY / mask.height;
		maskUVScale.value[0] = content.width / mask.width;
		maskUVScale.value[1] = content.height / mask.height;
		return this;
	}
}
