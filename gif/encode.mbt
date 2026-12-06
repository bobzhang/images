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
fn write_u16_le(out : @buffer.Buffer, v : Int32) -> Unit {
  out.write_byte((v & 0xFF).to_byte())
  out.write_byte(((v >> 8) & 0xFF).to_byte())
}

///|
fn encode_color_table(
  out : @buffer.Buffer,
  pal : @color.Palette,
) -> Int32 raise GifError {
  let n = pal.length()
  if n < 1 || n > 256 {
    raise GifError(Format("palette length \{n} out of range [1, 256]"))
  }
  let size_bits = log2_ceil_minus1(n)
  let padded = 1 << (size_bits + 1)
  for i = 0; i < padded; i = i + 1 {
    if i < n {
      let c = pal.at(i).to_rgba()
      out.write_byte(c.r)
      out.write_byte(c.g)
      out.write_byte(c.b)
    } else {
      out.write_byte(b'\x00')
      out.write_byte(b'\x00')
      out.write_byte(b'\x00')
    }
  }
  size_bits
}

///|
fn write_sub_blocks(out : @buffer.Buffer, data : Bytes) -> Unit {
  let len = data.length()
  let mut pos = 0
  while pos < len {
    let chunk = (len - pos).min(255)
    out.write_byte(chunk.to_byte())
    out.write_bytesview(data[pos:pos + chunk])
    pos += chunk
  }
  out.write_byte(b'\x00')
}

///|
/// Encode a single-frame GIF image.
///
/// If `img` is already `Paletted` with at most `num_colors` entries, it is
/// encoded directly; otherwise it is quantized to the Plan 9 palette (up to
/// `num_colors` entries in `[1, 256]`) with optional Floyd-Steinberg dithering.
pub fn encode(
  img : @images.Image,
  num_colors~ : Int32 = 256,
  dither~ : Bool = true,
) -> Bytes raise GifError {
  guard num_colors >= 1 && num_colors <= 256 else {
    raise GifError(Format("num_colors \{num_colors} out of range [1, 256]"))
  }
  let b = img.bounds()
  let paletted = match img {
    Paletted(p) if p.palette.length() >= 1 && p.palette.length() <= num_colors =>
      if p.rect.min.x == 0 && p.rect.min.y == 0 {
        p
      } else {
        {
          pix: p.pix,
          stride: p.stride,
          rect: @images.rect(0, 0, b.dx(), b.dy()),
          palette: p.palette,
        }
      }
    _ => {
      let base = @palette.plan9()
      let pal = if num_colors < base.length() {
        let cols : Array[@color.Color] = Array(capacity=num_colors)
        for i = 0; i < num_colors; i = i + 1 {
          cols.push(base.at(i))
        }
        @color.Palette::new(cols)
      } else {
        base
      }
      let dst = @images.Paletted::new(@images.rect(0, 0, b.dx(), b.dy()), pal)
      @draw.draw_paletted(dst, dst.rect, img, b.min, dither~)
      dst
    }
  }
  encode_all({
    images: [paletted],
    delays: [0],
    loop_count: -1,
    disposals: [],
    config: { width: b.dx(), height: b.dy(), color_model: Paletted, },
    background_index: b'\x00',
  })
}

