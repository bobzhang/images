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
priv struct InterlaceScan {
  x_factor : Int32
  y_factor : Int32
  x_offset : Int32
  y_offset : Int32
}

///|
let adam7 : FixedArray[InterlaceScan] = [
  { x_factor: 8, y_factor: 8, x_offset: 0, y_offset: 0, },
  { x_factor: 8, y_factor: 8, x_offset: 4, y_offset: 0, },
  { x_factor: 4, y_factor: 8, x_offset: 0, y_offset: 4, },
  { x_factor: 4, y_factor: 4, x_offset: 2, y_offset: 0, },
  { x_factor: 2, y_factor: 4, x_offset: 0, y_offset: 2, },
  { x_factor: 2, y_factor: 2, x_offset: 1, y_offset: 0, },
  { x_factor: 1, y_factor: 2, x_offset: 0, y_offset: 1, },
]

///|
priv struct IhdrInfo {
  width : Int32
  height : Int32
  depth : Int32
  color_type : Int32
  interlace : Int32
  bits_per_pixel : Int32
  bytes_per_pixel : Int32
}

///|
fn parse_ihdr(data : BytesView) -> IhdrInfo raise PngError {
  guard data.length() == 13 else { raise PngError(Format("bad IHDR length")) }
  let w_u = read_u32_be(data, 0)
  let h_u = read_u32_be(data, 4)
  if w_u == 0U || h_u == 0U || w_u > 0x7FFF_FFFFU || h_u > 0x7FFF_FFFFU {
    raise PngError(Format("invalid dimensions"))
  }
  let width = w_u.reinterpret_as_int()
  let height = h_u.reinterpret_as_int()
  let depth = data[8].to_int()
  let color_type = data[9].to_int()
  let compression = data[10].to_int()
  let filter_method = data[11].to_int()
  let interlace = data[12].to_int()
  guard compression == 0 else {
    raise PngError(Unsupported("compression method"))
  }
  guard filter_method == 0 else { raise PngError(Unsupported("filter method")) }
  guard interlace == 0 || interlace == 1 else {
    raise PngError(Format("invalid interlace method"))
  }
  let bits_per_pixel = match (color_type, depth) {
    (CT_GRAYSCALE, 1 | 2 | 4 | 8 | 16) => depth
    (CT_TRUE_COLOR, 8) => 24
    (CT_TRUE_COLOR, 16) => 48
    (CT_PALETTED, 1 | 2 | 4 | 8) => depth
    (CT_GRAYSCALE_ALPHA, 8) => 16
    (CT_GRAYSCALE_ALPHA, 16) => 32
    (CT_TRUE_COLOR_ALPHA, 8) => 32
    (CT_TRUE_COLOR_ALPHA, 16) => 64
    _ =>
      raise PngError(Unsupported("bit depth \{depth} color type \{color_type}"))
  }
  let bytes_per_pixel = (bits_per_pixel + 7) / 8
  {
    width,
    height,
    depth,
    color_type,
    interlace,
    bits_per_pixel,
    bytes_per_pixel,
  }
}

///|
fn check_signature(input : BytesView) -> Unit raise PngError {
  if input.length() < 8 {
    raise PngError(Format("not a PNG file"))
  }
  for i = 0; i < 8; i = i + 1 {
    if input[i] != png_signature[i] {
      raise PngError(Format("not a PNG file"))
    }
  }
}

///|
fn config_color_model(ihdr : IhdrInfo, has_trns : Bool) -> @images.ColorModel {
  match (ihdr.color_type, ihdr.depth) {
    (CT_GRAYSCALE, 16) => if has_trns { NRGBA64 } else { Gray16 }
    (CT_GRAYSCALE, _) => if has_trns { NRGBA } else { Gray }
    (CT_TRUE_COLOR, 16) => if has_trns { NRGBA64 } else { RGBA64 }
    (CT_TRUE_COLOR, _) => if has_trns { NRGBA } else { RGBA }
    (CT_PALETTED, _) => Paletted
    (CT_GRAYSCALE_ALPHA, 16) => NRGBA64
    (CT_GRAYSCALE_ALPHA, _) => NRGBA
    (CT_TRUE_COLOR_ALPHA, 16) => NRGBA64
    (CT_TRUE_COLOR_ALPHA, _) => NRGBA
    _ => NRGBA
  }
}

