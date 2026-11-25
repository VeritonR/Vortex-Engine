// Vortex Engine: a whole ASTC image into the pixels the game keeps (blue, green, red, alpha, the colors multiplied by the alpha, like
// lime's and backend/PngDecoder.hx's), block by block with the decoder of android_astc_decomp.cpp. Used by backend/AstcDecoder.hx.
// Only touches the memory it's given: safe on any thread, and it never calls back into Haxe.
#include <thread>
#include <atomic>
#include <vector>
#include <string.h>

namespace vortex_astc
{
	// The rows of blocks from `first` to `last` (not included). How many blocks couldn't be read (left see-through) goes to `failed`
	static void decodeRows(const unsigned char* blocks, unsigned char* out, int width, int height, int blockWidth, int blockHeight,
		int first, int last, int* failed)
	{
		const int blocksX = (width + blockWidth - 1) / blockWidth;
		unsigned char texels[12 * 12 * 4];
		int bad = 0;
		for (int by = first; by < last; by++)
		{
			for (int bx = 0; bx < blocksX; bx++)
			{
				const unsigned char* block = blocks + ((size_t)by * blocksX + bx) * 16;
				if (!basisu_astc::astc::decompress_ldr(texels, block, false, blockWidth, blockHeight, false))
				{
					memset(texels, 0, sizeof(texels));
					bad++;
				}

				int columns = width - bx * blockWidth;
				if (columns > blockWidth) columns = blockWidth;
				for (int y = 0; y < blockHeight; y++)
				{
					const int py = by * blockHeight + y;
					if (py >= height) break;
					const unsigned char* from = texels + y * blockWidth * 4;
					unsigned char* to = out + ((size_t)py * width + (size_t)bx * blockWidth) * 4;
					for (int x = 0; x < columns; x++)
					{
						const unsigned int a = from[3];
						if (a == 255)
						{
							to[0] = from[2];
							to[1] = from[1];
							to[2] = from[0];
						}
						else
						{
							// about color * alpha / 255, with lime's own numbers (`RGBA.h`, `__alpha16`)
							const unsigned int scale = (a + 1) * 257;
							to[0] = (unsigned char)((from[2] * scale) >> 16);
							to[1] = (unsigned char)((from[1] * scale) >> 16);
							to[2] = (unsigned char)((from[0] * scale) >> 16);
						}
						to[3] = (unsigned char)a;
						from += 4;
						to += 4;
					}
				}
			}
		}
		*failed = bad;
	}

	/**
	 * Decodes the blocks of an image of `width` x `height` pixels into `out` (width * height * 4 bytes), with up to `threads` threads.
	 * Gives how many blocks couldn't be read (HDR ones, broken ones), -1 if the block size isn't one of ASTC's.
	 */
	static int decode(const unsigned char* blocks, unsigned char* out, int width, int height, int blockWidth, int blockHeight, int threads)
	{
		if (blockWidth < 4 || blockWidth > 12 || blockHeight < 4 || blockHeight > 12 || width < 1 || height < 1) return -1;

		const int rows = (height + blockHeight - 1) / blockHeight;
		const int blocksX = (width + blockWidth - 1) / blockWidth;
		// (small images aren't worth a thread: one is about 4096 blocks)
		int count = threads;
		const int byWork = (rows * blocksX) / 4096;
		if (count > byWork) count = byWork;
		if (count > rows) count = rows;
		if (count < 1) count = 1;

		std::vector<int> failed(count, 0);
		if (count > 1)
		{
			std::vector<std::thread> workers;
			int started = 0;
			try
			{
				for (int i = 1; i < count; i++)
				{
					workers.push_back(std::thread(decodeRows, blocks, out, width, height, blockWidth, blockHeight,
						rows * i / count, rows * (i + 1) / count, &failed[i]));
					started = i;
				}
			}
			catch (...) {}
			// this thread does the first part, and whatever a thread that couldn't start was going to do
			decodeRows(blocks, out, width, height, blockWidth, blockHeight, 0, rows / count, &failed[0]);
			for (size_t i = 0; i < workers.size(); i++) workers[i].join();
			if (started < count - 1)
			{
				int rest = 0;
				decodeRows(blocks, out, width, height, blockWidth, blockHeight, rows * (started + 1) / count, rows, &rest);
				failed[0] += rest;
			}
		}
		else
			decodeRows(blocks, out, width, height, blockWidth, blockHeight, 0, rows, &failed[0]);

		int total = 0;
		for (int i = 0; i < count; i++) total += failed[i];
		return total;
	}

	// ------------------------------------------------------------------------------------------
	// If the blocks can go to the graphics card as they are (see AstcDecoder.gpuBitmap())
	// ------------------------------------------------------------------------------------------

