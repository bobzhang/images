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
/// Chroma subsample ratio used in a `YCbCr` image.
#derive(Eq, @debug.Debug)
pub(all) enum YCbCrSubsampleRatio {
  Ratio444
  Ratio422
  Ratio420
  Ratio440
  Ratio411
  Ratio410
}

///|
/// Color model tag used in `Config` and `Image::color_model`.
#derive(Eq, @debug.Debug)
pub(all) enum ColorModel {
  RGBA
  NRGBA
  RGBA64
  NRGBA64
  Gray
  Gray16
  Paletted
  YCbCr
  CMYK
}

///|
/// Image color model and dimensions returned by `decode_config`.
#derive(Eq, @debug.Debug)
pub(all) struct Config {
  width : Int32
  height : Int32
  color_model : ColorModel
}

///|
/// Compute pixel buffer length in bytes safely without signed 32-bit overflow.
/// Aborts if any dimension is negative or if `stride` or total bytes exceed
/// `0x3FFF_FF00`.
fn pixel_buffer_len(bytes_per_pixel : Int32, r : Rectangle) -> Int32 {
  let w = r.max.x.to_int64() - r.min.x.to_int64()
  let h = r.max.y.to_int64() - r.min.y.to_int64()
  let bpp = bytes_per_pixel.to_int64()
  if bpp < 0L || w < 0L || h < 0L {
    abort("images: rectangle has negative dimensions")
  }
  let stride = bpp * w
  if stride > 0x3FFF_FF00L {
    abort("images: rectangle stride overflows buffer capacity")
  }
  let prod = stride * h
  if prod > 0x3FFF_FF00L {
    abort("images: rectangle dimensions overflow buffer capacity")
  }
  prod.to_int()
}

///|
/// In-memory 8-bit alpha-premultiplied RGBA image.
pub(all) struct RGBA {
  pix : FixedArray[Byte]
  stride : Int32
  rect : Rectangle
}

///|
/// Allocate a new zero-initialized `RGBA` image with bounds `r`.
pub fn RGBA::new(r : Rectangle) -> RGBA {
  let len = pixel_buffer_len(4, r)
  { pix: FixedArray::make(len, b'\x00'), stride: 4 * r.dx(), rect: r, }
}

///|
/// Return the byte offset in `self.pix` of the pixel at `(x, y)`.
pub fn RGBA::pix_offset(self : RGBA, x : Int32, y : Int32) -> Int32 {
  (y - self.rect.min.y) * self.stride + (x - self.rect.min.x) * 4
}

///|
/// Return the `RGBA` pixel at `(x, y)`, or transparent zero if out of bounds.
pub fn RGBA::at(self : RGBA, x : Int32, y : Int32) -> @color.RGBA {
  if !pt(x, y).in_rect(self.rect) {
    return { r: b'\x00', g: b'\x00', b: b'\x00', a: b'\x00', }
  }
  let i = self.pix_offset(x, y)
  {
    r: self.pix[i],
    g: self.pix[i + 1],
    b: self.pix[i + 2],
    a: self.pix[i + 3],
  }
}

///|
/// Return the 16-bit premultiplied `RGBA64` pixel at `(x, y)`.
pub fn RGBA::rgba64_at(self : RGBA, x : Int32, y : Int32) -> @color.RGBA64 {
  self.at(x, y).to_rgba64()
}

///|
/// Set the pixel at `(x, y)` to `c`. Out-of-bounds writes are ignored.
pub fn RGBA::set(self : RGBA, x : Int32, y : Int32, c : @color.RGBA) -> Unit {
  if !pt(x, y).in_rect(self.rect) {
    return
  }
  let i = self.pix_offset(x, y)
  self.pix[i] = c.r
  self.pix[i + 1] = c.g
  self.pix[i + 2] = c.b
  self.pix[i + 3] = c.a
}

