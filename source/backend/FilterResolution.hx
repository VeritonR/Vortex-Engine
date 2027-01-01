package backend;

import openfl.display.DisplayObject;
import openfl.geom.Matrix;

/**
 * The "Half" of the Shaders option (the default one on phones, and for old or weak graphics cards): the shaders a mod puts over a whole camera or the whole game (`setFilters`, a ShaderFilter) drawn at half of the
 * screen's size, a quarter of its pixels. Those are drawn on every pixel of the camera, and a mod's are made on good computers:
 * on a phone they're what slows a song down the most (8 layers of particles worked out on each
 * pixel of the stage, a blur that reads 33 of them for each one). The camera's picture is drawn at that size too, the shaders
 * go over it, and the screen gets it stretched back, a bit softer.
 *
 * OpenFL does it by itself with `cacheAsBitmapMatrix` (what a picture with filters is drawn at), set here before each frame on
 * what has filters, and taken away when it has none or the option is "Full". The picture's place on the screen is fixed in
 * "fixes/openfl-9.5.3" (it was off by half the screen at any size but the screen's).
 *
 * V-Slice mods do the same by themselves (their shaders drawn at 720p on a bigger screen), and move the camera to make up for where
 * OpenFL puts that picture. What a script sets is left alone, and drawn where OpenFL has it: only a `FilterMatrix` is this class's.
 */
@:access(openfl.display.DisplayObject)
class FilterResolution
{
	static var listening:Bool = false;

	/** The option's choices besides Off: half of the screen's size, or all of it. */
	public static final CHOICES:Array<String> = ['Half', 'Full'];

	public static function listen():Void
	{
		if(listening) return;
		listening = true;
		FlxG.signals.preDraw.add(update);
		// (after the scripts' own: a mod takes away, now and then, the matrix of what it thinks is at its full size)
		FlxG.signals.postStateSwitch.add(function()
		{
			own.clear();
			scripted = [];
			FlxG.signals.preDraw.remove(update);
			FlxG.signals.preDraw.add(update);
		});
	}

	// What's drawn at another size because of the option
	static var own:Map<DisplayObject, FilterMatrix> = [];

	static function update():Void
	{
		var size:Float = (ClientPrefs.data.shaderResolution == 'Half') ? 0.5 : 1;
		for (camera in FlxG.cameras.list)
			if(camera != null)
			{
				fit(camera.flashSprite, size);
				placeBack(camera);
			}
		if(FlxG.game != null) fit(FlxG.game, size);
	}

	// The cameras a script draws its shaders on at another size
	static var scripted:Array<flixel.FlxCamera> = [];

	/**
	 * A script that draws a camera's shaders at another size moves the camera to make up for it, and back when it stops. With the
	 * window's size changed in between, the camera was already put in its place for the new one, and it was moved once more: a song
	 * started in fullscreen had its stage a quarter of the screen off after going back to a window. With nothing to make up for
	 * anymore, the camera goes where it belongs.
	 */
	@:access(flixel.FlxCamera)
	static function placeBack(camera:flixel.FlxCamera):Void
	{
		var matrix:Matrix = camera.flashSprite.__cacheAsBitmapMatrix;
		if(matrix != null && !Std.isOfType(matrix, FilterMatrix))
		{
			if(!scripted.contains(camera)) scripted.push(camera);
		}
		else if(scripted.remove(camera))
		{
			camera.updateFlashOffset();
			camera.updateFlashSpritePosition();
		}
	}

	static function fit(sprite:DisplayObject, size:Float):Void
	{
		if(sprite == null) return;
		var matrix:Matrix = sprite.__cacheAsBitmapMatrix;
		if(matrix != null && !Std.isOfType(matrix, FilterMatrix)) return; //(a script's)
		if(size >= 1 || sprite.__filters == null || sprite.__filters.length == 0)
		{
			if(matrix != null)
			{
				sprite.__cacheAsBitmapMatrix = null;
				own.remove(sprite);
			}
			return;
		}

		// (the size it's drawn at on the screen, from the last frame: the game zoomed by a tutorial, a turned camera)
		var shown:Matrix = sprite.__renderTransform;
		if(shown.a == 0 && shown.b == 0) return; //(not drawn yet)
		if(matrix == null && own.exists(sprite)) matrix = sprite.__cacheAsBitmapMatrix = own.get(sprite); //(a script took it away)
		if(matrix == null)
		{
			var made:FilterMatrix = new FilterMatrix();
			own.set(sprite, made);
			matrix = sprite.__cacheAsBitmapMatrix = made;
			// (the pictures it was drawn on are the screen's size, and OpenFL only makes them again when they're too small: they're
			// let go, and made again at the new one)
			sprite.__cacheBitmapData = null;
			sprite.__cacheBitmapData2 = null;
			sprite.__cacheBitmapData3 = null;
		}
		matrix.setTo(shown.a * size, shown.b * size, shown.c * size, shown.d * size, 0, 0);
	}

	/**
	 * How far a camera's picture goes past the camera on the left (or above, `vertical`), on the screen: the HUD's with the Widescreen
	 * option. A script that makes up for the place of a picture it shrinks only knows the camera's own size.
	 */
	public static function pastCamera(sprite:DisplayObject, vertical:Bool):Float
	{
		if(FlxG.cameras == null || FlxG.scaleMode == null) return 0;
		for (camera in FlxG.cameras.list)
		{
			if(camera == null || camera.flashSprite != sprite) continue;
			@:privateAccess var rect = camera._scrollRect;
			if(rect == null) return 0;
			return vertical ? Math.max(0, -rect.y - 0.5 * camera.height * camera.initialZoom * FlxG.scaleMode.scale.y)
				: Math.max(0, -rect.x - 0.5 * camera.width * camera.initialZoom * FlxG.scaleMode.scale.x);
		}
		return 0;
	}
}

/** The size the "Half" of the Shaders option draws something at, to tell it from one a script set. */
class FilterMatrix extends Matrix {}
