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
fn div_round(a : Int32, b : Int32) -> Int32 {
  if a >= 0 {
    (a + (b >> 1)) / b
  } else {
    -((-a + (b >> 1)) / b)
  }
}

///|
let bit_count : FixedArray[Int32] = make_bit_count()

///|
fn make_bit_count() -> FixedArray[Int32] {
  let t = FixedArray::make(256, 0)
  for i = 1; i < 256; i = i + 1 {
    let mut v = i
    let mut c = 0
    while v > 0 {
      v = v >> 1
      c += 1
    }
    t[i] = c
  }
  t
}

///|
let unscaled_quant_luma : FixedArray[Int32] = [
  16, 11, 12, 14, 12, 10, 16, 14, 13, 14, 18, 17, 16, 19, 24, 40, 26, 24, 22, 22,
  24, 49, 35, 37, 29, 40, 58, 51, 61, 60, 57, 51, 56, 55, 64, 72, 92, 78, 64, 68,
  87, 69, 55, 56, 80, 109, 81, 87, 95, 98, 103, 104, 103, 62, 77, 113, 121, 112,
  100, 120, 92, 101, 103, 99,
]

///|
let unscaled_quant_chroma : FixedArray[Int32] = [
  17, 18, 18, 24, 21, 24, 47, 26, 26, 47, 99, 66, 56, 66, 99, 99, 99, 99, 99, 99,
  99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99,
  99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99,
  99, 99, 99, 99,
]

///|
let huff_luma_dc_count : FixedArray[Byte] = [
  b'\x00', b'\x01', b'\x05', b'\x01', b'\x01', b'\x01', b'\x01', b'\x01', b'\x01',
  b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00',
]

///|
let huff_luma_dc_vals : FixedArray[Byte] = [
  b'\x00', b'\x01', b'\x02', b'\x03', b'\x04', b'\x05', b'\x06', b'\x07', b'\x08',
  b'\x09', b'\x0A', b'\x0B',
]

///|
let huff_luma_ac_count : FixedArray[Byte] = [
  b'\x00', b'\x02', b'\x01', b'\x03', b'\x03', b'\x02', b'\x04', b'\x03', b'\x05',
  b'\x05', b'\x04', b'\x04', b'\x00', b'\x00', b'\x01', b'\x7D',
]

///|
let huff_luma_ac_vals : FixedArray[Byte] = [
  b'\x01', b'\x02', b'\x03', b'\x00', b'\x04', b'\x11', b'\x05', b'\x12', b'\x21',
  b'\x31', b'\x41', b'\x06', b'\x13', b'\x51', b'\x61', b'\x07', b'\x22', b'\x71',
  b'\x14', b'\x32', b'\x81', b'\x91', b'\xA1', b'\x08', b'\x23', b'\x42', b'\xB1',
  b'\xC1', b'\x15', b'\x52', b'\xD1', b'\xF0', b'\x24', b'\x33', b'\x62', b'\x72',
  b'\x82', b'\x09', b'\x0A', b'\x16', b'\x17', b'\x18', b'\x19', b'\x1A', b'\x25',
  b'\x26', b'\x27', b'\x28', b'\x29', b'\x2A', b'\x34', b'\x35', b'\x36', b'\x37',
  b'\x38', b'\x39', b'\x3A', b'\x43', b'\x44', b'\x45', b'\x46', b'\x47', b'\x48',
  b'\x49', b'\x4A', b'\x53', b'\x54', b'\x55', b'\x56', b'\x57', b'\x58', b'\x59',
  b'\x5A', b'\x63', b'\x64', b'\x65', b'\x66', b'\x67', b'\x68', b'\x69', b'\x6A',
  b'\x73', b'\x74', b'\x75', b'\x76', b'\x77', b'\x78', b'\x79', b'\x7A', b'\x83',
  b'\x84', b'\x85', b'\x86', b'\x87', b'\x88', b'\x89', b'\x8A', b'\x92', b'\x93',
  b'\x94', b'\x95', b'\x96', b'\x97', b'\x98', b'\x99', b'\x9A', b'\xA2', b'\xA3',
  b'\xA4', b'\xA5', b'\xA6', b'\xA7', b'\xA8', b'\xA9', b'\xAA', b'\xB2', b'\xB3',
  b'\xB4', b'\xB5', b'\xB6', b'\xB7', b'\xB8', b'\xB9', b'\xBA', b'\xC2', b'\xC3',
  b'\xC4', b'\xC5', b'\xC6', b'\xC7', b'\xC8', b'\xC9', b'\xCA', b'\xD2', b'\xD3',
  b'\xD4', b'\xD5', b'\xD6', b'\xD7', b'\xD8', b'\xD9', b'\xDA', b'\xE1', b'\xE2',
  b'\xE3', b'\xE4', b'\xE5', b'\xE6', b'\xE7', b'\xE8', b'\xE9', b'\xEA', b'\xF1',
  b'\xF2', b'\xF3', b'\xF4', b'\xF5', b'\xF6', b'\xF7', b'\xF8', b'\xF9', b'\xFA',
]

