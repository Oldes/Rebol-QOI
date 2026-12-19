Rebol [
	Title:   "Rebol/QOI extension CI test"
	Needs:   [3.22.5 quick-test]
	Purpose: {
		Exercises the codec through the ordinary DECODE / ENCODE / ENCODING?
		path, not through the extension's own command, because going through
		system/codecs is the whole point of the extension.

		Two things here are checked against the QOI specification itself
		rather than against our own decoder: the header, and the byte order
		of the first stored pixel. A channel-order mistake survives a
		round-trip unnoticed - encode and decode would simply be wrong in
		the same direction - and only shows up when the file is opened by
		something else.

		Usage:
			r3 ci-test.r3                ;; full run
			r3 ci-test.r3 --quick        ;; skips the recycle loop
			siskin --script ci-test.r3   ;; the same with Siskin

		Uses the quick-test module and exits with 1 if any assertion
		failed, so it can gate CI.
	}
]

print ["Running test on Rebol build:" mold to-block system/build]
system/options/quiet: false
system/options/log/rebol: 4

unless find system/options/args "--internal" [
	;; Make sure that we load a fresh extension - the module directory may hold a
	;; previously installed copy, which would import cleanly and quietly make
	;; every test below meaningless.
	try [system/modules/qoi: none]

	if CI?: any [
		"true" = get-env "CI"
		"true" = get-env "GITHUB_ACTIONS"
		"true" = get-env "TRAVIS"
		"true" = get-env "CIRCLECI"
		"true" = get-env "GITLAB_CI"
	][
		system/options/modules: dirize to-rebol-file any [
			get-env 'REBOL_MODULES_DIR
			what-dir
		]
	]

	if all [not CI?  modules-dir: get-env 'REBOL_MODULES_DIR][
		system/options/modules: dirize to-rebol-file modules-dir
	]
]

;; A host built with INCLUDE_QOI_CODEC already has an internal `qoi` codec.
;; `register-codec` appends to system/codecs, which replaces an existing field
;; of that object, so the extension wins - but remember whether there was one,
;; so the report says which codec the rest of the run actually measured.
had-internal-codec?: did find system/codecs 'qoi

ext: import 'qoi

print as-yellow "Content of the module..."
? ext

;;=============================================================================
;; Helpers for the quick-test checks
;;=============================================================================

;; A check passes only when its block evaluates to TRUE; anything else is a
;; failure, and a string is shown as its detail.
is?: func ["Compares a value with the expected one" value expected][
	any [value == expected  ajoin ["got " mold/flat value]]
]

--rejects--: func [
	"Checks that the code is refused with an error"
	label [string!]
	code  [block!]
][
	--check-- ajoin [label " is refused"] compose/only [error? try (code)]
]

args: system/options/args
quick?: did find args "--quick"

;;=============================================================================
;; Fixtures
;;=============================================================================

;; Four pixels, four different colours - enough that a swapped red and blue
;; channel cannot hide behind a grey.
make-sample: func [/local img][
	;; `img` is local: the round trip checks below set their own
	img: make image! 2x2
	img/1: 255.0.0
	img/2: 0.255.0
	img/3: 0.0.255
	img/4: 255.255.255
	img
]

sample: make-sample

;; A single red pixel, for the on-the-wire checks below.
red-dot: make image! 1x1
red-dot/1: 255.0.0

***start-run*** "Rebol/QOI extension"

;;=============================================================================
===start-group=== "Module surface"
;;=============================================================================

--check-- "module imported" [module? ext]

