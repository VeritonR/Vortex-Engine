package backend;

import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxFrame;
import flixel.math.FlxMatrix;
import flixel.math.FlxRect;
import flixel.text.FlxText;
import openfl.display.BitmapData;
import openfl.geom.ColorTransform;

/**
 * With the Widescreen option (see backend.GameScaleMode) a song's window shows more than the game's 1280x720, but for the scripts the
 * screen is still that size: `FlxG.width`, `screenWidth`. What they make to cover it (a vignette, a flash, a fade, black bars, an
 * effect's shader) left the sides uncovered.
 *
 * It's fixed where they're drawn: a sprite as wide as the game is drawn as wide as the window, from the middle of the screen, so one
 * that slides in or out still does. Its position and size are the same as always for the scripts. The height too, on a window taller
 * than the game.
 *
 * And what stays on the screen (scroll factor 0) of the stage's camera, which is wider than the game, is drawn where it would be
 * without the option. It was off to the left.
 *
 * Called by flixel's sprites and texts when they're drawn (see `backend.macro.LibraryHooks`).
 */
@:access(flixel.FlxSprite)
class ScreenCover
{
	/** If there's anything past the game to cover, this frame. */
	public static var active:Bool = false;

	// (a size worked out from a scale can be a bit under the game's)
	static inline final TOLERANCE:Float = 2;

	static var bounds:FlxRect = FlxRect.get();

	/**
	 * Moves a sprite's matrix, right before it's drawn on a camera.
	 */
	public static function fit(sprite:FlxSprite, frame:FlxFrame, camera:FlxCamera, matrix:FlxMatrix):Void
	{
		keepInPlace(sprite, camera, matrix);

		var world:Bool = GameScaleMode.isWide(camera);
		if(!world && (camera.width != FlxG.width || camera.height != FlxG.height)) return;

		// (most sprites end here)
		var fullX:Bool = sprite.frameWidth * Math.abs(sprite.scale.x) >= FlxG.width - TOLERANCE;
		var fullY:Bool = sprite.frameHeight * Math.abs(sprite.scale.y) >= FlxG.height - TOLERANCE;
		if(!fullX && !fullY) return;
		if(sprite.angle % 360 != 0 || Std.isOfType(sprite, objects.Note) || Std.isOfType(sprite, FlxText)) return;
		// (the stage itself isn't: only what stays on the screen)
		if(world && (sprite.scrollFactor.x != 0 || sprite.scrollFactor.y != 0)) return;

		var padX:Float = GameScaleMode.songPad();
		var padY:Float = GameScaleMode.songPad(true);
		sprite.getScreenBounds(bounds, camera);
		if(world) bounds.offset(padX, padY);
		var middleX:Float = camera.width / 2;
		var middleY:Float = camera.height / 2;
		var zoom:Float = Math.min(1, camera.zoom);

		#if hxvlc
		if(Std.isOfType(sprite, hxvlc.flixel.FlxVideoSprite) && sprite.shader == null)
		{
			if(fullX && fullY) blackSides(sprite, camera, middleX, middleY, padX / zoom, padY / zoom);
			return;
		}
		#end

		var moved:Bool = false;
		if(padX > 0)
		{
			if(fullX && reachesEdges(sprite, frame, false))
			{
				var by:Float = stretch(bounds.x, bounds.right, middleX, FlxG.width / 2, padX, zoom);
				scaleX(matrix, by, middleX);
				moved = true;
			}
			// (a bar on one side, from the top to the bottom: it goes on to the window's edge)
			else if(!fullX && fullY && !world && bounds.width > 0)
			{
				if(Math.abs(bounds.x) <= 1) { scaleX(matrix, (bounds.width + padX) / bounds.width, bounds.right); moved = true; }
				else if(Math.abs(bounds.right - FlxG.width) <= 1) { scaleX(matrix, (bounds.width + padX) / bounds.width, bounds.x); moved = true; }
			}
		}
		if(padY > 0)
		{
			if(fullY && reachesEdges(sprite, frame, true))
			{
				var by:Float = stretch(bounds.y, bounds.bottom, middleY, FlxG.height / 2, padY, zoom);
				scaleY(matrix, by, middleY);
				moved = true;
			}
			else if(!fullY && fullX && !world && bounds.height > 0)
			{
				if(Math.abs(bounds.y) <= 1) { scaleY(matrix, (bounds.height + padY) / bounds.height, bounds.bottom); moved = true; }
				else if(Math.abs(bounds.bottom - FlxG.height) <= 1) { scaleY(matrix, (bounds.height + padY) / bounds.height, bounds.y); moved = true; }
			}
		}
		if(moved && !world) GameScaleMode.showSides(camera);
	}