///|
let huff_chroma_dc_count : FixedArray[Byte] = [
  b'\x00', b'\x03', b'\x01', b'\x01', b'\x01', b'\x01', b'\x01', b'\x01', b'\x01',
  b'\x01', b'\x01', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00',
]

///|
let huff_chroma_dc_vals : FixedArray[Byte] = [
  b'\x00', b'\x01', b'\x02', b'\x03', b'\x04', b'\x05', b'\x06', b'\x07', b'\x08',
  b'\x09', b'\x0A', b'\x0B',
]

///|
let huff_chroma_ac_count : FixedArray[Byte] = [
  b'\x00', b'\x02', b'\x01', b'\x02', b'\x04', b'\x04', b'\x03', b'\x04', b'\x07',
  b'\x05', b'\x04', b'\x04', b'\x00', b'\x01', b'\x02', b'\x77',
]

///|
let huff_chroma_ac_vals : FixedArray[Byte] = [
  b'\x00', b'\x01', b'\x02', b'\x03', b'\x11', b'\x04', b'\x05', b'\x21', b'\x31',
  b'\x06', b'\x12', b'\x41', b'\x51', b'\x07', b'\x61', b'\x71', b'\x13', b'\x22',
  b'\x32', b'\x81', b'\x08', b'\x14', b'\x42', b'\x91', b'\xA1', b'\xB1', b'\xC1',
  b'\x09', b'\x23', b'\x33', b'\x52', b'\xF0', b'\x15', b'\x62', b'\x72', b'\xD1',
  b'\x0A', b'\x16', b'\x24', b'\x34', b'\xE1', b'\x25', b'\xF1', b'\x17', b'\x18',
  b'\x19', b'\x1A', b'\x26', b'\x27', b'\x28', b'\x29', b'\x2A', b'\x35', b'\x36',
  b'\x37', b'\x38', b'\x39', b'\x3A', b'\x43', b'\x44', b'\x45', b'\x46', b'\x47',
  b'\x48', b'\x49', b'\x4A', b'\x53', b'\x54', b'\x55', b'\x56', b'\x57', b'\x58',
  b'\x59', b'\x5A', b'\x63', b'\x64', b'\x65', b'\x66', b'\x67', b'\x68', b'\x69',
  b'\x6A', b'\x73', b'\x74', b'\x75', b'\x76', b'\x77', b'\x78', b'\x79', b'\x7A',
  b'\x82', b'\x83', b'\x84', b'\x85', b'\x86', b'\x87', b'\x88', b'\x89', b'\x8A',
  b'\x92', b'\x93', b'\x94', b'\x95', b'\x96', b'\x97', b'\x98', b'\x99', b'\x9A',
  b'\xA2', b'\xA3', b'\xA4', b'\xA5', b'\xA6', b'\xA7', b'\xA8', b'\xA9', b'\xAA',
  b'\xB2', b'\xB3', b'\xB4', b'\xB5', b'\xB6', b'\xB7', b'\xB8', b'\xB9', b'\xBA',
  b'\xC2', b'\xC3', b'\xC4', b'\xC5', b'\xC6', b'\xC7', b'\xC8', b'\xC9', b'\xCA',
  b'\xD2', b'\xD3', b'\xD4', b'\xD5', b'\xD6', b'\xD7', b'\xD8', b'\xD9', b'\xDA',
  b'\xE2', b'\xE3', b'\xE4', b'\xE5', b'\xE6', b'\xE7', b'\xE8', b'\xE9', b'\xEA',
  b'\xF2', b'\xF3', b'\xF4', b'\xF5', b'\xF6', b'\xF7', b'\xF8', b'\xF9', b'\xFA',
]

///|
fn build_huff_lut(
  counts : FixedArray[Byte],
  vals : FixedArray[Byte],
) -> FixedArray[UInt32] {
  let lut = FixedArray::make(256, 0U)
  let mut code = 0U
  let mut k = 0
  for i = 0; i < 16; i = i + 1 {
    let n_bits = (i + 1).reinterpret_as_uint() << 24
    let cnt = counts[i].to_int()
    for _j = 0; _j < cnt; _j = _j + 1 {
      lut[vals[k].to_int()] = n_bits | code
      code += 1U
      k += 1
    }
    code = code << 1
  }
  lut
}

