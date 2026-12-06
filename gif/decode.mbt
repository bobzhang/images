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
const F_COLOR_TABLE : Int32 = 1 << 7

///|
const F_INTERLACE : Int32 = 1 << 6

///|
const F_COLOR_TABLE_BITS_MASK : Int32 = 7

///|
const GC_TRANSPARENT_COLOR_SET : Int32 = 1

///|
const GC_DISPOSAL_METHOD_MASK : Int32 = 7 << 2

///|
const S_EXTENSION : Byte = b'\x21'

///|
const S_IMAGE_DESCRIPTOR : Byte = b'\x2C'

///|
const S_TRAILER : Byte = b'\x3B'

///|
const E_GRAPHIC_CONTROL : Byte = b'\xF9'

///|
const E_APPLICATION : Byte = b'\xFF'

///|
fn read_color_table(
  input : BytesView,
  pos : Ref[Int32],
  fields : Int32,
) -> @color.Palette raise GifError {
  let n = 1 << ((fields & F_COLOR_TABLE_BITS_MASK) + 1)
  let bytes_needed = n * 3
  if bytes_needed > input.length() - pos.val {
    raise GifError(Format("unexpected EOF reading color table"))
  }
  let cols : Array[@color.RGBA] = Array(capacity=n)
  let base = pos.val
  for i = 0; i < n; i = i + 1 {
    cols.push({
      r: input[base + i * 3],
      g: input[base + i * 3 + 1],
      b: input[base + i * 3 + 2],
      a: b'\xFF',
    })
  }
  pos.val = base + bytes_needed
  @color.Palette::from_rgba(cols)
}

///|
fn skip_sub_blocks(input : BytesView, pos : Ref[Int32]) -> Unit raise GifError {
  let len = input.length()
  while true {
    if pos.val >= len {
      raise GifError(Format("unexpected EOF in sub-block"))
    }
    let block_len = input[pos.val].to_int()
    pos.val += 1
    if block_len == 0 {
      return
    }
    if block_len > len - pos.val {
      raise GifError(Format("truncated sub-block"))
    }
    pos.val += block_len
  }
}

///|
fn read_sub_blocks(input : BytesView, pos : Ref[Int32]) -> Bytes raise GifError {
  let len = input.length()
  let out = @buffer.Buffer(capacity=256)
  while true {
    if pos.val >= len {
      raise GifError(Format("unexpected EOF in image data sub-block"))
    }
    let block_len = input[pos.val].to_int()
    pos.val += 1
    if block_len == 0 {
      break
    }
    if block_len > len - pos.val {
      raise GifError(Format("truncated image data sub-block"))
    }
    out.write_bytesview(input[pos.val:pos.val + block_len])
    pos.val += block_len
  }
  out.to_bytes()
}

///|
fn uninterlace(img : @images.Paletted) -> Unit {
  let w = img.rect.dx()
  let h = img.rect.dy()
  let n_pix = FixedArray::make(img.pix.length(), b'\x00')
  let mut src_row = 0
  let passes : FixedArray[(Int32, Int32)] = [(0, 8), (4, 8), (2, 4), (1, 2)]
  for pass in passes {
    let (start, step) = pass
    let mut y = start
    while y < h {
      let dst_off = y * img.stride
      let src_off = src_row * img.stride
      for x = 0; x < w; x = x + 1 {
        n_pix[dst_off + x] = img.pix[src_off + x]
      }
      src_row += 1
      y += step
    }
  }
  for i = 0; i < img.pix.length(); i = i + 1 {
    img.pix[i] = n_pix[i]
  }
}

