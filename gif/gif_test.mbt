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
test "GIF single-frame paletted and RGBA roundtrip" {
  let pal = @color.Palette::from_rgba([
    @color.transparent,
    @color.black,
    { r: b'\xFF', g: b'\x00', b: b'\x00', a: b'\xFF', },
    { r: b'\x00', g: b'\xFF', b: b'\x00', a: b'\xFF', },
  ])
  let img = @images.Paletted::new(@images.rect(0, 0, 12, 9), pal)
  for y = 0; y < 9; y = y + 1 {
    for x = 0; x < 12; x = x + 1 {
      img.set_color_index(x, y, ((x + y) % 4).to_byte())
    }
  }
  let encoded = @gif.encode(Paletted(img))
  let cfg = @gif.decode_config(encoded)
  @test.assert_eq(cfg, { width: 12, height: 9, color_model: Paletted, })
  match @gif.decode(encoded) {
    Paletted(decoded) =>
      for y = 0; y < 9; y = y + 1 {
        for x = 0; x < 12; x = x + 1 {
          @test.assert_eq(
            decoded.color_index_at(x, y),
            img.color_index_at(x, y),
          )
          @test.assert_eq(decoded.rgba64_at(x, y), img.rgba64_at(x, y))
        }
      }
    _ => fail("expected Paletted")
  }
  // Encoding an RGBA image quantizes via Plan9 + Floyd-Steinberg
  let rgba = @images.RGBA::new(@images.rect(0, 0, 16, 16))
  for y = 0; y < 16; y = y + 1 {
    for x = 0; x < 16; x = x + 1 {
      rgba.set(x, y, {
        r: (x * 16).to_byte(),
        g: (y * 16).to_byte(),
        b: b'\x80',
        a: b'\xFF',
      })
    }
  }
  let q_gif = @gif.encode(RGBA(rgba), num_colors=64, dither=true)
  let q_dec = @gif.decode(q_gif)
  inspect(q_dec.width(), content="16")
  inspect(q_dec.height(), content="16")
}

///|
test "GIF multi-frame animation with local color tables, delays, disposal, and loop" {
  let pal1 = @color.Palette::from_rgba([@color.black, @color.white])
  let pal2 = @color.Palette::from_rgba([
    @color.transparent,
    { r: b'\x00', g: b'\x00', b: b'\xFF', a: b'\xFF', },
    { r: b'\xFF', g: b'\xFF', b: b'\x00', a: b'\xFF', },
  ])
  let f1 = @images.Paletted::new(@images.rect(0, 0, 8, 8), pal1)
  f1.set_color_index(1, 1, b'\x01')
  let f2 = @images.Paletted::new(@images.rect(2, 2, 6, 6), pal2)
  f2.set_color_index(3, 3, b'\x02')
  let anim : @gif.Gif = {
    images: [f1, f2],
    delays: [10, 25],
    loop_count: 3,
    disposals: [@gif.DISPOSAL_NONE, @gif.DISPOSAL_BACKGROUND],
    config: { width: 8, height: 8, color_model: Paletted, },
    background_index: b'\x00',
  }
  let encoded = @gif.encode_all(anim)
  let decoded = @gif.decode_all(encoded)
  inspect(decoded.images.length(), content="2")
  @test.assert_eq(decoded.delays, [10, 25])
  inspect(decoded.loop_count, content="3")
  @test.assert_eq(decoded.disposals, [
    @gif.DISPOSAL_NONE,
    @gif.DISPOSAL_BACKGROUND,
  ])
  @test.assert_eq(decoded.images[0].at(1, 1).to_rgba(), @color.white)
  @test.assert_eq(decoded.images[1].rect, @images.rect(2, 2, 6, 6))
  @test.assert_eq(decoded.images[1].at(2, 2).to_rgba(), @color.transparent)
  @test.assert_eq(decoded.images[1].at(3, 3).to_rgba(), {
    r: b'\xFF',
    g: b'\xFF',
    b: b'\x00',
    a: b'\xFF',
  })
  // Cumulative max_pixels across multi-frame GIF: 8*8 + 4*4 = 80 > 70
  let bomb = try {
    ignore(@gif.decode_all(encoded, max_pixels=70))
    ""
  } catch {
    err => err.to_string()
  }
  inspect(bomb, content="gif: frame dimensions exceed max_pixels limit")
}