///|
/// Report whether every pixel in `self` has alpha `0xFF`.
pub fn RGBA::is_opaque(self : RGBA) -> Bool {
  if self.rect.is_empty() {
    return true
  }
  let w = self.rect.dx()
  let h = self.rect.dy()
  for y = 0; y < h; y = y + 1 {
    let row = y * self.stride
    for x = 0; x < w; x = x + 1 {
      if self.pix[row + x * 4 + 3] != b'\xFF' {
        return false
      }
    }
  }
  true
}

///|
/// In-memory 8-bit non-alpha-premultiplied NRGBA image.
pub(all) struct NRGBA {
  pix : FixedArray[Byte]
  stride : Int32
  rect : Rectangle
}

///|
/// Allocate a new zero-initialized `NRGBA` image with bounds `r`.
pub fn NRGBA::new(r : Rectangle) -> NRGBA {
  let len = pixel_buffer_len(4, r)
  { pix: FixedArray::make(len, b'\x00'), stride: 4 * r.dx(), rect: r, }
}

///|
/// Return the byte offset in `self.pix` of the pixel at `(x, y)`.
pub fn NRGBA::pix_offset(self : NRGBA, x : Int32, y : Int32) -> Int32 {
  (y - self.rect.min.y) * self.stride + (x - self.rect.min.x) * 4
}

///|
/// Return the `NRGBA` pixel at `(x, y)`, or transparent zero if out of bounds.
pub fn NRGBA::at(self : NRGBA, x : Int32, y : Int32) -> @color.NRGBA {
  if !pt(x, y).in_rect(self.rect) {
    return { r: b'\x00', g: b'\x00', b: b'\x00', a: b'\x00', }
  }
  let i = self.pix_offset(x, y)
  {
    r: self.pix[i],
    g: self.pix[i + 1],
    b: self.pix[i + 2],
    a: self.pix[i + 3],
  }
}

///|
/// Return the 16-bit premultiplied `RGBA64` pixel at `(x, y)`.
pub fn NRGBA::rgba64_at(self : NRGBA, x : Int32, y : Int32) -> @color.RGBA64 {
  self.at(x, y).to_rgba64()
}

///|
/// Set the pixel at `(x, y)` to `c`. Out-of-bounds writes are ignored.
pub fn NRGBA::set(self : NRGBA, x : Int32, y : Int32, c : @color.NRGBA) -> Unit {
  if !pt(x, y).in_rect(self.rect) {
    return
  }
  let i = self.pix_offset(x, y)
  self.pix[i] = c.r
  self.pix[i + 1] = c.g
  self.pix[i + 2] = c.b
  self.pix[i + 3] = c.a
}

///|
/// Report whether every pixel in `self` has alpha `0xFF`.
pub fn NRGBA::is_opaque(self : NRGBA) -> Bool {
  if self.rect.is_empty() {
    return true
  }
  let w = self.rect.dx()
  let h = self.rect.dy()
  for y = 0; y < h; y = y + 1 {
    let row = y * self.stride
    for x = 0; x < w; x = x + 1 {
      if self.pix[row + x * 4 + 3] != b'\xFF' {
        return false
      }
    }
  }
  true
}

///|
/// In-memory 16-bit alpha-premultiplied RGBA64 image (big-endian channel order).
pub(all) struct RGBA64 {
  pix : FixedArray[Byte]
  stride : Int32
  rect : Rectangle
}

///|
/// Allocate a new zero-initialized `RGBA64` image with bounds `r`.
pub fn RGBA64::new(r : Rectangle) -> RGBA64 {
  let len = pixel_buffer_len(8, r)
  { pix: FixedArray::make(len, b'\x00'), stride: 8 * r.dx(), rect: r, }
}

///|
/// Return the byte offset in `self.pix` of the pixel at `(x, y)`.
pub fn RGBA64::pix_offset(self : RGBA64, x : Int32, y : Int32) -> Int32 {
  (y - self.rect.min.y) * self.stride + (x - self.rect.min.x) * 8
}