	/**
	 * What stays on the screen of the stage's camera (scroll factor 0), where it is without the option.
	 */
	public static function keepInPlace(sprite:FlxSprite, camera:FlxCamera, matrix:FlxMatrix):Void
	{
		if(!GameScaleMode.isWide(camera)) return;
		if(sprite.scrollFactor.x == 0) matrix.tx += GameScaleMode.songPad();
		if(sprite.scrollFactor.y == 0) matrix.ty += GameScaleMode.songPad(true);
	}

	/**
	 * How much wider it's drawn. As much as the window is when it's the game's size, less when it's bigger (nothing if it already
	 * covers the window). It doesn't jump while it slides over the screen or changes its size.
	 */
	static function stretch(start:Float, end:Float, middle:Float, half:Float, pad:Float, zoom:Float):Float
	{
		var most:Float = (half + pad) / half;
		var reach:Float = Math.max(half, Math.min(middle - start, end - middle));
		return Math.max(1, Math.min(most, (half + pad) / zoom / reach));
	}

	static inline function scaleX(matrix:FlxMatrix, by:Float, around:Float):Void
	{
		matrix.a *= by;
		matrix.c *= by;
		matrix.tx = around + (matrix.tx - around) * by;
	}

	static inline function scaleY(matrix:FlxMatrix, by:Float, around:Float):Void
	{
		matrix.b *= by;
		matrix.d *= by;
		matrix.ty = around + (matrix.ty - around) * by;
	}

	// ------------------------------------------------------------------------------------------
	// Pictures with nothing on their edges
	// ------------------------------------------------------------------------------------------

	// A picture can be the size of the screen only for what's on it to be in its place (a character that pops up, a logo): it doesn't
	// cover anything, and stretched it would be out of shape. Those have nothing on their left and right edges

	static inline final SAMPLES:Int = 32;
	static inline final ENOUGH:Int = 3; //(of those: the bars above and under a frame are enough)
	static inline final SEEN:Int = 8; //(alpha, 0 to 255)

	// For the images that are only on the graphics card (GPU Caching), taken before they went there: their key, and if their left and
	// right edges (x), and the ones above and under (y), have something
	static var onCard:Map<String, {x:Bool, y:Bool}> = [];

	public static function edgesOf(bitmap:BitmapData):{x:Bool, y:Bool}
	{
		if(bitmap == null || bitmap.image == null) return null;
		return {
			x: hasEdges(bitmap, 0, 0, bitmap.width, bitmap.height, false),
			y: hasEdges(bitmap, 0, 0, bitmap.width, bitmap.height, true)
		};
	}

	public static function rememberEdges(key:String, edges:{x:Bool, y:Bool}):Void
	{
		if(edges != null) onCard.set(key, edges);
		else onCard.remove(key);
	}

	public static function forgetEdges(key:String):Void onCard.remove(key);

