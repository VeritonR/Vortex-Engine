package funkin.graphics;

import flixel.FlxCamera;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import flixel.system.FlxAssets.FlxGraphicAsset;
import flixel.addons.display.FlxSliceSprite;

/**
 * A 9-slice sprite (its edges keep their size when it's stretched) of V-Slice 0.9.
 */
class FunkinSliceSprite extends FlxSliceSprite
{
	public var vcamPoint:Null<FlxPoint> = null;

	public function new(graphic:FlxGraphicAsset, sliceRect:FlxRect, width:Float, height:Float, ?sourceRect:FlxRect)
	{
		super(graphic, sliceRect, width, height, sourceRect);
		stretchCenter = true;
		stretchTop = true;
		stretchBottom = true;
		stretchLeft = true;
		stretchRight = true;
	}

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