///|
fn decode_header(
  input : BytesView,
  pos : Ref[Int32],
) -> (Int32, Int32, Byte, @color.Palette?) raise GifError {
  if input.length() < 13 {
    raise GifError(Format("unexpected EOF in header"))
  }
  let valid_sig = input[0] == b'G' &&
    input[1] == b'I' &&
    input[2] == b'F' &&
    input[3] == b'8' &&
    (input[4] == b'7' || input[4] == b'9') &&
    input[5] == b'a'
  if !valid_sig {
    raise GifError(Format("bad header"))
  }
  let width = read_u16_le(input, 6)
  let height = read_u16_le(input, 8)
  let fields = input[10].to_int()
  let has_gct = (fields & F_COLOR_TABLE) != 0
  let background_index = if has_gct { input[11] } else { b'\x00' }
  pos.val = 13
  let global_ct = if has_gct {
    Some(read_color_table(input, pos, fields))
  } else {
    None
  }
  (width, height, background_index, global_ct)
}

///|
/// Decode only the color model and logical screen dimensions of a GIF image.
pub fn decode_config(input : BytesView) -> @images.Config raise GifError {
  let pos : Ref[Int32] = { val: 0, }
  let (width, height, _, _) = decode_header(input, pos)
  { width, height, color_model: Paletted, }
}