///|
let enc_huff_luts : FixedArray[FixedArray[UInt32]] = [
  build_huff_lut(huff_luma_dc_count, huff_luma_dc_vals),
  build_huff_lut(huff_luma_ac_count, huff_luma_ac_vals),
  build_huff_lut(huff_chroma_dc_count, huff_chroma_dc_vals),
  build_huff_lut(huff_chroma_ac_count, huff_chroma_ac_vals),
]

///|
priv struct Encoder {
  out : @buffer.Buffer
  mut bits : UInt32
  mut n_bits : Int32
  quant : FixedArray[FixedArray[Int32]]
}

///|
fn Encoder::emit(self : Encoder, bits_in : UInt32, n_in : Int32) -> Unit {
  let mut n_bits = n_in + self.n_bits
  let mut bits = (bits_in << (32 - n_bits)) | self.bits
  while n_bits >= 8 {
    let b = (bits >> 24).to_byte()
    self.out.write_byte(b)
    if b == b'\xFF' {
      self.out.write_byte(b'\x00')
    }
    bits = bits << 8
    n_bits -= 8
  }
  self.bits = bits
  self.n_bits = n_bits
}

///|
fn Encoder::emit_huff(self : Encoder, h : Int32, value : Int32) -> Unit {
  let x = enc_huff_luts[h].unsafe_get(value)
  self.emit(x & 0x00FF_FFFFU, (x >> 24).reinterpret_as_int())
}

///|
fn Encoder::emit_huff_rle(
  self : Encoder,
  h : Int32,
  run_length : Int32,
  value : Int32,
) -> Unit {
  let (a, b) = if value < 0 { (-value, value - 1) } else { (value, value) }
  let n_bits = if a < 0x100 {
    bit_count.unsafe_get(a)
  } else {
    8 + bit_count.unsafe_get(a >> 8)
  }
  self.emit_huff(h, (run_length << 4) | n_bits)
  if n_bits > 0 {
    self.emit(b.reinterpret_as_uint() & ((1U << n_bits) - 1U), n_bits)
  }
}

///|
fn Encoder::write_marker_header(
  self : Encoder,
  marker : Int32,
  marker_len : Int32,
) -> Unit {
  self.out.write_byte(b'\xFF')
  self.out.write_byte(marker.to_byte())
  self.out.write_byte((marker_len >> 8).to_byte())
  self.out.write_byte((marker_len & 0xFF).to_byte())
}

///|
fn Encoder::write_dqt(self : Encoder) -> Unit {
  self.write_marker_header(DQT_MARKER, 2 + 2 * (1 + BLOCK_SIZE))
  for q = 0; q < 2; q = q + 1 {
    self.out.write_byte(q.to_byte())
    for i = 0; i < BLOCK_SIZE; i = i + 1 {
      self.out.write_byte(self.quant[q][i].to_byte())
    }
  }
}

///|
fn Encoder::write_sof0(
  self : Encoder,
  w : Int32,
  h : Int32,
  n_comp : Int32,
) -> Unit {
  self.write_marker_header(SOF0_MARKER, 8 + 3 * n_comp)
  self.out.write_byte(b'\x08')
  self.out.write_byte((h >> 8).to_byte())
  self.out.write_byte((h & 0xFF).to_byte())
  self.out.write_byte((w >> 8).to_byte())
  self.out.write_byte((w & 0xFF).to_byte())
  self.out.write_byte(n_comp.to_byte())
  if n_comp == 1 {
    self.out.write_byte(b'\x01')
    self.out.write_byte(b'\x11')
    self.out.write_byte(b'\x00')
  } else {
    self.out.write_byte(b'\x01')
    self.out.write_byte(b'\x22')
    self.out.write_byte(b'\x00')
    self.out.write_byte(b'\x02')
    self.out.write_byte(b'\x11')
    self.out.write_byte(b'\x01')
    self.out.write_byte(b'\x03')
    self.out.write_byte(b'\x11')
    self.out.write_byte(b'\x01')
  }
}