///|
/// Return the `RGBA64` pixel at `(x, y)`, or zero if out of bounds.
pub fn RGBA64::at(self : RGBA64, x : Int32, y : Int32) -> @color.RGBA64 {
  if !pt(x, y).in_rect(self.rect) {
    return { r: 0, g: 0, b: 0, a: 0, }
  }
  let i = self.pix_offset(x, y)
  {
    r: ((self.pix[i].to_uint() << 8) | self.pix[i + 1].to_uint()).to_uint16(),
    g: ((self.pix[i + 2].to_uint() << 8) | self.pix[i + 3].to_uint()).to_uint16(),
    b: ((self.pix[i + 4].to_uint() << 8) | self.pix[i + 5].to_uint()).to_uint16(),
    a: ((self.pix[i + 6].to_uint() << 8) | self.pix[i + 7].to_uint()).to_uint16(),
  }
}

///|
/// Set the pixel at `(x, y)` to `c`. Out-of-bounds writes are ignored.
pub fn RGBA64::set(
  self : RGBA64,
  x : Int32,
  y : Int32,
  c : @color.RGBA64,
) -> Unit {
  if !pt(x, y).in_rect(self.rect) {
    return
  }
  let i = self.pix_offset(x, y)
  self.pix[i] = (c.r.to_uint() >> 8).to_byte()
  self.pix[i + 1] = c.r.to_byte()
  self.pix[i + 2] = (c.g.to_uint() >> 8).to_byte()
  self.pix[i + 3] = c.g.to_byte()
  self.pix[i + 4] = (c.b.to_uint() >> 8).to_byte()
  self.pix[i + 5] = c.b.to_byte()
  self.pix[i + 6] = (c.a.to_uint() >> 8).to_byte()
  self.pix[i + 7] = c.a.to_byte()
}

///|
/// Report whether every pixel in `self` has alpha `0xFFFF`.
pub fn RGBA64::is_opaque(self : RGBA64) -> Bool {
  if self.rect.is_empty() {
    return true
  }
  let w = self.rect.dx()
  let h = self.rect.dy()
  for y = 0; y < h; y = y + 1 {
    let row = y * self.stride
    for x = 0; x < w; x = x + 1 {
      let off = row + x * 8
      if self.pix[off + 6] != b'\xFF' || self.pix[off + 7] != b'\xFF' {
        return false
      }
    }
  }
  true
}

///|
/// In-memory 16-bit non-alpha-premultiplied NRGBA64 image (big-endian channel order).
pub(all) struct NRGBA64 {
  pix : FixedArray[Byte]
  stride : Int32
  rect : Rectangle
}

///|
/// Allocate a new zero-initialized `NRGBA64` image with bounds `r`.
pub fn NRGBA64::new(r : Rectangle) -> NRGBA64 {
  let len = pixel_buffer_len(8, r)
  { pix: FixedArray::make(len, b'\x00'), stride: 8 * r.dx(), rect: r, }
}

///|
/// Return the byte offset in `self.pix` of the pixel at `(x, y)`.
pub fn NRGBA64::pix_offset(self : NRGBA64, x : Int32, y : Int32) -> Int32 {
  (y - self.rect.min.y) * self.stride + (x - self.rect.min.x) * 8
}

///|
/// Return the `NRGBA64` pixel at `(x, y)`, or zero if out of bounds.
pub fn NRGBA64::at(self : NRGBA64, x : Int32, y : Int32) -> @color.NRGBA64 {
  if !pt(x, y).in_rect(self.rect) {
    return { r: 0, g: 0, b: 0, a: 0, }
  }
  let i = self.pix_offset(x, y)
  {
    r: ((self.pix[i].to_uint() << 8) | self.pix[i + 1].to_uint()).to_uint16(),
    g: ((self.pix[i + 2].to_uint() << 8) | self.pix[i + 3].to_uint()).to_uint16(),
    b: ((self.pix[i + 4].to_uint() << 8) | self.pix[i + 5].to_uint()).to_uint16(),
    a: ((self.pix[i + 6].to_uint() << 8) | self.pix[i + 7].to_uint()).to_uint16(),
  }
}

///|
/// Return the 16-bit premultiplied `RGBA64` pixel at `(x, y)`.
pub fn NRGBA64::rgba64_at(
  self : NRGBA64,
  x : Int32,
  y : Int32,
) -> @color.RGBA64 {
  self.at(x, y).to_rgba64()
}

