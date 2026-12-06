// Copyright 2026 Hongbo Zhang
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

///|
test "YCbCr gray matches Gray in 16-bit RGBA64" {
  for y = 0; y < 256; y = y + 1 {
    let yb = y.to_byte()
    let yc : @color.YCbCr = { y: yb, cb: b'\x80', cr: b'\x80', }
    let gc : @color.Gray = { y: yb, }
    @test.assert_eq(yc.to_rgba64(), gc.to_rgba64())
  }
}

///|
test "YCbCrToRGB exact Go 1.26.5 parity" {
  // Known example from Go's image/color/ycbcr.go (with Go's 0x10101 rounding):
  // YCbCr{0x7f, 0x7f, 0x7f}.RGBA() == (0x7e18, 0x808e, 0x7db9, 0xffff)
  let c : @color.YCbCr = { y: b'\x7F', cb: b'\x7F', cr: b'\x7F', }
  @test.assert_eq(c.to_rgba64(), { r: 0x7E18, g: 0x808E, b: 0x7DB9, a: 0xFFFF, })
  // RGB -> YCbCr -> RGB roundtrip stays within max delta <= 2 across sampled grid
  for r = 0; r < 256; r = r + 17 {
    for g = 0; g < 256; g = g + 17 {
      for b = 0; b < 256; b = b + 17 {
        let (y, cb, cr) = @color.rgb_to_ycbcr(
          r.to_byte(),
          g.to_byte(),
          b.to_byte(),
        )
        let (r2, g2, b2) = @color.ycbcr_to_rgb(y, cb, cr)
        let dr = (r2.to_int() - r).abs()
        let dg = (g2.to_int() - g).abs()
        let db = (b2.to_int() - b).abs()
        assert_true(dr <= 2 && dg <= 2 && db <= 2)
      }
    }
  }
}

///|
test "CMYK roundtrip and black edge case" {
  @test.assert_eq(
    @color.rgb_to_cmyk(b'\x00', b'\x00', b'\x00'),
    (b'\x00', b'\x00', b'\x00', b'\xFF'),
  )
  @test.assert_eq(
    @color.cmyk_to_rgb(b'\x00', b'\x00', b'\x00', b'\xFF'),
    (b'\x00', b'\x00', b'\x00'),
  )
  for r = 0; r < 256; r = r + 17 {
    for g = 0; g < 256; g = g + 17 {
      for b = 0; b < 256; b = b + 17 {
        let (c, m, y, k) = @color.rgb_to_cmyk(
          r.to_byte(),
          g.to_byte(),
          b.to_byte(),
        )
        let (r2, g2, b2) = @color.cmyk_to_rgb(c, m, y, k)
        assert_true((r2.to_int() - r).abs() <= 1)
        assert_true((g2.to_int() - g).abs() <= 1)
        assert_true((b2.to_int() - b).abs() <= 1)
      }
    }
  }
}

///|
test "NRGBA and RGBA64 premultiplication conversions" {
  let n : @color.NRGBA = { r: b'\xFF', g: b'\x80', b: b'\x00', a: b'\x80', }
  let r64 = n.to_rgba64()
  inspect(r64.r, content="32896")
  inspect(r64.g, content="16512")
  inspect(r64.b, content="0")
  inspect(r64.a, content="32896")
  let back = r64.to_nrgba()
  @test.assert_eq(back, { r: b'\xFF', g: b'\x80', b: b'\x00', a: b'\x80', })
  // Zero alpha unpremultiplication returns zero without division by zero
  let zero_a : @color.RGBA64 = { r: 0, g: 0, b: 0, a: 0, }
  @test.assert_eq(zero_a.to_nrgba(), {
    r: b'\x00',
    g: b'\x00',
    b: b'\x00',
    a: b'\x00',
  })
}

///|
test "Palette nearest-color index" {
  let pal = @color.Palette::from_rgba([
    @color.black,
    @color.white,
    { r: b'\xFF', g: b'\x00', b: b'\x00', a: b'\xFF', },
    @color.transparent,
  ])
  inspect(pal.length(), content="4")
  inspect(
    pal.index(RGBA({ r: b'\xF0', g: b'\x10', b: b'\x10', a: b'\xFF', })),
    content="2",
  )
  inspect(
    pal.index(RGBA({ r: b'\x00', g: b'\x00', b: b'\x00', a: b'\x00', })),
    content="3",
  )
  inspect(
    pal.index(RGBA({ r: b'\xFE', g: b'\xFE', b: b'\xFE', a: b'\xFF', })),
    content="1",
  )
}
