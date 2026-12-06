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
/// Traditional 32-bit alpha-premultiplied color (8 bits per channel).
#derive(Eq, @debug.Debug)
pub(all) struct RGBA {
  r : Byte
  g : Byte
  b : Byte
  a : Byte
}

///|
/// Convert `self` to 16-bit alpha-premultiplied `RGBA64`.
pub fn RGBA::to_rgba64(self : RGBA) -> RGBA64 {
  let r = self.r.to_uint()
  let g = self.g.to_uint()
  let b = self.b.to_uint()
  let a = self.a.to_uint()
  {
    r: (r | (r << 8)).to_uint16(),
    g: (g | (g << 8)).to_uint16(),
    b: (b | (b << 8)).to_uint16(),
    a: (a | (a << 8)).to_uint16(),
  }
}

///|
/// 64-bit alpha-premultiplied color (16 bits per channel).
#derive(Eq, @debug.Debug)
pub(all) struct RGBA64 {
  r : UInt16
  g : UInt16
  b : UInt16
  a : UInt16
}

///|
/// Convert `self` to 8-bit alpha-premultiplied `RGBA`.
pub fn RGBA64::to_rgba(self : RGBA64) -> RGBA {
  {
    r: (self.r.to_uint() >> 8).to_byte(),
    g: (self.g.to_uint() >> 8).to_byte(),
    b: (self.b.to_uint() >> 8).to_byte(),
    a: (self.a.to_uint() >> 8).to_byte(),
  }
}

///|
/// Convert `self` to 8-bit non-alpha-premultiplied `NRGBA`.
pub fn RGBA64::to_nrgba(self : RGBA64) -> NRGBA {
  let r = self.r.to_uint()
  let g = self.g.to_uint()
  let b = self.b.to_uint()
  let a = self.a.to_uint()
  if a == 0xFFFFU {
    {
      r: (r >> 8).to_byte(),
      g: (g >> 8).to_byte(),
      b: (b >> 8).to_byte(),
      a: b'\xFF',
    }
  } else if a == 0U {
    { r: b'\x00', g: b'\x00', b: b'\x00', a: b'\x00', }
  } else {
    {
      r: ((r * 0xFFFFU / a) >> 8).to_byte(),
      g: ((g * 0xFFFFU / a) >> 8).to_byte(),
      b: ((b * 0xFFFFU / a) >> 8).to_byte(),
      a: (a >> 8).to_byte(),
    }
  }
}

///|
/// Convert `self` to 16-bit non-alpha-premultiplied `NRGBA64`.
pub fn RGBA64::to_nrgba64(self : RGBA64) -> NRGBA64 {
  let r = self.r.to_uint()
  let g = self.g.to_uint()
  let b = self.b.to_uint()
  let a = self.a.to_uint()
  if a == 0xFFFFU {
    { r: self.r, g: self.g, b: self.b, a: 0xFFFF, }
  } else if a == 0U {
    { r: 0, g: 0, b: 0, a: 0, }
  } else {
    {
      r: (r * 0xFFFFU / a).to_uint16(),
      g: (g * 0xFFFFU / a).to_uint16(),
      b: (b * 0xFFFFU / a).to_uint16(),
      a: self.a,
    }
  }
}

///|
/// Convert `self` to 8-bit `Gray` using JFIF luma coefficients.
pub fn RGBA64::to_gray(self : RGBA64) -> Gray {
  let y = (
      19595U * self.r.to_uint() +
      38470U * self.g.to_uint() +
      7471U * self.b.to_uint() +
      (1U << 15)
    ) >>
    24
  { y: y.to_byte(), }
}

///|
/// Convert `self` to 16-bit `Gray16` using JFIF luma coefficients.
pub fn RGBA64::to_gray16(self : RGBA64) -> Gray16 {
  let y = (
      19595U * self.r.to_uint() +
      38470U * self.g.to_uint() +
      7471U * self.b.to_uint() +
      (1U << 15)
    ) >>
    16
  { y: y.to_uint16(), }
}

