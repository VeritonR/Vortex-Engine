package backend;

import haxe.io.Bytes;
import backend.PngDecoder.PngPixels;
import openfl.display.BitmapData;

/**
 * Reads ".astc" images: the version of a V-Slice mod made for phones has its images in that format (V-Slice turns its PNGs into it
 * when it builds itself for phones, and mods made for it come like that), with no PNG. The game asks for "name.png" like always and
 * gets the ".astc" when there's no PNG (see `Paths.modFolders()`).
 *
 * On computers it's turned into the same pixels a PNG gives (most computers' graphics cards can't read ASTC). On phones whose graphics
 * card reads it, an image that looks the same that way goes to it as it is, like V-Slice does there (see `gpuBitmap()`): it takes
 * 4 to 12 times less of the graphics card's memory than its pixels. The rest is turned into pixels too.
 *
 * The decoding is the native code of `source/backend/native/` (Android's own ASTC decoder): it only uses the memory it's given, so it
 * runs on the loading threads too, and splits a big image among a few threads of its own.
 * Only 2D images with colors of 8 bits (LDR), which is what V-Slice makes: the blocks of an HDR image come out see-through.
 */
#if cpp
@:build(backend.macro.NativeCode.include(['backend/native/android_astc_decomp.cpp', 'backend/native/vortex_astc.cpp']))
#end
@:access(openfl.display.BitmapData)
@:access(openfl.display3D.Context3D)
@:access(openfl.display3D.textures.TextureBase)
class AstcDecoder
{
	// (the first 4 bytes of every .astc file, read as an Int of the little-endian kind)
	static inline final MAGIC:Int = 0x5CA1AB13;
	static inline final HEADER_SIZE:Int = 16;

	// How much brighter (of 255) a texel may be drawn on the graphics card than it should, for an image to go there as it is
	static inline final GPU_TOLERANCE:Int = 6;

	/**
	 * If a path is of an ".astc" file.
	 */
	public static inline function isAstc(path:String):Bool
		return path != null && path.length > 5 && path.substr(path.length - 5).toLowerCase() == '.astc';

	/**
	 * The ".astc" version of the path of a PNG ("images/bg.png" gives "images/bg.astc"). Null when it isn't a PNG's.
	 */
	public static function astcOf(png:String):String
	{
		if(png == null || png.length < 5 || png.substr(png.length - 4).toLowerCase() != '.png') return null;
		return png.substr(0, png.length - 4) + '.astc';
	}

	// What the header of an ".astc" file says, null if it isn't one this can read (2D, with blocks of one of ASTC's sizes, whole)
	static function readHeader(file:Bytes, ?name:String):AstcHeader
	{
		if(file == null || file.length < HEADER_SIZE || file.getInt32(0) != MAGIC) return null;

		var blockWidth:Int = file.get(4);
		var blockHeight:Int = file.get(5);
		var blockDepth:Int = file.get(6);
		var width:Int = file.get(7) | (file.get(8) << 8) | (file.get(9) << 16);
		var height:Int = file.get(10) | (file.get(11) << 8) | (file.get(12) << 16);
		var depth:Int = file.get(13) | (file.get(14) << 8) | (file.get(15) << 16);
		if(blockDepth != 1 || depth != 1 || width < 1 || height < 1 || width > 16384 || height > 16384)
		{
			trace('ASTC: "$name" is not a 2D image (${width}x${height}x$depth, blocks of ${blockWidth}x${blockHeight}x$blockDepth)');
			return null;
		}

		var blocks:Int = Std.int((width + blockWidth - 1) / blockWidth) * Std.int((height + blockHeight - 1) / blockHeight);
		if(blockWidth < 4 || blockWidth > 12 || blockHeight < 4 || blockHeight > 12 || file.length < HEADER_SIZE + blocks * 16)
		{
			trace('ASTC: "$name" is cut short or has blocks of a size ASTC does not have (${blockWidth}x$blockHeight)');
			return null;
		}
		return {width: width, height: height, blockWidth: blockWidth, blockHeight: blockHeight, blocks: blocks};
	}