///|
/// Encode a multi-frame `Gif` in GIF89a format.
pub fn encode_all(g : Gif) -> Bytes raise GifError {
  if g.images.is_empty() {
    raise GifError(Format("must provide at least one image"))
  }
  if g.delays.length() != g.images.length() {
    raise GifError(Format("mismatched images and delays lengths"))
  }
  if g.disposals.length() != 0 && g.disposals.length() != g.images.length() {
    raise GifError(Format("mismatched images and disposals lengths"))
  }
  if g.config.width < 0 || g.config.height < 0 {
    raise GifError(
      Format("invalid GIF dimensions \{g.config.width}x\{g.config.height}"),
    )
  }
  let width = if g.config.width > 0 {
    g.config.width
  } else {
    g.images[0].rect.max.x
  }
  let height = if g.config.height > 0 {
    g.config.height
  } else {
    g.images[0].rect.max.y
  }
  if width <= 0 || height <= 0 || width >= 65536 || height >= 65536 {
    raise GifError(Format("invalid GIF dimensions \{width}x\{height}"))
  }
  let out = @buffer.Buffer(capacity=1024)
  out.write_bytesview(b"GIF89a")
  write_u16_le(out, width)
  write_u16_le(out, height)
  // Use first frame's palette as Global Color Table
  let global_pal = g.images[0].palette
  let gct_buf = @buffer.Buffer(capacity=768)
  let g_bits = encode_color_table(gct_buf, global_pal)
  out.write_byte((F_COLOR_TABLE | g_bits).to_byte())
  out.write_byte(g.background_index)
  out.write_byte(b'\x00')
  out.write_bytesview(gct_buf.to_bytes())
  // NETSCAPE2.0 looping extension for animations when loop_count >= 0
  if g.images.length() > 1 && g.loop_count >= 0 {
    if g.loop_count >= 65536 {
      raise GifError(Format("loop_count out of range"))
    }
    out.write_bytesview(b"\x21\xff\x0bNETSCAPE2.0\x03\x01")
    write_u16_le(out, g.loop_count)
    out.write_byte(b'\x00')
  }
  for idx = 0; idx < g.images.length(); idx = idx + 1 {
    let pm = g.images[idx]
    let b = pm.rect
    if b.min.x < 0 ||
      b.min.y < 0 ||
      b.max.x > width ||
      b.max.y > height ||
      b.is_empty() {
      raise GifError(Format("frame bounds out of range"))
    }
    let delay = g.delays[idx]
    if delay < 0 || delay >= 65536 {
      raise GifError(Format("delay out of range"))
    }
    let disposal = if g.disposals.is_empty() {
      b'\x00'
    } else {
      g.disposals[idx]
    }
    // Find first transparent entry in this frame's palette
    let mut transparent_idx = -1
    for i = 0; i < pm.palette.length(); i = i + 1 {
      if pm.palette.at(i).to_rgba64().a == 0 {
        transparent_idx = i
        break
      }
    }
    // Graphic Control Extension
    if delay > 0 || disposal != b'\x00' || transparent_idx >= 0 {
      out.write_bytesview(b"\x21\xf9\x04")
      let mut flags = (disposal.to_int() & 0x07) << 2
      if transparent_idx >= 0 {
        flags = flags | GC_TRANSPARENT_COLOR_SET
      }
      out.write_byte(flags.to_byte())
      write_u16_le(out, delay)
      out.write_byte(
        if transparent_idx >= 0 {
          transparent_idx.to_byte()
        } else {
          b'\x00'
        },
      )
      out.write_byte(b'\x00')
    }
    // Image Descriptor
    out.write_byte(S_IMAGE_DESCRIPTOR)
    write_u16_le(out, b.min.x)
    write_u16_le(out, b.min.y)
    write_u16_le(out, b.dx())
    write_u16_le(out, b.dy())
    let same_pal = pm.palette == global_pal
    let lit_width = if same_pal {
      out.write_byte(b'\x00')
      (g_bits + 1).max(2)
    } else {
      let lct_buf = @buffer.Buffer(capacity=768)
      let l_bits = encode_color_table(lct_buf, pm.palette)
      out.write_byte((F_COLOR_TABLE | l_bits).to_byte())
      out.write_bytesview(lct_buf.to_bytes())
      (l_bits + 1).max(2)
    }
    out.write_byte(lit_width.to_byte())
    // Extract contiguous frame pixels (handles custom stride)
    let fw = b.dx()
    let fh = b.dy()
    let n_pix = fw.to_int64() * fh.to_int64()
    if n_pix > 0x3FFF_FF00L {
      raise GifError(Format("frame exceeds maximum buffer size"))
    }
    let pixels = FixedArray::make(n_pix.to_int(), b'\x00')
    let mut dst_i = 0
    for y = b.min.y; y < b.max.y; y = y + 1 {
      let row_off = pm.pix_offset(b.min.x, y)
      for x = 0; x < fw; x = x + 1 {
        pixels[dst_i] = pm.pix[row_off + x]
        dst_i += 1
      }
    }
    let compressed = @lzw.compress(
      Bytes::from_array(pixels),
      order=Lsb,
      lit_width~,
    ) catch {
      err => raise GifError(Format(err.to_string()))
    }
    write_sub_blocks(out, compressed)
  }
  out.write_byte(S_TRAILER)
  out.to_bytes()
}
