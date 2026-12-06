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
test "Point and Rectangle geometry" {
  let r = @images.rect(10, 20, 2, 5)
  @test.assert_eq(r, { min: { x: 2, y: 5, }, max: { x: 10, y: 20, }, })
  inspect(r.dx(), content="8")
  inspect(r.dy(), content="15")
  inspect(r.is_empty(), content="false")
  inspect(@images.pt(2, 5).in_rect(r), content="true")
  inspect(@images.pt(10, 20).in_rect(r), content="false")
  let r2 = @images.rect(5, 10, 15, 25)
  @test.assert_eq(r.intersect(r2), @images.rect(5, 10, 10, 20))
  @test.assert_eq(r.union(r2), @images.rect(2, 5, 15, 25))
  inspect(r.overlaps(r2), content="true")
  let disjoint = @images.rect(100, 100, 110, 110)
  inspect(r.overlaps(disjoint), content="false")
  @test.assert_eq(r.intersect(disjoint), @images.rect(0, 0, 0, 0))
  @test.assert_eq(r.inset(2), @images.rect(4, 7, 8, 18))
  @test.assert_eq(r.inset(100), @images.rect(6, 12, 6, 12))
}

///|
test "RGBA, NRGBA, Gray, Gray16, Paletted, YCbCr, CMYK roundtrip" {
  let b = @images.rect(1, 2, 5, 6)
  let rgba = @images.RGBA::new(b)
  rgba.set(2, 3, { r: b'\x10', g: b'\x20', b: b'\x30', a: b'\xFF', })
  @test.assert_eq(rgba.at(2, 3), {
    r: b'\x10',
    g: b'\x20',
    b: b'\x30',
    a: b'\xFF',
  })
  // Out of bounds reads return zero
  @test.assert_eq(rgba.at(0, 0), {
    r: b'\x00',
    g: b'\x00',
    b: b'\x00',
    a: b'\x00',
  })
  inspect(rgba.is_opaque(), content="false")
  let g16 = @images.Gray16::new(@images.rect(0, 0, 2, 2))
  g16.set(1, 1, { y: 0x1234, })
  @test.assert_eq(g16.at(1, 1), { y: 0x1234, })
  let pal = @color.Palette::from_rgba([@color.black, @color.white])
  let pimg = @images.Paletted::new(@images.rect(0, 0, 2, 2), pal)
  pimg.set_color_index(1, 0, b'\x01')
  @test.assert_eq(pimg.at(1, 0).to_rgba(), @color.white)
  inspect(pimg.is_opaque(), content="true")
  // YCbCr odd bounds across all 6 subsample ratios
  let ratios : FixedArray[@images.YCbCrSubsampleRatio] = [
    Ratio444,
    Ratio422,
    Ratio420,
    Ratio440,
    Ratio411,
    Ratio410,
  ]
  for ratio in ratios {
    let yimg = @images.YCbCr::new(@images.rect(1, 1, 9, 7), ratio)
    for y = 1; y < 7; y = y + 1 {
      for x = 1; x < 9; x = x + 1 {
        let yi = yimg.y_offset(x, y)
        let ci = yimg.c_offset(x, y)
        assert_true(yi >= 0 && yi < yimg.y.length())
        assert_true(ci >= 0 && ci < yimg.cb.length())
      }
    }
  }
}

///|
test "YCbCr negative coordinates across all subsampling ratios" {
  let ratios : FixedArray[@images.YCbCrSubsampleRatio] = [
    Ratio444,
    Ratio422,
    Ratio420,
    Ratio440,
    Ratio411,
    Ratio410,
  ]
  let rects : FixedArray[@images.Rectangle] = [
    @images.rect(-2, 0, 0, 1),
    @images.rect(-1, -1, 0, 0),
    @images.rect(-5, -5, 3, 3),
    @images.rect(-4, -3, -1, 2),
  ]
  for ratio in ratios {
    for r in rects {
      let yimg = @images.YCbCr::new(r, ratio)
      for y = r.min.y; y < r.max.y; y = y + 1 {
        for x = r.min.x; x < r.max.x; x = x + 1 {
          let yi = yimg.y_offset(x, y)
          let ci = yimg.c_offset(x, y)
          assert_true(yi >= 0 && yi < yimg.y.length())
          assert_true(ci >= 0 && ci < yimg.cb.length())
          ignore(yimg.at(x, y))
        }
      }
    }
  }
}

///|
test "Image::to_nrgba preserves straight-alpha Paletted entries" {
  let pal = @color.Palette::new([
    NRGBA({ r: b'\x12', g: b'\x34', b: b'\x56', a: b'\x00', }),
    NRGBA({ r: b'\xAA', g: b'\xBB', b: b'\xCC', a: b'\x01', }),
  ])
  let p = @images.Paletted::new(@images.rect(0, 0, 2, 1), pal)
  p.set_color_index(0, 0, b'\x00')
  p.set_color_index(1, 0, b'\x01')
  let n = @images.Image::Paletted(p).to_nrgba()
  @test.assert_eq(n.at(0, 0), {
    r: b'\x12',
    g: b'\x34',
    b: b'\x56',
    a: b'\x00',
  })
  @test.assert_eq(n.at(1, 0), {
    r: b'\xAA',
    g: b'\xBB',
    b: b'\xCC',
    a: b'\x01',
  })
}
