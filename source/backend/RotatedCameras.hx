package backend;

import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.graphics.frames.FlxFrame;
import flixel.math.FlxMatrix;
import flixel.math.FlxRect;
import openfl.geom.Rectangle;

/**
 * Keeps a camera covered while it's turned (`camera.angle`), pushed a bit to a side (`camera.x`) or shaking.
 *
 * Flixel cuts what a camera draws to its own rectangle and only draws what's inside of that rectangle, and the turning happens after
 * that, to the cut picture: the corners of the camera were left empty, showing its background (or the cameras under it).
 * While a camera is turned, the cut and what's drawn grow just enough for the turned picture to still cover all of the camera,
 * what's around the view is shown in the corners instead. It's what scripts like "zCameraFix" did on older versions of flixel.
 * The same for a camera as big as the game that a script pushes a bit (a sway on the beat) or shakes: it left a side empty.
 *
 * What a script keeps right outside of the screen to hide it (the black bars of a cutscene, a card that slides in) stays hidden, and
 * a plain color that reaches the edge of the screen (those bars once they're in, a flash) goes on to the corner.
 *
 * Also turns what a camera shows by V-Slice's `scrollAngle` (a field flixel doesn't have, see `hxc.FlxSpriteMacro.buildCamera()`):
 * V-Slice's flixel turns the picture inside of the camera's rectangle around its middle, which stays where it is, and draws what's
 * around the view for the corners. Here what the camera draws is turned the same way until the next frame (OpenFL shows it after
 * flixel is done with the frame), and its view grows for the corners like the one of a turned camera.
 */
class RotatedCameras
{
	static var installed:Bool = false;

	// a script can move a camera on purpose too, out of the screen or to share it with another: that isn't filled (part of the screen)
	static inline final PUSHED:Float = 0.08;

	/** If any camera has the bigger cut on this frame. */
	public static var active:Bool = false;

	// cameras that have the bigger cut right now, to give them back their own once they aren't turned
	static var grown:Array<FlxCamera> = [];
	static var views:Map<FlxCamera, GrownView> = new Map();

	// how far what each of them draws was moved for the bigger cut, until the next frame (OpenFL shows it after flixel is done with
	// the frame, see `grow()`)
	static var moved:Map<FlxCamera, Array<Float>> = new Map();

	// cameras whose picture is turned by their `scrollAngle` right now, with where what they draw was before it was turned and where
	// it was put (see `turnScroll()`)
	static var scrolled:Map<FlxCamera, Array<Float>> = new Map();
	static var scrolledList:Array<FlxCamera> = [];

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
		// (what they draw is put back first: the bigger cut of a turned camera moves it from where flixel put it)
		for (camera in scrolledList) unturnScroll(camera);
		scrolledList.resize(0);

		var index:Int = grown.length;
		while(--index >= 0)
		{
			var camera:FlxCamera = grown[index];
			if(camera == null || camera.flashSprite == null || !FlxG.cameras.list.contains(camera))
			{
				grown.splice(index, 1);
				moved.remove(camera);
				views.remove(camera);
			}
			else if(!isTurned(camera) && !isPushed(camera))
			{
				grown.splice(index, 1);
				// (unless its own cut is already back, with the sides of the window on a wide one)
				if(isOurs(camera))
				{
					putBack(camera);
					@:privateAccess camera.updateScrollRect();
				}
				moved.remove(camera);
				views.remove(camera);
			}
		}

		for (camera in FlxG.cameras.list)
			if(camera != null && camera.exists && camera.visible && camera.flashSprite != null && (isTurned(camera) || isPushed(camera)))
				grow(camera);
		active = grown.length > 0;