///|
/// Decode only the color model and dimensions of a PNG image without
/// decompressing the pixel data.
pub fn decode_config(input : BytesView) -> @images.Config raise PngError {
  check_signature(input)
  let mut pos = 8
  let len = input.length()
  let mut ihdr_opt : IhdrInfo? = None
  let mut has_plte = false
  let mut plte_entries = 0
  let mut has_trns = false
  while pos < len {
    if len - pos < 12 {
      raise PngError(Format("truncated chunk header"))
    }
    let clen_u = read_u32_be(input, pos)
    if clen_u > 0x7FFF_FFFFU {
      raise PngError(Format("chunk length overflow"))
    }
    let clen = clen_u.reinterpret_as_int()
    if clen > len - pos - 12 {
      raise PngError(Format("truncated chunk data"))
    }
    let type_and_data = input[pos + 4:pos + 8 + clen]
    let expected_crc = read_u32_be(input, pos + 8 + clen)
    if crc32_update(0U, type_and_data) != expected_crc {
      raise PngError(Format("invalid checksum"))
    }
    let ctype = read_u32_be(input, pos + 4)
    let cdata = input[pos + 8:pos + 8 + clen]
    pos += 12 + clen
    match ihdr_opt {
      None => {
        guard ctype == 0x49484452U else {
          raise PngError(Format("missing IHDR chunk"))
        }
        let info = parse_ihdr(cdata)
        ihdr_opt = Some(info)
        if info.color_type == CT_GRAYSCALE_ALPHA ||
          info.color_type == CT_TRUE_COLOR_ALPHA {
          return {
            width: info.width,
            height: info.height,
            color_model: config_color_model(info, false),
          }
        }
      }
      Some(info) =>
        if ctype == 0x49484452U {
          raise PngError(Format("duplicate IHDR chunk"))
        } else if ctype == 0x504C5445U { // PLTE
          if has_plte ||
            has_trns ||
            info.color_type == CT_GRAYSCALE ||
            info.color_type == CT_GRAYSCALE_ALPHA {
            raise PngError(Format("unexpected PLTE chunk"))
          }
          let max_entries = if info.color_type == CT_PALETTED {
            1 << info.depth
          } else {
            256
          }
          if clen == 0 || clen % 3 != 0 || clen / 3 > max_entries {
            raise PngError(Format("bad PLTE length"))
          }
          has_plte = true
          plte_entries = clen / 3
        } else if ctype == 0x74524E53U { // tRNS
          if has_trns {
            raise PngError(Format("unexpected tRNS chunk"))
          }
          match info.color_type {
            CT_GRAYSCALE =>
              if clen != 2 {
                raise PngError(Format("bad tRNS length"))
              }
            CT_TRUE_COLOR =>
              if clen != 6 {
                raise PngError(Format("bad tRNS length"))
              }
            CT_PALETTED =>
              if !has_plte {
                raise PngError(Format("tRNS before PLTE"))
              } else if clen > plte_entries {
                raise PngError(Format("bad tRNS length"))
              }
            _ => raise PngError(Format("tRNS not allowed for color type"))
          }
          has_trns = true
        } else if ctype == 0x49444154U || ctype == 0x49454E44U { // IDAT or IEND
          if info.color_type == CT_PALETTED && !has_plte {
            raise PngError(Format("missing PLTE chunk"))
          }
          return {
            width: info.width,
            height: info.height,
            color_model: config_color_model(info, has_trns),
          }
        } else if (ctype & 0x2000_0000U) == 0U {
          raise PngError(Unsupported("unknown critical chunk"))
        }
    }
  }
  raise PngError(Format("unexpected EOF"))
}

///|
fn expected_raw_size(ihdr : IhdrInfo) -> Int32 raise PngError {
  let mut total : Int64 = 0L
  if ihdr.interlace == 0 {
    let row_bytes = (
        ihdr.bits_per_pixel.to_int64() * ihdr.width.to_int64() + 7L
      ) /
      8L
    total = (1L + row_bytes) * ihdr.height.to_int64()
  } else {
    for p = 0; p < 7; p = p + 1 {
      let s = adam7[p]
      let pw = (
          ihdr.width.to_int64() -
          s.x_offset.to_int64() +
          s.x_factor.to_int64() -
          1L
        ) /
        s.x_factor.to_int64()
      let ph = (
          ihdr.height.to_int64() -
          s.y_offset.to_int64() +
          s.y_factor.to_int64() -
          1L
        ) /
        s.y_factor.to_int64()
      if pw > 0L && ph > 0L {
        let row_bytes = (ihdr.bits_per_pixel.to_int64() * pw + 7L) / 8L
        total += (1L + row_bytes) * ph
      }
    }
  }
  if total > 0x3FFF_FF00L {
    raise PngError(
      Format("decompressed image data exceeds maximum buffer size"),
    )
  }
  total.to_int()
}

