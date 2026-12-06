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
test "draw_uniform Over and Src Porter-Duff compositing" {
  let dst = @images.RGBA::new(@images.rect(0, 0, 4, 4))
  @draw.draw_uniform(
    dst,
    dst.rect,
    { r: b'\x00', g: b'\x00', b: b'\xFF', a: b'\xFF', },
    op=Src,
  )
  // Semi-transparent red (premultiplied: r=0x80, a=0x80) over opaque blue
  @draw.draw_uniform(
    dst,
    @images.rect(1, 1, 3, 3),
    { r: b'\x80', g: b'\x00', b: b'\x00', a: b'\x80', },
    op=Over,
  )
  @test.assert_eq(dst.at(0, 0), {
    r: b'\x00',
    g: b'\x00',
    b: b'\xFF',
    a: b'\xFF',
  })
  // Expected: r = 0x80, g = 0, b = (0xFF * (0xFFFF - 0x8080) * 0x101 / 0xFFFF) >> 8 = 0x7F, a = 0xFF
  @test.assert_eq(dst.at(1, 1), {
    r: b'\x80',
    g: b'\x00',
    b: b'\x7F',
    a: b'\xFF',
  })
}

///|
test "draw self-overlapping copy handles backward direction" {
  let img = @images.RGBA::new(@images.rect(0, 0, 4, 1))
  img.set(0, 0, { r: b'\x01', g: b'\x00', b: b'\x00', a: b'\xFF', })
  img.set(1, 0, { r: b'\x02', g: b'\x00', b: b'\x00', a: b'\xFF', })
  img.set(2, 0, { r: b'\x03', g: b'\x00', b: b'\x00', a: b'\xFF', })
  img.set(3, 0, { r: b'\x04', g: b'\x00', b: b'\x00', a: b'\xFF', })
  // Shift right by 1 pixel in place
  @draw.draw(img, @images.rect(1, 0, 4, 1), RGBA(img), @images.pt(0, 0), op=Src)
  inspect(img.at(0, 0).r.to_int(), content="1")
  inspect(img.at(1, 0).r.to_int(), content="1")
  inspect(img.at(2, 0).r.to_int(), content="2")
  inspect(img.at(3, 0).r.to_int(), content="3")
}

///|
test "draw_paletted with Floyd-Steinberg dithering" {
  let src = @images.RGBA::new(@images.rect(0, 0, 16, 16))
  for y = 0; y < 16; y = y + 1 {
    for x = 0; x < 16; x = x + 1 {
      let v = ((x * 16 + y) & 0xFF).to_byte()
      src.set(x, y, { r: v, g: v, b: v, a: b'\xFF', })
    }
  }
  let pal = @palette.plan9()
  let dst = @images.Paletted::new(src.rect, pal)
  @draw.draw_paletted(dst, dst.rect, RGBA(src), @images.pt(0, 0), dither=true)
  // Average luma of dithered output should stay very close to source average luma
  let mut src_sum = 0
  let mut dst_sum = 0
  for y = 0; y < 16; y = y + 1 {
    for x = 0; x < 16; x = x + 1 {
      src_sum += src.at(x, y).r.to_int()
      dst_sum += dst.at(x, y).to_rgba().r.to_int()
    }
  }
  assert_true((src_sum - dst_sum).abs() < 256 * 4)
}

///|
test "draw_mask handles aliased dst and mask" {
  let dst = @images.RGBA::new(@images.rect(0, 0, 4, 4))
  dst.set(0, 0, { r: b'\x00', g: b'\x00', b: b'\x00', a: b'\xFF', })
  dst.set(1, 0, { r: b'\x00', g: b'\x00', b: b'\x00', a: b'\x00', })
  let fill = @images.RGBA::new(@images.rect(0, 0, 4, 4))
  @draw.draw_uniform(
    fill,
    fill.rect,
    { r: b'\xFF', g: b'\x00', b: b'\x00', a: b'\xFF', },
    op=Src,
  )
  // Shift mask right by 1 while aliasing dst as mask: (1,0) reads original (0,0) alpha=0xFF,
  // while (2,0) reads original (1,0) alpha=0x00 (must not see updated (1,0)).
  @draw.draw_mask(
    dst,
    @images.rect(1, 0, 3, 1),
    RGBA(fill),
    @images.pt(0, 0),
    RGBA(dst),
    @images.pt(0, 0),
    op=Src,
  )
  @test.assert_eq(dst.at(1, 0), {
    r: b'\xFF',
    g: b'\x00',
    b: b'\x00',
    a: b'\xFF',
  })
  @test.assert_eq(dst.at(2, 0), {
    r: b'\x00',
    g: b'\x00',
    b: b'\x00',
    a: b'\x00',
  })
}
