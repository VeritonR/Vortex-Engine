package backend;

import openfl.display.Bitmap;
import openfl.display.BitmapData;
import openfl.display.IBitmapDrawable;

/**
 * Images whose pixels are only on the graphics card: the GPU Caching option, the giant ones without it, Texture Quality's smaller
 * copies and the ".astc" ones. OpenFL's functions that read or change an image do nothing on those, without saying so: what a script
 * blurs, cuts, recolors or draws from one wasn't there.
 *
 * Their file is read again the moment one of those functions is called on them (`BitmapData.gpuFile`, set by `Paths.keepOnGPU()`, and
 * the calls added by `backend.macro.LibraryHooks`). If they were only read, their pixels are let go again after a moment. If they were
 * changed they aren't the file's anymore, so they stay, like without GPU Caching.
 */
@:access(openfl.display.BitmapData)
@:access(openfl.display3D.textures.TextureBase)
class GPUImages
{
	static inline final KEPT_FOR:Float = 1; //(seconds)

	static var back:Array<{bitmap:BitmapData, version:Int, until:Float}> = [];
	// (read more than once: something looks at it all the time, and the file isn't read each time)
	static var readBefore:Map<String, Bool> = [];
	static var listening:Bool = false;

	public static function bringBack(bitmap:BitmapData, toChange:Bool):Void
	{
		var file:String = bitmap.gpuFile;
		if(file == null) return;

		if(!bitmap.readable || bitmap.image == null)
		{
			var image:lime.graphics.Image = Paths.readImageFile(file);
			if(image == null || image.width != bitmap.width || image.height != bitmap.height) return;
			if(image.transparent && !image.premultiplied) image.premultiplied = true; //(as every image on the screen has them)

			bitmap.image = image;
			bitmap.readable = true;
			bitmap.__surface = null; //(it was of the pixels let go)
			bitmap.__textureVersion = image.version; //(they're the ones on the graphics card already)

			if(!toChange)
			{
				if(readBefore.exists(file)) return;
				readBefore.set(file, true);
				back.push({bitmap: bitmap, version: image.version, until: haxe.Timer.stamp() + KEPT_FOR});
				if(!listening)
				{
					listening = true;
					FlxG.signals.postUpdate.add(letGo);
				}
				return;
			}
		}
		if(toChange) own(bitmap);
	}

	/** An image, or one shown by a Bitmap, about to be drawn on another in the RAM. */
	public static function bringBackDrawn(source:IBitmapDrawable):Void
	{
		var bitmap:BitmapData = null;
		if(Std.isOfType(source, BitmapData)) bitmap = cast source;
		else if(Std.isOfType(source, Bitmap)) bitmap = cast(source, Bitmap).bitmapData;
		if(bitmap != null && !bitmap.readable && bitmap.gpuFile != null) bringBack(bitmap, false);
	}

	// Its pixels are going to be other than the file's
	static function own(bitmap:BitmapData):Void
	{
		var texture = bitmap.__texture;
		var plain:Bool = texture == null || (texture.__width == bitmap.width && texture.__height == bitmap.height && !AstcDecoder.isAstc(bitmap.gpuFile));
		bitmap.gpuFile = null;
		if(plain) return;

		// (a smaller copy, or one the card reads compressed: the new pixels don't go on that one)
		var limit:Int = TextureQuality.maxTextureSize();
		if(limit > 0 && (bitmap.width > limit || bitmap.height > limit))
		{
			bitmap.__textureVersion = 0x7FFFFFFF; //(the card doesn't take the whole one: what it has stays)
			return;
		}
		bitmap.__texture = null;
		bitmap.__framebuffer = null;
		texture.dispose();
	}

	static function letGo():Void
	{
		if(back.length == 0) return;
		var now:Float = haxe.Timer.stamp();
		var i:Int = back.length;
		while(i-- > 0)
		{
			var one = back[i];
			var bitmap:BitmapData = one.bitmap;
			if(bitmap.gpuFile == null || bitmap.image == null) back.splice(i, 1); //(changed, or gone)
			else if(bitmap.image.version != one.version)
			{
				// (changed directly on its image)
				own(bitmap);
				back.splice(i, 1);
			}
			else if(now >= one.until)
			{
				bitmap.readable = false;
				bitmap.image = null;
				bitmap.__surface = null;
				back.splice(i, 1);
			}
		}
	}

	/** The image is being let go. */
	public static function forget(bitmap:BitmapData):Void
	{
		if(bitmap == null || bitmap.gpuFile == null) return;
		readBefore.remove(bitmap.gpuFile);
		bitmap.gpuFile = null;
	}
}