///|
fn unfilter_row(
  ft : Int32,
  cdat : FixedArray[Byte],
  pdat : FixedArray[Byte],
  len : Int32,
  bpp : Int32,
) -> Unit raise PngError {
  match ft {
    FT_NONE => ()
    FT_SUB =>
      for i = bpp; i < len; i = i + 1 {
        cdat.unsafe_set(
          i,
          ((cdat.unsafe_get(i).to_int() + cdat.unsafe_get(i - bpp).to_int()) &
          0xFF).to_byte(),
        )
      }
    FT_UP =>
      for i = 0; i < len; i = i + 1 {
        cdat.unsafe_set(
          i,
          ((cdat.unsafe_get(i).to_int() + pdat.unsafe_get(i).to_int()) & 0xFF).to_byte(),
        )
      }
    FT_AVERAGE => {
      for i = 0; i < bpp; i = i + 1 {
        let avg = pdat.unsafe_get(i).to_int() / 2
        cdat.unsafe_set(
          i,
          ((cdat.unsafe_get(i).to_int() + avg) & 0xFF).to_byte(),
        )
      }
      for i = bpp; i < len; i = i + 1 {
        let avg = (
            cdat.unsafe_get(i - bpp).to_int() + pdat.unsafe_get(i).to_int()
          ) /
          2
        cdat.unsafe_set(
          i,
          ((cdat.unsafe_get(i).to_int() + avg) & 0xFF).to_byte(),
        )
      }
    }
    FT_PAETH => filter_paeth_decode(cdat, pdat, len, bpp)
    _ => raise PngError(Format("bad filter type \{ft}"))
  }
}