	/**
	 * The pixels of an ".astc" file's contents, null if they aren't one this can read.
	 */
	public static function decode(file:Bytes, ?name:String):PngPixels
	{
		#if cpp
		var header:AstcHeader = readHeader(file, name);
		if(header == null) return null;

		var pixels:Bytes = Bytes.alloc(header.width * header.height * 4);
		var from = cpp.NativeArray.address(file.getData(), HEADER_SIZE).raw;
		var to = cpp.NativeArray.address(pixels.getData(), 0).raw;
		var failed:Int = untyped __cpp__('vortex_astc::decode((const unsigned char*){0}, (unsigned char*){1}, {2}, {3}, {4}, {5}, {6})',
			from, to, header.width, header.height, header.blockWidth, header.blockHeight, threadCount());
		if(failed < 0) return null;
		if(failed > 0) trace('ASTC: $failed of the ${header.blocks} blocks of "$name" could not be read (HDR or broken), they are see-through');
		return {width: header.width, height: header.height, pixels: pixels};
		#else
		return null;
		#end
	}

	/**
	 * The pixels of an ".astc" file, null if it can't be read.
	 */
	public static function decodeFile(path:String):PngPixels
	{
		var file:Bytes = readFile(path);
		return (file != null) ? decode(file, path) : null;
	}

	static function readFile(path:String):Bytes
	{
		#if sys
		try
		{
			return sys.io.File.getBytes(path);
		}
		catch(e:Dynamic)
		{
			trace('ASTC: "$path" could not be read: $e');
		}
		#end
		return null;
	}

	/**
	 * An ".astc" file as an image of the game (on the game's thread: lime's objects aren't for other threads). On a phone whose graphics
	 * card reads ASTC it can be one that's only there (see `gpuBitmap()`), when `allowGPU`: only for what the game can send there again
	 * if the phone throws away what was on it (`Paths.keepOnGPU()`). Null if it can't be read.
	 */
	public static function bitmapFromFile(path:String, ?allowGPU:Bool = false):BitmapData
	{
		var file:Bytes = readFile(path);
		if(file == null) return null;

		var onCard:BitmapData = allowGPU ? gpuBitmap(file, path) : null;
		if(onCard != null) return onCard;

		var pixels:PngPixels = decode(file, path);
		return (pixels != null) ? PngDecoder.toBitmapData(pixels) : null;
	}

	/**
	 * An ".astc" file as one of lime's images (the colors multiplied by the alpha, like the game keeps them), always with its pixels:
	 * what reads the colors of an image that's only on the graphics card reads them from here (see `Paths.readablePixels()`).
	 * Null if it can't be read.
	 */
	public static function imageFromFile(path:String):lime.graphics.Image
	{
		var pixels:PngPixels = decodeFile(path);
		if(pixels == null) return null;
		var buffer:lime.graphics.ImageBuffer = new lime.graphics.ImageBuffer(lime.utils.UInt8Array.fromBytes(pixels.pixels), pixels.width,
			pixels.height, 32, lime.graphics.PixelFormat.BGRA32);
		buffer.premultiplied = true;
		buffer.transparent = true;
		return new lime.graphics.Image(buffer);
	}

	/**
	 * A picture file's image as the game keeps it, whether it's an ".astc" file, a ".dds" one (see `DdsDecoder`) or any of the kinds
	 * lime reads (PNG, JPG...).
	 */
	public static function bitmapFromAnyFile(path:String, ?allowGPU:Bool = false):BitmapData
	{
		if(isAstc(path)) return bitmapFromFile(path, allowGPU);
		if(DdsDecoder.isDds(path)) return DdsDecoder.bitmapFromFile(path); //(".dds" ones too, see DdsDecoder)
		return BitmapData.fromFile(backend.MobileStorage.forLime(path));
	}

	/**
	 * The same, as one of lime's images.
	 */
	public static function imageFromAnyFile(path:String):lime.graphics.Image
	{
		if(isAstc(path)) return imageFromFile(path);
		if(DdsDecoder.isDds(path)) return DdsDecoder.imageFromFile(path);
		return lime.graphics.Image.fromFile(backend.MobileStorage.forLime(path));
	}

	// ------------------------------------------------------------------------------------------
	// Straight to the graphics card (phones)
	// ------------------------------------------------------------------------------------------

