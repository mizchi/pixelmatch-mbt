///|
/// Compare packed row-major RGBA8 without widening or copying the images.
/// Each buffer must contain exactly width * height * 4 bytes. The output
/// follows pixelmatch: in mask mode, unmarked pixels retain their old bytes.
pub fn pixelmatch_rgba(
  left : FixedArray[Byte],
  right : FixedArray[Byte],
  output : FixedArray[Byte]?,
  options : Options,
  width~ : Int32,
  height~ : Int32,
) -> Int32 {
  let size = rgba_size(width, height)
  if left.length() != size || right.length() != size {
    abort("Input length must match RGBA dimensions")
  }
  if output is Some(out) && out.length() != size {
    abort("Output length must match RGBA dimensions")
  }
  compare_rgba(left, right, output, width, height, options)
}

///|
fn rgba_size(width : Int32, height : Int32) -> Int32 {
  if width < 0 ||
    height < 0 ||
    width.to_int64() * height.to_int64() > 536870911L {
    abort("Invalid RGBA dimensions")
  }
  width * height * 4
}

///|
/// Keep the original Image.data API. Specialize one pixel loop for both layouts.
priv trait Channel: Eq {
  fn channel_int(Self) -> Int32
  fn from_channel(Int32) -> Self
  fn same_span(FixedArray[Self], FixedArray[Self], Int32, Int32) -> Bool
}

///|
impl Channel for Int32 with fn channel_int(self) {
  self
}

///|
impl Channel for Int32 with fn from_channel(x) {
  x
}

///|
impl Channel for Byte with fn channel_int(self) {
  self.to_int()
}

///|
impl Channel for Byte with fn from_channel(x) {
  x.to_byte()
}

///|
fn[T : Channel] paint(out : FixedArray[T], p : Int32, color : Color) -> Unit {
  out[p] = T::from_channel(color.r)
  out[p + 1] = T::from_channel(color.g)
  out[p + 2] = T::from_channel(color.b)
  out[p + 3] = T::from_channel(color.a)
}

///|
#inline
fn[T : Channel] paint_gray(
  out : FixedArray[T],
  a : FixedArray[T],
  p : Int32,
  alpha : Double,
) -> Unit {
  let v = T::from_channel(blend_gray(a, p, alpha))
  out[p] = v
  out[p + 1] = v
  out[p + 2] = v
  out[p + 3] = T::from_channel(255)
}

///|
const TILE_WIDTH : Int32 = 64

///|
const TILE_HEIGHT : Int32 = 8

///|
// AA requires an extremum next to the pixel and matching neighbours of
// that extremum in BOTH images. A tile with no equal pair in its two-pixel
// halo cannot contain an AA pixel. Check all four undirected edge directions.
fn[T : Eq] has_equal_pair(
  data : FixedArray[T],
  width : Int32,
  height : Int32,
  x : Int32,
  y : Int32,
) -> Bool {
  let left = (x - 2).max(0)
  let right = (x + TILE_WIDTH + 2).min(width)
  let top = (y - 2).max(0)
  let bottom = (y + TILE_HEIGHT + 2).min(height)
  let stride = width * 4
  for row in top..<bottom {
    let start = row * stride + left * 4
    let last = row * stride + (right - 1) * 4
    if row > top && same_pixel(data, start, data, start - stride) {
      return true
    }
    for p = start + 4; p <= last; p = p + 4 {
      if same_pixel(data, p, data, p - 4) {
        return true
      }
      if row > top &&
        (
          same_pixel(data, p, data, p - stride) ||
          same_pixel(data, p, data, p - stride - 4) ||
          same_pixel(data, p - 4, data, p - stride)
        ) {
        return true
      }
    }
  }
  false
}

///|
#inline
fn[T : Eq] same_pixel(
  a : FixedArray[T],
  p : Int32,
  b : FixedArray[T],
  q : Int32,
) -> Bool {
  a[p] == b[q] &&
  a[p + 1] == b[q + 1] &&
  a[p + 2] == b[q + 2] &&
  a[p + 3] == b[q + 3]
}