///|
fn decode_pass(
  raw : Bytes,
  raw_pos : Ref[Int32],
  ihdr : IhdrInfo,
  pw : Int32,
  ph : Int32,
  trns : BytesView?,
  palette : @color.Palette?,
) -> @images.Image raise PngError {
  let row_bytes = ((ihdr.bits_per_pixel.to_int64() * pw.to_int64() + 7L) / 8L).to_int()
  let bpp = ihdr.bytes_per_pixel
  let mut cr = FixedArray::make(row_bytes, b'\x00')
  let mut pr = FixedArray::make(row_bytes, b'\x00')
  let bounds = @images.rect(0, 0, pw, ph)
  let has_trns = match trns {
    Some(_) => true
    None => false
  }
  let (trns_r, trns_g, trns_b) = match trns {
    Some(t) =>
      if ihdr.color_type == CT_GRAYSCALE && t.length() == 2 {
        (read_u16_be(t, 0), 0U, 0U)
      } else if ihdr.color_type == CT_TRUE_COLOR && t.length() == 6 {
        (read_u16_be(t, 0), read_u16_be(t, 2), read_u16_be(t, 4))
      } else {
        (0U, 0U, 0U)
      }
    None => (0U, 0U, 0U)
  }
  let dst : @images.Image = match (ihdr.color_type, ihdr.depth) {
    (CT_GRAYSCALE, 16) =>
      if has_trns {
        NRGBA64(@images.NRGBA64::new(bounds))
      } else {
        Gray16(@images.Gray16::new(bounds))
      }
    (CT_GRAYSCALE, _) =>
      if has_trns {
        NRGBA(@images.NRGBA::new(bounds))
      } else {
        Gray(@images.Gray::new(bounds))
      }
    (CT_TRUE_COLOR, 16) =>
      if has_trns {
        NRGBA64(@images.NRGBA64::new(bounds))
      } else {
        RGBA64(@images.RGBA64::new(bounds))
      }
    (CT_TRUE_COLOR, _) =>
      if has_trns {
        NRGBA(@images.NRGBA::new(bounds))
      } else {
        RGBA(@images.RGBA::new(bounds))
      }
    (CT_PALETTED, _) =>
      match palette {
        Some(pal) => Paletted(@images.Paletted::new(bounds, pal))
        None => raise PngError(Format("missing PLTE chunk"))
      }
    (CT_GRAYSCALE_ALPHA, 16) => NRGBA64(@images.NRGBA64::new(bounds))
    (CT_GRAYSCALE_ALPHA, _) => NRGBA(@images.NRGBA::new(bounds))
    (CT_TRUE_COLOR_ALPHA, 16) => NRGBA64(@images.NRGBA64::new(bounds))
    (CT_TRUE_COLOR_ALPHA, _) => NRGBA(@images.NRGBA::new(bounds))
    _ => raise PngError(Unsupported("color type"))
  }
  for y = 0; y < ph; y = y + 1 {
    let pos = raw_pos.val
    if pos + 1 + row_bytes > raw.length() {
      raise PngError(Format("not enough image data"))
    }
    let ft = raw[pos].to_int()
    for i = 0; i < row_bytes; i = i + 1 {
      cr.unsafe_set(i, raw[pos + 1 + i])
    }
    raw_pos.val = pos + 1 + row_bytes
    unfilter_row(ft, cr, pr, row_bytes, bpp)
    match (ihdr.color_type, ihdr.depth, dst) {
      (CT_GRAYSCALE, 1, Gray(img)) => {
        let mut x = 0
        for i = 0; i < row_bytes; i = i + 1 {
          let mut b = cr[i].to_int()
          for _k = 0; _k < 8 && x < pw; _k = _k + 1 {
            let v = if (b & 0x80) != 0 { b'\xFF' } else { b'\x00' }
            img.pix[y * img.stride + x] = v
            b = b << 1
            x += 1
          }
        }
      }
      (CT_GRAYSCALE, 2, Gray(img)) => {
        let mut x = 0
        for i = 0; i < row_bytes; i = i + 1 {
          let mut b = cr[i].to_int()
          for _k = 0; _k < 4 && x < pw; _k = _k + 1 {
            let v = (((b >> 6) & 0x03) * 0x55).to_byte()
            img.pix[y * img.stride + x] = v
            b = b << 2
            x += 1
          }
        }
      }
      (CT_GRAYSCALE, 4, Gray(img)) => {
        let mut x = 0
        for i = 0; i < row_bytes; i = i + 1 {
          let mut b = cr[i].to_int()
          for _k = 0; _k < 2 && x < pw; _k = _k + 1 {
            let v = (((b >> 4) & 0x0F) * 0x11).to_byte()
            img.pix[y * img.stride + x] = v
            b = b << 4
            x += 1
          }
        }
      }
      (CT_GRAYSCALE, 8, Gray(img)) => {
        let off = y * img.stride
        for x = 0; x < pw; x = x + 1 {
          img.pix[off + x] = cr[x]
        }
      }
      (CT_GRAYSCALE, 16, Gray16(img)) => {
        let off = y * img.stride
        for i = 0; i < pw * 2; i = i + 1 {
          img.pix[off + i] = cr[i]
        }
      }
      (CT_GRAYSCALE, 1 | 2 | 4 | 8, NRGBA(img)) => {
        let off = y * img.stride
        let mask_val = (1U << ihdr.depth) - 1U
        let scale = 255U / mask_val
        let per_byte = 8 / ihdr.depth
        let mut x = 0
        for i = 0; i < row_bytes; i = i + 1 {
          let b = cr[i].to_uint()
          for k = 0; k < per_byte && x < pw; k = k + 1 {
            let shift = 8 - ihdr.depth * (k + 1)
            let sample = (b >> shift) & mask_val
            let g8 = (sample * scale).to_byte()
            let a8 = if sample == trns_r { b'\x00' } else { b'\xFF' }
            let o = off + x * 4
            img.pix[o] = g8
            img.pix[o + 1] = g8
            img.pix[o + 2] = g8
            img.pix[o + 3] = a8
            x += 1
          }
        }
      }
      (CT_GRAYSCALE, 16, NRGBA64(img)) => {
        let off = y * img.stride
        for x = 0; x < pw; x = x + 1 {
          let hi = cr[x * 2]
          let lo = cr[x * 2 + 1]
          let v = (hi.to_uint() << 8) | lo.to_uint()
          let a = if v == trns_r { b'\x00' } else { b'\xFF' }
          let o = off + x * 8
          img.pix[o] = hi
          img.pix[o + 1] = lo
          img.pix[o + 2] = hi
          img.pix[o + 3] = lo
          img.pix[o + 4] = hi
          img.pix[o + 5] = lo
          img.pix[o + 6] = a
          img.pix[o + 7] = a
        }
      }
      (CT_TRUE_COLOR, 8, RGBA(img)) => {
        let off = y * img.stride
        for x = 0; x < pw; x = x + 1 {
          let o = off + x * 4
          let s = x * 3
          img.pix[o] = cr[s]
          img.pix[o + 1] = cr[s + 1]
          img.pix[o + 2] = cr[s + 2]
          img.pix[o + 3] = b'\xFF'
        }
      }
      (CT_TRUE_COLOR, 8, NRGBA(img)) => {
        let off = y * img.stride
        for x = 0; x < pw; x = x + 1 {
          let o = off + x * 4
          let s = x * 3
          let r = cr[s]
          let g = cr[s + 1]
          let b = cr[s + 2]
          img.pix[o] = r
          img.pix[o + 1] = g
          img.pix[o + 2] = b
          img.pix[o + 3] = if r.to_uint() == trns_r &&
            g.to_uint() == trns_g &&
            b.to_uint() == trns_b {
            b'\x00'
          } else {
            b'\xFF'
          }
        }
      }
      (CT_TRUE_COLOR, 16, RGBA64(img)) => {
        let off = y * img.stride
        for x = 0; x < pw; x = x + 1 {
          let o = off + x * 8
          let s = x * 6
          img.pix[o] = cr[s]
          img.pix[o + 1] = cr[s + 1]
          img.pix[o + 2] = cr[s + 2]
          img.pix[o + 3] = cr[s + 3]
          img.pix[o + 4] = cr[s + 4]
          img.pix[o + 5] = cr[s + 5]
          img.pix[o + 6] = b'\xFF'
          img.pix[o + 7] = b'\xFF'
        }
      }
      (CT_TRUE_COLOR, 16, NRGBA64(img)) => {
        let off = y * img.stride
        for x = 0; x < pw; x = x + 1 {
          let o = off + x * 8
          let s = x * 6
          let r = (cr[s].to_uint() << 8) | cr[s + 1].to_uint()
          let g = (cr[s + 2].to_uint() << 8) | cr[s + 3].to_uint()
          let b = (cr[s + 4].to_uint() << 8) | cr[s + 5].to_uint()
          let a = if r == trns_r && g == trns_g && b == trns_b {
            b'\x00'
          } else {
            b'\xFF'
          }
          img.pix[o] = cr[s]
          img.pix[o + 1] = cr[s + 1]
          img.pix[o + 2] = cr[s + 2]
          img.pix[o + 3] = cr[s + 3]
          img.pix[o + 4] = cr[s + 4]
          img.pix[o + 5] = cr[s + 5]
          img.pix[o + 6] = a
          img.pix[o + 7] = a
        }
      }
      (CT_PALETTED, depth, Paletted(img)) => {
        let off = y * img.stride
        let pal_len = img.palette.length()
        if depth == 8 {
          for x = 0; x < pw; x = x + 1 {
            let idx = cr[x].to_int()
            if idx >= pal_len {
              raise PngError(Format("palette index out of range"))
            }
            img.pix[off + x] = cr[x]
          }
        } else {
          let per_byte = 8 / depth
          let mask = (1 << depth) - 1
          let mut x = 0
          for i = 0; i < row_bytes; i = i + 1 {
            let b = cr[i].to_int()
            for k = 0; k < per_byte && x < pw; k = k + 1 {
              let shift = 8 - depth * (k + 1)
              let idx = (b >> shift) & mask
              if idx >= pal_len {
                raise PngError(Format("palette index out of range"))
              }
              img.pix[off + x] = idx.to_byte()
              x += 1
            }
          }
        }
      }
      (CT_GRAYSCALE_ALPHA, 8, NRGBA(img)) => {
        let off = y * img.stride
        for x = 0; x < pw; x = x + 1 {
          let g = cr[x * 2]
          let a = cr[x * 2 + 1]
          let o = off + x * 4
          img.pix[o] = g
          img.pix[o + 1] = g
          img.pix[o + 2] = g
          img.pix[o + 3] = a
        }
      }
      (CT_GRAYSCALE_ALPHA, 16, NRGBA64(img)) => {
        let off = y * img.stride
        for x = 0; x < pw; x = x + 1 {
          let o = off + x * 8
          let s = x * 4
          img.pix[o] = cr[s]
          img.pix[o + 1] = cr[s + 1]
          img.pix[o + 2] = cr[s]
          img.pix[o + 3] = cr[s + 1]
          img.pix[o + 4] = cr[s]
          img.pix[o + 5] = cr[s + 1]
          img.pix[o + 6] = cr[s + 2]
          img.pix[o + 7] = cr[s + 3]
        }
      }
      (CT_TRUE_COLOR_ALPHA, 8, NRGBA(img)) => {
        let off = y * img.stride
        for i = 0; i < pw * 4; i = i + 1 {
          img.pix[off + i] = cr[i]
        }
      }
      (CT_TRUE_COLOR_ALPHA, 16, NRGBA64(img)) => {
        let off = y * img.stride
        for i = 0; i < pw * 8; i = i + 1 {
          img.pix[off + i] = cr[i]
        }
      }
      _ => raise PngError(Unsupported("color format combination"))
    }
    let tmp = pr
    pr = cr
    cr = tmp
  }
  dst
}

