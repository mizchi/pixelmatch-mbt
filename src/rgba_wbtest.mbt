///|
// Scalar reference for the traversal. Always run the per-pixel AA test,
// including at row, tile and image boundaries.
fn reference_diff(a : Image, b : Image, out : Image, opts : Options) -> Int32 {
  let limit = 35215.0 * opts.threshold * opts.threshold
  let mut count = 0
  for y in 0..<a.height {
    for x in 0..<a.width {
      let p = (y * a.width + x) * 4
      let l = a.get_pixel(x, y)
      let r = b.get_pixel(x, y)
      let d = color_delta(l.r, l.g, l.b, l.a, r.r, r.g, r.b, r.a, false, pos=p)
      if d.abs() <= limit {
        if !opts.diff_mask {
          let g = blend_gray(a.data, p, opts.alpha)
          out.set_pixel(x, y, Color::rgb(g, g, g))
        }
      } else if !opts.include_aa &&
        (
          is_antialiased(a.data, b.data, a.width, a.height, x, y) ||
          is_antialiased(b.data, a.data, a.width, a.height, x, y)
        ) {
        if !opts.diff_mask {
          out.set_pixel(x, y, opts.aa_color)
        }
      } else {
        count += 1
        let color = if d < 0.0 {
          opts.diff_color_alt.unwrap_or(opts.diff_color)
        } else {
          opts.diff_color
        }
        out.set_pixel(x, y, color)
      }
    }
  }
  count
}

///|
test "span and AA skips agree with scalar traversal across tile boundaries" {
  let default = Options::default()
  let mask = {
    ..default,
    threshold: 0.0,
    diff_mask: true,
    diff_color_alt: Some(Color::rgba(1, 2, 3, 4)),
  }
  for width in [1, 7, 8, 63, 64, 65, 127, 129] {
    let height = 19
    let a = Image::new(width, height)
    let b = Image::new(width, height)
    for y in 0..<height {
      for x in 0..<width {
        let v = (x * 37 + y * 71) % 256
        let alpha = if y < 10 { 255 } else { (x * 17 + y) % 256 }
        let color = Color::rgba(v, 255 - v, v, alpha)
        a.set_pixel(x, y, color)
        b.set_pixel(
          x,
          y,
          if y == 0 || (x < 64 && y == 9) {
            color
          } else {
            Color::rgba(255 - v, v, 255 - v, alpha)
          },
        )
      }
    }
    // At (63,7) the brightest neighbour and its siblings are across both seams.
    if width >= 67 {
      for img in [a, b] {
        for x in 64..<67 {
          for y in 8..<11 {
            img.set_pixel(x, y, Color::rgb(255, 255, 255))
          }
        }
        img.set_pixel(62, 7, Color::rgb(0, 0, 0))
      }
      a.set_pixel(63, 7, Color::rgb(128, 128, 128))
      b.set_pixel(63, 7, Color::rgb(0, 0, 0))
    }
    let left = a.data.map(x => x.to_byte())
    let right = b.data.map(x => x.to_byte())
    for
      opts in [default, mask, { ..default, include_aa: true, threshold: 0.23, }] {
      let expected = Image::new(width, height)
      expected.data.fill(37)
      let actual = Image::new(width, height)
      actual.data.fill(37)
      let packed = FixedArray::make(left.length(), (37).to_byte())
      let n = reference_diff(a, b, expected, opts)
      if width >= 67 && !opts.include_aa && !opts.diff_mask {
        assert_eq(expected.get_pixel(63, 7), opts.aa_color)
      }
      assert_eq(pixelmatch(a, b, None, opts), n)
      assert_eq(pixelmatch(a, b, Some(actual), opts), n)
      assert_eq(actual.data, expected.data)
      assert_eq(pixelmatch_rgba(left, right, None, opts, width~, height~), n)
      assert_eq(
        pixelmatch_rgba(left, right, Some(packed), opts, width~, height~),
        n,
      )
      assert_eq(packed, expected.data.map(x => x.to_byte()))
    }
    // Existing callers may overwrite an input. A cached AA decision would
    // observe stale neighbours after an earlier row has been painted.
    let in_place = { ..a, data: a.data.copy(), }
    let n = reference_diff(a, b, a, default)
    assert_eq(pixelmatch(in_place, b, Some(in_place), default), n)
    assert_eq(in_place.data, a.data)
    assert_eq(
      pixelmatch_rgba(left, right, Some(left), default, width~, height~),
      n,
    )
    assert_eq(left, a.data.map(x => x.to_byte()))
  }
}
