package backend;

import haxe.io.Bytes;
import haxe.io.BytesData;

/**
 * Reads PNG files without lime, for the loading threads (see `states.LoadingState`): lime's own decoder can't run on two threads
 * at once, and if it's used on one while the game's thread uses lime too, the whole game can freeze forever.
 * Inflation and pixel conversion use local buffers. The native row helpers never call back into the game.
 *
 * The pixels come out the way the game keeps them (blue, green, red, alpha, with the colors multiplied by the alpha), the same
 * bytes lime gives: the image is made out of them without any more work (see `toBitmapData()`).
 * Interlaced files and broken ones give null: those are left to lime, on the game's thread.
 */
#if cpp
@:build(backend.macro.NativeCode.include(['backend/native/vortex_png.cpp']))
#end
class PngDecoder
{
	static final SIGNATURE:Array<Int> = [137, 80, 78, 71, 13, 10, 26, 10];
	static inline final INFLATE_PIECE:Int = 65536;

	public static function decode(file:Bytes, half:Bool = false):PngPixels
	{
		try
		{
			return read(file, half);
		}
		catch(e:Dynamic)
		{
			return null;
		}
	}

	/**
	 * The image of decoded pixels. On the game's thread: it's what lime's objects are made of, and those aren't for other threads.
	 */
	public static function toBitmapData(png:PngPixels):openfl.display.BitmapData
	{
		var buffer:lime.graphics.ImageBuffer = new lime.graphics.ImageBuffer(lime.utils.UInt8Array.fromBytes(png.pixels), png.width, png.height, 32, lime.graphics.PixelFormat.BGRA32);
		buffer.premultiplied = true;
		buffer.transparent = true;
		return openfl.display.BitmapData.fromImage(new lime.graphics.Image(buffer), true);
	}

	static function read(file:Bytes, half:Bool):PngPixels
	{
		if(file == null || file.length < 8) return null;
		for (i in 0...8)
			if(file.get(i) != SIGNATURE[i]) return null;

		var width:Int = 0;
		var height:Int = 0;
		var depth:Int = 0;
		var colorType:Int = -1;
		var palette:Bytes = null;
		var paletteAlpha:Bytes = null;
		var transparent:Bytes = null;
		// where the compressed pixels are (they can be split in many chunks), put together after
		var chunks:Array<Int> = [];
		var compressedSize:Int = 0;

		var pos:Int = 8;
		while(pos + 8 <= file.length)
		{
			var length:Int = readInt(file, pos);
			var type:String = file.getString(pos + 4, 4);
			var start:Int = pos + 8;
			if(length < 0 || length > file.length - start - 4) return null;

			switch(type)
			{
				case 'IHDR':
					if(length != 13) return null;
					width = readInt(file, start);
					height = readInt(file, start + 4);
					depth = file.get(start + 8);
					colorType = file.get(start + 9);
					if(file.get(start + 12) != 0) return null; //interlaced
				case 'PLTE':
					palette = file.sub(start, length);
				case 'tRNS':
					if(colorType == 3) paletteAlpha = file.sub(start, length);
					else transparent = file.sub(start, length);
				case 'IDAT':
					chunks.push(start);
					chunks.push(length);
					compressedSize += length;
				case 'IEND':
					break;
			}
			pos = start + length + 4; //(and its CRC)
		}
		if(width <= 0 || height <= 0) return null;

		var channels:Int = switch(colorType)
		{
			case 0: 1;
			case 2: 3;
			case 3: 1;
			case 4: 2;
			case 6: 4;
			default: return null;
		}
		if(colorType == 3 && palette == null) return null;
		if(depth != 1 && depth != 2 && depth != 4 && depth != 8 && depth != 16) return null;
		if((colorType == 3 && depth == 16) || (channels > 1 && depth < 8)) return null;
		if(4.0 * width * height > 0x7fffffff) return null;

		var bitsPerPixel:Int = channels * depth;
		var rowBytes:Float = Math.fceil(width * (bitsPerPixel / 8.0));
		if((rowBytes + 1) * height > 0x7fffffff) return null;
		var stride:Int = Std.int(rowBytes);
		var distance:Int = (bitsPerPixel + 7) >> 3; //(the bytes of one pixel, at least one: how far back the filters look)
		var time:Float = Sys.time();
		// (copied whole: Haxe's BytesBuffer, and so `Uncompress.run()`, copy a byte at a time, which took longer than all the rest)
		var compressed:Bytes = Bytes.alloc(compressedSize);
		var at:Int = 0;
		var i:Int = 0;
		while(i < chunks.length)
		{
			compressed.blit(at, file, chunks[i], chunks[i + 1]);
			at += chunks[i + 1];
			i += 2;
		}

		#if cpp
		if(half && colorType == 6 && depth == 8 && (width & 1) == 0 && (height & 1) == 0
			&& width * height >= TextureQuality.MIN_PIXELS)
			return readHalf(compressed, width, height, stride);
		#end
		var size:Int = height * (stride + 1);
		var raw:Bytes = Bytes.alloc(size);
		// A piece at a time: zlib doesn't let hxcpp clean the memory while it works, the cleaning waits for every thread, and a big
		// image all at once stopped the game's thread for over 100 ms when its memory was cleaned then. Between the pieces it can
		var inflater:haxe.zip.Uncompress = new haxe.zip.Uncompress();
		inflater.setFlushMode(SYNC);
		var piece:Bytes = Bytes.alloc(INFLATE_PIECE);
		var read:Int = 0;
		var written:Int = 0;
		while(written < size)
		{
			var result = inflater.execute(compressed, read, piece, 0);
			if(result == null) break;
			var count:Int = (result.write < size - written) ? result.write : size - written;
			raw.blit(written, piece, 0, count);
			written += count;
			read += result.read;
			if(result.done || (result.write == 0 && result.read == 0)) break;
		}
		inflater.close();
		if(written < size) return null;
		inflateTime += Sys.time() - time;

		time = Sys.time();
		unfilter(raw, height, stride, distance);
		unfilterTime += Sys.time() - time;
		time = Sys.time();
		var pixels:Bytes = toPixels(raw, width, height, stride, depth, colorType, palette, paletteAlpha, transparent);
		pixelsTime += Sys.time() - time;
		return {width: width, height: height, pixels: pixels};
	}

