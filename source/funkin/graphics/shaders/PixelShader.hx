package funkin.graphics.shaders;

import flixel.addons.display.FlxRuntimeShader;

/**
 * V-Slice 0.9's shader that makes a sprite look pixelated: `pixelIntensity` is how many pixels wide each block is (1 leaves it as it
 * is). Written for the engine (V-Slice's reads its code from a file of the base game).
 */
class PixelShader extends FlxRuntimeShader
{
	public var pixelIntensity(default, set):Int = 1;

	function set_pixelIntensity(value:Int):Int
	{
		pixelIntensity = (value < 1) ? 1 : value;
		setInt('pixelization', pixelIntensity);
		return value;
	}

	public function new()
	{
		super(FRAGMENT);
		pixelIntensity = 1;
	}

	static final FRAGMENT:String = '#pragma header

uniform int pixelization;

void main()
{
	vec2 block = vec2(float(pixelization)) / openfl_TextureSize;
	vec2 coord = openfl_TextureCoordv;
	if (pixelization > 1) coord = coord - mod(coord, block) + block * 0.5;
	gl_FragColor = flixel_texture2D(bitmap, coord);
}';
}
