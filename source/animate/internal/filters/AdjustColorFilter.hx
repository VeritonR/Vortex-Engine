package animate.internal.filters;

import openfl.filters.ColorMatrixFilter;

/**
 * The colors of a camera or a sprite changed like Adobe Animate's "Adjust Color" does, as the library V-Slice 0.9 draws its texture
 * atlases with has it (scripts add its `filter` to a camera). Made with the engine's own library for that.
 */
@:keep
class AdjustColorFilter
{
	public var filter:ColorMatrixFilter = new ColorMatrixFilter();

	public function new() {}

	/** Brightness, contrast and saturation from -100 to 100, the hue in degrees. */
	public function set(brightness:Float, hue:Float, contrast:Float, saturation:Float):Void
	{
		#if flxanimate
		var color:flxanimate.motion.AdjustColor = new flxanimate.motion.AdjustColor();
		color.brightness = brightness / 2; //(that library doubles it)
		color.hue = hue;
		color.contrast = contrast;
		color.saturation = saturation;
		filter.matrix = [for (value in color.calculateFinalFlatArray()) value];
		#end
	}
}