///|
fn merge_adam7_pass(
  full : @images.Image,
  pass_img : @images.Image,
  s : InterlaceScan,
) -> Unit {
  let pb = pass_img.bounds()
  let pw = pb.dx()
  let ph = pb.dy()
  match (full, pass_img) {
    (Gray(d), Gray(p)) =>
      for y = 0; y < ph; y = y + 1 {
        let dy = y * s.y_factor + s.y_offset
        for x = 0; x < pw; x = x + 1 {
          d.pix[dy * d.stride + x * s.x_factor + s.x_offset] = p.pix[y *
            p.stride +
            x]
        }
      }
    (Gray16(d), Gray16(p)) =>
      for y = 0; y < ph; y = y + 1 {
        let dy = y * s.y_factor + s.y_offset
        for x = 0; x < pw; x = x + 1 {
          let doff = dy * d.stride + (x * s.x_factor + s.x_offset) * 2
          let poff = y * p.stride + x * 2
          d.pix[doff] = p.pix[poff]
          d.pix[doff + 1] = p.pix[poff + 1]
        }
      }
    (Paletted(d), Paletted(p)) =>
      for y = 0; y < ph; y = y + 1 {
        let dy = y * s.y_factor + s.y_offset
        for x = 0; x < pw; x = x + 1 {
          d.pix[dy * d.stride + x * s.x_factor + s.x_offset] = p.pix[y *
            p.stride +
            x]
        }
      }
    (RGBA(d), RGBA(p)) =>
      for y = 0; y < ph; y = y + 1 {
        let dy = y * s.y_factor + s.y_offset
        for x = 0; x < pw; x = x + 1 {
          let doff = dy * d.stride + (x * s.x_factor + s.x_offset) * 4
          let poff = y * p.stride + x * 4
          d.pix[doff] = p.pix[poff]
          d.pix[doff + 1] = p.pix[poff + 1]
          d.pix[doff + 2] = p.pix[poff + 2]
          d.pix[doff + 3] = p.pix[poff + 3]
        }
      }
    (NRGBA(d), NRGBA(p)) =>
      for y = 0; y < ph; y = y + 1 {
        let dy = y * s.y_factor + s.y_offset
        for x = 0; x < pw; x = x + 1 {
          let doff = dy * d.stride + (x * s.x_factor + s.x_offset) * 4
          let poff = y * p.stride + x * 4
          d.pix[doff] = p.pix[poff]
          d.pix[doff + 1] = p.pix[poff + 1]
          d.pix[doff + 2] = p.pix[poff + 2]
          d.pix[doff + 3] = p.pix[poff + 3]
        }
      }
    (RGBA64(d), RGBA64(p)) =>
      for y = 0; y < ph; y = y + 1 {
        let dy = y * s.y_factor + s.y_offset
        for x = 0; x < pw; x = x + 1 {
          let doff = dy * d.stride + (x * s.x_factor + s.x_offset) * 8
          let poff = y * p.stride + x * 8
          for k = 0; k < 8; k = k + 1 {
            d.pix[doff + k] = p.pix[poff + k]
          }
        }
      }
    (NRGBA64(d), NRGBA64(p)) =>
      for y = 0; y < ph; y = y + 1 {
        let dy = y * s.y_factor + s.y_offset
        for x = 0; x < pw; x = x + 1 {
          let doff = dy * d.stride + (x * s.x_factor + s.x_offset) * 8
          let poff = y * p.stride + x * 8
          for k = 0; k < 8; k = k + 1 {
            d.pix[doff + k] = p.pix[poff + k]
          }
        }
      }
    _ => ()
  }
}

