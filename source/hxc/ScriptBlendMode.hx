package hxc;

import openfl.display.BlendMode;

/**
 * `openfl.display.BlendMode` for scripts (`import openfl.display.BlendMode;`, `sprite.blend = BlendMode.ADD`). It's an abstract,
 * which scripts can't import as it is: these are its values, the same ones the game uses.
 */
@:keep
class ScriptBlendMode
{
	public static var ADD:BlendMode = BlendMode.ADD;
	public static var ALPHA:BlendMode = BlendMode.ALPHA;
	public static var DARKEN:BlendMode = BlendMode.DARKEN;
	public static var DIFFERENCE:BlendMode = BlendMode.DIFFERENCE;
	public static var ERASE:BlendMode = BlendMode.ERASE;
	public static var HARDLIGHT:BlendMode = BlendMode.HARDLIGHT;
	public static var INVERT:BlendMode = BlendMode.INVERT;
	public static var LAYER:BlendMode = BlendMode.LAYER;
	public static var LIGHTEN:BlendMode = BlendMode.LIGHTEN;
	public static var MULTIPLY:BlendMode = BlendMode.MULTIPLY;
	public static var NORMAL:BlendMode = BlendMode.NORMAL;
	public static var OVERLAY:BlendMode = BlendMode.OVERLAY;
	public static var SCREEN:BlendMode = BlendMode.SCREEN;
	public static var SHADER:BlendMode = BlendMode.SHADER;
	public static var SUBTRACT:BlendMode = BlendMode.SUBTRACT;

	// V-Slice's version of OpenFL has these too (done by the cameras here, like on V-Slice: see backend.CameraBlend)
	public static var COLORDODGE:BlendMode = cast 15;
	public static var COLORBURN:BlendMode = cast 16;
	public static var SOFTLIGHT:BlendMode = cast 17;
	public static var EXCLUSION:BlendMode = cast 18;
	public static var HUE:BlendMode = cast 19;
	public static var SATURATION:BlendMode = cast 20;
	public static var COLOR:BlendMode = cast 21;
	public static var LUMINOSITY:BlendMode = cast 22;

	public static function fromString(value:String):BlendMode
		return psychlua.LuaUtils.blendModeFromString(value);
}