///|
/// Set the pixel at `(x, y)` to `c`. Out-of-bounds writes are ignored.
pub fn NRGBA64::set(
  self : NRGBA64,
  x : Int32,
  y : Int32,
  c : @color.NRGBA64,
) -> Unit {
  if !pt(x, y).in_rect(self.rect) {
    return
  }
  let i = self.pix_offset(x, y)
  self.pix[i] = (c.r.to_uint() >> 8).to_byte()
  self.pix[i + 1] = c.r.to_byte()
  self.pix[i + 2] = (c.g.to_uint() >> 8).to_byte()
  self.pix[i + 3] = c.g.to_byte()
  self.pix[i + 4] = (c.b.to_uint() >> 8).to_byte()
  self.pix[i + 5] = c.b.to_byte()
  self.pix[i + 6] = (c.a.to_uint() >> 8).to_byte()
  self.pix[i + 7] = c.a.to_byte()
}

///|
/// Report whether every pixel in `self` has alpha `0xFFFF`.
pub fn NRGBA64::is_opaque(self : NRGBA64) -> Bool {
  if self.rect.is_empty() {
    return true
  }
  let w = self.rect.dx()
  let h = self.rect.dy()
  for y = 0; y < h; y = y + 1 {
    let row = y * self.stride
    for x = 0; x < w; x = x + 1 {
      let off = row + x * 8
      if self.pix[off + 6] != b'\xFF' || self.pix[off + 7] != b'\xFF' {
        return false
      }
    }
  }
  true
}

///|
/// In-memory 8-bit grayscale image.
pub(all) struct Gray {
  pix : FixedArray[Byte]
  stride : Int32
  rect : Rectangle
}

///|
/// Allocate a new zero-initialized `Gray` image with bounds `r`.
pub fn Gray::new(r : Rectangle) -> Gray {
  let len = pixel_buffer_len(1, r)
  { pix: FixedArray::make(len, b'\x00'), stride: r.dx(), rect: r, }
}

///|
/// Return the byte offset in `self.pix` of the pixel at `(x, y)`.
pub fn Gray::pix_offset(self : Gray, x : Int32, y : Int32) -> Int32 {
  (y - self.rect.min.y) * self.stride + (x - self.rect.min.x)
}

///|
/// Return the `Gray` pixel at `(x, y)`, or zero if out of bounds.
pub fn Gray::at(self : Gray, x : Int32, y : Int32) -> @color.Gray {
  if !pt(x, y).in_rect(self.rect) {
    return { y: b'\x00', }
  }
  { y: self.pix[self.pix_offset(x, y)], }
}

///|
/// Return the 16-bit premultiplied `RGBA64` pixel at `(x, y)`.
pub fn Gray::rgba64_at(self : Gray, x : Int32, y : Int32) -> @color.RGBA64 {
  if !pt(x, y).in_rect(self.rect) {
    return { r: 0, g: 0, b: 0, a: 0, }
  }
  self.at(x, y).to_rgba64()
}

///|
/// Set the pixel at `(x, y)` to `c`. Out-of-bounds writes are ignored.
pub fn Gray::set(self : Gray, x : Int32, y : Int32, c : @color.Gray) -> Unit {
  if !pt(x, y).in_rect(self.rect) {
    return
  }
  self.pix[self.pix_offset(x, y)] = c.y
}

///|
/// In-memory 16-bit grayscale image (big-endian channel order).
pub(all) struct Gray16 {
  pix : FixedArray[Byte]
  stride : Int32
  rect : Rectangle
}

///|
/// Allocate a new zero-initialized `Gray16` image with bounds `r`.
pub fn Gray16::new(r : Rectangle) -> Gray16 {
  let len = pixel_buffer_len(2, r)
  { pix: FixedArray::make(len, b'\x00'), stride: 2 * r.dx(), rect: r, }
}

///|
/// Return the byte offset in `self.pix` of the pixel at `(x, y)`.
pub fn Gray16::pix_offset(self : Gray16, x : Int32, y : Int32) -> Int32 {
  (y - self.rect.min.y) * self.stride + (x - self.rect.min.x) * 2
}

