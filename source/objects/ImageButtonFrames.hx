package objects;

import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import openfl.display.BitmapData;
import haxe.ds.Vector;
import flixel.math.FlxRect;

/**
 * A menu button made of a plain picture, with no .xml: the main menu's "mainmenu/menu_freeplay.png" by itself. It gets the two
 * animations the menu plays ("freeplay idle" and "freeplay selected"): the picture, and the picture with a white outline (or
 * "menu_freeplay-selected.png", when there's one). Both frames have the same size, the outline's, so the button doesn't move.
 */
class ImageButtonFrames
{
	static inline final OUTLINE:Int = 6;

	/**
	 * If the picture has its .xml next to it. A mod's picture without one doesn't take the game's (its frames are another picture's).
	 */
	public static function hasAtlas(key:String):Bool
	{
		#if MODS_ALLOWED
		var modImage:String = Paths.modsImages(key);
		if(modImage != null && FileSystem.exists(modImage))
			return FileSystem.exists(haxe.io.Path.withoutExtension(modImage) + '.xml');
		#end
		return imageFile(key) == null || openfl.utils.Assets.exists(Paths.getPath('images/$key.xml', TEXT, null, false), TEXT);
	}

	/**
	 * The frames of a button made of a picture (null if there's no picture). `name` is the start of its animations' names.
	 */
	public static function make(key:String, name:String):FlxAtlasFrames
	{
		var file:String = imageFile(key);
		if(file == null) return null;
		var cacheKey:String = 'imagebutton:' + file;
		var made:FlxGraphic = Paths.currentTrackedAssets.get(cacheKey);
		if(made != null && made.bitmap != null)
		{
			var cached:FlxAtlasFrames = FlxAtlasFrames.findFrame(made);
			if(cached != null)
			{
				Paths.trackLocal(cacheKey); //(kept for this screen, like any image it uses)
				return cached;
			}
		}

		var idleBitmap:BitmapData = readBitmap(file);
		if(idleBitmap == null) return null;
		var selectedFile:String = imageFile(key + '-selected');
		var selectedBitmap:BitmapData = (selectedFile != null) ? readBitmap(selectedFile) : null;
		if(selectedBitmap == null) selectedBitmap = outlined(idleBitmap);

		var bitmap:BitmapData = new BitmapData(idleBitmap.width + selectedBitmap.width, Std.int(Math.max(idleBitmap.height, selectedBitmap.height)), true, 0);
		bitmap.copyPixels(idleBitmap, idleBitmap.rect, new openfl.geom.Point(0, 0));
		bitmap.copyPixels(selectedBitmap, selectedBitmap.rect, new openfl.geom.Point(idleBitmap.width, 0));
		var width:Float = Math.max(idleBitmap.width, selectedBitmap.width);
		var height:Float = Math.max(idleBitmap.height, selectedBitmap.height);
		var idleWidth:Int = idleBitmap.width, idleHeight:Int = idleBitmap.height;
		var selectedWidth:Int = selectedBitmap.width, selectedHeight:Int = selectedBitmap.height;
		idleBitmap.dispose();
		selectedBitmap.dispose();

		// (kept like the images the game reads, let go with the screen. Not on the graphics card only: a phone that loses it would
		// read it back from the picture's file, which is only half of it)
		made = Paths.cacheBitmap(cacheKey, null, bitmap, false);
		if(made == null) return null;
		var frames:FlxAtlasFrames = new FlxAtlasFrames(made);
		addFrame(frames, 0, idleWidth, idleHeight, width, height, '$name idle0000');
		addFrame(frames, idleWidth, selectedWidth, selectedHeight, width, height, '$name selected0000');
		return frames;
	}

	// The file of a picture (a mod's first), null if there's none
	static function imageFile(key:String):String
	{
		#if MODS_ALLOWED
		var modImage:String = Paths.modsImages(key);
		if(modImage != null && FileSystem.exists(modImage)) return modImage;
		#end
		var file:String = Paths.getPath('images/$key.png', IMAGE, null, false);
		return openfl.utils.Assets.exists(file, IMAGE) ? file : null;
	}

	// Its pixels, read from the file (an image the game already read may only be on the graphics card)
	static function readBitmap(file:String):BitmapData
	{
		#if MODS_ALLOWED
		if(FileSystem.exists(file)) return backend.AstcDecoder.bitmapFromAnyFile(file, false);
		#end
		return openfl.utils.Assets.getBitmapData(file, false);
	}

	static function addFrame(frames:FlxAtlasFrames, left:Float, width:Float, height:Float, fullWidth:Float, fullHeight:Float, name:String):Void
	{
		// (in the middle of the bigger of the two)
		frames.addAtlasFrame(FlxRect.get(left, 0, width, height), FlxPoint.get(fullWidth, fullHeight),
			FlxPoint.get(Math.round((fullWidth - width) / 2), Math.round((fullHeight - height) / 2)), name);
	}

	// The picture with a white outline around it, as wide as OUTLINE (bigger by it on every side)
	static function outlined(source:BitmapData):BitmapData
	{
		var width:Int = source.width + OUTLINE * 2;
		var height:Int = source.height + OUTLINE * 2;
		var pixels = source.getVector(source.rect);

		// how solid the outline is at each pixel: the most solid pixel of the picture within OUTLINE (across, then down)
		var across:Vector<Int> = new Vector(width * height);
		for (y in 0...height)
		{
			var sourceY:Int = y - OUTLINE;
			for (x in 0...width)
			{
				var most:Int = 0;
				if(sourceY >= 0 && sourceY < source.height)
				{
					var from:Int = Std.int(Math.max(0, x - OUTLINE * 2));
					var to:Int = Std.int(Math.min(source.width - 1, x));
					for (sourceX in from...(to + 1))
					{
						var alpha:Int = (pixels[sourceY * source.width + sourceX] >>> 24) & 0xFF;
						if(alpha > most) most = alpha;
					}
				}
				across[y * width + x] = most;
			}
		}

		var result = new openfl.Vector<UInt>(width * height);
		for (x in 0...width)
		{
			for (y in 0...height)
			{
				var most:Int = 0;
				for (near in Std.int(Math.max(0, y - OUTLINE))...Std.int(Math.min(height, y + OUTLINE + 1)))
					if(across[near * width + x] > most) most = across[near * width + x];

				// the picture over the white outline
				var sourceX:Int = x - OUTLINE, sourceY:Int = y - OUTLINE;
				var pixel:Int = (sourceX >= 0 && sourceY >= 0 && sourceX < source.width && sourceY < source.height) ? pixels[sourceY * source.width + sourceX] : 0;
				var alpha:Float = ((pixel >>> 24) & 0xFF) / 255;
				var outline:Float = most / 255 * (1 - alpha);
				var total:Float = alpha + outline;
				if(total <= 0)
				{
					result[y * width + x] = 0;
					continue;
				}
				var red:Int = Math.round((((pixel >> 16) & 0xFF) * alpha + 255 * outline) / total);
				var green:Int = Math.round((((pixel >> 8) & 0xFF) * alpha + 255 * outline) / total);
				var blue:Int = Math.round(((pixel & 0xFF) * alpha + 255 * outline) / total);
				result[y * width + x] = (Math.round(total * 255) << 24) | (red << 16) | (green << 8) | blue;
			}
		}
		var bitmap:BitmapData = new BitmapData(width, height, true, 0);
		bitmap.setVector(bitmap.rect, result);
		return bitmap;
	}
}