	// (once a row: lets hxcpp clean the memory if it's waiting for this thread, these loops don't make anything that would let it)
	static inline function safePoint():Void
	{
		#if cpp cpp.vm.Gc.safePoint(); #end
	}

	static inline function readInt(bytes:Bytes, pos:Int):Int
		return (bytes.get(pos) << 24) | (bytes.get(pos + 1) << 16) | (bytes.get(pos + 2) << 8) | bytes.get(pos + 3);

	// Undoes the filter of each row, in place: each row starts with the number of its filter, the row before is already undone
	#if cpp
	// Retain one previous scanline for the PNG predictor, then two lines for each output row.
	static function readHalf(compressed:Bytes, width:Int, height:Int, stride:Int):PngPixels
	{
		var line = stride + 1;
		var rows = Bytes.alloc(line * 3);
		var pixels = Bytes.alloc(width * height);
		var rowData = rows.getData();
		var output = pixels.getData();
		var mul = getMultiplied();
		var piece = Bytes.alloc(INFLATE_PIECE);
		var inflater = new haxe.zip.Uncompress();
		var at = 0;
		var read = 0;
		var left = 0;
		var done = false;
		try
		{
			inflater.setFlushMode(SYNC);
			for(y in 0...(height >> 1))
			{
				if(y > 0) rows.blit(0, rows, 2 * line, line);
				var pos = line;
				while(pos < rows.length)
				{
					if(left == 0)
					{
						if(done) throw 'short PNG';
						var result = inflater.execute(compressed, read, piece, 0);
						if(result == null || (result.write == 0 && result.read == 0)) throw 'incomplete PNG';
						read += result.read;
						done = result.done;
						left = result.write;
						at = 0;
						continue;
					}
					var count = left < rows.length - pos ? left : rows.length - pos;
					rows.blit(pos, piece, at, count);
					pos += count;
					left -= count;
					at += count;
				}
				unfilter(rows, 3, stride, 4, 1);
				untyped __cpp__('vortex_png::halfRow({0}, {1}, {2}, {3}, {4})',
					cpp.Pointer.arrayElem(rowData, line + 1).raw, cpp.Pointer.arrayElem(rowData, 2 * line + 1).raw,
					cpp.Pointer.arrayElem(output, y * (stride >> 1)).raw, width, cpp.Pointer.ofArray(mul).raw);
			}
		}
		catch(e:Dynamic)
		{
			inflater.close();
			return null;
		}
		inflater.close();
		return {width:width >> 1, height:height >> 1, pixels:pixels, half:true};
	}
	#end