	/**
	 * If an ".astc" file's image looks the same drawn on the graphics card as it is (see `gpuBitmap()`). Safe on any thread: the
	 * loading threads find it out, and leave the image as it is for the game's thread when it does. Always false on computers.
	 */
	public static function canGoAsIs(file:Bytes, ?name:String):Bool
	{
		#if (cpp && mobile)
		if(gpuSupport == false || DirectPlay.has('astccpu')) return false;
		return looksTheSameAsIs(file, name);
		#else
		return false;
		#end
	}

	/**
	 * The check of `canGoAsIs()` itself, on any platform (to try it on a computer): if the image's colors drawn as they are look the
	 * same as its decoded pixels.
	 */
	public static function looksTheSameAsIs(file:Bytes, ?name:String):Bool
	{
		#if cpp
		var header:AstcHeader = readHeader(file, name);
		if(header == null) return false;
		var from = cpp.NativeArray.address(file.getData(), HEADER_SIZE).raw;
		var asIs:Bool = untyped __cpp__('vortex_astc::drawsAsIs((const unsigned char*){0}, {1}, {2}, {3}, {4}, {5}, {6})',
			from, header.width, header.height, header.blockWidth, header.blockHeight, GPU_TOLERANCE, threadCount());
		return asIs;
		#else
		return false;
		#end
	}

	/**
	 * An ".astc" file's contents as an image that's only on the graphics card, sent to it as they are, like V-Slice does on phones:
	 * it takes 4 to 12 times less of its memory than the image's pixels (a 4096 x 4096 image in blocks of 8 x 6: 5.6 MB, not 67).
	 * Null when it can't be (the image is decoded instead):
	 * - on computers, and on phones whose graphics card doesn't read ASTC (very old ones);
	 * - when the image wouldn't look the same: the graphics card takes the colors as already multiplied by their alpha, like everything
	 *   the game draws, and ASTC images are made with colors that aren't, often with color where they're see-through (a white box
	 *   around a health icon). Opaque images and see-through ones with no color there go (`canGoAsIs()`);
	 * - when it's bigger than what the graphics card takes (the decoded one is shrunk to fit, see `TextureQuality`).
	 * Its pixels can't be read (`readable` is false): what needs them reads the file again (`Paths.readablePixels()`).
	 *
	 * @param checked 	If `canGoAsIs()` already said yes (on a loading thread).
	 */
	public static function gpuBitmap(file:Bytes, ?name:String, ?checked:Bool = false):BitmapData
	{
		#if (cpp && mobile)
		var texture = gpuTexture(file, name, checked);
		if(texture == null) return null;

		// (made empty, with no pixels of its own: `new BitmapData(width, height)` would make a whole image of them first)
		var bitmap:BitmapData = new BitmapData(0, 0, true, 0);
		bitmap.width = texture.__width;
		bitmap.height = texture.__height;
		bitmap.rect = new openfl.geom.Rectangle(0, 0, texture.__width, texture.__height);
		bitmap.__textureWidth = texture.__width;
		bitmap.__textureHeight = texture.__height;
		bitmap.__isValid = true;
		bitmap.readable = false;
		bitmap.image = null;
		bitmap.__texture = texture;
		bitmap.__textureContext = texture.__textureContext;
		return bitmap;
		#else
		return null;
		#end
	}

	/**
	 * Gives an image that's only on the graphics card its texture again from its ".astc" file, after the phone threw away what was
	 * there (see `Paths.restoreGPUImages()`). False if it can't, and the image is read as pixels instead.
	 */
	public static function restoreTexture(bitmap:BitmapData, path:String):Bool
	{
		#if (cpp && mobile)
		var file:Bytes = readFile(path);
		var texture = (file != null) ? gpuTexture(file, path, false) : null;
		if(texture == null || texture.__width != bitmap.width || texture.__height != bitmap.height)
		{
			if(texture != null) texture.dispose();
			return false;
		}
		bitmap.__texture = texture;
		bitmap.__textureContext = texture.__textureContext;
		return true;
		#else
		return false;
		#end
	}