///|
/// Decode a PNG image from `input`.
///
/// `max_pixels` guards against decompression bombs (defaults to 64M pixels).
pub fn decode(
  input : BytesView,
  max_pixels~ : Int32 = DEFAULT_MAX_PIXELS,
) -> @images.Image raise PngError {
  guard max_pixels > 0 else {
    raise PngError(Format("max_pixels must be positive"))
  }
  check_signature(input)
  let mut pos = 8
  let len = input.length()
  let mut ihdr_opt : IhdrInfo? = None
  let mut plte_raw : BytesView? = None
  let mut trns_raw : BytesView? = None
  let idat_buf = @buffer.Buffer(capacity=1024)
  let mut seen_idat = false
  let mut finished_idat = false
  let mut seen_iend = false
  while pos < len && !seen_iend {
    if len - pos < 12 {
      raise PngError(Format("truncated chunk header"))
    }
    let clen_u = read_u32_be(input, pos)
    if clen_u > 0x7FFF_FFFFU {
      raise PngError(Format("chunk length overflow"))
    }
    let clen = clen_u.reinterpret_as_int()
    if clen > len - pos - 12 {
      raise PngError(Format("truncated chunk data"))
    }
    let type_and_data = input[pos + 4:pos + 8 + clen]
    let expected_crc = read_u32_be(input, pos + 8 + clen)
    if crc32_update(0U, type_and_data) != expected_crc {
      raise PngError(Format("invalid checksum"))
    }
    let ctype = read_u32_be(input, pos + 4)
    let cdata = input[pos + 8:pos + 8 + clen]
    pos += 12 + clen
    match ihdr_opt {
      None => {
        guard ctype == 0x49484452U else {
          raise PngError(Format("missing IHDR chunk"))
        }
        let info = parse_ihdr(cdata)
        if info.width.to_int64() * info.height.to_int64() >
          max_pixels.to_int64() {
          raise PngError(Format("image dimensions exceed max_pixels limit"))
        }
        ihdr_opt = Some(info)
      }
      Some(info) =>
        if ctype == 0x49484452U { // duplicate IHDR
          raise PngError(Format("duplicate IHDR chunk"))
        } else if ctype == 0x504C5445U { // PLTE
          if seen_idat ||
            plte_raw is Some(_) ||
            trns_raw is Some(_) ||
            info.color_type == CT_GRAYSCALE ||
            info.color_type == CT_GRAYSCALE_ALPHA {
            raise PngError(Format("unexpected PLTE chunk"))
          }
          let max_entries = if info.color_type == CT_PALETTED {
            1 << info.depth
          } else {
            256
          }
          if clen == 0 || clen % 3 != 0 || clen / 3 > max_entries {
            raise PngError(Format("bad PLTE length"))
          }
          plte_raw = Some(cdata)
        } else if ctype == 0x74524E53U { // tRNS
          if seen_idat || trns_raw is Some(_) {
            raise PngError(Format("unexpected tRNS chunk"))
          }
          match info.color_type {
            CT_GRAYSCALE =>
              if clen != 2 {
                raise PngError(Format("bad tRNS length"))
              }
            CT_TRUE_COLOR =>
              if clen != 6 {
                raise PngError(Format("bad tRNS length"))
              }
            CT_PALETTED =>
              match plte_raw {
                None => raise PngError(Format("tRNS before PLTE"))
                Some(p) =>
                  if clen > p.length() / 3 {
                    raise PngError(Format("bad tRNS length"))
                  }
              }
            _ => raise PngError(Format("tRNS not allowed for color type"))
          }
          trns_raw = Some(cdata)
        } else if ctype == 0x49444154U { // IDAT
          if finished_idat {
            raise PngError(Format("non-contiguous IDAT chunk"))
          }
          seen_idat = true
          idat_buf.write_bytesview(cdata)
        } else if ctype == 0x49454E44U { // IEND
          if clen != 0 {
            raise PngError(Format("bad IEND length"))
          }
          if !seen_idat {
            raise PngError(Format("missing IDAT chunk"))
          }
          seen_iend = true
        } else {
          if seen_idat {
            finished_idat = true
          }
          // Reject unknown critical chunks (bit 5 of first byte is 0)
          if (ctype & 0x2000_0000U) == 0U {
            raise PngError(Unsupported("unknown critical chunk"))
          }
        }
    }
  }
  guard seen_iend else { raise PngError(Format("missing IEND chunk")) }
  let ihdr = match ihdr_opt {
    Some(info) => info
    None => raise PngError(Format("missing IHDR chunk"))
  }
  let palette : @color.Palette? = if ihdr.color_type == CT_PALETTED {
    let pdata = match plte_raw {
      Some(p) => p
      None => raise PngError(Format("missing PLTE chunk"))
    }
    let n = pdata.length() / 3
    let cols : Array[@color.Color] = Array(capacity=n)
    for i = 0; i < n; i = i + 1 {
      let r = pdata[i * 3]
      let g = pdata[i * 3 + 1]
      let b = pdata[i * 3 + 2]
      match trns_raw {
        Some(t) if i < t.length() => cols.push(NRGBA({ r, g, b, a: t[i], }))
        _ => cols.push(RGBA({ r, g, b, a: b'\xFF', }))
      }
    }
    Some(@color.Palette::new(cols))
  } else {
    None
  }
  let expected_len = expected_raw_size(ihdr)
  // Guard decoded pixel buffer size against Int32/Wasm buffer limits before allocation.
  let out_bpp : Int64 = match
    (ihdr.color_type, ihdr.depth, trns_raw is Some(_)) {
    (CT_GRAYSCALE, 16, true) => 8L
    (CT_GRAYSCALE, 16, false) => 2L
    (CT_GRAYSCALE, _, true) => 4L
    (CT_GRAYSCALE, _, false) => 1L
    (CT_TRUE_COLOR, 16, _) => 8L
    (CT_TRUE_COLOR, _, _) => 4L
    (CT_PALETTED, _, _) => 1L
    (CT_GRAYSCALE_ALPHA, 16, _) => 8L
    (CT_GRAYSCALE_ALPHA, _, _) => 4L
    (CT_TRUE_COLOR_ALPHA, 16, _) => 8L
    (CT_TRUE_COLOR_ALPHA, _, _) => 4L
    _ => 8L
  }
  if ihdr.width.to_int64() * ihdr.height.to_int64() * out_bpp > 0x3FFF_FF00L {
    raise PngError(Format("decoded image exceeds maximum buffer size"))
  }
  let raw = @zlib.decompress(idat_buf.to_bytes(), max_output_bytes=expected_len) catch {
    err => raise PngError(Format("zlib: \{err.to_string()}"))
  }
  if raw.length() < expected_len {
    raise PngError(Format("not enough decompressed image data"))
  }
  let raw_pos : Ref[Int32] = { val: 0, }
  if ihdr.interlace == 0 {
    decode_pass(raw, raw_pos, ihdr, ihdr.width, ihdr.height, trns_raw, palette)
  } else {
    let full_bounds = @images.rect(0, 0, ihdr.width, ihdr.height)
    let has_trns = trns_raw is Some(_)
    let full : @images.Image = match (ihdr.color_type, ihdr.depth) {
      (CT_GRAYSCALE, 16) =>
        if has_trns {
          NRGBA64(@images.NRGBA64::new(full_bounds))
        } else {
          Gray16(@images.Gray16::new(full_bounds))
        }
      (CT_GRAYSCALE, _) =>
        if has_trns {
          NRGBA(@images.NRGBA::new(full_bounds))
        } else {
          Gray(@images.Gray::new(full_bounds))
        }
      (CT_TRUE_COLOR, 16) =>
        if has_trns {
          NRGBA64(@images.NRGBA64::new(full_bounds))
        } else {
          RGBA64(@images.RGBA64::new(full_bounds))
        }
      (CT_TRUE_COLOR, _) =>
        if has_trns {
          NRGBA(@images.NRGBA::new(full_bounds))
        } else {
          RGBA(@images.RGBA::new(full_bounds))
        }
      (CT_PALETTED, _) =>
        match palette {
          Some(pal) => Paletted(@images.Paletted::new(full_bounds, pal))
          None => raise PngError(Format("missing PLTE chunk"))
        }
      (CT_GRAYSCALE_ALPHA, 16) => NRGBA64(@images.NRGBA64::new(full_bounds))
      (CT_GRAYSCALE_ALPHA, _) => NRGBA(@images.NRGBA::new(full_bounds))
      (CT_TRUE_COLOR_ALPHA, 16) => NRGBA64(@images.NRGBA64::new(full_bounds))
      (CT_TRUE_COLOR_ALPHA, _) => NRGBA(@images.NRGBA::new(full_bounds))
      _ => raise PngError(Unsupported("color type"))
    }
    for p = 0; p < 7; p = p + 1 {
      let s = adam7[p]
      let pw = (ihdr.width - s.x_offset + s.x_factor - 1) / s.x_factor
      let ph = (ihdr.height - s.y_offset + s.y_factor - 1) / s.y_factor
      if pw > 0 && ph > 0 {
        let pass_img = decode_pass(
          raw, raw_pos, ihdr, pw, ph, trns_raw, palette,
        )
        merge_adam7_pass(full, pass_img, s)
      }
    }
    full
  }
}