	static function unfilter(raw:Bytes, height:Int, stride:Int, distance:Int, startRow:Int = 0):Void
	{
		var rd:BytesData = raw.getData();
		for (y in startRow...height)
		{
			safePoint();
			var row:Int = y * (stride + 1);
			var filter:Int = get(rd, row);
			var at:Int = row + 1;
			var above:Int = at - (stride + 1); //(nothing above the first row: counts as zeros)
			var first:Bool = (y == 0);

			switch(filter)
			{
				case 0:
				case 1:
					for (i in distance...stride)
						set(rd, at + i, get(rd, at + i) + get(rd, at + i - distance));
				case 2:
					if(!first)
						for (i in 0...stride)
							set(rd, at + i, get(rd, at + i) + get(rd, above + i));
				case 3:
					for (i in 0...stride)
					{
						var left:Int = (i >= distance) ? get(rd, at + i - distance) : 0;
						var up:Int = first ? 0 : get(rd, above + i);
						set(rd, at + i, get(rd, at + i) + ((left + up) >> 1));
					}
				case 4:
					for (i in 0...stride)
					{
						var left:Int = (i >= distance) ? get(rd, at + i - distance) : 0;
						var up:Int = first ? 0 : get(rd, above + i);
						var upLeft:Int = (!first && i >= distance) ? get(rd, above + i - distance) : 0;

						var guess:Int = left + up - upLeft;
						var toLeft:Int = guess > left ? guess - left : left - guess;
						var toUp:Int = guess > up ? guess - up : up - guess;
						var toUpLeft:Int = guess > upLeft ? guess - upLeft : upLeft - guess;
						var near:Int = (toLeft <= toUp && toLeft <= toUpLeft) ? left : (toUp <= toUpLeft ? up : upLeft);
						set(rd, at + i, get(rd, at + i) + near);
					}
				default:
					throw 'unknown filter $filter';
			}
		}
	}

	static function toPixels(raw:Bytes, width:Int, height:Int, stride:Int, depth:Int, colorType:Int, palette:Bytes, paletteAlpha:Bytes,
			transparent:Bytes):Bytes
	{
		// RGBA8 rows have one extra filter byte each, so the packed output always trails the input.
		var out:Bytes = #if cpp (colorType == 6 && depth == 8) ? raw : #end Bytes.alloc(width * height * 4);
		var rd:BytesData = raw.getData();
		var od:BytesData = out.getData();
		var multiplied:BytesData = getMultiplied();
		var max:Int = (1 << depth) - 1;
		// the one color that's see-through, on files without alpha (as it's written: with all its bits)
		var clearGray:Int = (transparent != null && colorType == 0 && transparent.length >= 2) ? (transparent.get(0) << 8) | transparent.get(1) : -1;
		var clearR:Int = -1, clearG:Int = -1, clearB:Int = -1;
		if(transparent != null && colorType == 2 && transparent.length >= 6)
		{
			clearR = (transparent.get(0) << 8) | transparent.get(1);
			clearG = (transparent.get(2) << 8) | transparent.get(3);
			clearB = (transparent.get(4) << 8) | transparent.get(5);
		}

		var o:Int = 0;
		#if cpp
		if(colorType == 6 && depth == 8)
		{
			for (y in 0...height)
			{
				safePoint();
				untyped __cpp__('vortex_png::rgbaRow({0}, {1}, {2}, {3})', cpp.Pointer.arrayElem(rd, o + y + 1).raw,
					cpp.Pointer.arrayElem(od, o).raw, width, cpp.Pointer.ofArray(multiplied).raw);
				o += stride;
			}
			od.resize(o);
			return Bytes.ofData(od);
		}
		#end

		if(colorType == 3)
		{
			var colors = Bytes.alloc(4 << depth);
			for (i in 0...(1 << depth))
			{
				var a = (paletteAlpha != null && i < paletteAlpha.length) ? paletteAlpha.get(i) : 255;
				var color = a << 24;
				if(a != 0 && i * 3 + 2 < palette.length)
				{
					var row = a << 8;
					color |= get(multiplied, row | palette.get(i * 3)) << 16;
					color |= get(multiplied, row | palette.get(i * 3 + 1)) << 8;
					color |= get(multiplied, row | palette.get(i * 3 + 2));
				}
				colors.setInt32(i * 4, color);
			}
			#if cpp
			var paletteData = colors.getData();
			#end
			for (y in 0...height)
			{
				safePoint();
				var at = y * (stride + 1) + 1;
				#if cpp
				if(depth == 8)
				{
					untyped __cpp__('vortex_png::indexedRow({0}, {1}, {2}, {3})', cpp.Pointer.arrayElem(rd, at).raw,
						cpp.Pointer.arrayElem(od, o).raw, width, cpp.Pointer.ofArray(paletteData).raw);
					o += width * 4;
					continue;
				}
				#end
				for (x in 0...width)
				{
					var index = sample(rd, at, x, depth);
					out.setInt32(o, colors.getInt32(index * 4));
					o += 4;
				}
			}
			return out;
		}

		for (y in 0...height)
		{
			safePoint();
			var at:Int = y * (stride + 1) + 1;
			for (x in 0...width)
			{
				var r:Int = 0, g:Int = 0, b:Int = 0, a:Int = 255;
				switch(colorType)
				{
					case 6:
						if(depth == 8)
						{
							var p:Int = at + x * 4;
							r = get(rd, p); g = get(rd, p + 1); b = get(rd, p + 2); a = get(rd, p + 3);
						}
						else
						{
							var p:Int = at + x * 8;
							r = wide(rd, p); g = wide(rd, p + 2); b = wide(rd, p + 4); a = wide(rd, p + 6);
						}
					case 2:
						if(depth == 8)
						{
							var p:Int = at + x * 3;
							r = get(rd, p); g = get(rd, p + 1); b = get(rd, p + 2);
							if(r == clearR && g == clearG && b == clearB) a = 0;
						}
						else
						{
							var p:Int = at + x * 6;
							if(((get(rd, p) << 8) | get(rd, p + 1)) == clearR && ((get(rd, p + 2) << 8) | get(rd, p + 3)) == clearG
								&& ((get(rd, p + 4) << 8) | get(rd, p + 5)) == clearB) a = 0;
							r = wide(rd, p); g = wide(rd, p + 2); b = wide(rd, p + 4);
						}
					case 4:
						if(depth == 8)
						{
							var p:Int = at + x * 2;
							r = g = b = get(rd, p); a = get(rd, p + 1);
						}
						else
						{
							var p:Int = at + x * 4;
							r = g = b = wide(rd, p); a = wide(rd, p + 2);
						}
					case 0:
						var value:Int = sample(rd, at, x, depth);
						if(value == clearGray) a = 0;
						r = g = b = (depth == 16) ? ((value * 255 + 32895) >> 16) : (depth == 8 ? value : Std.int(value * 255 / max));
				}

				if(a == 0)
				{
					r = g = b = 0;
				}
				else if(a != 255)
				{
					// about color * alpha / 255, the way lime does it
					var row:Int = a << 8;
					r = get(multiplied, row | r);
					g = get(multiplied, row | g);
					b = get(multiplied, row | b);
				}
				set(od, o, b);
				set(od, o + 1, g);
				set(od, o + 2, r);
				set(od, o + 3, a);
				o += 4;
			}
		}
		return out;
	}

