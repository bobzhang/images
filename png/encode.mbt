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
fn abs8(d : Byte) -> Int32 {
  let v = d.to_int()
  if v < 128 {
    v
  } else {
    256 - v
  }
}

///|
fn write_chunk(out : @buffer.Buffer, name : Bytes, data : BytesView) -> Unit {
  out.write_uint_be(data.length().reinterpret_as_uint())
  out.write_bytesview(name)
  out.write_bytesview(data)
  let crc = crc32_update(crc32_update(0U, name), data)
  out.write_uint_be(crc)
}

///|
fn choose_filter(
  cr : FixedArray[FixedArray[Byte]],
  pr : FixedArray[Byte],
  n : Int32,
  bpp : Int32,
) -> Int32 {
  let c0 = cr[0]
  let c1 = cr[1]
  let c2 = cr[2]
  let c3 = cr[3]
  let c4 = cr[4]
  // Up
  let mut sum : Int64 = 0L
  for i = 0; i < n; i = i + 1 {
    let v = ((c0[i].to_int() - pr[i].to_int()) & 0xFF).to_byte()
    c2[i] = v
    sum += abs8(v).to_int64()
  }
  let mut best = sum
  let mut best_ft = FT_UP
  // Paeth
  sum = 0L
  for i = 0; i < bpp; i = i + 1 {
    let v = ((c0[i].to_int() - pr[i].to_int()) & 0xFF).to_byte()
    c4[i] = v
    sum += abs8(v).to_int64()
  }
  for i = bpp; i < n; i = i + 1 {
    let pred = paeth(c0[i - bpp], pr[i], pr[i - bpp]).to_int()
    let v = ((c0[i].to_int() - pred) & 0xFF).to_byte()
    c4[i] = v
    sum += abs8(v).to_int64()
    if sum >= best {
      break
    }
  }
  if sum < best {
    best = sum
    best_ft = FT_PAETH
  }
  // None
  sum = 0L
  for i = 0; i < n; i = i + 1 {
    sum += abs8(c0[i]).to_int64()
    if sum >= best {
      break
    }
  }
  if sum < best {
    best = sum
    best_ft = FT_NONE
  }
  // Sub
  sum = 0L
  for i = 0; i < bpp; i = i + 1 {
    c1[i] = c0[i]
    sum += abs8(c1[i]).to_int64()
  }
  for i = bpp; i < n; i = i + 1 {
    let v = ((c0[i].to_int() - c0[i - bpp].to_int()) & 0xFF).to_byte()
    c1[i] = v
    sum += abs8(v).to_int64()
    if sum >= best {
      break
    }
  }
  if sum < best {
    best = sum
    best_ft = FT_SUB
  }
  // Average
  sum = 0L
  for i = 0; i < bpp; i = i + 1 {
    let v = ((c0[i].to_int() - pr[i].to_int() / 2) & 0xFF).to_byte()
    c3[i] = v
    sum += abs8(v).to_int64()
  }
  for i = bpp; i < n; i = i + 1 {
    let avg = (c0[i - bpp].to_int() + pr[i].to_int()) / 2
    let v = ((c0[i].to_int() - avg) & 0xFF).to_byte()
    c3[i] = v
    sum += abs8(v).to_int64()
    if sum >= best {
      break
    }
  }
  if sum < best {
    best_ft = FT_AVERAGE
  }
  best_ft
}

