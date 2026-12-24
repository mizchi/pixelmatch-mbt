///|
test "RGBA8 matches Image including transparent pixels, alternative color and mask" {
  let a : FixedArray[Byte] = [
    255, 0, 0, 0, 255, 255, 255, 255, 0, 0, 0, 255, 64, 80, 12, 120,
  ]
  let b : FixedArray[Byte] = [
    0, 255, 0, 0, 0, 0, 0, 255, 255, 255, 255, 255, 64, 80, 12, 120,
  ]
  let output : FixedArray[Byte] = FixedArray::make(16, 37)
  let opts = @pixelmatch.Options::default()
  let alt = @pixelmatch.Color::rgba(11, 22, 33, 44)
  let mask = { ..opts, diff_mask: true, diff_color_alt: Some(alt), }
  assert_eq(@pixelmatch.pixelmatch_rgba(a, b, None, mask, width=4, height=1), 2)
  assert_eq(
    @pixelmatch.pixelmatch_rgba(a, b, Some(output), mask, width=4, height=1),
    2,
  )
  assert_eq(output, [
    37, 37, 37, 37, 11, 22, 33, 44, 255, 0, 0, 255, 37, 37, 37, 37,
  ])
  assert_eq(
    @pixelmatch.pixelmatch_rgba([], [], None, opts, width=0, height=5),
    0,
  )
}

///|
test "panic RGBA8 rejects truncated inputs" {
  ignore(
    @pixelmatch.pixelmatch_rgba(
      [0, 0, 0],
      [0, 0, 0, 0],
      None,
      @pixelmatch.Options::default(),
      width=1,
      height=1,
    ),
  )
}

///|
test "panic RGBA8 rejects incorrect output size" {
  ignore(
    @pixelmatch.pixelmatch_rgba(
      [0, 0, 0, 0],
      [0, 0, 0, 0],
      Some([]),
      @pixelmatch.Options::default(),
      width=1,
      height=1,
    ),
  )
}

///|
test "panic RGBA8 rejects overflowing dimensions before multiplying by four" {
  ignore(
    @pixelmatch.pixelmatch_rgba(
      [],
      [],
      None,
      @pixelmatch.Options::default(),
      width=1073741824,
      height=1073741824,
    ),
  )
}

///|
test "panic pixelmatch rejects a manually constructed short input before row comparison" {
  let a : @pixelmatch.Image = { width: 64, height: 1, data: [], }
  ignore(@pixelmatch.pixelmatch(a, a, None, @pixelmatch.Options::default()))
}
