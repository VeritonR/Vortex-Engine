// Called once per unfiltered row so the loading thread can still yield to the GC between rows.
#include <cstring>

namespace vortex_png
{
	// Average premultiplied colors, keeping the original two rows intact for PNG filters.
	static void halfRow(const unsigned char* a, const unsigned char* b, unsigned char* dst,
	                    int width, const unsigned char* mul)
	{
		for (int x = 0; x < width; x += 2, a += 8, b += 8, dst += 4)
		{
			for (int c = 0; c < 3; ++c)
				dst[2-c] = (mul[(a[3]<<8) | a[c]] + mul[(a[7]<<8) | a[c+4]]
				          + mul[(b[3]<<8) | b[c]] + mul[(b[7]<<8) | b[c+4]]) >> 2;
			dst[3] = (a[3] + a[7] + b[3] + b[7]) >> 2;
		}
	}

	static void rgbaRow(const unsigned char* src, unsigned char* dst, int width, const unsigned char* multiplied)
	{
		for (int x = 0; x < width; ++x, src += 4, dst += 4)
		{
			// Removing filter bytes makes dst overlap src. Read the complete pixel before writing.
			const unsigned char alpha = src[3];
			if (alpha == 0)
			{
				std::memset(dst, 0, 4);
				continue;
			}
			unsigned char r = src[0], g = src[1], b = src[2];
			if (alpha != 255)
			{
				const unsigned char* row = multiplied + (alpha << 8);
				r = row[r];
				g = row[g];
				b = row[b];
			}
			dst[0] = b;
			dst[1] = g;
			dst[2] = r;
			dst[3] = alpha;
		}
	}

	static void indexedRow(const unsigned char* src, unsigned char* dst, int width, const unsigned char* colors)
	{
		for (int x = 0; x < width; ++x, dst += 4)
			std::memcpy(dst, colors + src[x] * 4, 4);
	}
}
