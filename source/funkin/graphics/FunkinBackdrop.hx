package funkin.graphics;

import flixel.FlxCamera;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import flixel.system.FlxAssets.FlxGraphicAsset;
import flixel.addons.display.FlxBackdrop;

/**
 * A backdrop (a picture repeated over the whole screen) of V-Slice 0.9, for the stages' scripts.
 */
class FunkinBackdrop extends FlxBackdrop
{
	public var vcamPoint:Null<FlxPoint> = null;

	/**
	 * Where it's drawn from (0.9): like any sprite, or from the point of a virtual camera when it has one (`vcamPoint`, what 0.9's
	 * camera editor sets).
	 */
	override function getScreenPosition(?result:FlxPoint, ?camera:FlxCamera):FlxPoint
	{
		if(vcamPoint == null) return super.getScreenPosition(result, camera);
		if(result == null) result = FlxPoint.get();
		if(camera == null) camera = FlxG.camera;
		result.set(x, y);
		return result.subtract((vcamPoint.x * scrollFactor.x) + camera.scroll.x, (vcamPoint.y * scrollFactor.y) + camera.scroll.y);
	}
}