///|
/// Encode `img` into PNG format with the given `level` (default `Default`).
pub fn encode(
  img : @images.Image,
  level~ : CompressionLevel = Default,
) -> Bytes raise PngError {
  let b = img.bounds()
  let w = b.dx()
  let h = b.dy()
  if w <= 0 || h <= 0 {
    raise PngError(Format("invalid image size: \{w}x\{h}"))
  }
  let w64 = w.to_int64()
  let (depth, color_type, bpp, row_bytes64, use_filter) = match img {
    Gray(_) => (8, CT_GRAYSCALE, 1, w64, true)
    Gray16(_) => (16, CT_GRAYSCALE, 2, w64 * 2L, true)
    Paletted(p) => {
      let n = p.palette.length()
      if n < 1 || n > 256 {
        raise PngError(Format("bad palette length: \{n}"))
      }
      let d = if n <= 2 {
        1
      } else if n <= 4 {
        2
      } else if n <= 16 {
        4
      } else {
        8
      }
      let rb = (w64 * d.to_int64() + 7L) / 8L
      (d, CT_PALETTED, 1, rb, false)
    }
    RGBA64(_) | NRGBA64(_) =>
      if img.is_opaque() {
        (16, CT_TRUE_COLOR, 6, w64 * 6L, true)
      } else {
        (16, CT_TRUE_COLOR_ALPHA, 8, w64 * 8L, true)
      }
    _ =>
      if img.is_opaque() {
        (8, CT_TRUE_COLOR, 3, w64 * 3L, true)
      } else {
        (8, CT_TRUE_COLOR_ALPHA, 4, w64 * 4L, true)
      }
  }
  let raw_total = (row_bytes64 + 1L) * h.to_int64()
  if row_bytes64 > 0x3FFF_FF00L || raw_total > 0x3FFF_FF00L {
    raise PngError(Format("encoded image exceeds maximum buffer size"))
  }
  let row_bytes = row_bytes64.to_int()
  let out_cap = (64L + w.to_int64() * h.to_int64()).min(1L << 20).to_int()
  let out = @buffer.Buffer(capacity=out_cap)
  out.write_bytesview(png_signature)
  // IHDR
  let ihdr = @buffer.Buffer(capacity=13)
  ihdr.write_uint_be(w.reinterpret_as_uint())
  ihdr.write_uint_be(h.reinterpret_as_uint())
  ihdr.write_byte(depth.to_byte())
  ihdr.write_byte(color_type.to_byte())
  ihdr.write_byte(b'\x00')
  ihdr.write_byte(b'\x00')
  ihdr.write_byte(b'\x00')
  write_chunk(out, b"IHDR", ihdr.to_bytes())
  // PLTE + optional tRNS for Paletted
  match img {
    Paletted(p) => {
      let n = p.palette.length()
      let plte = @buffer.Buffer(capacity=n * 3)
      let alphas = FixedArray::make(n, b'\xFF')
      let mut last_alpha = -1
      for i = 0; i < n; i = i + 1 {
        let c = p.palette.at(i).to_nrgba()
        plte.write_byte(c.r)
        plte.write_byte(c.g)
        plte.write_byte(c.b)
        alphas[i] = c.a
        if c.a != b'\xFF' {
          last_alpha = i
        }
      }
      write_chunk(out, b"PLTE", plte.to_bytes())
      if last_alpha >= 0 {
        let trns = @buffer.Buffer(capacity=last_alpha + 1)
        for i = 0; i <= last_alpha; i = i + 1 {
          trns.write_byte(alphas[i])
        }
        write_chunk(out, b"tRNS", trns.to_bytes())
      }
    }
    _ => ()
  }
  // Prepare filtered scanlines
  let raw = @buffer.Buffer(capacity=raw_total.to_int())
  let do_filter = use_filter && level != NoCompression
  let aux_len = if do_filter { row_bytes } else { 0 }
  let cr : FixedArray[FixedArray[Byte]] = [
    FixedArray::make(row_bytes, b'\x00'),
    FixedArray::make(aux_len, b'\x00'),
    FixedArray::make(aux_len, b'\x00'),
    FixedArray::make(aux_len, b'\x00'),
    FixedArray::make(aux_len, b'\x00'),
  ]
  let mut pr = FixedArray::make(aux_len, b'\x00')
  for y = b.min.y; y < b.max.y; y = y + 1 {
    let c0 = cr[0]
    match (img, color_type, depth) {
      (Gray(g), _, _) => {
        let off = g.pix_offset(b.min.x, y)
        for x = 0; x < w; x = x + 1 {
          c0[x] = g.pix[off + x]
        }
      }
      (Gray16(g), _, _) => {
        let off = g.pix_offset(b.min.x, y)
        for i = 0; i < w * 2; i = i + 1 {
          c0[i] = g.pix[off + i]
        }
      }
      (Paletted(p), _, d) => {
        let off = p.pix_offset(b.min.x, y)
        let pal_len = p.palette.length()
        if d == 8 {
          for x = 0; x < w; x = x + 1 {
            let idx = p.pix[off + x].to_int()
            if idx >= pal_len {
              raise PngError(Format("palette index out of range"))
            }
            c0[x] = p.pix[off + x]
          }
        } else {
          c0.fill(b'\x00')
          let per_byte = 8 / d
          for x = 0; x < w; x = x + 1 {
            let idx = p.pix[off + x].to_int()
            if idx >= pal_len {
              raise PngError(Format("palette index out of range"))
            }
            let byte_i = x / per_byte
            let shift = 8 - d * (x % per_byte + 1)
            c0[byte_i] = (c0[byte_i].to_int() | (idx << shift)).to_byte()
          }
        }
      }
      (NRGBA(n), CT_TRUE_COLOR_ALPHA, 8) => {
        let off = n.pix_offset(b.min.x, y)
        for i = 0; i < w * 4; i = i + 1 {
          c0[i] = n.pix[off + i]
        }
      }
      (NRGBA(n), CT_TRUE_COLOR, 8) => {
        let off = n.pix_offset(b.min.x, y)
        for x = 0; x < w; x = x + 1 {
          c0[x * 3] = n.pix[off + x * 4]
          c0[x * 3 + 1] = n.pix[off + x * 4 + 1]
          c0[x * 3 + 2] = n.pix[off + x * 4 + 2]
        }
      }
      (RGBA(r), CT_TRUE_COLOR, 8) => {
        let off = r.pix_offset(b.min.x, y)
        for x = 0; x < w; x = x + 1 {
          c0[x * 3] = r.pix[off + x * 4]
          c0[x * 3 + 1] = r.pix[off + x * 4 + 1]
          c0[x * 3 + 2] = r.pix[off + x * 4 + 2]
        }
      }
      (NRGBA64(n), CT_TRUE_COLOR_ALPHA, 16) => {
        let off = n.pix_offset(b.min.x, y)
        for i = 0; i < w * 8; i = i + 1 {
          c0[i] = n.pix[off + i]
        }
      }
      (NRGBA64(n), CT_TRUE_COLOR, 16) => {
        let off = n.pix_offset(b.min.x, y)
        for x = 0; x < w; x = x + 1 {
          for k = 0; k < 6; k = k + 1 {
            c0[x * 6 + k] = n.pix[off + x * 8 + k]
          }
        }
      }
      (RGBA64(r), CT_TRUE_COLOR, 16) => {
        let off = r.pix_offset(b.min.x, y)
        for x = 0; x < w; x = x + 1 {
          for k = 0; k < 6; k = k + 1 {
            c0[x * 6 + k] = r.pix[off + x * 8 + k]
          }
        }
      }
      (_, CT_TRUE_COLOR, 8) =>
        for x = 0; x < w; x = x + 1 {
          let c = img.rgba_at(b.min.x + x, y)
          c0[x * 3] = c.r
          c0[x * 3 + 1] = c.g
          c0[x * 3 + 2] = c.b
        }
      (_, CT_TRUE_COLOR_ALPHA, 8) =>
        for x = 0; x < w; x = x + 1 {
          let c = img.rgba64_at(b.min.x + x, y).to_nrgba()
          c0[x * 4] = c.r
          c0[x * 4 + 1] = c.g
          c0[x * 4 + 2] = c.b
          c0[x * 4 + 3] = c.a
        }
      (_, CT_TRUE_COLOR, 16) =>
        for x = 0; x < w; x = x + 1 {
          let c = img.rgba64_at(b.min.x + x, y)
          c0[x * 6] = (c.r.to_uint() >> 8).to_byte()
          c0[x * 6 + 1] = c.r.to_byte()
          c0[x * 6 + 2] = (c.g.to_uint() >> 8).to_byte()
          c0[x * 6 + 3] = c.g.to_byte()
          c0[x * 6 + 4] = (c.b.to_uint() >> 8).to_byte()
          c0[x * 6 + 5] = c.b.to_byte()
        }
      (_, CT_TRUE_COLOR_ALPHA, 16) =>
        for x = 0; x < w; x = x + 1 {
          let c = img.rgba64_at(b.min.x + x, y).to_nrgba64()
          c0[x * 8] = (c.r.to_uint() >> 8).to_byte()
          c0[x * 8 + 1] = c.r.to_byte()
          c0[x * 8 + 2] = (c.g.to_uint() >> 8).to_byte()
          c0[x * 8 + 3] = c.g.to_byte()
          c0[x * 8 + 4] = (c.b.to_uint() >> 8).to_byte()
          c0[x * 8 + 5] = c.b.to_byte()
          c0[x * 8 + 6] = (c.a.to_uint() >> 8).to_byte()
          c0[x * 8 + 7] = c.a.to_byte()
        }
      _ => ()
    }
    let ft = if do_filter {
      choose_filter(cr, pr, row_bytes, bpp)
    } else {
      FT_NONE
    }
    raw.write_byte(ft.to_byte())
    let chosen = cr[ft]
    for i = 0; i < row_bytes; i = i + 1 {
      raw.write_byte(chosen[i])
    }
    // Swap pr with cr[0] (previous unfiltered row) when filtering is active
    if do_filter {
      let tmp = pr
      pr = cr[0]
      cr[0] = tmp
    }
  }
  let strategy : @flate.Strategy = match level {
    NoCompression => Standard(level=0)
    BestSpeed => Standard(level=1)
    Default => Standard(level=6)
    BestCompression => Standard(level=9)
  }
  let compressed = @zlib.compress(raw.to_bytes(), strategy~)
  write_chunk(out, b"IDAT", compressed)
  write_chunk(out, b"IEND", b"")
  out.to_bytes()
}