	#if (cpp && mobile)
	static function gpuTexture(file:Bytes, name:String, checked:Bool):openfl.display3D.textures.RectangleTexture
	{
		var header:AstcHeader = readHeader(file, name);
		if(header == null || !gpuReads() || DirectPlay.has('astccpu')) return null;

		var limit:Int = TextureQuality.maxTextureSize();
		if(limit > 0 && (header.width > limit || header.height > limit)) return null;
		var format:Int = glFormat(header.blockWidth, header.blockHeight);
		if(format < 0) return null;
		if(!checked && !canGoAsIs(file, name)) return null;

		var context = flixel.FlxG.stage.context3D;
		var gl = context.gl;
		var texture = null;
		try
		{
			// a texture of 1 pixel, given the image's blocks in place of what it had
			texture = context.createRectangleTexture(1, 1, openfl.display3D.Context3DTextureFormat.BGRA, false);
			while(gl.getError() != gl.NO_ERROR) {}
			context.__bindGLTexture2D(texture.__textureID);
			var data = lime.utils.UInt8Array.fromBytes(file, HEADER_SIZE, header.blocks * 16);
			gl.compressedTexImage2D(gl.TEXTURE_2D, 0, format, header.width, header.height, 0, data);
			var error:Int = gl.getError();
			context.__bindGLTexture2D(null);
			if(error != gl.NO_ERROR)
			{
				trace('ASTC: the graphics card did not take "$name" (GL error $error), it is decoded instead');
				texture.dispose();
				return null;
			}
			texture.__width = header.width;
			texture.__height = header.height;
			trace('ASTC: "$name" went to the graphics card as it is (${header.width}x${header.height}: '
				+ Math.round(header.blocks * 16 / 104857.6) / 10 + ' MB there, not ' + Math.round(header.width * header.height * 4 / 104857.6) / 10 + ')');
			return texture;
		}
		catch(e:Dynamic)
		{
			trace('ASTC: "$name" could not go to the graphics card ($e), it is decoded instead');
			if(texture != null) texture.dispose();
		}
		return null;
	}

	// If the graphics card reads ASTC (OpenGL ES's KHR_texture_compression_astc_ldr), found out once, on the game's thread.
	// Null until then: the loading threads don't check images before it's known
	static var gpuSupport:Null<Bool> = null;
	static function gpuReads():Bool
	{
		if(gpuSupport == null)
		{
			var context = (flixel.FlxG.stage != null) ? flixel.FlxG.stage.context3D : null;
			if(context == null) return false;
			var found:Bool = false;
			try
			{
				var extensions:Array<String> = context.gl.getSupportedExtensions();
				if(extensions != null)
					for (extension in extensions)
						if(extension != null && extension.indexOf('texture_compression_astc_ldr') > -1) found = true;
			}
			catch(e:Dynamic) {}
			gpuSupport = found;
			trace('ASTC: the graphics card ' + (found ? 'reads it, images that look the same go to it as they are' : 'does not read it, images are decoded'));
		}
		return gpuSupport;
	}

	// The OpenGL format of the blocks of a size (KHR_texture_compression_astc_ldr's COMPRESSED_RGBA_ASTC_WxH_KHR), -1 if it has none
	static function glFormat(blockWidth:Int, blockHeight:Int):Int
	{
		var sizes:Array<Int> = [0x0404, 0x0504, 0x0505, 0x0605, 0x0606, 0x0805, 0x0806, 0x0808, 0x0A05, 0x0A06, 0x0A08, 0x0A0A, 0x0C0A, 0x0C0C];
		var index:Int = sizes.indexOf((blockWidth << 8) | blockHeight);
		return (index < 0) ? -1 : 0x93B0 + index;
	}
	#end

	// The threads a big image is decoded with: the processor's cores, up to 8 (each loading thread may be decoding one at once too)
	static var cores:Int = 0;
	static function threadCount():Int
	{
		#if cpp
		if(cores < 1)
		{
			var found:Int = untyped __cpp__('(int)std::thread::hardware_concurrency()');
			cores = (found < 1) ? 1 : ((found > 8) ? 8 : found);
		}
		#end
		return cores;
	}
}

private typedef AstcHeader = {width:Int, height:Int, blockWidth:Int, blockHeight:Int, blocks:Int};
