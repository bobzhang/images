# bobzhang/images

A pure MoonBit port of Go's standard library `image` packages (plus `lzw`),
designed with minimal public APIs (zero custom public traits) and full Go 1.26.5
codec parity.

## Packages

- `bobzhang/images`: Geometry (`Point`, `Rectangle`), core pixel buffers
  (`RGBA`, `NRGBA`, `RGBA64`, `NRGBA64`, `Gray`, `Gray16`, `Paletted`, `YCbCr`,
  `CMYK`), unified `Image` enum, and `Config`.
- `bobzhang/images/color`: Color representations, premultiplication/luma/YCbCr/CMYK
  conversions, and `Palette` nearest-color matching.
- `bobzhang/images/color/palette`: Standard 256-color `plan9()` and 216-color
  `websafe()` palettes.
- `bobzhang/images/draw`: Porter-Duff `Over` / `Src` compositing (`draw`,
  `draw_uniform`, `draw_mask`) and Floyd-Steinberg error-diffusion quantization
  (`draw_paletted`).
- `bobzhang/images/lzw`: Variable-width 12-bit LZW compression and decompression
  (`Lsb` and `Msb` orders) with `max_output_bytes` bomb protection.
- `bobzhang/images/png`: Full PNG encoder and decoder (Gray/RGB/Paletted/GrayAlpha/RGBA,
  bit depths 1/2/4/8/16, `PLTE` + `tRNS`, Adam7 interlacing, adaptive filters).
- `bobzhang/images/gif`: Full GIF87a/GIF89a single-frame and animated encoder
  and decoder (global/local color tables, interlacing, transparency, disposal,
  looping, Floyd-Steinberg dithering).
- `bobzhang/images/jpeg`: Full baseline/extended/progressive JPEG decoder
  (all 6 YCbCr subsampling ratios, Gray, RGB, CMYK/YCbCrK, restart markers) and
  baseline 4:2:0 / grayscale JPEG encoder.

## Quick Example

```mbt check
///|
test "create and inspect an RGBA image" {
  let img = @images.RGBA::new(@images.rect(0, 0, 4, 4))
  img.set(1, 2, { r: b'\xFF', g: b'\x80', b: b'\x00', a: b'\xFF', })
  inspect(img.at(1, 2).r.to_int(), content="255")
  inspect(img.at(1, 2).g.to_int(), content="128")
  let wrapped : @images.Image = RGBA(img)
  inspect(wrapped.width(), content="4")
  inspect(wrapped.height(), content="4")
}
```