///|
test "GIF regression: non-zero origin encode, empty app ext, 0x0 bounds/DoS, missing trailer, loop_count" {
  // P1-8: encode(Paletted(p)) with non-zero rect.min
  let pal = @color.Palette::from_rgba([@color.black, @color.white])
  let sub = @images.Paletted::new(@images.rect(5, 7, 9, 11), pal)
  sub.set_color_index(6, 8, b'\x01')
  let enc = @gif.encode(Paletted(sub))
  let g_one = @gif.decode_all(enc)
  inspect(g_one.loop_count, content="-1")
  @test.assert_eq(g_one.images[0].rect, @images.rect(0, 0, 4, 4))
  @test.assert_eq(g_one.images[0].at(1, 1).to_rgba(), @color.white)

  // P2-2: missing trailer rejected in decode_all
  let no_trailer = enc[0:enc.length() - 1]
  let trailer_err = try {
    ignore(@gif.decode_all(no_trailer))
    ""
  } catch {
    err => err.to_string()
  }
  inspect(trailer_err, content="gif: unexpected EOF: missing trailer")

  // P1-9: empty application extension (0x21 0xFF 0x00) followed by valid frame
  let with_empty_app = @buffer.Buffer(capacity=128)
  // Header: GIF89a, 1x1, GCT 2 colors (black, white)
  with_empty_app.write_bytesview(
    b"GIF89a\x01\x00\x01\x00\x80\x00\x00\x00\x00\x00\xff\xff\xff",
  )
  // Empty Application Extension (block size 0 is terminator)
  with_empty_app.write_bytesview(b"\x21\xff\x00")
  // Image Descriptor 1x1 at (0,0) + LZW lit_width=2 + codes [clear=4, 1, eof=5]
  with_empty_app.write_bytesview(
    b"\x2c\x00\x00\x00\x00\x01\x00\x01\x00\x00\x02\x02\x4c\x01\x00\x3b",
  )
  let app_dec = @gif.decode(with_empty_app.to_bytes())
  @test.assert_eq(app_dec.rgba64_at(0, 0).to_rgba(), @color.white)

  // P1-2: 0x0 header with out-of-bounds frame rejected strictly
  let zero_hdr_oob = b"GIF89a\x00\x00\x00\x00\x80\x00\x00\x00\x00\x00\xff\xff\xff\x2c\x00\x00\x00\x00\x01\x00\x01\x00\x00\x02\x02\x4c\x01\x00\x3b"
  let oob_err = try {
    ignore(@gif.decode_all(zero_hdr_oob))
    ""
  } catch {
    err => err.to_string()
  }
  inspect(oob_err, content="gif: frame bounds larger than image bounds")

  // P1-1: many 0x0 frames trigger max_pixels via per-frame minimum cost
  let zero_frames = @buffer.Buffer(capacity=256)
  zero_frames.write_bytesview(
    b"GIF89a\x01\x00\x01\x00\x80\x00\x00\x00\x00\x00\xff\xff\xff",
  )
  for _i = 0; _i < 10; _i = _i + 1 {
    // 0x0 frame with valid empty LZW stream (lit_width=2, codes [clear=4, eof=5] = 0x2C)
    zero_frames.write_bytesview(
      b"\x2c\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x01\x2c\x00",
    )
  }
  zero_frames.write_byte(b'\x3b')
  let zf_err = try {
    ignore(@gif.decode_all(zero_frames.to_bytes(), max_pixels=4096))
    ""
  } catch {
    err => err.to_string()
  }
  inspect(zf_err, content="gif: frame dimensions exceed max_pixels limit")
}