///|
fn Encoder::write_dht(self : Encoder, n_comp : Int32) -> Unit {
  let counts : FixedArray[FixedArray[Byte]] = [
    huff_luma_dc_count, huff_luma_ac_count, huff_chroma_dc_count, huff_chroma_ac_count,
  ]
  let vals : FixedArray[FixedArray[Byte]] = [
    huff_luma_dc_vals, huff_luma_ac_vals, huff_chroma_dc_vals, huff_chroma_ac_vals,
  ]
  let ids : FixedArray[Byte] = [b'\x00', b'\x10', b'\x01', b'\x11']
  let n_tables = if n_comp == 1 { 2 } else { 4 }
  let mut marker_len = 2
  for i = 0; i < n_tables; i = i + 1 {
    marker_len += 1 + 16 + vals[i].length()
  }
  self.write_marker_header(DHT_MARKER, marker_len)
  for i = 0; i < n_tables; i = i + 1 {
    self.out.write_byte(ids[i])
    for j = 0; j < 16; j = j + 1 {
      self.out.write_byte(counts[i][j])
    }
    for j = 0; j < vals[i].length(); j = j + 1 {
      self.out.write_byte(vals[i][j])
    }
  }
}

///|
fn Encoder::write_block(
  self : Encoder,
  b : FixedArray[Int32],
  q : Int32,
  prev_dc : Int32,
) -> Int32 {
  fdct(b)
  let qt = self.quant[q]
  let dc = div_round(b[0], 8 * qt[0])
  self.emit_huff_rle(2 * q, 0, dc - prev_dc)
  let h = 2 * q + 1
  let mut run_len = 0
  for zig = 1; zig < BLOCK_SIZE; zig = zig + 1 {
    let ac = div_round(b[unzig.unsafe_get(zig)], 8 * qt[zig])
    if ac == 0 {
      run_len += 1
    } else {
      while run_len > 15 {
        self.emit_huff(h, 0xF0)
        run_len -= 16
      }
      self.emit_huff_rle(h, run_len, ac)
      run_len = 0
    }
  }
  if run_len > 0 {
    self.emit_huff(h, 0x00)
  }
  dc
}

///|
fn fill_ycbcr_block(
  img : @images.Image,
  dx : Int32,
  dy : Int32,
  w : Int32,
  h : Int32,
  y_blk : FixedArray[Int32],
  cb_blk : FixedArray[Int32],
  cr_blk : FixedArray[Int32],
) -> Unit {
  let b = img.bounds()
  let max_dx = w - 1
  let max_dy = h - 1
  match img {
    YCbCr(ym) =>
      for j = 0; j < 8; j = j + 1 {
        let sy = b.min.y + (dy + j).min(max_dy)
        for i = 0; i < 8; i = i + 1 {
          let sx = b.min.x + (dx + i).min(max_dx)
          let yi = ym.y_offset(sx, sy)
          let ci = ym.c_offset(sx, sy)
          y_blk[8 * j + i] = ym.y[yi].to_int()
          cb_blk[8 * j + i] = ym.cb[ci].to_int()
          cr_blk[8 * j + i] = ym.cr[ci].to_int()
        }
      }
    RGBA(rm) =>
      for j = 0; j < 8; j = j + 1 {
        let rj = (dy + j).min(max_dy)
        let row = rj * rm.stride
        for i = 0; i < 8; i = i + 1 {
          let ri = (dx + i).min(max_dx)
          let off = row + ri * 4
          let (yy, cb, cr) = @color.rgb_to_ycbcr(
            rm.pix[off],
            rm.pix[off + 1],
            rm.pix[off + 2],
          )
          y_blk[8 * j + i] = yy.to_int()
          cb_blk[8 * j + i] = cb.to_int()
          cr_blk[8 * j + i] = cr.to_int()
        }
      }
    _ =>
      for j = 0; j < 8; j = j + 1 {
        let sy = b.min.y + (dy + j).min(max_dy)
        for i = 0; i < 8; i = i + 1 {
          let sx = b.min.x + (dx + i).min(max_dx)
          let c = img.rgba_at(sx, sy)
          let (yy, cb, cr) = @color.rgb_to_ycbcr(c.r, c.g, c.b)
          y_blk[8 * j + i] = yy.to_int()
          cb_blk[8 * j + i] = cb.to_int()
          cr_blk[8 * j + i] = cr.to_int()
        }
      }
  }
}

///|
fn downsample_chroma(
  dst : FixedArray[Int32],
  src : FixedArray[FixedArray[Int32]],
) -> Unit {
  for i = 0; i < 4; i = i + 1 {
    let dst_off = ((i & 2) << 4) | ((i & 1) << 2)
    let sb = src[i]
    for y = 0; y < 4; y = y + 1 {
      for x = 0; x < 4; x = x + 1 {
        let j = 16 * y + 2 * x
        let sum = sb[j] + sb[j + 1] + sb[j + 8] + sb[j + 9]
        dst[8 * y + x + dst_off] = (sum + 2) >> 2
      }
    }
  }
}