	// If a block's texels can be anything but fully opaque: only the color endpoint modes of 8 bits with no alpha (0, 1, 6, 8, 9) can't.
	// Anything unusual (void-extent, errors, HDR) counts as maybe, and is decoded to be sure
	static bool blockMayHaveAlpha(const unsigned char* data, int blockWidth, int blockHeight)
	{
		using namespace basisu_astc::astc;
		const Block128 blockData(data);
		const ASTCBlockMode blockMode = getASTCBlockMode(blockData.getBits(0, 10));
		if (blockMode.isError || blockMode.isVoidExtent) return true;

		const int numWeights = computeNumWeights(blockMode);
		const int numWeightDataBits = computeNumRequiredBits(blockMode.weightISEParams, numWeights);
		const int numPartitions = (int)blockData.getBits(11, 12) + 1;
		if (numWeights > 64 || numWeightDataBits > 96 || numWeightDataBits < 24 || blockMode.weightGridWidth > blockWidth
			|| blockMode.weightGridHeight > blockHeight || (numPartitions == 4 && blockMode.isDualPlane))
			return true;

		const bool isSingleUniqueCem = (numPartitions == 1) || (blockData.getBits(23, 24) == 0);
		const int extraCemBitsStart = 127 - numWeightDataBits - (isSingleUniqueCem ? -1 : (numPartitions == 4) ? 7
			: (numPartitions == 3) ? 4 : (numPartitions == 2) ? 1 : 0);
		deUint32 modes[4];
		decodeColorEndpointModes(&modes[0], blockData, numPartitions, extraCemBitsStart);
		for (int i = 0; i < numPartitions; i++)
		{
			const deUint32 mode = modes[i];
			if (mode != 0 && mode != 1 && mode != 6 && mode != 8 && mode != 9) return true;
		}
		return false;
	}

	// Rows of blocks for drawsAsIs(): sets `bad` at the first texel that would look different, and every thread stops
	static void checkRows(const unsigned char* blocks, int width, int height, int blockWidth, int blockHeight, int first, int last,
		int tolerance, std::atomic<int>* bad)
	{
		const int blocksX = (width + blockWidth - 1) / blockWidth;
		unsigned char texels[12 * 12 * 4];
		for (int by = first; by < last && bad->load() == 0; by++)
		{
			for (int bx = 0; bx < blocksX; bx++)
			{
				const unsigned char* block = blocks + ((size_t)by * blocksX + bx) * 16;
				if (!blockMayHaveAlpha(block, blockWidth, blockHeight)) continue;
				if (!basisu_astc::astc::decompress_ldr(texels, block, false, blockWidth, blockHeight, false))
				{
					bad->store(1);
					return;
				}

				int columns = width - bx * blockWidth;
				if (columns > blockWidth) columns = blockWidth;
				int rows = height - by * blockHeight;
				if (rows > blockHeight) rows = blockHeight;
				for (int y = 0; y < rows; y++)
				{
					const unsigned char* texel = texels + y * blockWidth * 4;
					for (int x = 0; x < columns; x++, texel += 4)
					{
						const int a = texel[3];
						if (a == 255) continue;
						int c = texel[0];
						if (texel[1] > c) c = texel[1];
						if (texel[2] > c) c = texel[2];
						// what it's drawn brighter by, taken as already multiplied by its alpha
						if (c * (255 - a) > tolerance * 255)
						{
							bad->store(1);
							return;
						}
					}
				}
			}
		}
	}

	/**
	 * If the image's blocks look the same drawn as they are on the graphics card (which takes colors as already multiplied by their
	 * alpha, like everything the game draws) as their decoded pixels do, within `tolerance` (of 255) on every texel: opaque images,
	 * and see-through ones whose see-through parts have no color. Images made with colors that aren't multiplied by the alpha (the usual)
	 * and color where they're see-through came out with white boxes around them there.
	 */
	static bool drawsAsIs(const unsigned char* blocks, int width, int height, int blockWidth, int blockHeight, int tolerance, int threads)
	{
		if (blockWidth < 4 || blockWidth > 12 || blockHeight < 4 || blockHeight > 12 || width < 1 || height < 1) return false;

		const int rows = (height + blockHeight - 1) / blockHeight;
		const int blocksX = (width + blockWidth - 1) / blockWidth;
		int count = threads;
		const int byWork = (rows * blocksX) / 4096;
		if (count > byWork) count = byWork;
		if (count > rows) count = rows;
		if (count < 1) count = 1;

		std::atomic<int> bad(0);
		std::vector<std::thread> workers;
		int started = 0;
		try
		{
			for (int i = 1; i < count; i++)
			{
				workers.push_back(std::thread(checkRows, blocks, width, height, blockWidth, blockHeight, rows * i / count,
					rows * (i + 1) / count, tolerance, &bad));
				started = i;
			}
		}
		catch (...) {}
		checkRows(blocks, width, height, blockWidth, blockHeight, 0, rows / count, tolerance, &bad);
		for (size_t i = 0; i < workers.size(); i++) workers[i].join();
		if (count > 1 && started < count - 1)
			checkRows(blocks, width, height, blockWidth, blockHeight, rows * (started + 1) / count, rows, tolerance, &bad);
		return bad.load() == 0;
	}
}