	// What each color comes out as for each alpha (alpha * 256 + color): about color * alpha / 255, the way lime does it.
	// Made once, by whichever thread needs it first (two making it at once make the same thing)
	static var multipliedTable:BytesData = null;

	// (seconds spent on each part, for `--checkpng`)
	public static var inflateTime:Float = 0;
	public static var unfilterTime:Float = 0;
	public static var pixelsTime:Float = 0;
	static function getMultiplied():BytesData
	{
		if(multipliedTable != null) return multipliedTable;

		var table:Bytes = Bytes.alloc(65536);
		for (a in 0...256)
			for (c in 0...256)
				table.set((a << 8) | c, Std.int((c * a + 127) / 255)); //(lime's own numbers, rounded to the nearest: `RGBA.h`, `MultiplyAlpha`)
		multipliedTable = table.getData();
		return multipliedTable;
	}

	// Bytes without checking where they are (the sizes are checked before): the checks made reading a big image several times slower
	static inline function get(data:BytesData, pos:Int):Int
		return #if cpp cpp.NativeArray.unsafeGet(data, pos) #else Bytes.ofData(data).get(pos) #end;

	static inline function set(data:BytesData, pos:Int, value:Int):Void
		#if cpp cpp.NativeArray.unsafeSet(data, pos, cast(value & 0xFF)) #else Bytes.ofData(data).set(pos, value) #end;

	// A value of 16 bits made into one of 8, rounded like lime does (libpng's `png_set_scale_16`)
	static inline function wide(data:BytesData, pos:Int):Int
		return ((((get(data, pos) << 8) | get(data, pos + 1)) * 255) + 32895) >> 16;

	// One value of a row, of any size up to 16 bits
	static inline function sample(raw:BytesData, at:Int, x:Int, depth:Int):Int
	{
		return switch(depth)
		{
			case 8: get(raw, at + x);
			case 16: (get(raw, at + x * 2) << 8) | get(raw, at + x * 2 + 1);
			default:
				var bit:Int = x * depth;
				(get(raw, at + (bit >> 3)) >> (8 - depth - (bit & 7))) & ((1 << depth) - 1);
		}
	}
}

typedef PngPixels = {width:Int, height:Int, pixels:Bytes, ?half:Bool};