///|
/// Encode `img` in baseline JPEG format (4:2:0 YCbCr for color images,
/// 1-component for `Gray`), matching Go 1.26.5 `image/jpeg.Encode`.
///
/// `quality` is clamped to `[1, 100]` (default `DEFAULT_QUALITY = 75`).
pub fn encode(
  img : @images.Image,
  quality~ : Int32 = DEFAULT_QUALITY,
) -> Bytes raise JpegError {
  let b = img.bounds()
  let w = b.dx()
  let h = b.dy()
  if w <= 0 || h <= 0 {
    raise JpegError(Format("invalid image size: \{w}x\{h}"))
  }
  if w >= 65536 || h >= 65536 {
    raise JpegError(Format("image is too large to encode"))
  }
  let q = if quality < 1 { 1 } else if quality > 100 { 100 } else { quality }
  let scale = if q < 50 { 5000 / q } else { 200 - q * 2 }
  let quant = FixedArray::makei(2, _ => FixedArray::make(BLOCK_SIZE, 0))
  for j = 0; j < BLOCK_SIZE; j = j + 1 {
    let ql = ((unscaled_quant_luma[j] * scale + 50) / 100).max(1).min(255)
    let qc = ((unscaled_quant_chroma[j] * scale + 50) / 100).max(1).min(255)
    quant[0][j] = ql
    quant[1][j] = qc
  }
  let n_comp = match img {
    Gray(_) => 1
    _ => 3
  }
  let init_cap = (1024L + w.to_int64() * h.to_int64() / 4L)
    .min(1L << 20)
    .to_int()
  let enc : Encoder = {
    out: Buffer(capacity=init_cap),
    bits: 0U,
    n_bits: 0,
    quant,
  }
  // SOI
  enc.out.write_bytesview(b"\xFF\xD8")
  enc.write_dqt()
  enc.write_sof0(w, h, n_comp)
  enc.write_dht(n_comp)
  // SOS
  match img {
    Gray(g) => {
      enc.out.write_bytesview(b"\xFF\xDA\x00\x08\x01\x01\x00\x00\x3F\x00")
      let blk = FixedArray::make(BLOCK_SIZE, 0)
      let mut prev_dc_y = 0
      let max_dx = w - 1
      let max_dy = h - 1
      let mut dy = 0
      while dy < h {
        let mut dx = 0
        while dx < w {
          for j = 0; j < 8; j = j + 1 {
            let rj = (dy + j).min(max_dy)
            let row = rj * g.stride
            for i = 0; i < 8; i = i + 1 {
              let ri = (dx + i).min(max_dx)
              blk[8 * j + i] = g.pix[row + ri].to_int()
            }
          }
          prev_dc_y = enc.write_block(blk, 0, prev_dc_y)
          dx += 8
        }
        dy += 8
      }
    }
    _ => {
      enc.out.write_bytesview(
        b"\xFF\xDA\x00\x0C\x03\x01\x00\x02\x11\x03\x11\x00\x3F\x00",
      )
      let blk = FixedArray::make(BLOCK_SIZE, 0)
      let cb = FixedArray::makei(4, _ => FixedArray::make(BLOCK_SIZE, 0))
      let cr = FixedArray::makei(4, _ => FixedArray::make(BLOCK_SIZE, 0))
      let mut prev_dc_y = 0
      let mut prev_dc_cb = 0
      let mut prev_dc_cr = 0
      let mut dy = 0
      while dy < h {
        let mut dx = 0
        while dx < w {
          for i = 0; i < 4; i = i + 1 {
            let x_off = (i & 1) * 8
            let y_off = (i & 2) * 4
            fill_ycbcr_block(
              img,
              dx + x_off,
              dy + y_off,
              w,
              h,
              blk,
              cb[i],
              cr[i],
            )
            prev_dc_y = enc.write_block(blk, 0, prev_dc_y)
          }
          downsample_chroma(blk, cb)
          prev_dc_cb = enc.write_block(blk, 1, prev_dc_cb)
          downsample_chroma(blk, cr)
          prev_dc_cr = enc.write_block(blk, 1, prev_dc_cr)
          dx += 16
        }
        dy += 16
      }
    }
  }
  // Pad remaining bits with 1s and emit EOI
  enc.emit(0x7FU, 7)
  enc.out.write_bytesview(b"\xFF\xD9")
  enc.out.to_bytes()
}
