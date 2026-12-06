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
/// Default JPEG encoding quality (in `[1, 100]`).
pub const DEFAULT_QUALITY : Int32 = 75

///|
const DEFAULT_MAX_PIXELS : Int32 = 64 * 1024 * 1024

///|
const BLOCK_SIZE : Int32 = 64

///|
/// Internal classification of JPEG errors.
#derive(@debug.Debug)
priv enum ErrorKind {
  Format(String)
  Unsupported(String)
}

///|
/// Error raised when decoding invalid/unsupported JPEG data or encoding an
/// invalid image.
#derive(@debug.Debug)
suberror JpegError {
  JpegError(ErrorKind)
}

///|
pub impl Show for JpegError with fn output(self, logger) {
  let JpegError(kind) = self
  match kind {
    Format(msg) => logger.write_string("jpeg: invalid format: \{msg}")
    Unsupported(msg) => logger.write_string("jpeg: unsupported feature: \{msg}")
  }
}

///|
const SOF0_MARKER : Int32 = 0xC0

///|
const SOF1_MARKER : Int32 = 0xC1

///|
const SOF2_MARKER : Int32 = 0xC2

///|
const DHT_MARKER : Int32 = 0xC4

///|
const RST0_MARKER : Int32 = 0xD0

///|
const RST7_MARKER : Int32 = 0xD7

///|
const SOI_MARKER : Int32 = 0xD8

///|
const EOI_MARKER : Int32 = 0xD9

///|
const SOS_MARKER : Int32 = 0xDA

///|
const DQT_MARKER : Int32 = 0xDB

///|
const DRI_MARKER : Int32 = 0xDD

///|
const COM_MARKER : Int32 = 0xFE

///|
const APP0_MARKER : Int32 = 0xE0

///|
const APP14_MARKER : Int32 = 0xEE

///|
const APP15_MARKER : Int32 = 0xEF

///|
const ADOBE_TRANSFORM_UNKNOWN : Int32 = 0

///|
let unzig : FixedArray[Int32] = [
  0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5, 12, 19, 26, 33, 40, 48,
  41, 34, 27, 20, 13, 6, 7, 14, 21, 28, 35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15,
  23, 30, 37, 44, 51, 58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62,
  63,
]
