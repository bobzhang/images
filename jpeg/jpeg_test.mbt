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
test "JPEG Gray and RGBA encode/decode roundtrip" {
  // Grayscale odd dimensions (tests MCU edge clamping & padding)
  let g = @images.Gray::new(@images.rect(0, 0, 23, 19))
  for y = 0; y < 19; y = y + 1 {
    for x = 0; x < 23; x = x + 1 {
      g.set(x, y, { y: ((x * 8 + y * 5) & 0xFF).to_byte(), })
    }
  }
  let g_jpg = @jpeg.encode(Gray(g), quality=95)
  // Byte-for-byte parity with Go 1.26.5 image/jpeg.Encode
  inspect(g_jpg.length(), content="544")
  let mut gh : UInt64 = 0xcbf29ce484222325UL
  for b in g_jpg {
    gh = (gh ^ b.to_int().to_uint64()) * 0x100000001b3UL
  }
  @test.assert_eq(gh, 0x42540add42fedf26UL)
  let g_cfg = @jpeg.decode_config(g_jpg)
  @test.assert_eq(g_cfg, { width: 23, height: 19, color_model: Gray, })
  match @jpeg.decode(g_jpg) {
    Gray(g2) => {
      inspect(g2.rect.dx(), content="23")
      inspect(g2.rect.dy(), content="19")
      let mut max_diff = 0
      for y = 0; y < 19; y = y + 1 {
        for x = 0; x < 23; x = x + 1 {
          let d = (g2.at(x, y).y.to_int() - g.at(x, y).y.to_int()).abs()
          if d > max_diff {
            max_diff = d
          }
        }
      }
      assert_true(max_diff <= 8)
    }
    _ => fail("expected Gray")
  }

  // Smooth RGB gradient roundtrip (4:2:0 YCbCr)
  let rgba = @images.RGBA::new(@images.rect(0, 0, 32, 24))
  for y = 0; y < 24; y = y + 1 {
    for x = 0; x < 32; x = x + 1 {
      rgba.set(x, y, {
        r: (x * 8).to_byte(),
        g: (y * 10).to_byte(),
        b: ((x * 4 + y * 4) & 0xFF).to_byte(),
        a: b'\xFF',
      })
    }
  }
  let c_jpg = @jpeg.encode(RGBA(rgba), quality=95)
  // Byte-for-byte parity with Go 1.26.5 image/jpeg.Encode
  inspect(c_jpg.length(), content="823")
  let mut ch : UInt64 = 0xcbf29ce484222325UL
  for b in c_jpg {
    ch = (ch ^ b.to_int().to_uint64()) * 0x100000001b3UL
  }
  @test.assert_eq(ch, 0x1527c4390bb59983UL)
  let c_cfg = @jpeg.decode_config(c_jpg)
  @test.assert_eq(c_cfg, { width: 32, height: 24, color_model: YCbCr, })
  match @jpeg.decode(c_jpg) {
    YCbCr(y2) => {
      inspect(y2.rect.dx(), content="32")
      inspect(y2.rect.dy(), content="24")
      let mut total_diff = 0
      for y = 0; y < 24; y = y + 1 {
        for x = 0; x < 32; x = x + 1 {
          let orig = rgba.at(x, y)
          let got = y2.rgba64_at(x, y).to_rgba()
          total_diff += (got.r.to_int() - orig.r.to_int()).abs() +
            (got.g.to_int() - orig.g.to_int()).abs() +
            (got.b.to_int() - orig.b.to_int()).abs()
        }
      }
      // Mean per-channel error on smooth gradient at q=95 should be tiny
      assert_true(total_diff / (32 * 24 * 3) <= 3)
    }
    _ => fail("expected YCbCr")
  }
}

///|
test "JPEG error handling: bad SOI and max_pixels bomb guard" {
  let bad = try {
    ignore(@jpeg.decode(b"\x00\x00\x00\x00"))
    ""
  } catch {
    err => err.to_string()
  }
  inspect(bad, content="jpeg: invalid format: missing SOI marker")

  let g = @images.Gray::new(@images.rect(0, 0, 16, 16))
  let valid = @jpeg.encode(Gray(g))
  let bomb = try {
    ignore(@jpeg.decode(valid, max_pixels=100))
    ""
  } catch {
    err => err.to_string()
  }
  inspect(
    bomb,
    content="jpeg: invalid format: image dimensions exceed max_pixels limit",
  )

  // Oversubscribed DHT table (3 codes of length 1) must be rejected cleanly
  let oversub_dht = b"\xFF\xD8\xFF\xC4\x00\x16\x00\x03\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x01\x02\xFF\xD9"
  let dht_err = try {
    ignore(@jpeg.decode(oversub_dht))
    ""
  } catch {
    err => err.to_string()
  }
  inspect(dht_err, content="jpeg: invalid format: oversubscribed Huffman table")
}
