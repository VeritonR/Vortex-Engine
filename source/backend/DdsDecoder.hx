package backend;

import haxe.io.Bytes;
import backend.PngDecoder.PngPixels;
import openfl.display.BitmapData;

/**
 * Reads ".dds" images (DirectDraw Surface, DirectX's compressed textures): some V-Slice mods have their images in that format, with
 * no PNG (their atlases still say "image.png"). The game asks for "name.png" like always and gets the ".dds" when there's no PNG nor
 * ".astc" (see `Paths.modFolders()`), like `AstcDecoder`'s images.
 *
 * It's turned into the same pixels a PNG gives, by the native code of `source/backend/native/vortex_dds.cpp` (it only uses the memory
 * it's given, so it runs on the loading threads too). Only the image itself (the first of its mipmaps), 2D, of these kinds:
 * - DXT1, DXT3 and DXT5 (BC1, BC2 and BC3), and DXT2 and DXT4 (their colors already multiplied by the alpha), also with the header of
 *   DirectX 10 (DXGI formats 71 to 78);
 * - with no compression, of 16, 24 or 32 bits a pixel (DXGI formats 28, 29, 87, 88, 91 and 93 too).
 * Others (BC4 to BC7, HDR, cube maps, volumes) aren't read, and say so.
 */
#if cpp
@:build(backend.macro.NativeCode.include(['backend/native/vortex_dds.cpp']))
#end
class DdsDecoder
{
	// (the first 4 bytes of every .dds file, "DDS ", read as an Int of the little-endian kind)
	static inline final MAGIC:Int = 0x20534444;
	static inline final HEADER_SIZE:Int = 128; //(the 4 of the magic, then the header's 124)
	static inline final DX10_HEADER_SIZE:Int = 20;

	// The pixel format's flags
	static inline final DDPF_ALPHAPIXELS:Int = 0x1;
	static inline final DDPF_FOURCC:Int = 0x4;
	static inline final DDPF_RGB:Int = 0x40;
	static inline final DDPF_LUMINANCE:Int = 0x20000;

	// The kinds of images of the native code (vortex_dds.cpp)
	static inline final BC1:Int = 1;
	static inline final BC2:Int = 2;
	static inline final BC3:Int = 3;
	static inline final BC2_PREMULTIPLIED:Int = 4;
	static inline final BC3_PREMULTIPLIED:Int = 5;

	/**
	 * If a path is of a ".dds" file.
	 */
	public static inline function isDds(path:String):Bool
		return path != null && path.length > 4 && path.substr(path.length - 4).toLowerCase() == '.dds';

	/**
	 * The ".dds" version of the path of a PNG ("images/bg.png" gives "images/bg.dds"). Null when it isn't a PNG's.
	 */
	public static function ddsOf(png:String):String
	{
		if(png == null || png.length < 5 || png.substr(png.length - 4).toLowerCase() != '.png') return null;
		return png.substr(0, png.length - 4) + '.dds';
	}

