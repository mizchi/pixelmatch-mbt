///|
/// Fastest available simple comparison for this target.
/// On JS/WASM: uses row-level prefilter (memcmp-style skip).
/// On native: replaced by C FFI implementation (lib_native.mbt).
pub fn pixelmatch_fast(img1 : Image, img2 : Image, threshold : Double) -> Int32 {
  pixelmatch_simple_prefilter(img1, img2, threshold)
}

///|
impl Channel for Int32 with fn same_span(a, b, start, len) {
  row_i32_equal(a, start, b, start, len)
}

///|
impl Channel for Byte with fn same_span(a, b, start, len) {
  for i in start..<(start + len) {
    if a[i] != b[i] {
      return false
    }
  }
  true
}
