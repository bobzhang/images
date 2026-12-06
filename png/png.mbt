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
/// PNG compression level for `encode`.
#derive(Eq, @debug.Debug)
pub(all) enum CompressionLevel {
  Default
  NoCompression
  BestSpeed
  BestCompression
}

///|
/// Internal classification of PNG decoding and encoding errors.
#derive(@debug.Debug)
priv enum ErrorKind {
  Format(String)
  Unsupported(String)
}

///|
/// Error raised when decoding malformed/unsupported PNG data or encoding an
/// invalid image.
#derive(@debug.Debug)
suberror PngError {
  PngError(ErrorKind)
}

///|
pub impl Show for PngError with fn output(self, logger) {
  let PngError(kind) = self
  match kind {
    Format(msg) => logger.write_string("png: invalid format: \{msg}")
    Unsupported(msg) => logger.write_string("png: unsupported feature: \{msg}")
  }
}

///|
const CT_GRAYSCALE : Int32 = 0

///|
const CT_TRUE_COLOR : Int32 = 2

///|
const CT_PALETTED : Int32 = 3

///|
const CT_GRAYSCALE_ALPHA : Int32 = 4

///|
const CT_TRUE_COLOR_ALPHA : Int32 = 6

///|
const FT_NONE : Int32 = 0

///|
const FT_SUB : Int32 = 1

///|
const FT_UP : Int32 = 2

///|
const FT_AVERAGE : Int32 = 3

///|
const FT_PAETH : Int32 = 4

///|
const DEFAULT_MAX_PIXELS : Int32 = 64 * 1024 * 1024

///|
let png_signature : Bytes = b"\x89PNG\r\n\x1a\n"

///|
let crc32_table : FixedArray[UInt32] = make_crc32_table()

///|
fn make_crc32_table() -> FixedArray[UInt32] {
  let t = FixedArray::make(256, 0U)
  for n = 0; n < 256; n = n + 1 {
    let mut c = n.reinterpret_as_uint()
    for _k = 0; _k < 8; _k = _k + 1 {
      if (c & 1U) != 0U {
        c = 0xEDB88320U ^ (c >> 1)
      } else {
        c = c >> 1
      }
    }
    t[n] = c
  }
  t
}

///|
fn crc32_update(crc : UInt32, data : BytesView) -> UInt32 {
  let mut c = crc.lnot()
  let len = data.length()
  for i = 0; i < len; i = i + 1 {
    let idx = ((c ^ data[i].to_uint()) & 0xFFU).reinterpret_as_int()
    c = crc32_table.unsafe_get(idx) ^ (c >> 8)
  }
  c.lnot()
}

///|
fn read_u32_be(b : BytesView, off : Int32) -> UInt32 {
  (b[off].to_uint() << 24) |
  (b[off + 1].to_uint() << 16) |
  (b[off + 2].to_uint() << 8) |
  b[off + 3].to_uint()
}

///|
fn read_u16_be(b : BytesView, off : Int32) -> UInt32 {
  (b[off].to_uint() << 8) | b[off + 1].to_uint()
}

///|
fn paeth(a : Byte, b : Byte, c : Byte) -> Byte {
  let pc = c.to_int()
  let pa = b.to_int() - pc
  let pb = a.to_int() - pc
  let pc2 = (pa + pb).abs()
  let pa2 = pa.abs()
  let pb2 = pb.abs()
  if pa2 <= pb2 && pa2 <= pc2 {
    a
  } else if pb2 <= pc2 {
    b
  } else {
    c
  }
}

///|
fn filter_paeth_decode(
  cdat : FixedArray[Byte],
  pdat : FixedArray[Byte],
  len : Int32,
  bpp : Int32,
) -> Unit {
  for i = 0; i < bpp; i = i + 1 {
    let mut a = 0
    let mut c = 0
    let mut j = i
    while j < len {
      let b = pdat.unsafe_get(j).to_int()
      let pa = b - c
      let pb = a - c
      let pc = (pa + pb).abs()
      let pa2 = pa.abs()
      let pb2 = pb.abs()
      if pa2 <= pb2 && pa2 <= pc {
        ()
      } else if pb2 <= pc {
        a = b
      } else {
        a = c
      }
      a = (a + cdat.unsafe_get(j).to_int()) & 0xFF
      cdat.unsafe_set(j, a.to_byte())
      c = b
      j += bpp
    }
  }
}