		for (camera in FlxG.cameras.list)
			if(camera != null && camera.exists && camera.visible && camera.canvas != null && Math.abs(camera.scrollAngle % 360) > 0.001)
				turnScroll(camera);
	}

	static function afterDraw():Void
	{
		@:privateAccess for (camera in scrolledList)
		{
			camera.calcMarginX();
			camera.calcMarginY();
		}
		for (camera in grown)
		{
			var view:GrownView = views.get(camera);
			@:privateAccess camera.viewMarginX = view.marginX;
			@:privateAccess camera.viewMarginY = view.marginY;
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

	// Turns what the camera draws by its `scrollAngle` around the middle of its rectangle, and makes its view big enough for the
	// turned picture to cover the camera
	static function turnScroll(camera:FlxCamera):Void
	{
		var degrees:Float = camera.scrollAngle % 360;
		var radians:Float = degrees * Math.PI / 180;
		var cos:Float = Math.cos(radians);
		var sin:Float = Math.sin(radians);
		var halfWidth:Float = camera.width / 2;
		var halfHeight:Float = camera.height / 2;
		var extraX:Float = Math.max(0, (halfWidth * Math.abs(cos) + halfHeight * Math.abs(sin)) - halfWidth);
		var extraY:Float = Math.max(0, (halfWidth * Math.abs(sin) + halfHeight * Math.abs(cos)) - halfHeight);

		@:privateAccess
		{
			// (on top of what a turned camera's view already grew, see `grow()`)
			camera.viewMarginX -= extraX / camera.scaleX * camera.initialZoom;
			camera.viewMarginY -= extraY / camera.scaleY * camera.initialZoom;

			// the middle of the rectangle what's drawn is cut to, where it's drawn
			var rect:Rectangle = (camera._scrollRect != null) ? camera._scrollRect.scrollRect : null;
			var middleX:Float = (rect != null) ? rect.width / 2 : camera.width * camera.initialZoom * FlxG.scaleMode.scale.x / 2;
			var middleY:Float = (rect != null) ? rect.height / 2 : camera.height * camera.initialZoom * FlxG.scaleMode.scale.y / 2;

			var canvas = camera.canvas;
			var x:Float = canvas.x;
			var y:Float = canvas.y;
			canvas.rotation = degrees;
			canvas.x = middleX + (x - middleX) * cos - (y - middleY) * sin;
			canvas.y = middleY + (x - middleX) * sin + (y - middleY) * cos;
			scrolled.set(camera, [x, y, canvas.x, canvas.y]);
		}
		scrolledList.push(camera);
	}

	// What the camera draws back where it was before `turnScroll()` (unless flixel already placed it again)
	static function unturnScroll(camera:FlxCamera):Void
	{
		var by:Array<Float> = scrolled.get(camera);
		scrolled.remove(camera);
		if(by == null || camera.canvas == null) return;
		camera.canvas.rotation = 0;
		if(camera.canvas.x == by[2] && camera.canvas.y == by[3])
		{
			camera.canvas.x = by[0];
			camera.canvas.y = by[1];
		}
	}

	inline static function isTurned(camera:FlxCamera):Bool
	{
		// (turned upside down it's still covered, turned sideways it isn't: the camera isn't a square)
		return Math.abs(camera.flashSprite.rotation % 180) > 0.001;
	}

	// How far from its place on the screen it's shown, in the window's pixels
	static inline function pushX(camera:FlxCamera):Float return camera.flashSprite.x - FlxG.width * 0.5 * FlxG.scaleMode.scale.x;
	static inline function pushY(camera:FlxCamera):Float return camera.flashSprite.y - FlxG.height * 0.5 * FlxG.scaleMode.scale.y;

	static function canBePushed(camera:FlxCamera):Bool
	{
		if(camera.width < FlxG.width || camera.height < FlxG.height) return false;
		return Math.abs(pushX(camera)) <= FlxG.width * PUSHED * FlxG.scaleMode.scale.x
			&& Math.abs(pushY(camera)) <= FlxG.height * PUSHED * FlxG.scaleMode.scale.y;
	}

	static function isPushed(camera:FlxCamera):Bool
	{
		if(Math.abs(pushX(camera)) < 0.01 && Math.abs(pushY(camera)) < 0.01) return false;
		// (the picture its shaders are drawn on would have another size on every frame of a shake)
		if(camera.filtersEnabled && camera.filters != null && camera.filters.length > 0) return false;
		return canBePushed(camera);
	}

	// If the cut it has is still the bigger one
	static function isOurs(camera:FlxCamera):Bool
	{
		var view:GrownView = views.get(camera);
		var rect:Rectangle = @:privateAccess ((camera._scrollRect != null) ? camera._scrollRect.scrollRect : null);
		return view != null && rect != null && rect.width == view.width && rect.height == view.height;
	}

	/** A camera's own cut was changed while the frame is drawn (the sides of a wide window, see backend.GameScaleMode). */
	public static function cutChanged(camera:FlxCamera):Void
	{
		if(active && grown.contains(camera)) grow(camera);
	}

	static function grow(camera:FlxCamera):Void
	{
		@:privateAccess
		{
			var rect:Rectangle = (camera._scrollRect != null) ? camera._scrollRect.scrollRect : null;
			if(rect == null) return;

			// its own cut, from its middle, in the window's pixels (a wide window's is bigger than the camera). Flixel and
			// backend.GameScaleMode put it back when they place the camera again
			var view:GrownView = views.get(camera);
			if(view == null) views.set(camera, view = new GrownView());
			if(rect.width != view.width || rect.height != view.height)
			{
				view.halfWidth = rect.width / 2;
				view.halfHeight = rect.height / 2;
			}

			// how much bigger it has to be for it to still cover the camera when it's turned that much
			var radians:Float = camera.flashSprite.rotation * Math.PI / 180;
			var realCos:Float = Math.cos(radians);
			var realSin:Float = Math.sin(radians);
			var cos:Float = Math.abs(realCos);
			var sin:Float = Math.abs(realSin);
			// (never smaller: turned sideways, a camera taller than it's wide would lose the sides that the turned picture shows, which
			// Psych shows. A mod can have notes come across the whole screen on one like that)
			var extraX:Float = 0;
			var extraY:Float = 0;
			if(isTurned(camera))
			{
				extraX = Math.max(0, view.halfWidth * cos + view.halfHeight * sin - view.halfWidth);
				extraY = Math.max(0, view.halfWidth * sin + view.halfHeight * cos - view.halfHeight);
			}

			// and to still cover the screen from where it was pushed to
			if(canBePushed(camera))
			{
				var scale = FlxG.scaleMode.scale;
				var screenWidth:Float = Math.min(view.halfWidth, (FlxG.width * 0.5 + GameScaleMode.songPad()) * scale.x);
				var screenHeight:Float = Math.min(view.halfHeight, (FlxG.height * 0.5 + GameScaleMode.songPad(true)) * scale.y);
				var x:Float = pushX(camera);
				var y:Float = pushY(camera);
				extraX = Math.max(extraX, screenWidth * cos + screenHeight * sin + Math.abs(x * realCos + y * realSin) - view.halfWidth);
				extraY = Math.max(extraY, screenWidth * sin + screenHeight * cos + Math.abs(y * realCos - x * realSin) - view.halfHeight);
			}

			// what's drawn: the view, in the units of the world, which the camera's zoom changes
			// (its own cut can be bigger than the camera, but what backend.GameScaleMode hides on its sides stays hidden)
			view.marginX = camera.viewMarginX;
			view.marginY = camera.viewMarginY;
			camera.viewMarginX -= extraX / FlxG.scaleMode.scale.x / camera.scaleX;
			camera.viewMarginY -= extraY / FlxG.scaleMode.scale.y / camera.scaleY;
			view.small = extraX <= view.halfWidth * 0.16 && extraY <= view.halfHeight * 0.16;

			// where it's cut, on the screen
			view.width = (view.halfWidth + extraX) * 2;
			view.height = (view.halfHeight + extraY) * 2;
			// (the cut starts at its corner, and what's drawn moves instead: OpenFL takes a cut that starts somewhere else for where it
			// is, and the shaders of a camera with filters (`setFilters`) got a picture that far from what was drawn, cut off on a side)
			rect.setTo(0, 0, view.width, view.height);
			camera._scrollRect.scrollRect = rect;
			camera._scrollRect.x = -0.5 * view.width;
			camera._scrollRect.y = -0.5 * view.height;

			putBack(camera); //(a camera turned since last time: flixel didn't put it back)
			if(camera.canvas != null)
			{
				camera.canvas.x += extraX;
				camera.canvas.y += extraY;
				moved.set(camera, [extraX, extraY, camera.canvas.x, camera.canvas.y]);
			}
			#if FLX_DEBUG
			if(camera.debugLayer != null)
			{
				camera.debugLayer.x += extraX;
				camera.debugLayer.y += extraY;
			}
			#end
		}

		if(!grown.contains(camera)) grown.push(camera);
	}

	// ------------------------------------------------------------------------------------------
	// What's drawn on them (called by flixel's sprites, see backend.macro.LibraryHooks)
	// ------------------------------------------------------------------------------------------

	static var bounds:FlxRect = FlxRect.get();

	// What has its place on the screen, not on the stage
	static inline function isOnTheScreen(sprite:FlxSprite, camera:FlxCamera):Bool
		return camera.bgColor.alpha == 0 || (sprite.scrollFactor.x == 0 && sprite.scrollFactor.y == 0);

	/**
	 * If a sprite is all outside of what the camera shows when it's straight: it's hidden there.
	 */
	public static function hides(sprite:FlxSprite, camera:FlxCamera):Bool
	{
		var view:GrownView = views.get(camera);
		if(view == null || !isOnTheScreen(sprite, camera)) return false;

		sprite.getScreenBounds(bounds, camera);
		var width:Float = camera.width - view.marginX * 2;
		var height:Float = camera.height - view.marginY * 2;
		var besides:Bool = bounds.right <= view.marginX + 0.01 || bounds.x >= view.marginX + width - 0.01;
		var over:Bool = bounds.bottom <= view.marginY + 0.01 || bounds.y >= view.marginY + height - 0.01;
		if(!besides && !over) return false;
		// (turned a lot, the corners show a big part of what's outside, and notes come from there: only what covers a whole side is
		// hidden then)
		return view.small || (over && bounds.width >= camera.width - 2) || (besides && bounds.height >= camera.height - 2);
	}

	/**
	 * A plain color that reaches the edge of the screen goes on to the corners: moves its matrix, right before it's drawn.
	 */
	public static function cover(sprite:FlxSprite, frame:FlxFrame, camera:FlxCamera, matrix:FlxMatrix):Void
	{
		var view:GrownView = views.get(camera);
		if(view == null || matrix.b != 0 || matrix.c != 0 || matrix.a == 0 || matrix.d == 0) return;
		if(!isOnTheScreen(sprite, camera) || !isPlain(frame)) return;

		var width:Float = frame.frame.width * matrix.a;
		var height:Float = frame.frame.height * matrix.d;
		var left:Float = Math.min(matrix.tx, matrix.tx + width);
		var right:Float = Math.max(matrix.tx, matrix.tx + width);
		var top:Float = Math.min(matrix.ty, matrix.ty + height);
		var bottom:Float = Math.max(matrix.ty, matrix.ty + height);

		var newLeft:Float = (left <= view.marginX + 1) ? Math.min(left, camera.viewMarginLeft) : left;
		var newRight:Float = (right >= camera.width - view.marginX - 1) ? Math.max(right, camera.viewMarginRight) : right;
		var newTop:Float = (top <= view.marginY + 1) ? Math.min(top, camera.viewMarginTop) : top;
		var newBottom:Float = (bottom >= camera.height - view.marginY - 1) ? Math.max(bottom, camera.viewMarginBottom) : bottom;

		var byX:Float = (newRight - newLeft) / (right - left);
		var byY:Float = (newBottom - newTop) / (bottom - top);
		matrix.a *= byX;
		matrix.tx = newLeft + (matrix.tx - left) * byX;
		matrix.d *= byY;
		matrix.ty = newTop + (matrix.ty - top) * byY;
	}

	// (flixel's name for the picture of a `makeGraphic()`, and V-Slice's for the one of a `makeSolidColor()`)
	static var plainKey:EReg = ~/^([0-9]+x[0-9]+:-?[0-9]+$|solid#)/;

	static function isPlain(frame:FlxFrame):Bool
		return frame.parent != null && frame.parent.key != null && plainKey.match(frame.parent.key);
}

/** What a camera with the bigger cut shows. */
private class GrownView
{
	// half of its own cut
	public var halfWidth:Float = 0;
	public var halfHeight:Float = 0;
	// the bigger one
	public var width:Float = -1;
	public var height:Float = -1;
	// where its own view starts
	public var marginX:Float = 0;
	public var marginY:Float = 0;
	// if only a bit of what's outside is seen
	public var small:Bool = true;

	public function new() {}
}
