# Native RGBA8 comparison

Both `pixelmatch` and `pixelmatch_rgba` skip work on matching regions. The packed
API also reads four bytes per pixel, down from sixteen for `Image`. For a caller
that already has an `Image`, the middle column shows the gain without conversion.

These are median times in milliseconds for 1920 × 1080 synthetic inputs on an
Apple M5. The baseline is `pixelmatch` at `aab5b0a`. Each implementation ran 15
timed batches after warmup, then another 15 with the execution order reversed.
Input construction and conversion are outside the timed loop. Rendering includes
allocating the output. All three implementations produced the same counts and
identical RGBA output for every input.

## Counting differences

| Input | Before | Image | RGBA8 |
|---|---:|---:|---:|
| Identical | 3.439 | 0.750 | 0.178 |
| Every 997th pixel changed | 3.679 | 1.374 | 0.680 |
| Inverted, AA detection off | 8.247 | 8.355 | 8.370 |
| Stripe edges | 6.376 | 6.731 | 6.644 |
| Inverted, AA detection on | 109.352 | 18.648 | 18.474 |
| Inverted, varying alpha | 198.286 | 23.865 | 23.318 |

## Rendering a diff

| Input | Before | Image | RGBA8 |
|---|---:|---:|---:|
| Every 997th pixel changed | 16.811 | 6.717 | 5.551 |
| Inverted, AA detection off | 11.716 | 12.749 | 12.859 |
| Stripe edges | 19.268 | 11.575 | 11.154 |
| Inverted, AA detection on | 112.715 | 23.932 | 22.982 |
| Inverted, varying alpha | 205.437 | 31.063 | 28.713 |

The inverted inputs have no identical adjacent pixels, so the tile check can
rule out nearly all anti-aliasing work. Screenshots with solid fills and text
may behave differently. Counting stripe edges was 4% slower with RGBA8, and
rendering a fully changed image with AA detection off was 10% slower.

`just bench-rgba` runs the sparse and inverted count cases with AA detection on
using MoonBit's native benchmark runner. The tables use the separate comparison
harness in `blood-playground/bench/ports.mbt` with native release builds.
That harness also checks both layouts against Blood before timing.
