[![rebol-qoi](https://github.com/user-attachments/assets/11347379-58dc-4dbb-9c38-067f0d297042)](https://github.com/Oldes/Rebol-QOI)
[![Rebol-QOI CI](https://github.com/Oldes/Rebol-QOI/actions/workflows/main.yml/badge.svg)](https://github.com/Oldes/Rebol-QOI/actions/workflows/main.yml)
[![Gitter](https://badges.gitter.im/rebol3/community.svg)](https://app.gitter.im/#/room/#Rebol3:gitter.im)
[![Zulip](https://img.shields.io/badge/zulip-join_chat-brightgreen.svg)](https://rebol.zulipchat.com/)

# Rebol/QOI extension

The [Quite OK Image](https://qoiformat.org) codec as a loadable Rebol
extension, instead of an `INCLUDE_QOI_CODEC` build option of the interpreter.

```rebol
import 'qoi

save %photo.qoi img            ;; the suffix is registered
img: load %photo.qoi

bin: encode 'qoi img
img: decode 'qoi bin
encoding? bin                  ;; == qoi
```

Importing the module registers the codec in `system/codecs/qoi` and appends
`%.qoi` to `system/catalog/file-types`. Nothing is exported into the user
context - `DECODE`, `ENCODE`, `ENCODING?` and `LOAD`/`SAVE` are the interface.

## How it plugs in

`system/codecs/qoi/entry` holds a `codec` handle pointing at the extension's
dispatcher, which has the signature `DO-CODEC` expects. From `sys-codec.reb`'s
point of view this codec is indistinguishable from an internal one:

```rebol
decode 'qoi bin  ->  do-codec system/codecs/qoi/entry 'decode bin
```

The codec **object** is built in the module's mezzanine, by `register-codec`,
rather than on the C side. The boot loop in `base-defs.reb` which wraps a raw
handle into an object runs once, at boot - an extension registering later
would leave a bare handle in `system/codecs` and `DECODE` would not recognise
it.

## Requirements

Needs a host with `RL_Alloc`/`RL_Free` in the `RL_API` table (see
`core-patch/rl-alloc.patch`) and `reb-codec.h` in the amalgamated
`rebol-extension.h`. `RX_Init` refuses to load on an older host: the two
functions sit at the tail of the table, so an older host's table is shorter
and calling them would read past its end.

## Building

```
siskin Rebol-QOI.nest
```

`qoi.h` comes from the `qoi` submodule and is compiled in with
`QOI_IMPLEMENTATION`; it is not modified.

## Known limits

* **Unloading is not safe.** `system/codecs/qoi/entry` holds a raw pointer
  into this library. Unloading the extension leaves `DECODE` and `ENCODING?`
  calling into freed code. Nothing unregisters the codec on `RX_Quit` yet -
  the same gap `RL_Register_Compress_Method` has.
* **One copy more than necessary.** A decoded buffer is copied out of the one
  `qoi.h` allocated, because its `QOI_MALLOC` and `QOI_FREE` are guarded by a
  single `#ifndef` and `RL_Free` needs a size which `QOI_FREE` is not given.
  Overriding both would remove the copy at the cost of patching the vendored
  header.
* **Replaces an internal codec.** On a host built with `INCLUDE_QOI_CODEC`,
  importing this module replaces `system/codecs/qoi`.

## Testing

```
r3 ci-test.r3            ;; full run
r3 ci-test.r3 --quick    ;; skips the recycle loop
```

The header and the byte order of the first stored pixel are checked against
the QOI specification rather than against our own decoder - a swapped channel
order survives a round-trip unnoticed and only shows up when the file is
opened by something else.

Run the recycle loop against a DEBUG build at least once: the accounting
assertion in `Dispose_Core` is what catches an allocator mismatch between the
codec's output and the `Free_Mem` which releases it.
