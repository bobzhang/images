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
let cached_plan9 : @color.Palette = build_plan9()

///|
let cached_websafe : @color.Palette = build_websafe()

///|
fn build_plan9() -> @color.Palette {
  let entries : FixedArray[@color.RGBA] = FixedArray::make(256, {
    r: b'\x00',
    g: b'\x00',
    b: b'\x00',
    a: b'\xFF',
  })
  let mut i = 0
  for r = 0; r != 4; r = r + 1 {
    for v = 0; v != 4; v = v + 1 {
      let mut j = v - r
      for g = 0; g != 4; g = g + 1 {
        for b = 0; b != 4; b = b + 1 {
          let mut den = r
          if g > den {
            den = g
          }
          if b > den {
            den = b
          }
          let (cr, cg, cb) = if den == 0 {
            let x = 0x11 * v
            (x, x, x)
          } else {
            let num = 17 * (4 * den + v)
            (r * num / den, g * num / den, b * num / den)
          }
          entries[i + (j & 0x0F)] = {
            r: cr.to_byte(),
            g: cg.to_byte(),
            b: cb.to_byte(),
            a: b'\xFF',
          }
          j += 1
        }
      }
      i += 16
    }
  }
  let out : Array[@color.RGBA] = Array(capacity=256)
  for k = 0; k < 256; k = k + 1 {
    out.push(entries[k])
  }
  @color.Palette::from_rgba(out)
}

///|
/// Return the 256-color Plan 9 palette matching Go's `image/color/palette.Plan9`.
pub fn plan9() -> @color.Palette {
  cached_plan9
}

///|
fn build_websafe() -> @color.Palette {
  let out : Array[@color.RGBA] = Array(capacity=216)
  for r = 0; r < 6; r = r + 1 {
    for g = 0; g < 6; g = g + 1 {
      for b = 0; b < 6; b = b + 1 {
        out.push({
          r: (0x33 * r).to_byte(),
          g: (0x33 * g).to_byte(),
          b: (0x33 * b).to_byte(),
          a: b'\xFF',
        })
      }
    }
  }
  @color.Palette::from_rgba(out)
}

///|
/// Return the 216-color WebSafe palette matching Go's `image/color/palette.WebSafe`.
pub fn websafe() -> @color.Palette {
  cached_websafe
}
