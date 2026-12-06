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

///|
test "JPEG regression: progressive pre-scan bomb, truncated DQT, duplicate sequential SOS, high-origin encode" {
  // P0-1: truncated 8000x8000 4-component progressive JPEG (0 bytes or 1 byte after SOS, with or without DHT)
  // must fail immediately without huge allocation
  let prog_bomb : Bytes = b"\xff\xd8\xff\xc2\x00\x14\x08\x1f\x40\x1f\x40\x04\x01\x11\x00\x02\x11\x00\x03\x11\x00\x04\x11\x00\xff\xda\x00\x0e\x04\x01\x00\x02\x00\x03\x00\x04\x00\x00\x00\x00\x00"
  let pb_err = try {
    ignore(@jpeg.decode(prog_bomb))
    ""
  } catch {
    err => err.to_string()
  }
  inspect(pb_err, content="jpeg: invalid format: uninitialized Huffman table")
  // Same 8000x8000 progressive bomb WITH a valid DC Huffman table (DHT tc=0 th=0, 1 symbol) + 1 trailing byte
  let prog_bomb_dht : Bytes = b"\xff\xd8\xff\xc4\x00\x14\x00\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xff\xc2\x00\x14\x08\x1f\x40\x1f\x40\x04\x01\x11\x00\x02\x11\x00\x03\x11\x00\x04\x11\x00\xff\xda\x00\x0e\x04\x01\x00\x02\x00\x03\x00\x04\x00\x00\x00\x00\x00"
  let pb_dht_err = try {
    ignore(@jpeg.decode(prog_bomb_dht))
    ""
  } catch {
    err => err.to_string()
  }
  inspect(pb_dht_err, content="jpeg: invalid format: short Huffman data")

  // P1-11: truncated 1-byte DQT payload (length = 3, payload = 1 byte) must fail
  let bad_dqt : Bytes = b"\xff\xd8\xff\xdb\x00\x03\x00\xff\xd9"
  let dqt_err = try {
    ignore(@jpeg.decode(bad_dqt))
    ""
  } catch {
    err => err.to_string()
  }
  inspect(dqt_err, content="jpeg: invalid format: DQT has wrong length")

  // P1-5: encode on valid image whose max.x approaches Int32::MAX must not overflow/loop
  let hi_rect = @images.rect(2147483640, 0, 2147483647, 8)
  let hi_gray = @images.Gray::new(hi_rect)
  hi_gray.set(2147483640, 0, { y: b'\x80', })
  let hi_enc = @jpeg.encode(Gray(hi_gray), quality=80)
  let hi_dec = @jpeg.decode(hi_enc)
  inspect(hi_dec.width(), content="7")
  inspect(hi_dec.height(), content="8")

  // P0-2: duplicate sequential SOS for the same component must be rejected
  let valid_jpg = hi_enc
  // Find SOS marker (0xFF 0xDA) and duplicate everything from SOS up to EOI (0xFF 0xD9)
  let mut sos_pos = -1
  for i = 0; i + 1 < valid_jpg.length(); i = i + 1 {
    if valid_jpg[i] == b'\xFF' && valid_jpg[i + 1] == b'\xDA' {
      sos_pos = i
      break
    }
  }
  assert_true(sos_pos > 0)
  let dup_sos = @buffer.Buffer(capacity=valid_jpg.length() * 2)
  dup_sos.write_bytesview(valid_jpg[0:valid_jpg.length() - 2])
  dup_sos.write_bytesview(valid_jpg[sos_pos:valid_jpg.length()])
  let dup_err = try {
    ignore(@jpeg.decode(dup_sos.to_bytes()))
    ""
  } catch {
    err => err.to_string()
  }
  inspect(dup_err, content="jpeg: invalid format: duplicate scan for component")
}
