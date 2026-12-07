/*
 * beatkey_aax_chunk.h: the AAX shim's one owner of the 'BKst' chunk's size/get pairing (plugin F9).
 *
 * The AAX contract (AAX_IACFEffectParameters.h, GetChunkSize): "each call to GetChunkSize() will correspond to a
 * following call to GetChunk().  The chunk provided in GetChunk() must have the same size as the size provided by
 * GetChunkSize()."  So GetChunkSize stages the state's bytes (the host sizes its buffer from that length), and the
 * GetChunk that follows takes exactly those bytes, once.  A GetChunk with no unconsumed GetChunkSize before it is
 * refused: the host's buffer size is unknown, and the staged bytes belong to an earlier save.
 *
 * No AAX SDK in here, so plugin/test/bkp_test.cpp drives it directly.  Not thread-safe: the host calls both on its
 * main thread.
 */
#ifndef BEATKEY_AAX_CHUNK_H
#define BEATKEY_AAX_CHUNK_H

#include <cstddef>
#include <cstdint>

#include "../shared/bkp.h"

struct BeatKeyAaxChunk {
	/* GetChunkSize: stage the state now.  Returns its length; 0 = the state could not be made (bkp_state_save
	 * logged why) and nothing is staged. */
	size_t stage(bkp_instance* inst)
	{
		len = bkp_state_save(inst, bytes, sizeof bytes);
		sized = len > 0;
		return len;
	}

	/* GetChunk: the bytes the paired GetChunkSize staged, once.  false = no GetChunkSize since the last take. */
	bool take(const uint8_t** out, size_t* outLen)
	{
		if (!sized) {
			return false;
		}
		sized = false;
		*out = bytes;
		*outLen = len;
		return true;
	}

private:
	uint8_t bytes[BKP_STATE_CAP];
	size_t len = 0;
	bool sized = false;
};

#endif