///|
/// Return the `Gray16` pixel at `(x, y)`, or zero if out of bounds.
pub fn Gray16::at(self : Gray16, x : Int32, y : Int32) -> @color.Gray16 {
  if !pt(x, y).in_rect(self.rect) {
    return { y: 0, }
  }
  let i = self.pix_offset(x, y)
  { y: ((self.pix[i].to_uint() << 8) | self.pix[i + 1].to_uint()).to_uint16(), }
}

///|
/// Return the 16-bit premultiplied `RGBA64` pixel at `(x, y)`.
pub fn Gray16::rgba64_at(self : Gray16, x : Int32, y : Int32) -> @color.RGBA64 {
  if !pt(x, y).in_rect(self.rect) {
    return { r: 0, g: 0, b: 0, a: 0, }
  }
  self.at(x, y).to_rgba64()
}

///|
/// Set the pixel at `(x, y)` to `c`. Out-of-bounds writes are ignored.
pub fn Gray16::set(
  self : Gray16,
  x : Int32,
  y : Int32,
  c : @color.Gray16,
) -> Unit {
  if !pt(x, y).in_rect(self.rect) {
    return
  }
  let i = self.pix_offset(x, y)
  self.pix[i] = (c.y.to_uint() >> 8).to_byte()
  self.pix[i + 1] = c.y.to_byte()
}

///|
/// In-memory paletted (indexed color) image.
pub(all) struct Paletted {
  pix : FixedArray[Byte]
  stride : Int32
  rect : Rectangle
  palette : @color.Palette
}

///|
/// Allocate a new zero-initialized `Paletted` image with bounds `r` and `palette`.
pub fn Paletted::new(r : Rectangle, palette : @color.Palette) -> Paletted {
  let len = pixel_buffer_len(1, r)
  { pix: FixedArray::make(len, b'\x00'), stride: r.dx(), rect: r, palette, }
}

///|
/// Return the byte offset in `self.pix` of the pixel at `(x, y)`.
pub fn Paletted::pix_offset(self : Paletted, x : Int32, y : Int32) -> Int32 {
  (y - self.rect.min.y) * self.stride + (x - self.rect.min.x)
}

///|
/// Return the palette index at `(x, y)`, or `0` if out of bounds.
pub fn Paletted::color_index_at(self : Paletted, x : Int32, y : Int32) -> Byte {
  if !pt(x, y).in_rect(self.rect) {
    return b'\x00'
  }
  self.pix[self.pix_offset(x, y)]
}

///|
/// Set the palette index at `(x, y)`. Out-of-bounds writes are ignored.
pub fn Paletted::set_color_index(
  self : Paletted,
  x : Int32,
  y : Int32,
  index : Byte,
) -> Unit {
  if !pt(x, y).in_rect(self.rect) {
    return
  }
  self.pix[self.pix_offset(x, y)] = index
}

///|
/// Return the `Color` at `(x, y)`, or transparent zero if out of bounds
/// or the palette is empty.
pub fn Paletted::at(self : Paletted, x : Int32, y : Int32) -> @color.Color {
  if self.palette.length() == 0 || !pt(x, y).in_rect(self.rect) {
    return RGBA(@color.transparent)
  }
  let idx = self.pix[self.pix_offset(x, y)].to_int()
  if idx < self.palette.length() {
    self.palette.at(idx)
  } else {
    RGBA(@color.transparent)
  }
}

///|
/// Return the 16-bit premultiplied `RGBA64` pixel at `(x, y)`.
pub fn Paletted::rgba64_at(
  self : Paletted,
  x : Int32,
  y : Int32,
) -> @color.RGBA64 {
  self.at(x, y).to_rgba64()
}