///|
/// Non-alpha-premultiplied 32-bit color (8 bits per channel).
#derive(Eq, @debug.Debug)
pub(all) struct NRGBA {
  r : Byte
  g : Byte
  b : Byte
  a : Byte
}

///|
/// Convert `self` to 16-bit alpha-premultiplied `RGBA64`.
pub fn NRGBA::to_rgba64(self : NRGBA) -> RGBA64 {
  let a8 = self.a.to_uint()
  let r = self.r.to_uint()
  let r = (r | (r << 8)) * a8 / 0xFFU
  let g = self.g.to_uint()
  let g = (g | (g << 8)) * a8 / 0xFFU
  let b = self.b.to_uint()
  let b = (b | (b << 8)) * a8 / 0xFFU
  let a = a8 | (a8 << 8)
  { r: r.to_uint16(), g: g.to_uint16(), b: b.to_uint16(), a: a.to_uint16(), }
}

///|
/// Non-alpha-premultiplied 64-bit color (16 bits per channel).
#derive(Eq, @debug.Debug)
pub(all) struct NRGBA64 {
  r : UInt16
  g : UInt16
  b : UInt16
  a : UInt16
}

///|
/// Convert `self` to 16-bit alpha-premultiplied `RGBA64`.
pub fn NRGBA64::to_rgba64(self : NRGBA64) -> RGBA64 {
  let a = self.a.to_uint()
  {
    r: (self.r.to_uint() * a / 0xFFFFU).to_uint16(),
    g: (self.g.to_uint() * a / 0xFFFFU).to_uint16(),
    b: (self.b.to_uint() * a / 0xFFFFU).to_uint16(),
    a: self.a,
  }
}

///|
/// 8-bit grayscale color.
#derive(Eq, @debug.Debug)
pub(all) struct Gray {
  y : Byte
}

///|
/// Convert `self` to 16-bit alpha-premultiplied `RGBA64`.
pub fn Gray::to_rgba64(self : Gray) -> RGBA64 {
  let y = self.y.to_uint()
  let y16 = (y | (y << 8)).to_uint16()
  { r: y16, g: y16, b: y16, a: 0xFFFF, }
}

///|
/// 16-bit grayscale color.
#derive(Eq, @debug.Debug)
pub(all) struct Gray16 {
  y : UInt16
}

///|
/// Convert `self` to 16-bit alpha-premultiplied `RGBA64`.
pub fn Gray16::to_rgba64(self : Gray16) -> RGBA64 {
  { r: self.y, g: self.y, b: self.y, a: 0xFFFF, }
}

///|
/// A color value in one of the standard color spaces.
#derive(Eq, @debug.Debug)
pub(all) enum Color {
  RGBA(RGBA)
  RGBA64(RGBA64)
  NRGBA(NRGBA)
  NRGBA64(NRGBA64)
  Gray(Gray)
  Gray16(Gray16)
  YCbCr(YCbCr)
  CMYK(CMYK)
}

///|
/// Convert any `Color` to 16-bit alpha-premultiplied `RGBA64`.
pub fn Color::to_rgba64(self : Color) -> RGBA64 {
  match self {
    RGBA(c) => c.to_rgba64()
    RGBA64(c) => c
    NRGBA(c) => c.to_rgba64()
    NRGBA64(c) => c.to_rgba64()
    Gray(c) => c.to_rgba64()
    Gray16(c) => c.to_rgba64()
    YCbCr(c) => c.to_rgba64()
    CMYK(c) => c.to_rgba64()
  }
}

///|
/// Convert any `Color` to 8-bit alpha-premultiplied `RGBA`.
pub fn Color::to_rgba(self : Color) -> RGBA {
  match self {
    RGBA(c) => c
    _ => self.to_rgba64().to_rgba()
  }
}

///|
/// Convert any `Color` to 8-bit non-alpha-premultiplied `NRGBA`.
pub fn Color::to_nrgba(self : Color) -> NRGBA {
  match self {
    NRGBA(c) => c
    _ => self.to_rgba64().to_nrgba()
  }
}

