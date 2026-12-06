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
test "PNG roundtrip across Gray, Gray16, RGBA, NRGBA, NRGBA64, Paletted" {
  // Gray
  let g = @images.Gray::new(@images.rect(0, 0, 17, 13))
  for y = 0; y < 13; y = y + 1 {
    for x = 0; x < 17; x = x + 1 {
      g.set(x, y, { y: ((x * 13 + y * 19) & 0xFF).to_byte(), })
    }
  }
  let g_png = @png.encode(Gray(g))
  let g_cfg = @png.decode_config(g_png)
  @test.assert_eq(g_cfg, { width: 17, height: 13, color_model: Gray, })
  match @png.decode(g_png) {
    Gray(g2) =>
      for y = 0; y < 13; y = y + 1 {
        for x = 0; x < 17; x = x + 1 {
          @test.assert_eq(g2.at(x, y), g.at(x, y))
        }
      }
    _ => fail("expected Gray")
  }

  // Gray16
  let g16 = @images.Gray16::new(@images.rect(0, 0, 7, 5))
  for y = 0; y < 5; y = y + 1 {
    for x = 0; x < 7; x = x + 1 {
      g16.set(x, y, { y: ((x * 4000 + y * 9000) & 0xFFFF).to_uint16(), })
    }
  }
  let g16_png = @png.encode(Gray16(g16), level=BestCompression)
  match @png.decode(g16_png) {
    Gray16(g16_2) =>
      for y = 0; y < 5; y = y + 1 {
        for x = 0; x < 7; x = x + 1 {
          @test.assert_eq(g16_2.at(x, y), g16.at(x, y))
        }
      }
    _ => fail("expected Gray16")
  }

  // NRGBA with transparency
  let n = @images.NRGBA::new(@images.rect(0, 0, 15, 11))
  for y = 0; y < 11; y = y + 1 {
    for x = 0; x < 15; x = x + 1 {
      n.set(x, y, {
        r: ((x * 17) & 0xFF).to_byte(),
        g: ((y * 23) & 0xFF).to_byte(),
        b: (((x + y) * 11) & 0xFF).to_byte(),
        a: if (x + y) % 3 == 0 {
          b'\x80'
        } else {
          b'\xFF'
        },
      })
    }
  }
  let n_png = @png.encode(NRGBA(n), level=BestSpeed)
  let n_cfg = @png.decode_config(n_png)
  @test.assert_eq(n_cfg, { width: 15, height: 11, color_model: NRGBA, })
  match @png.decode(n_png) {
    NRGBA(n2) =>
      for y = 0; y < 11; y = y + 1 {
        for x = 0; x < 15; x = x + 1 {
          @test.assert_eq(n2.at(x, y), n.at(x, y))
        }
      }
    _ => fail("expected NRGBA")
  }

  // NRGBA64 with transparency
  let n64 = @images.NRGBA64::new(@images.rect(0, 0, 5, 4))
  for y = 0; y < 4; y = y + 1 {
    for x = 0; x < 5; x = x + 1 {
      n64.set(x, y, {
        r: (x * 12000).to_uint16(),
        g: (y * 15000).to_uint16(),
        b: ((x + y) * 7000).to_uint16(),
        a: if x == 0 {
          0x8000
        } else {
          0xFFFF
        },
      })
    }
  }
  let n64_png = @png.encode(NRGBA64(n64), level=NoCompression)
  match @png.decode(n64_png) {
    NRGBA64(n64_2) =>
      for y = 0; y < 4; y = y + 1 {
        for x = 0; x < 5; x = x + 1 {
          @test.assert_eq(n64_2.at(x, y), n64.at(x, y))
        }
      }
    _ => fail("expected NRGBA64")
  }

  // Paletted across 1-bit (2 colors), 2-bit (4 colors), 4-bit (10 colors), 8-bit (20 colors)
  for pal_n in [2, 4, 10, 20] {
    let cols : Array[@color.RGBA] = Array(capacity=pal_n)
    for i = 0; i < pal_n; i = i + 1 {
      cols.push({
        r: ((i * 23) & 0xFF).to_byte(),
        g: ((i * 47) & 0xFF).to_byte(),
        b: ((i * 71) & 0xFF).to_byte(),
        a: if i == 0 {
          b'\x00'
        } else {
          b'\xFF'
        },
      })
    }
    let p = @images.Paletted::new(
      @images.rect(0, 0, 11, 7),
      @color.Palette::from_rgba(cols),
    )
    for y = 0; y < 7; y = y + 1 {
      for x = 0; x < 11; x = x + 1 {
        p.set_color_index(x, y, ((x + y * 3) % pal_n).to_byte())
      }
    }
    let p_png = @png.encode(Paletted(p))
    match @png.decode(p_png) {
      Paletted(p2) =>
        for y = 0; y < 7; y = y + 1 {
          for x = 0; x < 11; x = x + 1 {
            @test.assert_eq(p2.color_index_at(x, y), p.color_index_at(x, y))
            @test.assert_eq(p2.rgba64_at(x, y), p.rgba64_at(x, y))
          }
        }
      _ => fail("expected Paletted")
    }
  }
}

///|
test "PNG error handling: bad signature, bad CRC, max_pixels bomb guard" {
  let bad_sig = try {
    ignore(@png.decode(b"not a png"))
    ""
  } catch {
    err => err.to_string()
  }
  inspect(bad_sig, content="png: invalid format: not a PNG file")

  let g = @images.Gray::new(@images.rect(0, 0, 10, 10))
  let valid = @png.encode(Gray(g))
  // Corrupt last byte of IHDR CRC (offset 8 + 8 + 13 + 3 = 32)
  let corrupted_arr = FixedArray::make(valid.length(), b'\x00')
  for i = 0; i < valid.length(); i = i + 1 {
    corrupted_arr[i] = valid[i]
  }
  corrupted_arr[32] = (corrupted_arr[32].to_int() ^ 0x01).to_byte()
  let bad_crc = try {
    ignore(@png.decode(Bytes::from_array(corrupted_arr)))
    ""
  } catch {
    err => err.to_string()
  }
  inspect(bad_crc, content="png: invalid format: invalid checksum")

  let bomb = try {
    ignore(@png.decode(valid, max_pixels=50))
    ""
  } catch {
    err => err.to_string()
  }
  inspect(
    bomb,
    content="png: invalid format: image dimensions exceed max_pixels limit",
  )
}