///|
#inline
fn[T : Channel] rgba_delta(
  a : FixedArray[T],
  b : FixedArray[T],
  p : Int32,
) -> Double {
  color_delta(
    a[p].channel_int(),
    a[p + 1].channel_int(),
    a[p + 2].channel_int(),
    a[p + 3].channel_int(),
    b[p].channel_int(),
    b[p + 1].channel_int(),
    b[p + 2].channel_int(),
    b[p + 3].channel_int(),
    false,
    pos=p,
  )
}

///|
fn[T : Channel] compare_rgba(
  a : FixedArray[T],
  b : FixedArray[T],
  output : FixedArray[T]?,
  width : Int32,
  height : Int32,
  opts : Options,
) -> Int32 {
  if width == 0 || height == 0 {
    return 0
  }
  let limit = 35215.0 * opts.threshold * opts.threshold
  let skip_equal_rows = output is None || opts.diff_mask
  let in_place = output is Some(dst) &&
    (physical_equal(dst, a) || physical_equal(dst, b))
  // One slot per 64-pixel column. +stripe means possible AA, -stripe rules it out.
  // Never reuse a decision when writing to either of the inputs.
  let cache = !opts.include_aa && !in_place && width >= 8
  let tiles = FixedArray::make(
    if cache {
      (width + TILE_WIDTH - 1) / TILE_WIDTH
    } else {
      0
    },
    0,
  )
  let mut changed = 0
  for y in 0..<height {
    let row = y * width * 4
    if skip_equal_rows && T::same_span(a, b, row, width * 4) {
      continue
    }
    for start = 0; start < width; start = start + TILE_WIDTH {
      let end = (start + TILE_WIDTH).min(width)
      if width > TILE_WIDTH &&
        T::same_span(a, b, row + start * 4, (end - start) * 4) {
        if output is Some(out) && !opts.diff_mask {
          for p = row + start * 4; p < row + end * 4; p = p + 4 {
            paint_gray(out, a, p, opts.alpha)
          }
        }
        continue
      }
      let stripe = y / TILE_HEIGHT + 1
      let slot = start / TILE_WIDTH
      let status = if cache { tiles[slot] } else { 0 }
      let mut check_aa = !opts.include_aa && status != -stripe
      // Count-only spans with no AA work need neither drawing nor neighbourhoods.
      if !check_aa && output is None {
        for p = row + start * 4; p < row + end * 4; p = p + 4 {
          if rgba_delta(a, b, p).abs() > limit {
            changed += 1
          }
        }
        continue
      }
      let mut unknown = cache && status != stripe && status != -stripe
      let mut seen = false
      for x in start..<end {
        let p = row + x * 4
        if same_pixel(a, p, b, p) {
          if output is Some(out) && !opts.diff_mask {
            paint_gray(out, a, p, opts.alpha)
          }
          continue
        }
        let d = rgba_delta(a, b, p)
        if d.abs() > limit {
          // Avoid a tile scan for isolated changes.
          if unknown {
            if seen {
              let top = y / TILE_HEIGHT * TILE_HEIGHT
              check_aa = has_equal_pair(a, width, height, start, top) &&
                has_equal_pair(b, width, height, start, top)
              tiles[slot] = if check_aa { stripe } else { -stripe }
              unknown = false
            } else {
              seen = true
            }
          }
          if check_aa &&
            (
              is_antialiased(a, b, width, height, x, y) ||
              is_antialiased(b, a, width, height, x, y)
            ) {
            if output is Some(out) && !opts.diff_mask {
              paint(out, p, opts.aa_color)
            }
          } else {
            changed += 1
            if output is Some(out) {
              let color = if d < 0.0 {
                opts.diff_color_alt.unwrap_or(opts.diff_color)
              } else {
                opts.diff_color
              }
              paint(out, p, color)
            }
          }
        } else if output is Some(out) && !opts.diff_mask {
          paint_gray(out, a, p, opts.alpha)
        }
      }
    }
  }
  changed
}
