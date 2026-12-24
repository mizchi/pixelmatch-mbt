///|
// The same opaque 1080p inputs as the cross-language benchmark. Build and
// convert both arrays outside the timed section.
fn bench_count(b : @bench.T, dense~ : Bool, packed~ : Bool) -> Unit {
  let width = 1920
  let height = 1080
  let left : FixedArray[Byte] = FixedArray::make(width * height * 4, 255)
  let right = left.copy()
  for i in 0..<(width * height) {
    let rgb = (i * 91337 + 7919) & 0xffffff
    let change = dense || i % 997 == 0
    for c in 0..<3 {
      let channel = (rgb >> (8 * c)) & 255
      left[i * 4 + c] = channel.to_byte()
      right[i * 4 + c] = (if change { 255 - channel } else { channel }).to_byte()
    }
  }
  let opts = @pixelmatch.Options::default()
  if packed {
    b.bench(() => {
      b.keep(
        @pixelmatch.pixelmatch_rgba(left, right, None, opts, width~, height~),
      )
    })
  } else {
    let a : @pixelmatch.Image = {
      width,
      height,
      data: left.map(x => x.to_int()),
    }
    let r : @pixelmatch.Image = {
      width,
      height,
      data: right.map(x => x.to_int()),
    }
    b.bench(() => b.keep(@pixelmatch.pixelmatch(a, r, None, opts)))
  }
}

///|
test "bench: Image 1080p sparse changes" (b : @bench.T) {
  bench_count(b, dense=false, packed=false)
}

///|
test "bench: RGBA8 1080p sparse changes" (b : @bench.T) {
  bench_count(b, dense=false, packed=true)
}

///|
test "bench: Image 1080p dense changes with AA detection" (b : @bench.T) {
  bench_count(b, dense=true, packed=false)
}

///|
test "bench: RGBA8 1080p dense changes with AA detection" (b : @bench.T) {
  bench_count(b, dense=true, packed=true)
}
