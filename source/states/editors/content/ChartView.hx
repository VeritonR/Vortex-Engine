package states.editors.content;

/**
 * Moves what a camera shows to the sides and up or down, on top of its zoom: the chart editor's view (Ctrl + mouse wheel, the
 * middle button held). Its picture is moved inside it, so nothing at its edges is cut, and the mouse's place on it
 * (`FlxG.mouse.getWorldPosition()` goes by `viewMarginX`) is worked out by the chart editor itself. What's drawn is chosen by the
 * camera's margins, made wide enough for both sides: flixel takes them as the same on both sides.
 * Call it every frame before drawing: flixel puts the camera's picture back in the middle when its zoom or size changes.
 */
@:access(flixel.FlxCamera)
class ChartView
{
	public static function show(camera:FlxCamera, moveX:Float, moveY:Float):Void
	{
		if(camera == null || !FlxG.renderTile || camera.canvas == null) return;

		// (flixel's margins: from the middle of the camera, see FlxCamera.calcMarginX())
		var marginX:Float = 0.5 * camera.width * (camera.scaleX - camera.initialZoom) / camera.scaleX;
		var marginY:Float = 0.5 * camera.height * (camera.scaleY - camera.initialZoom) / camera.scaleY;
		camera.canvas.x = -(marginX + moveX) * camera.scaleX * FlxG.scaleMode.scale.x;
		camera.canvas.y = -(marginY + moveY) * camera.scaleY * FlxG.scaleMode.scale.y;
		camera.viewMarginX = marginX - Math.abs(moveX);
		camera.viewMarginY = marginY - Math.abs(moveY);
	}
}
