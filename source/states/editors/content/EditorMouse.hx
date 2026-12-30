package states.editors.content;

/**
 * Mouse controls the editors that show a scene share: the wheel zooms in and out where the mouse is, and the middle button
 * (held and moved) moves the camera around.
 */
class EditorMouse
{
	/**
	 * Returns true if the camera was moved or zoomed.
	 */
	public static function cameraControls(camera:FlxCamera, minZoom:Float, maxZoom:Float):Bool
	{
		var changed:Bool = false;

		#if FLX_MOUSE
		if(FlxG.mouse.wheel != 0)
		{
			// (what's under the mouse stays under it)
			var before:FlxPoint = FlxG.mouse.getWorldPosition(camera);
			var zoom:Float = camera.zoom * Math.pow(1.1, FlxG.mouse.wheel);
			camera.zoom = FlxMath.bound(zoom, minZoom, maxZoom);
			var after:FlxPoint = FlxG.mouse.getWorldPosition(camera);
			camera.scroll.x += before.x - after.x;
			camera.scroll.y += before.y - after.y;
			before.put();
			after.put();
			changed = true;
		}

		#if FLX_MOUSE_ADVANCED
		if(FlxG.mouse.pressedMiddle && (FlxG.mouse.deltaScreenX != 0 || FlxG.mouse.deltaScreenY != 0))
		{
			// (already in the scene's pixels: divided by the zoom once more, the scene ran away from the mouse with the camera far)
			camera.scroll.x -= FlxG.mouse.deltaViewX;
			camera.scroll.y -= FlxG.mouse.deltaViewY;
			changed = true;
		}
		#end
		#end

		return changed;
	}
}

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