///|
fn decode_impl(
  input : BytesView,
  first_only : Bool,
  max_pixels : Int32,
) -> Gif raise GifError {
  guard max_pixels > 0 else {
    raise GifError(Format("max_pixels must be positive"))
  }
  let pos : Ref[Int32] = { val: 0, }
  let (width, height, background_index, global_ct) = decode_header(input, pos)
  if width.to_int64() * height.to_int64() > max_pixels.to_int64() {
    raise GifError(Format("image dimensions exceed max_pixels limit"))
  }
  let mut total_pixels : Int64 = 0L
  let images : Array[@images.Paletted] = []
  let delays : Array[Int32] = []
  let disposals : Array[Byte] = []
  let mut loop_count = 0
  let mut has_loop_ext = false
  let mut seen_trailer = false
  let mut delay_time = 0
  let mut disposal_method : Byte = b'\x00'
  let mut transparent_index : Byte = b'\x00'
  let mut has_transparent = false
  let len = input.length()
  while pos.val < len {
    let block = input[pos.val]
    pos.val += 1
    if block == S_EXTENSION {
      if pos.val >= len {
        raise GifError(Format("unexpected EOF in extension"))
      }
      let ext = input[pos.val]
      pos.val += 1
      if ext == E_GRAPHIC_CONTROL {
        if 6 > len - pos.val {
          raise GifError(Format("unexpected EOF in graphic control extension"))
        }
        let bsize = input[pos.val].to_int()
        if bsize != 4 {
          raise GifError(Format("bad graphic control extension size"))
        }
        let flags = input[pos.val + 1].to_int()
        disposal_method = ((flags & GC_DISPOSAL_METHOD_MASK) >> 2).to_byte()
        delay_time = read_u16_le(input, pos.val + 2)
        if (flags & GC_TRANSPARENT_COLOR_SET) != 0 {
          transparent_index = input[pos.val + 4]
          has_transparent = true
        } else {
          has_transparent = false
        }
        if input[pos.val + 5] != b'\x00' {
          raise GifError(Format("missing graphic control terminator"))
        }
        pos.val += 6
      } else if ext == E_APPLICATION {
        if pos.val >= len {
          raise GifError(Format("unexpected EOF in application extension"))
        }
        let app_len = input[pos.val].to_int()
        pos.val += 1
        if app_len == 0 {
          continue
        }
        if app_len > len - pos.val {
          raise GifError(Format("truncated application extension"))
        }
        let is_netscape = app_len == 11 &&
          (
            input[pos.val:pos.val + 11] == b"NETSCAPE2.0" ||
            input[pos.val:pos.val + 11] == b"ANIMEXTS1.0"
          )
        pos.val += app_len
        if is_netscape {
          let sub = read_sub_blocks(input, pos)
          if sub.length() >= 3 && sub[0] == b'\x01' {
            loop_count = read_u16_le(sub, 1)
            has_loop_ext = true
          }
        } else {
          skip_sub_blocks(input, pos)
        }
      } else {
        skip_sub_blocks(input, pos)
      }
    } else if block == S_IMAGE_DESCRIPTOR {
      if 9 > len - pos.val {
        raise GifError(Format("unexpected EOF in image descriptor"))
      }
      let left = read_u16_le(input, pos.val)
      let top = read_u16_le(input, pos.val + 2)
      let fw = read_u16_le(input, pos.val + 4)
      let fh = read_u16_le(input, pos.val + 6)
      let img_fields = input[pos.val + 8].to_int()
      pos.val += 9
      let bounds = @images.rect(left, top, left + fw, top + fh)
      if bounds.max.x > width || bounds.max.y > height {
        raise GifError(Format("frame bounds larger than image bounds"))
      }
      let frame_pixels = fw.to_int64() * fh.to_int64()
      // Charge a minimum per-frame cost (1024) so 0x0 frames cannot bypass max_pixels.
      let frame_cost = if frame_pixels > 1024L { frame_pixels } else { 1024L }
      total_pixels += frame_cost
      if frame_pixels > 0x3FFF_FF00L ||
        (total_pixels > max_pixels.to_int64() && images.length() > 0) ||
        frame_pixels > max_pixels.to_int64() {
        raise GifError(Format("frame dimensions exceed max_pixels limit"))
      }
      let base_pal = if (img_fields & F_COLOR_TABLE) != 0 {
        read_color_table(input, pos, img_fields)
      } else {
        match global_ct {
          Some(g) => g
          None => raise GifError(Format("no color table"))
        }
      }
      let pal = if has_transparent {
        let idx = transparent_index.to_int()
        let cols = base_pal.to_array()
        while cols.length() <= idx {
          cols.push(RGBA(@color.transparent))
        }
        cols[idx] = RGBA(@color.transparent)
        @color.Palette::new(cols)
      } else {
        base_pal
      }
      if pos.val >= len {
        raise GifError(Format("unexpected EOF before LZW lit_width"))
      }
      let lit_width = input[pos.val].to_int()
      pos.val += 1
      if lit_width < 2 || lit_width > 8 {
        raise GifError(Format("invalid LZW lit_width \{lit_width}"))
      }
      let compressed = read_sub_blocks(input, pos)
      let expected = frame_pixels.to_int()
      let raw = @lzw.decompress(
        compressed,
        order=Lsb,
        lit_width~,
        max_output_bytes=expected,
      ) catch {
        err => raise GifError(Format(err.to_string()))
      }
      if raw.length() < expected {
        raise GifError(Format("not enough image data"))
      }
      let img = @images.Paletted::new(bounds, pal)
      let pal_len = pal.length()
      for i = 0; i < expected; i = i + 1 {
        let px = raw[i]
        if px.to_int() >= pal_len {
          raise GifError(Format("invalid pixel value"))
        }
        img.pix[i] = px
      }
      if (img_fields & F_INTERLACE) != 0 {
        uninterlace(img)
      }
      images.push(img)
      delays.push(delay_time)
      disposals.push(disposal_method)
      delay_time = 0
      disposal_method = b'\x00'
      has_transparent = false
      if first_only {
        break
      }
    } else if block == S_TRAILER {
      seen_trailer = true
      break
    } else {
      raise GifError(Format("unknown block type \{block.to_int()}"))
    }
  }
  if images.is_empty() {
    raise GifError(Format("no images in GIF"))
  }
  if !first_only && !seen_trailer {
    raise GifError(Format("unexpected EOF: missing trailer"))
  }
  let final_loop_count = if has_loop_ext { loop_count } else { -1 }
  let cfg : @images.Config = { width, height, color_model: Paletted, }
  {
    images,
    delays,
    loop_count: final_loop_count,
    disposals,
    config: cfg,
    background_index,
  }
}

///|
/// Decode the first frame of a GIF image.
pub fn decode(
  input : BytesView,
  max_pixels~ : Int32 = DEFAULT_MAX_PIXELS,
) -> @images.Image raise GifError {
  let g = decode_impl(input, true, max_pixels)
  Paletted(g.images[0])
}

///|
/// Decode all frames and animation metadata of a GIF image.
pub fn decode_all(
  input : BytesView,
  max_pixels~ : Int32 = DEFAULT_MAX_PIXELS,
) -> Gif raise GifError {
  decode_impl(input, false, max_pixels)
}
