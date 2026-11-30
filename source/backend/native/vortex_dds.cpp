// Vortex Engine: the images of ".dds" files (DirectDraw Surface, the format of DirectX's compressed textures) into the pixels the game
// keeps (blue, green, red, alpha, the colors multiplied by the alpha, like lime's and backend/PngDecoder.hx's). Used by
// backend/DdsDecoder.hx. The block formats are DirectX's own (BC1, BC2 and BC3, which DDS files call DXT1, DXT3 and DXT5), decoded
// the way Direct3D does; and images with no compression, of 24 or 32 bits a pixel, by the masks of their colors.
// Only touches the memory it's given: safe on any thread, and it never calls back into Haxe.
#include <thread>
#include <vector>
#include <string.h>

namespace vortex_dds
{
	// The kinds of images this reads (the same numbers as DdsDecoder.hx)
	enum
	{
		BC1 = 1, // DXT1: colors, and with them see-through or not
		BC2 = 2, // DXT3: colors, and an alpha of 4 bits for each pixel
		BC3 = 3, // DXT5: colors, and an alpha made like the colors
		BC2_PREMULTIPLIED = 4, // DXT2: a DXT3 with its colors already multiplied by their alpha
		BC3_PREMULTIPLIED = 5 // DXT4: a DXT5 with its colors already multiplied by their alpha
	};

	static inline unsigned char premultiply(unsigned int color, unsigned int alpha)
	{
		// about color * alpha / 255, with lime's own numbers (`RGBA.h`, `__alpha16`), like vortex_astc.cpp
		return (unsigned char)((color * ((alpha + 1) * 257)) >> 16);
	}

	// A pixel of red, green, blue and alpha written as the game keeps it
	static inline void put(unsigned char* to, unsigned int r, unsigned int g, unsigned int b, unsigned int a, bool premultiplied)
	{
		if (a == 255 || premultiplied)
		{
			to[0] = (unsigned char)b;
			to[1] = (unsigned char)g;
			to[2] = (unsigned char)r;
		}
		else
		{
			to[0] = premultiply(b, a);
			to[1] = premultiply(g, a);
			to[2] = premultiply(r, a);
		}
		to[3] = (unsigned char)a;
	}

	// The 4 colors of a color block (red, green, blue, alpha each), and if the 4th is a see-through one (BC1 with its first color not
	// over its second: 3 colors and transparency; BC2 and BC3 always have 4)
	static void blockColors(const unsigned char* block, unsigned char colors[16], bool threeColorMode)
	{
		const unsigned int c0 = block[0] | (block[1] << 8);
		const unsigned int c1 = block[2] | (block[3] << 8);

		// (5 and 6 bits made 8 by repeating their top bits, like Direct3D)
		unsigned int r0 = (c0 >> 11) & 31, g0 = (c0 >> 5) & 63, b0 = c0 & 31;
		unsigned int r1 = (c1 >> 11) & 31, g1 = (c1 >> 5) & 63, b1 = c1 & 31;
		r0 = (r0 << 3) | (r0 >> 2); g0 = (g0 << 2) | (g0 >> 4); b0 = (b0 << 3) | (b0 >> 2);
		r1 = (r1 << 3) | (r1 >> 2); g1 = (g1 << 2) | (g1 >> 4); b1 = (b1 << 3) | (b1 >> 2);

		colors[0] = r0; colors[1] = g0; colors[2] = b0; colors[3] = 255;
		colors[4] = r1; colors[5] = g1; colors[6] = b1; colors[7] = 255;
		if (!threeColorMode || c0 > c1)
		{
			colors[8] = (2 * r0 + r1 + 1) / 3; colors[9] = (2 * g0 + g1 + 1) / 3; colors[10] = (2 * b0 + b1 + 1) / 3; colors[11] = 255;
			colors[12] = (r0 + 2 * r1 + 1) / 3; colors[13] = (g0 + 2 * g1 + 1) / 3; colors[14] = (b0 + 2 * b1 + 1) / 3; colors[15] = 255;
		}
		else
		{
			colors[8] = (r0 + r1) / 2; colors[9] = (g0 + g1) / 2; colors[10] = (b0 + b1) / 2; colors[11] = 255;
			colors[12] = 0; colors[13] = 0; colors[14] = 0; colors[15] = 0;
		}
	}

