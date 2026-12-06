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
/// Convert an RGB triple to a Y'CbCr triple following the JFIF specification
/// and Go's `image/color.RGBToYCbCr` exact integer arithmetic.
pub fn rgb_to_ycbcr(r : Byte, g : Byte, b : Byte) -> (Byte, Byte, Byte) {
  let r1 = r.to_int()
  let g1 = g.to_int()
  let b1 = b.to_int()
  let yy = (19595 * r1 + 38470 * g1 + 7471 * b1 + (1 << 15)) >> 16
  let mut cb = -11056 * r1 - 21712 * g1 + 32768 * b1 + (257 << 15)
  if (cb.reinterpret_as_uint() & 0xFF00_0000U) == 0U {
    cb = cb >> 16
  } else {
    cb = (cb >> 31).lnot()
  }
  let mut cr = 32768 * r1 - 27440 * g1 - 5328 * b1 + (257 << 15)
  if (cr.reinterpret_as_uint() & 0xFF00_0000U) == 0U {
    cr = cr >> 16
  } else {
    cr = (cr >> 31).lnot()
  }
  (yy.to_byte(), cb.to_byte(), cr.to_byte())
}

///|
/// Convert a Y'CbCr triple to an RGB triple following the JFIF specification
/// and Go's `image/color.YCbCrToRGB` exact integer arithmetic.
pub fn ycbcr_to_rgb(y : Byte, cb : Byte, cr : Byte) -> (Byte, Byte, Byte) {
  let yy1 = y.to_int() * 0x10101
  let cb1 = cb.to_int() - 128
  let cr1 = cr.to_int() - 128
  let mut r = yy1 + 91881 * cr1
  if (r.reinterpret_as_uint() & 0xFF00_0000U) == 0U {
    r = r >> 16
  } else {
    r = (r >> 31).lnot()
  }
  let mut g = yy1 - 22554 * cb1 - 46802 * cr1
  if (g.reinterpret_as_uint() & 0xFF00_0000U) == 0U {
    g = g >> 16
  } else {
    g = (g >> 31).lnot()
  }
  let mut b = yy1 + 116130 * cb1
  if (b.reinterpret_as_uint() & 0xFF00_0000U) == 0U {
    b = b >> 16
  } else {
    b = (b >> 31).lnot()
  }
  (r.to_byte(), g.to_byte(), b.to_byte())
}

///|
/// Fully opaque 24-bit Y'CbCr color (8 bits each for luma and two chroma
/// components).
#derive(Eq, @debug.Debug)
pub(all) struct YCbCr {
  y : Byte
  cb : Byte
  cr : Byte
}

///|
/// Convert `self` to 16-bit alpha-premultiplied `RGBA64`.
pub fn YCbCr::to_rgba64(self : YCbCr) -> RGBA64 {
  let yy1 = self.y.to_int() * 0x10101
  let cb1 = self.cb.to_int() - 128
  let cr1 = self.cr.to_int() - 128
  let mut r = yy1 + 91881 * cr1
  if (r.reinterpret_as_uint() & 0xFF00_0000U) == 0U {
    r = r >> 8
  } else {
    r = (r >> 31).lnot() & 0xFFFF
  }
  let mut g = yy1 - 22554 * cb1 - 46802 * cr1
  if (g.reinterpret_as_uint() & 0xFF00_0000U) == 0U {
    g = g >> 8
  } else {
    g = (g >> 31).lnot() & 0xFFFF
  }
  let mut b = yy1 + 116130 * cb1
  if (b.reinterpret_as_uint() & 0xFF00_0000U) == 0U {
    b = b >> 8
  } else {
    b = (b >> 31).lnot() & 0xFFFF
  }
  { r: r.to_uint16(), g: g.to_uint16(), b: b.to_uint16(), a: 0xFFFF, }
}

///|
/// Convert an RGB triple to a CMYK quadruple.
pub fn rgb_to_cmyk(r : Byte, g : Byte, b : Byte) -> (Byte, Byte, Byte, Byte) {
  let rr = r.to_uint()
  let gg = g.to_uint()
  let bb = b.to_uint()
  let mut w = rr
  if w < gg {
    w = gg
  }
  if w < bb {
    w = bb
  }
  if w == 0U {
    return (b'\x00', b'\x00', b'\x00', b'\xFF')
  }
  let c = (w - rr) * 0xFFU / w
  let m = (w - gg) * 0xFFU / w
  let y = (w - bb) * 0xFFU / w
  (c.to_byte(), m.to_byte(), y.to_byte(), (0xFFU - w).to_byte())
}

///|
/// Convert a CMYK quadruple to an RGB triple.
pub fn cmyk_to_rgb(
  c : Byte,
  m : Byte,
  y : Byte,
  k : Byte,
) -> (Byte, Byte, Byte) {
  let w = 0xFFFFU - k.to_uint() * 0x101U
  let r = (0xFFFFU - c.to_uint() * 0x101U) * w / 0xFFFFU
  let g = (0xFFFFU - m.to_uint() * 0x101U) * w / 0xFFFFU
  let b = (0xFFFFU - y.to_uint() * 0x101U) * w / 0xFFFFU
  ((r >> 8).to_byte(), (g >> 8).to_byte(), (b >> 8).to_byte())
}

///|
/// Fully opaque CMYK color (8 bits each for cyan, magenta, yellow, and black).
#derive(Eq, @debug.Debug)
pub(all) struct CMYK {
  c : Byte
  m : Byte
  y : Byte
  k : Byte
}

///|
/// Convert `self` to 16-bit alpha-premultiplied `RGBA64`.
pub fn CMYK::to_rgba64(self : CMYK) -> RGBA64 {
  let w = 0xFFFFU - self.k.to_uint() * 0x101U
  let r = (0xFFFFU - self.c.to_uint() * 0x101U) * w / 0xFFFFU
  let g = (0xFFFFU - self.m.to_uint() * 0x101U) * w / 0xFFFFU
  let b = (0xFFFFU - self.y.to_uint() * 0x101U) * w / 0xFFFFU
  { r: r.to_uint16(), g: g.to_uint16(), b: b.to_uint16(), a: 0xFFFF, }
}
