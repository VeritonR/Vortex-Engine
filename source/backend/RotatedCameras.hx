package backend;

import flixel.FlxCamera;
import openfl.geom.Rectangle;

/**
 * Keeps a camera covered while it's turned (`camera.angle`).
 *
 * Flixel cuts what a camera draws to its own rectangle and only draws what's inside of that rectangle, and the turning happens after
 * that, to the cut picture: the corners of the camera were left empty, showing its background (or the cameras under it).
 * While a camera is turned, the cut and what's drawn grow just enough for the turned picture to still cover all of the camera,
 * what's around the view is shown in the corners instead. It's what scripts like "zCameraFix" did on older versions of flixel.
 */
class RotatedCameras
{
	static var installed:Bool = false;

	// cameras that have the bigger cut right now, to give them back their own once they aren't turned
	static var grown:Array<FlxCamera> = [];

	// how far what each of them draws was moved for the bigger cut, until the next frame (OpenFL shows it after flixel is done with
	// the frame, see `grow()`)
	static var moved:Map<FlxCamera, Array<Float>> = new Map();

	public static function install():Void
	{
		if(installed || !FlxG.renderTile) return;
		installed = true;

		// (before the cameras are cleared and filled with their background, and before anything is drawn)
		FlxG.signals.preDraw.add(beforeDraw);
		// (what the cameras tell about their view goes back to normal for the game's logic, what was drawn is kept)
		FlxG.signals.postDraw.add(afterDraw);
	}

	static function beforeDraw():Void
	{
		var index:Int = grown.length;
		while(--index >= 0)
		{
			var camera:FlxCamera = grown[index];
			if(camera == null || camera.flashSprite == null || !FlxG.cameras.list.contains(camera))
			{
				grown.splice(index, 1);
				moved.remove(camera);
			}
			else if(!isTurned(camera))
			{
				grown.splice(index, 1);
				putBack(camera);
				@:privateAccess camera.updateScrollRect();
			}
		}

		for (camera in FlxG.cameras.list)
			if(camera != null && camera.exists && camera.visible && camera.flashSprite != null && isTurned(camera))
				grow(camera);
	}

	static function afterDraw():Void
	{
		for (camera in grown)
		{
			@:privateAccess
			{
				camera.calcMarginX();
				camera.calcMarginY();
			}
		}
	}

	// What the camera draws back where flixel puts it (unless flixel already placed it again)
	static function putBack(camera:FlxCamera):Void
	{
		var by:Array<Float> = moved.get(camera);
		if(by == null) return;
		moved.remove(camera);
		if(camera.canvas != null && camera.canvas.x == by[2] && camera.canvas.y == by[3])
		{
			camera.canvas.x -= by[0];
			camera.canvas.y -= by[1];
		}
		#if FLX_DEBUG
		if(camera.debugLayer != null)
		{
			camera.debugLayer.x -= by[0];
			camera.debugLayer.y -= by[1];
		}
		#end
	}

	inline static function isTurned(camera:FlxCamera):Bool
	{
		// (turned upside down it's still covered, turned sideways it isn't: the camera isn't a square)
		return Math.abs(camera.flashSprite.rotation % 180) > 0.001;
	}

	static function grow(camera:FlxCamera):Void
	{
		// how much bigger the camera's rectangle has to be for it to still cover the camera when it's turned that much
		var radians:Float = camera.flashSprite.rotation * Math.PI / 180;
		var cos:Float = Math.abs(Math.cos(radians));
		var sin:Float = Math.abs(Math.sin(radians));
		var halfWidth:Float = camera.width / 2;
		var halfHeight:Float = camera.height / 2;
		// (never smaller: turned sideways, a camera taller than it's wide would lose the sides that the turned picture shows, which
		// Psych shows. A mod can have notes come across the whole screen on one like that)
		var extraX:Float = Math.max(0, (halfWidth * cos + halfHeight * sin) - halfWidth);
		var extraY:Float = Math.max(0, (halfWidth * sin + halfHeight * cos) - halfHeight);

		@:privateAccess
		{
			// what's drawn: the view, in the units of the world, which the camera's zoom changes
			camera.calcMarginX();
			camera.calcMarginY();
			camera.viewMarginX -= extraX / camera.scaleX * camera.initialZoom;
			camera.viewMarginY -= extraY / camera.scaleY * camera.initialZoom;

			// where it's cut, on the screen
			var rect:Rectangle = (camera._scrollRect != null) ? camera._scrollRect.scrollRect : null;
			if(rect == null) return;

			var screenX:Float = extraX * camera.initialZoom * FlxG.scaleMode.scale.x;
			var screenY:Float = extraY * camera.initialZoom * FlxG.scaleMode.scale.y;
			var width:Float = camera.width * camera.initialZoom * FlxG.scaleMode.scale.x;
			var height:Float = camera.height * camera.initialZoom * FlxG.scaleMode.scale.y;
			// (the cut starts at its corner, and what's drawn moves instead: OpenFL takes a cut that starts somewhere else for where it
			// is, and the shaders of a camera with filters (`setFilters`) got a picture that far from what was drawn, cut off on a side)
			rect.setTo(0, 0, width + screenX * 2, height + screenY * 2);
			camera._scrollRect.scrollRect = rect;
			camera._scrollRect.x = -0.5 * width - screenX;
			camera._scrollRect.y = -0.5 * height - screenY;

			putBack(camera); //(a camera turned since last time: flixel didn't put it back)
			if(camera.canvas != null)
			{
				camera.canvas.x += screenX;
				camera.canvas.y += screenY;
				moved.set(camera, [screenX, screenY, camera.canvas.x, camera.canvas.y]);
			}
			#if FLX_DEBUG
			if(camera.debugLayer != null)
			{
				camera.debugLayer.x += screenX;
				camera.debugLayer.y += screenY;
			}
			#end
		}

		if(!grown.contains(camera)) grown.push(camera);
	}
}