	// The 16 alphas of a BC3 alpha block (8 bytes: two ends, then 3 bits for each pixel)
	static void blockAlphas3(const unsigned char* block, unsigned char alphas[16])
	{
		const unsigned int a0 = block[0], a1 = block[1];
		unsigned int values[8];
		values[0] = a0;
		values[1] = a1;
		if (a0 > a1)
		{
			for (int i = 1; i < 7; i++) values[i + 1] = ((7 - i) * a0 + i * a1 + 3) / 7;
		}
		else
		{
			for (int i = 1; i < 5; i++) values[i + 1] = ((5 - i) * a0 + i * a1 + 2) / 5;
			values[6] = 0;
			values[7] = 255;
		}

		unsigned long long bits = 0;
		for (int i = 0; i < 6; i++) bits |= (unsigned long long)block[2 + i] << (8 * i);
		for (int i = 0; i < 16; i++) alphas[i] = (unsigned char)values[(bits >> (3 * i)) & 7];
	}

	// The 16 alphas of a BC2 alpha block (8 bytes: 4 bits for each pixel)
	static void blockAlphas2(const unsigned char* block, unsigned char alphas[16])
	{
		for (int i = 0; i < 16; i++)
		{
			const unsigned int nibble = (block[i / 2] >> ((i & 1) * 4)) & 15;
			alphas[i] = (unsigned char)(nibble * 17);
		}
	}

	// The rows of blocks from `first` to `last` (not included)
	static void decodeRows(const unsigned char* data, unsigned char* out, int width, int height, int format, int first, int last)
	{
		const int blocksX = (width + 3) / 4;
		const int blockSize = (format == BC1) ? 8 : 16;
		const bool premultiplied = (format == BC2_PREMULTIPLIED || format == BC3_PREMULTIPLIED);
		unsigned char colors[16];
		unsigned char alphas[16];

		for (int by = first; by < last; by++)
		{
			for (int bx = 0; bx < blocksX; bx++)
			{
				const unsigned char* block = data + ((size_t)by * blocksX + bx) * blockSize;
				const unsigned char* colorBlock = block;
				bool hasAlphas = false;
				if (format == BC2 || format == BC2_PREMULTIPLIED)
				{
					blockAlphas2(block, alphas);
					colorBlock = block + 8;
					hasAlphas = true;
				}
				else if (format == BC3 || format == BC3_PREMULTIPLIED)
				{
					blockAlphas3(block, alphas);
					colorBlock = block + 8;
					hasAlphas = true;
				}
				blockColors(colorBlock, colors, format == BC1);
				const unsigned int indices = colorBlock[4] | (colorBlock[5] << 8) | (colorBlock[6] << 16) | ((unsigned int)colorBlock[7] << 24);

				for (int y = 0; y < 4; y++)
				{
					const int py = by * 4 + y;
					if (py >= height) break;
					for (int x = 0; x < 4; x++)
					{
						const int px = bx * 4 + x;
						if (px >= width) break;
						const int i = y * 4 + x;
						const unsigned char* color = colors + ((indices >> (2 * i)) & 3) * 4;
						const unsigned int a = hasAlphas ? alphas[i] : color[3];
						put(out + ((size_t)py * width + px) * 4, color[0], color[1], color[2], a, premultiplied);
					}
				}
			}
		}
	}

