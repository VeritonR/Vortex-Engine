package backend;

import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxFrame;
import flixel.math.FlxMatrix;
import flixel.math.FlxPoint;
import openfl.display.BitmapData;

/**
 * Hitboxes in the shape of a sprite: a sprite that asks for one is only touched (by the mouse or a finger) where it's seen, not on the
 * clear parts of its rectangle. For buttons that aren't rectangles, like two halves of a picture cut on the diagonal, where the clear
 * corner of one is over the other.
 *
 * Only the sprites that ask for it (`useDynamicHitbox(sprite)`), everything else is touched by its rectangle like always (and like
 * on V-Slice). It works with what already checks the pointer: `FlxG.mouse.overlaps(sprite)` and the touches' `overlaps()` (see
 * `backend.macro.LibraryHooks`), and in Lua with `mouseOverlaps()`.
 *
 * The pixel is found with the sprite's frame, scale, angle, flip and offset, the way it's drawn. An image that's only on the graphics
 * card is read from its file the first time (`Paths.readablePixels()`). Texture atlases (Adobe Animate) keep their rectangle.
 */
@:keep
@:access(flixel.FlxSprite)
class DynamicHitbox
{
	/** How seen a pixel has to be to count (its alpha, 0 to 255): any pixel that isn't fully clear. */
	public static inline final DEFAULT_TOLERANCE:Int = 1;

	static var sprites:haxe.ds.ObjectMap<FlxSprite, Int> = null; //(each one with its tolerance)
	static var _point:FlxPoint = new FlxPoint();
	static var _matrix:FlxMatrix = new FlxMatrix();

	/**
	 * Gives `sprite` a hitbox in its shape (or takes it away, `enabled` false). `alphaTolerance` is how seen a pixel has to be to count
	 * (1 to 255: 128 leaves out soft shadows and glows). Gives the sprite back.
	 */
	public static function useDynamicHitbox(sprite:FlxSprite, enabled:Bool = true, alphaTolerance:Int = DEFAULT_TOLERANCE):FlxSprite
	{
		if(sprite == null) return sprite;
		if(sprites == null)
		{
			sprites = new haxe.ds.ObjectMap();
			FlxG.signals.postStateSwitch.add(forgetDestroyed);
		}
		if(enabled) sprites.set(sprite, Std.int(Math.max(1, Math.min(255, alphaTolerance))));
		else sprites.remove(sprite);
		return sprite;
	}

	/** If `sprite` has a hitbox in its shape. */
	public static function usesDynamicHitbox(sprite:FlxSprite):Bool
		return sprites != null && sprite != null && sprites.exists(sprite);

	/**
	 * If a point of the world is on a pixel of `sprite` that's seen (its alpha at least `alphaTolerance`), whether it asked for a hitbox
	 * in its shape or not. `camera` is the one the point was taken on (the sprite's scroll factor), `FlxG.camera` when it's null.
	 */
	public static function pixelOverlaps(sprite:FlxSprite, worldPoint:FlxPoint, ?camera:FlxCamera, alphaTolerance:Int = DEFAULT_TOLERANCE):Bool
	{
		if(sprite == null || worldPoint == null) return false;
		return seenAt(sprite, worldPoint, camera, alphaTolerance);
	}

	/**
	 * For the pointers (`FlxPointer.overlaps()`, after the rectangle was touched): false only for a sprite with a hitbox in its shape
	 * touched where it's clear.
	 */
	public static function allows(object:FlxBasic, worldPoint:FlxPoint, ?camera:FlxCamera):Bool
	{
		if(sprites == null || object == null) return true;
		var sprite:FlxSprite = Std.downcast(object, FlxSprite);
		if(sprite == null || !sprites.exists(sprite)) return true;
		return seenAt(sprite, worldPoint, camera, sprites.get(sprite));
	}

	static function seenAt(sprite:FlxSprite, worldPoint:FlxPoint, camera:FlxCamera, tolerance:Int):Bool
	{
		if(isAtlas(sprite)) return true;
		var frame:FlxFrame = sprite._frame;
		var graphic:FlxGraphic = sprite.graphic;
		if(frame == null || frame.frame == null || graphic == null || graphic.bitmap == null) return true;

		// from the world to the frame as it's drawn (its scale, angle, origin and offset undone), then to its part of the image: the
		// frame's own matrix (flipped, turned in the sheet, trimmed), the same one the sprite is drawn with, the other way around
		var local:FlxPoint = sprite.transformWorldToPixels(worldPoint, camera, _point);
		frame.prepareMatrix(_matrix, ANGLE_0, sprite.checkFlipX(), sprite.checkFlipY());
		_matrix.invert();
		var x:Float = _matrix.a * local.x + _matrix.c * local.y + _matrix.tx;
		var y:Float = _matrix.b * local.x + _matrix.d * local.y + _matrix.ty;
		if(Math.isNaN(x) || Math.isNaN(y) || x < 0 || y < 0 || x >= frame.frame.width || y >= frame.frame.height) return false;
		return alphaAt(graphic, frame.frame.x + x, frame.frame.y + y) >= tolerance;
	}

	// The alpha of a pixel of an image (in its own size). 255 when it can't be read: it counts like the rectangle
	static function alphaAt(graphic:FlxGraphic, x:Float, y:Float):Int
	{
		var bitmap:BitmapData = graphic.bitmap;
		var pixels:BitmapData = (bitmap.image != null && bitmap.readable) ? bitmap : Paths.readablePixels(graphic);
		if(pixels == null || pixels.image == null) return 255;

		// (the copy read from the file has the file's size: an image the graphics card has at half its size is smaller)
		var px:Int = Std.int(x * (pixels.width / Math.max(1, bitmap.width)));
		var py:Int = Std.int(y * (pixels.height / Math.max(1, bitmap.height)));
		if(px < 0 || py < 0 || px >= pixels.width || py >= pixels.height) return 0;
		return pixels.getPixel32(px, py) >>> 24;
	}

	static function isAtlas(sprite:FlxSprite):Bool
	{
		var character:objects.Character = Std.downcast(sprite, objects.Character);
		if(character != null && character.isAnimateAtlas) return true;
		var funkinSprite:funkin.graphics.FunkinSprite = Std.downcast(sprite, funkin.graphics.FunkinSprite);
		if(funkinSprite != null && funkinSprite.atlas != null) return true;
		var animate:flxanimate.FlxAnimate = Std.downcast(sprite, flxanimate.FlxAnimate);
		if(animate != null && animate.anim != null && animate.anim.curSymbol != null) return true;
		return false;
	}

	// The sprites of the state that was left are let go (a destroyed sprite doesn't exist and has no frames anymore)
	static function forgetDestroyed():Void
	{
		if(sprites == null) return;
		for (sprite in [for (sprite in sprites.keys()) sprite])
			if(!sprite.exists && sprite.frames == null) sprites.remove(sprite);
	}
}