///|
/// Report whether every referenced palette color is opaque.
pub fn Paletted::is_opaque(self : Paletted) -> Bool {
  let present : FixedArray[Bool] = FixedArray::make(256, false)
  let w = self.rect.dx()
  let h = self.rect.dy()
  for y = 0; y < h; y = y + 1 {
    let row = y * self.stride
    for x = 0; x < w; x = x + 1 {
      present[self.pix[row + x].to_int()] = true
    }
  }
  let pal_len = self.palette.length()
  for i = 0; i < 256; i = i + 1 {
    if present[i] {
      if i >= pal_len || self.palette.at(i).to_rgba64().a != 0xFFFF {
        return false
      }
    }
  }
  true
}

///|
/// Compute `(w, h, cw, ch)` plane dimensions for a `YCbCr` image using floor
/// division (`>> 1`, `>> 2`) so negative coordinates stay strictly in bounds.
fn ycbcr_size(
  r : Rectangle,
  ratio : YCbCrSubsampleRatio,
) -> (Int64, Int64, Int64, Int64) {
  let min_x = r.min.x.to_int64()
  let min_y = r.min.y.to_int64()
  let max_x = r.max.x.to_int64()
  let max_y = r.max.y.to_int64()
  let w = max_x - min_x
  let h = max_y - min_y
  match ratio {
    Ratio422 => (w, h, ((max_x + 1L) >> 1) - (min_x >> 1), h)
    Ratio420 =>
      (
        w,
        h,
        ((max_x + 1L) >> 1) - (min_x >> 1),
        ((max_y + 1L) >> 1) - (min_y >> 1),
      )
    Ratio440 => (w, h, w, ((max_y + 1L) >> 1) - (min_y >> 1))
    Ratio411 => (w, h, ((max_x + 3L) >> 2) - (min_x >> 2), h)
    Ratio410 =>
      (
        w,
        h,
        ((max_x + 3L) >> 2) - (min_x >> 2),
        ((max_y + 1L) >> 1) - (min_y >> 1),
      )
    Ratio444 => (w, h, w, h)
  }
}

///|
/// In-memory planar Y'CbCr image with configurable chroma subsampling.
pub(all) struct YCbCr {
  y : FixedArray[Byte]
  cb : FixedArray[Byte]
  cr : FixedArray[Byte]
  y_stride : Int32
  c_stride : Int32
  subsample_ratio : YCbCrSubsampleRatio
  rect : Rectangle
}

///|
/// Allocate a new zero-initialized `YCbCr` image with bounds `r` and `subsample_ratio`.
pub fn YCbCr::new(
  r : Rectangle,
  subsample_ratio : YCbCrSubsampleRatio,
) -> YCbCr {
  let (w, h, cw, ch) = ycbcr_size(r, subsample_ratio)
  if w < 0L || h < 0L || cw < 0L || ch < 0L {
    abort("images: YCbCr rectangle has negative dimensions")
  }
  if w > 0x3FFF_FF00L || cw > 0x3FFF_FF00L {
    abort("images: YCbCr stride overflows buffer capacity")
  }
  let y_len = w * h
  let c_len = cw * ch
  if y_len > 0x3FFF_FF00L ||
    c_len > 0x3FFF_FF00L ||
    y_len + 2L * c_len > 0x3FFF_FF00L {
    abort("images: YCbCr dimensions overflow buffer capacity")
  }
  {
    y: FixedArray::make(y_len.to_int(), b'\x00'),
    cb: FixedArray::make(c_len.to_int(), b'\x00'),
    cr: FixedArray::make(c_len.to_int(), b'\x00'),
    y_stride: w.to_int(),
    c_stride: cw.to_int(),
    subsample_ratio,
    rect: r,
  }
}

///|
/// Return the index in `self.y` corresponding to `(x, y)`.
pub fn YCbCr::y_offset(self : YCbCr, x : Int32, y : Int32) -> Int32 {
  (y - self.rect.min.y) * self.y_stride + (x - self.rect.min.x)
}

