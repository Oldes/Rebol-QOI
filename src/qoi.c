//
// Project: Rebol/QOI extension
// SPDX-License-Identifier: Apache-2.0
// ===========================================================================
// Entry points of the QOI codec extension.
//
//   REB_EXT defined ... standalone qoi-x64.rebx
//   REB_EXT absent .... compiled into the host
//
// One-time setup lives in Qoi_Init(), called from the generated `_init`
// command when the module body evaluates - which is also when the mezzanine
// calls `register-codec`, so the word below is always resolved before the
// dispatcher can be handed out.
//
// The entry points themselves (RX_Init, RX_Quit, RX_Abi, RX_Call of the
// library build, OS_Init_Ext_Qoi of the embedded one) are generated into
// gen-qoi.c. They are declared with `RXIEXT`, which carries API_EXPORT on
// every platform, so they stay exported although the library is built with
// -fvisibility=hidden (see the nest file).
//
// The generated RX_Init refuses a host whose function table is shorter than
// the one this was built with. That matters here more than elsewhere: the
// codec calls RL_ALLOC, which was appended to the table without an ABI bump.
//
// NOTE: system/codecs/qoi keeps a handle holding a raw pointer into this
// library, so unloading it would leave DECODE and ENCODING? calling into
// freed code. Nothing unregisters the codec yet - see the README.
//

#include "gen-qoi.h"

extern u32 Qoi_codec_word;   // qoi-commands.c


// Returns plain TRUE/FALSE, NOT an RXR_* code: RXR_FALSE is 3, which is
// truthy in C. The generated handler raises an error on FALSE, so the import fails.
int Qoi_Init(void)
{
	// DO-CODEC refuses any handle whose type is not `codec`, so this is
	// what makes the dispatcher callable at all. The word already exists
	// in the host (SYM_CODEC), and RL_MAP_WORD returns its canonical id.
	Qoi_codec_word = AS_WORD("codec");

	// The decoder hands DO-CODEC a buffer of w * h * 4 bytes and the image
	// is copied out of it verbatim, so a pixel really has to be four bytes.
	STATIC_ASSERT(sizeof(unsigned int) == 4);

	return Qoi_codec_word != 0;
}