///|
/// Convert any `Color` to 8-bit `Gray`.
pub fn Color::to_gray(self : Color) -> Gray {
  match self {
    Gray(c) => c
    _ => self.to_rgba64().to_gray()
  }
}

///|
/// A palette of `Color` entries with nearest-color lookup in Euclidean RGBA
/// space (matching Go's `image/color.Palette`).
#derive(Eq, @debug.Debug)
pub struct Palette {
  priv colors : FixedArray[Color]
}

///|
/// Create a `Palette` from an array view of `Color` values.
pub fn Palette::new(colors : ArrayView[Color]) -> Palette {
  let n = colors.length()
  let arr : FixedArray[Color] = FixedArray::make(n, RGBA(transparent))
  for i = 0; i < n; i = i + 1 {
    arr[i] = colors[i]
  }
  { colors: arr, }
}

///|
/// Create a `Palette` from an array view of `RGBA` colors.
pub fn Palette::from_rgba(colors : ArrayView[RGBA]) -> Palette {
  let n = colors.length()
  let arr : FixedArray[Color] = FixedArray::make(n, RGBA(transparent))
  for i = 0; i < n; i = i + 1 {
    arr[i] = RGBA(colors[i])
  }
  { colors: arr, }
}

///|
/// Return the number of entries in the palette.
pub fn Palette::length(self : Palette) -> Int32 {
  self.colors.length()
}

///|
/// Return the palette color at index `i`.
pub fn Palette::at(self : Palette, i : Int32) -> Color {
  self.colors[i]
}

///|
/// Return a copy of the palette entries as an array.
pub fn Palette::to_array(self : Palette) -> Array[Color] {
  let n = self.colors.length()
  let out : Array[Color] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    out.push(self.colors[i])
  }
  out
}

///|
/// Squared difference of `x` and `y` in `[0, 0xFFFF]`, shifted right by 2 so
/// the sum of four channels cannot overflow `UInt32`.
fn sq_diff(x : UInt32, y : UInt32) -> UInt32 {
  let d = x - y
  (d * d) >> 2
}

///|
/// Return the index of the palette color closest to `c` in Euclidean R, G, B, A
/// space (matching Go's `color.Palette.Index`). Returns `0` if empty.
pub fn Palette::index_rgba64(self : Palette, c : RGBA64) -> Int32 {
  let cr = c.r.to_uint()
  let cg = c.g.to_uint()
  let cb = c.b.to_uint()
  let ca = c.a.to_uint()
  let mut ret = 0
  let mut best_sum = 0xFFFF_FFFFU
  for i = 0; i < self.colors.length(); i = i + 1 {
    let v = self.colors[i].to_rgba64()
    let sum = sq_diff(cr, v.r.to_uint()) +
      sq_diff(cg, v.g.to_uint()) +
      sq_diff(cb, v.b.to_uint()) +
      sq_diff(ca, v.a.to_uint())
    if sum < best_sum {
      if sum == 0U {
        return i
      }
      ret = i
      best_sum = sum
    }
  }
  ret
}

///|
/// Return the index of the palette color closest to `c` in Euclidean R, G, B, A
/// space. Returns `0` if empty.
pub fn Palette::index(self : Palette, c : Color) -> Int32 {
  self.index_rgba64(c.to_rgba64())
}

///|
/// Standard opaque black (`RGBA::{ r: 0, g: 0, b: 0, a: 255 }`).
pub let black : RGBA = { r: b'\x00', g: b'\x00', b: b'\x00', a: b'\xFF', }

///|
/// Standard opaque white (`RGBA::{ r: 255, g: 255, b: 255, a: 255 }`).
pub let white : RGBA = { r: b'\xFF', g: b'\xFF', b: b'\xFF', a: b'\xFF', }

///|
/// Standard fully transparent color (`RGBA::{ r: 0, g: 0, b: 0, a: 0 }`).
pub let transparent : RGBA = { r: b'\x00', g: b'\x00', b: b'\x00', a: b'\x00', }