///|
/// Return the index in `self.cb` and `self.cr` corresponding to `(x, y)`.
pub fn YCbCr::c_offset(self : YCbCr, x : Int32, y : Int32) -> Int32 {
  match self.subsample_ratio {
    Ratio422 =>
      (y - self.rect.min.y) * self.c_stride +
      ((x >> 1) - (self.rect.min.x >> 1))
    Ratio420 =>
      ((y >> 1) - (self.rect.min.y >> 1)) * self.c_stride +
      ((x >> 1) - (self.rect.min.x >> 1))
    Ratio440 =>
      ((y >> 1) - (self.rect.min.y >> 1)) * self.c_stride +
      (x - self.rect.min.x)
    Ratio411 =>
      (y - self.rect.min.y) * self.c_stride +
      ((x >> 2) - (self.rect.min.x >> 2))
    Ratio410 =>
      ((y >> 1) - (self.rect.min.y >> 1)) * self.c_stride +
      ((x >> 2) - (self.rect.min.x >> 2))
    Ratio444 => (y - self.rect.min.y) * self.c_stride + (x - self.rect.min.x)
  }
}

///|
/// Return the `YCbCr` pixel at `(x, y)`, or zero if out of bounds.
pub fn YCbCr::at(self : YCbCr, x : Int32, y : Int32) -> @color.YCbCr {
  if !pt(x, y).in_rect(self.rect) {
    return { y: b'\x00', cb: b'\x00', cr: b'\x00', }
  }
  let yi = self.y_offset(x, y)
  let ci = self.c_offset(x, y)
  { y: self.y[yi], cb: self.cb[ci], cr: self.cr[ci], }
}

///|
/// Return the 16-bit premultiplied `RGBA64` pixel at `(x, y)`.
pub fn YCbCr::rgba64_at(self : YCbCr, x : Int32, y : Int32) -> @color.RGBA64 {
  if !pt(x, y).in_rect(self.rect) {
    return { r: 0, g: 0, b: 0, a: 0, }
  }
  self.at(x, y).to_rgba64()
}

///|
/// In-memory 8-bit CMYK image.
pub(all) struct CMYK {
  pix : FixedArray[Byte]
  stride : Int32
  rect : Rectangle
}

///|
/// Allocate a new zero-initialized `CMYK` image with bounds `r`.
pub fn CMYK::new(r : Rectangle) -> CMYK {
  let len = pixel_buffer_len(4, r)
  { pix: FixedArray::make(len, b'\x00'), stride: 4 * r.dx(), rect: r, }
}

///|
/// Return the byte offset in `self.pix` of the pixel at `(x, y)`.
pub fn CMYK::pix_offset(self : CMYK, x : Int32, y : Int32) -> Int32 {
  (y - self.rect.min.y) * self.stride + (x - self.rect.min.x) * 4
}

///|
/// Return the `CMYK` pixel at `(x, y)`, or zero if out of bounds.
pub fn CMYK::at(self : CMYK, x : Int32, y : Int32) -> @color.CMYK {
  if !pt(x, y).in_rect(self.rect) {
    return { c: b'\x00', m: b'\x00', y: b'\x00', k: b'\x00', }
  }
  let i = self.pix_offset(x, y)
  {
    c: self.pix[i],
    m: self.pix[i + 1],
    y: self.pix[i + 2],
    k: self.pix[i + 3],
  }
}

///|
/// Return the 16-bit premultiplied `RGBA64` pixel at `(x, y)`.
pub fn CMYK::rgba64_at(self : CMYK, x : Int32, y : Int32) -> @color.RGBA64 {
  if !pt(x, y).in_rect(self.rect) {
    return { r: 0, g: 0, b: 0, a: 0, }
  }
  self.at(x, y).to_rgba64()
}

///|
/// Set the pixel at `(x, y)` to `c`. Out-of-bounds writes are ignored.
pub fn CMYK::set(self : CMYK, x : Int32, y : Int32, c : @color.CMYK) -> Unit {
  if !pt(x, y).in_rect(self.rect) {
    return
  }
  let i = self.pix_offset(x, y)
  self.pix[i] = c.c
  self.pix[i + 1] = c.m
  self.pix[i + 2] = c.y
  self.pix[i + 3] = c.k
}

///|
/// Unified image value across all supported pixel formats.
pub(all) enum Image {
  RGBA(RGBA)
  NRGBA(NRGBA)
  RGBA64(RGBA64)
  NRGBA64(NRGBA64)
  Gray(Gray)
  Gray16(Gray16)
  Paletted(Paletted)
  YCbCr(YCbCr)
  CMYK(CMYK)
}

