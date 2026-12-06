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
/// Disposal method: do not dispose (leave graphic in place).
pub const DISPOSAL_NONE : Byte = b'\x01'

///|
/// Disposal method: restore to background color.
pub const DISPOSAL_BACKGROUND : Byte = b'\x02'

///|
/// Disposal method: restore to previous frame.
pub const DISPOSAL_PREVIOUS : Byte = b'\x03'

///|
const DEFAULT_MAX_PIXELS : Int32 = 64 * 1024 * 1024

///|
/// Decoded or encodable multi-frame GIF image, matching Go's `image/gif.GIF`.
pub(all) struct Gif {
  images : Array[@images.Paletted]
  delays : Array[Int32]
  loop_count : Int32
  disposals : Array[Byte]
  config : @images.Config
  background_index : Byte
}

///|
/// Internal classification of GIF decoding and encoding errors.
#derive(@debug.Debug)
priv enum ErrorKind {
  Format(String)
}

///|
/// Error raised when decoding malformed GIF data or encoding an invalid GIF.
#derive(@debug.Debug)
suberror GifError {
  GifError(ErrorKind)
}

///|
pub impl Show for GifError with fn output(self, logger) {
  let GifError(kind) = self
  match kind {
    Format(msg) => logger.write_string("gif: \{msg}")
  }
}

///|
fn read_u16_le(b : BytesView, off : Int32) -> Int32 {
  b[off].to_int() | (b[off + 1].to_int() << 8)
}

///|
fn log2_ceil_minus1(x : Int32) -> Int32 {
  if x <= 2 {
    return 0
  }
  let mut v = x - 1
  let mut n = 0
  while v > 1 {
    v = v >> 1
    n += 1
  }
  n
}