	static function reachesEdges(sprite:FlxSprite, frame:FlxFrame, vertical:Bool):Bool
	{
		if(sprite.shader != null) return true; //(what's seen is up to it)
		if(frame.angle != FlxFrameAngle.ANGLE_0) return true;

		// (a spritesheet's frames are cut where they have nothing)
		var part:FlxRect = frame.frame;
		var before:Float = vertical ? frame.offset.y : frame.offset.x;
		var size:Float = vertical ? part.height : part.width;
		var whole:Float = vertical ? frame.sourceSize.y : frame.sourceSize.x;
		if(before > TOLERANCE || before + size < whole - TOLERANCE) return false;

		var graphic:FlxGraphic = frame.parent;
		var bitmap:BitmapData = (graphic != null) ? graphic.bitmap : null;
		if(bitmap == null) return true;
		if(bitmap.image != null) return hasEdges(bitmap, Std.int(part.x), Std.int(part.y), Std.int(part.width), Std.int(part.height), vertical);

		var known = (graphic.key != null && part.width >= bitmap.width && part.height >= bitmap.height) ? onCard.get(graphic.key) : null;
		return (known == null) ? true : vertical ? known.y : known.x;
	}

	static function hasEdges(bitmap:BitmapData, left:Int, top:Int, width:Int, height:Int, vertical:Bool):Bool
	{
		if(!bitmap.transparent) return true;
		var length:Int = vertical ? width : height;
		var last:Int = (vertical ? height : width) - 1;
		var seen:Int = 0;
		for (i in 0...SAMPLES)
		{
			var along:Int = Std.int((i + 0.5) * length / SAMPLES);
			var first:Int = vertical ? bitmap.getPixel32(left + along, top) : bitmap.getPixel32(left, top + along);
			if((first >>> 24) < SEEN) continue;
			var second:Int = vertical ? bitmap.getPixel32(left + along, top + last) : bitmap.getPixel32(left + last, top + along);
			if((second >>> 24) >= SEEN && ++seen >= ENOUGH) return true;
		}
		return false;
	}

	// ------------------------------------------------------------------------------------------
	// Videos
	// ------------------------------------------------------------------------------------------

	static var black:FlxGraphic = null;
	static var blackMatrix:FlxMatrix = new FlxMatrix();
	static var blackColor:ColorTransform = new ColorTransform();

	/**
	 * A video that covers the game keeps its shape, with black on its sides (as clear as the video is).
	 */
	static function blackSides(sprite:FlxSprite, camera:FlxCamera, middleX:Float, middleY:Float, padX:Float, padY:Float):Void
	{
		var halfWidth:Float = FlxG.width / 2;
		var halfHeight:Float = FlxG.height / 2;
		if(sprite.blend != null && sprite.blend != openfl.display.BlendMode.NORMAL) return;
		if(bounds.x > middleX - halfWidth + TOLERANCE || bounds.right < middleX + halfWidth - TOLERANCE) return;
		if(bounds.y > middleY - halfHeight + TOLERANCE || bounds.bottom < middleY + halfHeight - TOLERANCE) return;

		if(!GameScaleMode.isWide(camera)) GameScaleMode.showSides(camera);
		if(black == null || black.isDestroyed || black.bitmap == null)
		{
			black = FlxGraphic.fromBitmapData(new BitmapData(1, 1, false, 0xFF000000), true, null, false);
			black.persist = true;
			black.destroyOnNoUse = false;
		}
		blackColor.alphaMultiplier = sprite.alpha;

		var left:Float = middleX - halfWidth * 2 - padX;
		var right:Float = middleX + halfWidth * 2 + padX;
		if(padX > 0)
		{
			var top:Float = middleY - halfHeight * 2 - padY;
			var bottom:Float = middleY + halfHeight * 2 + padY;
			blackBox(camera, left, top, bounds.x, bottom);
			blackBox(camera, bounds.right, top, right, bottom);
		}
		if(padY > 0)
		{
			blackBox(camera, bounds.x, middleY - halfHeight * 2 - padY, bounds.right, bounds.y);
			blackBox(camera, bounds.x, bounds.bottom, bounds.right, middleY + halfHeight * 2 + padY);
		}
	}

	static function blackBox(camera:FlxCamera, left:Float, top:Float, right:Float, bottom:Float):Void
	{
		if(right <= left || bottom <= top) return;
		blackMatrix.setTo(right - left, 0, 0, bottom - top, left, top);
		camera.drawPixels(black.imageFrame.frame, null, blackMatrix, blackColor, null, false, null);
	}
}