///|
/// Return the bounding rectangle of `self`.
pub fn Image::bounds(self : Image) -> Rectangle {
  match self {
    RGBA(img) => img.rect
    NRGBA(img) => img.rect
    RGBA64(img) => img.rect
    NRGBA64(img) => img.rect
    Gray(img) => img.rect
    Gray16(img) => img.rect
    Paletted(img) => img.rect
    YCbCr(img) => img.rect
    CMYK(img) => img.rect
  }
}

///|
/// Return the width of `self` in pixels.
pub fn Image::width(self : Image) -> Int32 {
  self.bounds().dx()
}

///|
/// Return the height of `self` in pixels.
pub fn Image::height(self : Image) -> Int32 {
  self.bounds().dy()
}

///|
/// Return the `ColorModel` tag of `self`.
pub fn Image::color_model(self : Image) -> ColorModel {
  match self {
    RGBA(_) => RGBA
    NRGBA(_) => NRGBA
    RGBA64(_) => RGBA64
    NRGBA64(_) => NRGBA64
    Gray(_) => Gray
    Gray16(_) => Gray16
    Paletted(_) => Paletted
    YCbCr(_) => YCbCr
    CMYK(_) => CMYK
  }
}

///|
/// Return the 16-bit premultiplied `RGBA64` color at `(x, y)`.
pub fn Image::rgba64_at(self : Image, x : Int32, y : Int32) -> @color.RGBA64 {
  match self {
    RGBA(img) => img.rgba64_at(x, y)
    NRGBA(img) => img.rgba64_at(x, y)
    RGBA64(img) => img.at(x, y)
    NRGBA64(img) => img.rgba64_at(x, y)
    Gray(img) => img.rgba64_at(x, y)
    Gray16(img) => img.rgba64_at(x, y)
    Paletted(img) => img.rgba64_at(x, y)
    YCbCr(img) => img.rgba64_at(x, y)
    CMYK(img) => img.rgba64_at(x, y)
  }
}

///|
/// Return the 8-bit premultiplied `RGBA` color at `(x, y)`.
pub fn Image::rgba_at(self : Image, x : Int32, y : Int32) -> @color.RGBA {
  match self {
    RGBA(img) => img.at(x, y)
    Paletted(img) => img.at(x, y).to_rgba()
    _ => self.rgba64_at(x, y).to_rgba()
  }
}

///|
/// Report whether every pixel in `self` is fully opaque.
pub fn Image::is_opaque(self : Image) -> Bool {
  match self {
    RGBA(img) => img.is_opaque()
    NRGBA(img) => img.is_opaque()
    RGBA64(img) => img.is_opaque()
    NRGBA64(img) => img.is_opaque()
    Paletted(img) => img.is_opaque()
    Gray(_) | Gray16(_) | YCbCr(_) | CMYK(_) => true
  }
}

///|
/// Convert `self` to an 8-bit premultiplied `RGBA` image with the same bounds.
pub fn Image::to_rgba(self : Image) -> RGBA {
  let b = self.bounds()
  let dst = RGBA::new(b)
  for y = b.min.y; y < b.max.y; y = y + 1 {
    for x = b.min.x; x < b.max.x; x = x + 1 {
      dst.set(x, y, self.rgba_at(x, y))
    }
  }
  dst
}

///|
/// Convert `self` to an 8-bit non-premultiplied `NRGBA` image with the same bounds.
pub fn Image::to_nrgba(self : Image) -> NRGBA {
  let b = self.bounds()
  let dst = NRGBA::new(b)
  for y = b.min.y; y < b.max.y; y = y + 1 {
    for x = b.min.x; x < b.max.x; x = x + 1 {
      let c = match self {
        NRGBA(img) => img.at(x, y)
        Paletted(img) => img.at(x, y).to_nrgba()
        _ => self.rgba64_at(x, y).to_nrgba()
      }
      dst.set(x, y, c)
    }
  }
  dst
}