	// What the header of a ".dds" file says, null if it isn't one this can read
	static function readHeader(file:Bytes, ?name:String):DdsHeader
	{
		if(file == null || file.length < HEADER_SIZE || file.getInt32(0) != MAGIC || file.getInt32(4) != 124)
		{
			trace('DDS: "$name" is not a DDS file');
			return null;
		}

		var height:Int = file.getInt32(12);
		var width:Int = file.getInt32(16);
		var pitch:Int = file.getInt32(20);
		var depth:Int = file.getInt32(24);
		var flags:Int = file.getInt32(80);
		var fourCC:String = file.getString(84, 4);
		var bits:Int = file.getInt32(88);
		var caps2:Int = file.getInt32(112);
		if(width < 1 || height < 1 || width > 16384 || height > 16384 || (caps2 & 0x200) != 0 || ((caps2 & 0x200000) != 0 && depth > 1))
		{
			trace('DDS: "$name" is not a 2D image (${width}x$height, a cube map or a volume)');
			return null;
		}

		var header:DdsHeader = {width: width, height: height, dataStart: HEADER_SIZE, format: 0, bytesPerPixel: 0, pitch: 0,
			redMask: 0, greenMask: 0, blueMask: 0, alphaMask: 0};
		if((flags & DDPF_FOURCC) != 0)
		{
			switch(fourCC)
			{
				case 'DXT1': header.format = BC1;
				case 'DXT2': header.format = BC2_PREMULTIPLIED;
				case 'DXT3': header.format = BC2;
				case 'DXT4': header.format = BC3_PREMULTIPLIED;
				case 'DXT5': header.format = BC3;
				case 'DX10':
					if(file.length < HEADER_SIZE + DX10_HEADER_SIZE) return null;
					header.dataStart = HEADER_SIZE + DX10_HEADER_SIZE;
					var dxgi:Int = file.getInt32(HEADER_SIZE);
					var dimension:Int = file.getInt32(HEADER_SIZE + 4);
					if(dimension != 3) //(D3D10_RESOURCE_DIMENSION_TEXTURE2D)
					{
						trace('DDS: "$name" is not a 2D image');
						return null;
					}
					switch(dxgi)
					{
						case 71 | 72: header.format = BC1; //(BC1_UNORM, and its sRGB)
						case 74 | 75: header.format = BC2;
						case 77 | 78: header.format = BC3;
						case 28 | 29: setMasked(header, width, 4, 0xFF, 0xFF00, 0xFF0000, 0xFF000000); //(R8G8B8A8)
						case 87 | 91: setMasked(header, width, 4, 0xFF0000, 0xFF00, 0xFF, 0xFF000000); //(B8G8R8A8)
						case 88 | 93: setMasked(header, width, 4, 0xFF0000, 0xFF00, 0xFF, 0); //(B8G8R8X8)
						default:
							trace('DDS: "$name" is of a kind that is not read (DXGI format $dxgi): only DXT1, DXT3, DXT5 and images with no compression are');
							return null;
					}
				default:
					trace('DDS: "$name" is of a kind that is not read ("$fourCC"): only DXT1, DXT3, DXT5 and images with no compression are');
					return null;
			}
		}
		else if((flags & DDPF_RGB) != 0 && (bits == 16 || bits == 24 || bits == 32))
		{
			var alphaMask:Int = ((flags & DDPF_ALPHAPIXELS) != 0) ? file.getInt32(104) : 0;
			setMasked(header, width, Std.int(bits / 8), file.getInt32(92), file.getInt32(96), file.getInt32(100), alphaMask);
			// (the pitch the file says, when it says one that fits)
			if(pitch >= width * header.bytesPerPixel) header.pitch = pitch;
		}
		else
		{
			trace('DDS: "$name" is of a kind that is not read (flags $flags, $bits bits): only DXT1, DXT3, DXT5 and images with no compression are');
			return null;
		}

		// (the whole first image has to be there)
		var size:Int = (header.format > 0)
			? Std.int((width + 3) / 4) * Std.int((height + 3) / 4) * ((header.format == BC1) ? 8 : 16)
			: header.pitch * (height - 1) + width * header.bytesPerPixel;
		if(file.length < header.dataStart + size)
		{
			trace('DDS: "$name" is cut short');
			return null;
		}
		return header;
	}

	static function setMasked(header:DdsHeader, width:Int, bytesPerPixel:Int, red:Int, green:Int, blue:Int, alpha:Int):Void
	{
		header.bytesPerPixel = bytesPerPixel;
		header.pitch = width * bytesPerPixel;
		header.redMask = red;
		header.greenMask = green;
		header.blueMask = blue;
		header.alphaMask = alpha;
	}

	/**
	 * The pixels of a ".dds" file's contents, null if they aren't one this can read.
	 */
	public static function decode(file:Bytes, ?name:String):PngPixels
	{
		#if cpp
		var header:DdsHeader = readHeader(file, name);
		if(header == null) return null;

		var pixels:Bytes = Bytes.alloc(header.width * header.height * 4);
		var from = cpp.NativeArray.address(file.getData(), header.dataStart).raw;
		var to = cpp.NativeArray.address(pixels.getData(), 0).raw;
		var done:Bool;
		if(header.format > 0)
		{
			done = untyped __cpp__('vortex_dds::decodeBlocks((const unsigned char*){0}, (unsigned char*){1}, {2}, {3}, {4}, {5})',
				from, to, header.width, header.height, header.format, threadCount());
		}
		else
		{
			done = untyped __cpp__('vortex_dds::decodeMasked((const unsigned char*){0}, (unsigned char*){1}, {2}, {3}, {4}, {5}, (unsigned int){6}, (unsigned int){7}, (unsigned int){8}, (unsigned int){9})',
				from, to, header.width, header.height, header.pitch, header.bytesPerPixel, header.redMask, header.greenMask, header.blueMask,
				header.alphaMask);
		}
		return done ? {width: header.width, height: header.height, pixels: pixels} : null;
		#else
		return null;
		#end
	}

	/**
	 * The pixels of a ".dds" file, null if it can't be read.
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
			trace('DDS: "$path" could not be read: $e');
		}
		#end
		return null;
	}

	/**
	 * A ".dds" file as an image of the game (on the game's thread: lime's objects aren't for other threads). Null if it can't be read.
	 */
	public static function bitmapFromFile(path:String):BitmapData
	{
		var pixels:PngPixels = decodeFile(path);
		return (pixels != null) ? PngDecoder.toBitmapData(pixels) : null;
	}

	/**
	 * A ".dds" file as one of lime's images (the colors multiplied by the alpha, like the game keeps them). Null if it can't be read.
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

private typedef DdsHeader = {width:Int, height:Int, dataStart:Int, format:Int, bytesPerPixel:Int, pitch:Int, redMask:Int, greenMask:Int,
	blueMask:Int, alphaMask:Int};