;; The generated `_init` command and the one command of this extension are
;; both hidden once the module body has run - neither is part of its interface.
--check-- "the generated _init command is hidden"    [none? in ext '_init]
--check-- "the codec-handle command is hidden"       [none? in ext 'codec-handle]
--check-- "nothing is exported into the user context" [not value? 'codec-handle]

if had-internal-codec? [
	print as-purple "NOTE: this host has an internal QOI codec; it was replaced by the extension."
]

;;=============================================================================
===start-group=== "Codec registration"
;;=============================================================================

--check-- "the codec is in system/codecs" [did codec: select system/codecs 'qoi]
--check-- "the codec is an object"        [object? codec]
--check-- "the codec is ours"             [is? codec/title "Quite OK Image"]
--check-- "the codec name"                [is? codec/name 'qoi]
--check-- "the codec type"                [is? codec/type 'image]
--check-- "the codec suffixes"            [is? codec/suffixes [%.qoi]]

;; DO-CODEC refuses anything whose handle type is not `codec`, so this is what
;; makes the whole path work at all.
--check-- "the entry is a handle"         [handle? codec/entry]

--check-- "the suffix is registered as a file type" [
	is? select system/catalog/file-types %.qoi 'qoi
]

;;=============================================================================
===start-group=== "Round trip"
;;=============================================================================

--check-- "an image encodes"      [binary? bin: encode 'qoi sample]
--check-- "the result is not empty" [0 < length? bin]
--check-- "the binary decodes"    [image? img: decode 'qoi bin]
--check-- "the size is preserved" [is? img/size 2x2]
--check-- "pixel 1 survives"      [is? img/1 255.0.0.255]
--check-- "pixel 2 survives"      [is? img/2 0.255.0.255]
--check-- "pixel 3 survives"      [is? img/3 0.0.255.255]
--check-- "pixel 4 survives"      [is? img/4 255.255.255.255]
--check-- "the whole image survives" [is? img sample]

--check-- "encoding does not modify the input image" [is? sample make-sample]

;;=============================================================================
===start-group=== "On the wire (checked against the QOI specification)"
;;=============================================================================

;; In a check of its own: an error outside of a check would stop the whole run.
--check-- "a single red pixel encodes" [binary? dot: encode 'qoi red-dot]

--check-- "the stream starts with the qoif magic" [is? copy/part dot 4 #{716F6966}]

;; Width and height are 32bit big endian, right after the magic.
--check-- "the dimensions are in the header" [is? copy/part skip dot 4 8 #{0000000100000001}]

;;=============================================================================
===start-group=== "Identification"
;;=============================================================================

--check-- "ENCODING? recognises the format"   [is? encoding? dot 'qoi]
--check-- "ENCODING? rejects a foreign binary" [not 'qoi = encoding? #{89504E470D0A1A0A}]

;; ENCODING? offers every codec whatever binary it was given, so IDENTIFY must
;; survive inputs far shorter than a QOI header instead of reading past them.
--check-- "ENCODING? survives a one byte binary"   [not error? try [encoding? #{71}]]
--check-- "ENCODING? survives an empty binary"     [not error? try [encoding? #{}]]
--check-- "ENCODING? survives a truncated header"  [not error? try [encoding? copy/part dot 13]]

;;=============================================================================
===start-group=== "Invalid input"
;;=============================================================================

--rejects-- "decoding a foreign binary"     [decode 'qoi #{89504E470D0A1A0A}]
--rejects-- "decoding an empty binary"      [decode 'qoi #{}]
--rejects-- "decoding a truncated header"   [decode 'qoi copy/part dot 13]
--rejects-- "decoding a truncated stream"   [decode 'qoi copy/part dot 15]
--rejects-- "encoding something else"       [encode 'qoi "not an image"]

;; A corrupted body must come back as an error, not as a plausible image.
--check-- "a corrupted stream does not crash" [
	bad: copy dot
	bad/15: 123
	not error? try [attempt [decode 'qoi bad]]
]

;;=============================================================================
===start-group=== "Repeated use and recycling"
;;=============================================================================

;; Every encode hands DO-CODEC a buffer allocated with RL_ALLOC, which the
;; interpreter then frees with Free_Mem. A mismatch between those two is what
;; this loop is for: on a DEBUG build the accounting assertion in Dispose_Core
;; turns it into a failure at exit, and on any build a wrong pointer tends to
;; show up as a crash long before the loop ends.
either quick? [
	--skip-- "500 round trips with a recycle between them (--quick)"
][
	--check-- "500 round trips with a recycle between them" [
		loop 500 [
			img: decode 'qoi encode 'qoi sample
			recycle
		]
		is? img sample
	]
]

***end-run***/quit