	/**
	 * Decodes the blocks of an image of `width` x `height` pixels of one of the formats above into `out` (width * height * 4 bytes),
	 * with up to `threads` threads. False if the format isn't one of them.
	 */
	static bool decodeBlocks(const unsigned char* data, unsigned char* out, int width, int height, int format, int threads)
	{
		if (format < BC1 || format > BC3_PREMULTIPLIED || width < 1 || height < 1) return false;

		const int rows = (height + 3) / 4;
		const int blocksX = (width + 3) / 4;
		// (small images aren't worth a thread: one is about 16384 blocks, these are much quicker to read than ASTC's)
		int count = threads;
		const int byWork = (rows * blocksX) / 16384;
		if (count > byWork) count = byWork;
		if (count > rows) count = rows;
		if (count < 1) count = 1;

		if (count > 1)
		{
			std::vector<std::thread> workers;
			int started = 0;
			try
			{
				for (int i = 1; i < count; i++)
				{
					workers.push_back(std::thread(decodeRows, data, out, width, height, format, rows * i / count, rows * (i + 1) / count));
					started = i;
				}
			}
			catch (...) {}
			// this thread does the first part, and whatever a thread that couldn't start was going to do
			decodeRows(data, out, width, height, format, 0, rows / count);
			for (size_t i = 0; i < workers.size(); i++) workers[i].join();
			if (started < count - 1) decodeRows(data, out, width, height, format, rows * (started + 1) / count, rows);
		}
		else
			decodeRows(data, out, width, height, format, 0, rows);
		return true;
	}

	// Where the lowest bit of a mask is, and how many bits it has
	static void maskShape(unsigned int mask, int* shift, int* bits)
	{
		*shift = 0;
		*bits = 0;
		if (mask == 0) return;
		while (((mask >> *shift) & 1) == 0) (*shift)++;
		while (*shift + *bits < 32 && ((mask >> (*shift + *bits)) & 1) == 1) (*bits)++;
	}

	// A part of a pixel by its mask, made 8 bits
	static inline unsigned int channel(unsigned int pixel, unsigned int mask, int shift, int bits, unsigned int none)
	{
		if (mask == 0 || bits == 0) return none;
		unsigned int value = (pixel & mask) >> shift;
		if (bits == 8) return value;
		if (bits > 8) return value >> (bits - 8);
		const unsigned int top = (1u << bits) - 1;
		return (value * 255 + top / 2) / top;
	}

	/**
	 * An image with no compression, of `bytesPerPixel` (2, 3 or 4) bytes a pixel, its colors where their masks say, rows of `pitch`
	 * bytes, into `out`. With no alpha mask it's opaque. False if it isn't one this reads.
	 */
	static bool decodeMasked(const unsigned char* data, unsigned char* out, int width, int height, int pitch, int bytesPerPixel,
		unsigned int redMask, unsigned int greenMask, unsigned int blueMask, unsigned int alphaMask)
	{
		if (bytesPerPixel < 2 || bytesPerPixel > 4 || width < 1 || height < 1 || pitch < width * bytesPerPixel) return false;

		int rs, rb, gs, gb, bs, bb, as, ab;
		maskShape(redMask, &rs, &rb);
		maskShape(greenMask, &gs, &gb);
		maskShape(blueMask, &bs, &bb);
		maskShape(alphaMask, &as, &ab);
		for (int y = 0; y < height; y++)
		{
			const unsigned char* from = data + (size_t)y * pitch;
			unsigned char* to = out + (size_t)y * width * 4;
			for (int x = 0; x < width; x++)
			{
				unsigned int pixel = 0;
				for (int i = 0; i < bytesPerPixel; i++) pixel |= (unsigned int)from[i] << (8 * i);
				put(to, channel(pixel, redMask, rs, rb, 0), channel(pixel, greenMask, gs, gb, 0), channel(pixel, blueMask, bs, bb, 0),
					channel(pixel, alphaMask, as, ab, 255), false);
				from += bytesPerPixel;
				to += 4;
			}
		}
		return true;
	}
}
