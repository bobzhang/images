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
const M : UInt32 = 0xFFFFU

///|
/// Porter-Duff compositing operator.
#derive(Eq, @debug.Debug)
pub(all) enum Op {
  /// `(src in mask) over dst` (alpha blending).
  Over
  /// `src in mask` (replace destination).
  Src
}

///|
fn clip(
  dst_bounds : @images.Rectangle,
  r : @images.Rectangle,
  src_bounds : @images.Rectangle,
  sp : @images.Point,
  mask_bounds : @images.Rectangle?,
  mp : @images.Point,
) -> (@images.Rectangle, @images.Point, @images.Point) {
  let orig = r.min
  let mut cr = r.intersect(dst_bounds)
  cr = cr.intersect(src_bounds.add(orig.sub(sp)))
  match mask_bounds {
    Some(mb) => cr = cr.intersect(mb.add(orig.sub(mp)))
    None => ()
  }
  let dx = cr.min.x - orig.x
  let dy = cr.min.y - orig.y
  if dx == 0 && dy == 0 {
    (cr, sp, mp)
  } else {
    (cr, { x: sp.x + dx, y: sp.y + dy, }, { x: mp.x + dx, y: mp.y + dy, })
  }
}

///|
fn process_backward(
  dst : @images.RGBA,
  r : @images.Rectangle,
  src : @images.Image,
  sp : @images.Point,
) -> Bool {
  match src {
    RGBA(s) =>
      physical_equal(dst.pix, s.pix) &&
      r.overlaps(r.add(sp.sub(r.min))) &&
      (sp.y < r.min.y || (sp.y == r.min.y && sp.x < r.min.x))
    _ => false
  }
}

///|
/// Fill rectangle `r` in `dst` with uniform color `c` using compositing
/// operator `op` (default `Over`).
pub fn draw_uniform(
  dst : @images.RGBA,
  r : @images.Rectangle,
  c : @color.RGBA,
  op~ : Op = Over,
) -> Unit {
  let cr = r.intersect(dst.rect)
  if cr.is_empty() {
    return
  }
  let w = cr.dx()
  let h = cr.dy()
  if op == Src || c.a == b'\xFF' {
    let mut i0 = dst.pix_offset(cr.min.x, cr.min.y)
    for _y = 0; _y < h; _y = _y + 1 {
      let mut i = i0
      for _x = 0; _x < w; _x = _x + 1 {
        dst.pix[i] = c.r
        dst.pix[i + 1] = c.g
        dst.pix[i + 2] = c.b
        dst.pix[i + 3] = c.a
        i += 4
      }
      i0 += dst.stride
    }
  } else {
    let sr = c.r.to_uint() * 0x101U
    let sg = c.g.to_uint() * 0x101U
    let sb = c.b.to_uint() * 0x101U
    let sa = c.a.to_uint() * 0x101U
    let a = (M - sa) * 0x101U
    let mut i0 = dst.pix_offset(cr.min.x, cr.min.y)
    for _y = 0; _y < h; _y = _y + 1 {
      let mut i = i0
      for _x = 0; _x < w; _x = _x + 1 {
        let dr = dst.pix[i].to_uint()
        let dg = dst.pix[i + 1].to_uint()
        let db = dst.pix[i + 2].to_uint()
        let da = dst.pix[i + 3].to_uint()
        dst.pix[i] = ((dr * a / M + sr) >> 8).to_byte()
        dst.pix[i + 1] = ((dg * a / M + sg) >> 8).to_byte()
        dst.pix[i + 2] = ((db * a / M + sb) >> 8).to_byte()
        dst.pix[i + 3] = ((da * a / M + sa) >> 8).to_byte()
        i += 4
      }
      i0 += dst.stride
    }
  }
}

///|
/// Align `r.min` in `dst` with `sp` in `src` and composite `src` onto `dst`
/// over rectangle `r` using operator `op` (default `Over`).
pub fn draw(
  dst : @images.RGBA,
  r : @images.Rectangle,
  src : @images.Image,
  sp : @images.Point,
  op~ : Op = Over,
) -> Unit {
  let (cr, sp, _) = clip(dst.rect, r, src.bounds(), sp, None, { x: 0, y: 0, })
  if cr.is_empty() {
    return
  }
  let backward = process_backward(dst, cr, src, sp)
  let (x0, x1, dx) = if backward {
    (cr.max.x - 1, cr.min.x - 1, -1)
  } else {
    (cr.min.x, cr.max.x, 1)
  }
  let (y0, y1, dy) = if backward {
    (cr.max.y - 1, cr.min.y - 1, -1)
  } else {
    (cr.min.y, cr.max.y, 1)
  }
  let mut sy = sp.y + y0 - cr.min.y
  let sx0 = sp.x + x0 - cr.min.x
  let sx1 = sx0 + (x1 - x0)
  let mut i0 = dst.pix_offset(x0, y0)
  let di = dx * 4
  match src {
    RGBA(s) =>
      if op == Src {
        for y = y0; y != y1; y = y + dy {
          let mut i = i0
          let mut si = s.pix_offset(sx0, sy)
          for sx = sx0; sx != sx1; sx = sx + dx {
            dst.pix[i] = s.pix[si]
            dst.pix[i + 1] = s.pix[si + 1]
            dst.pix[i + 2] = s.pix[si + 2]
            dst.pix[i + 3] = s.pix[si + 3]
            i += di
            si += di
          }
          i0 += dy * dst.stride
          sy += dy
        }
      } else {
        for y = y0; y != y1; y = y + dy {
          let mut i = i0
          let mut si = s.pix_offset(sx0, sy)
          for sx = sx0; sx != sx1; sx = sx + dx {
            let sr = s.pix[si].to_uint() * 0x101U
            let sg = s.pix[si + 1].to_uint() * 0x101U
            let sb = s.pix[si + 2].to_uint() * 0x101U
            let sa = s.pix[si + 3].to_uint() * 0x101U
            let a = (M - sa) * 0x101U
            let dr = dst.pix[i].to_uint()
            let dg = dst.pix[i + 1].to_uint()
            let db = dst.pix[i + 2].to_uint()
            let da = dst.pix[i + 3].to_uint()
            dst.pix[i] = ((dr * a / M + sr) >> 8).to_byte()
            dst.pix[i + 1] = ((dg * a / M + sg) >> 8).to_byte()
            dst.pix[i + 2] = ((db * a / M + sb) >> 8).to_byte()
            dst.pix[i + 3] = ((da * a / M + sa) >> 8).to_byte()
            i += di
            si += di
          }
          i0 += dy * dst.stride
          sy += dy
        }
      }
    Gray(s) =>
      for y = y0; y != y1; y = y + dy {
        let mut i = i0
        let mut si = s.pix_offset(sx0, sy)
        for sx = sx0; sx != sx1; sx = sx + dx {
          let v = s.pix[si]
          dst.pix[i] = v
          dst.pix[i + 1] = v
          dst.pix[i + 2] = v
          dst.pix[i + 3] = b'\xFF'
          i += di
          si += dx
        }
        i0 += dy * dst.stride
        sy += dy
      }
    _ =>
      if op == Over {
        for y = y0; y != y1; y = y + dy {
          let mut i = i0
          for sx = sx0; sx != sx1; sx = sx + dx {
            let srgba = src.rgba64_at(sx, sy)
            let dr = dst.pix[i].to_uint()
            let dg = dst.pix[i + 1].to_uint()
            let db = dst.pix[i + 2].to_uint()
            let da = dst.pix[i + 3].to_uint()
            let a = (M - srgba.a.to_uint()) * 0x101U
            dst.pix[i] = ((dr * a / M + srgba.r.to_uint()) >> 8).to_byte()
            dst.pix[i + 1] = ((dg * a / M + srgba.g.to_uint()) >> 8).to_byte()
            dst.pix[i + 2] = ((db * a / M + srgba.b.to_uint()) >> 8).to_byte()
            dst.pix[i + 3] = ((da * a / M + srgba.a.to_uint()) >> 8).to_byte()
            i += di
          }
          i0 += dy * dst.stride
          sy += dy
        }
      } else {
        for y = y0; y != y1; y = y + dy {
          let mut i = i0
          for sx = sx0; sx != sx1; sx = sx + dx {
            let srgba = src.rgba64_at(sx, sy)
            dst.pix[i] = (srgba.r.to_uint() >> 8).to_byte()
            dst.pix[i + 1] = (srgba.g.to_uint() >> 8).to_byte()
            dst.pix[i + 2] = (srgba.b.to_uint() >> 8).to_byte()
            dst.pix[i + 3] = (srgba.a.to_uint() >> 8).to_byte()
            i += di
          }
          i0 += dy * dst.stride
          sy += dy
        }
      }
  }
}

///|
/// Align `r.min` in `dst` with `sp` in `src` and `mp` in `mask`, and composite
/// `(src in mask)` onto `dst` using operator `op` (default `Over`).
pub fn draw_mask(
  dst : @images.RGBA,
  r : @images.Rectangle,
  src : @images.Image,
  sp : @images.Point,
  mask : @images.Image,
  mp : @images.Point,
  op~ : Op = Over,
) -> Unit {
  let (cr, sp, mp) = clip(
    dst.rect,
    r,
    src.bounds(),
    sp,
    Some(mask.bounds()),
    mp,
  )
  if cr.is_empty() {
    return
  }
  let backward = process_backward(dst, cr, src, sp) ||
    process_backward(dst, cr, mask, mp)
  let (x0, x1, dx) = if backward {
    (cr.max.x - 1, cr.min.x - 1, -1)
  } else {
    (cr.min.x, cr.max.x, 1)
  }
  let (y0, y1, dy) = if backward {
    (cr.max.y - 1, cr.min.y - 1, -1)
  } else {
    (cr.min.y, cr.max.y, 1)
  }
  let mut sy = sp.y + y0 - cr.min.y
  let mut my = mp.y + y0 - cr.min.y
  let sx0 = sp.x + x0 - cr.min.x
  let mx0 = mp.x + x0 - cr.min.x
  let sx1 = sx0 + (x1 - x0)
  let mut i0 = dst.pix_offset(x0, y0)
  let di = dx * 4
  if op == Over {
    for y = y0; y != y1; y = y + dy {
      let mut i = i0
      let mut mx = mx0
      for sx = sx0; sx != sx1; sx = sx + dx {
        let ma = mask.rgba64_at(mx, my).a.to_uint()
        let srgba = src.rgba64_at(sx, sy)
        let dr = dst.pix[i].to_uint()
        let dg = dst.pix[i + 1].to_uint()
        let db = dst.pix[i + 2].to_uint()
        let da = dst.pix[i + 3].to_uint()
        let a = (M - srgba.a.to_uint() * ma / M) * 0x101U
        dst.pix[i] = (((dr * a + srgba.r.to_uint() * ma) / M) >> 8).to_byte()
        dst.pix[i + 1] = (((dg * a + srgba.g.to_uint() * ma) / M) >> 8).to_byte()
        dst.pix[i + 2] = (((db * a + srgba.b.to_uint() * ma) / M) >> 8).to_byte()
        dst.pix[i + 3] = (((da * a + srgba.a.to_uint() * ma) / M) >> 8).to_byte()
        i += di
        mx += dx
      }
      i0 += dy * dst.stride
      sy += dy
      my += dy
    }
  } else {
    for y = y0; y != y1; y = y + dy {
      let mut i = i0
      let mut mx = mx0
      for sx = sx0; sx != sx1; sx = sx + dx {
        let ma = mask.rgba64_at(mx, my).a.to_uint()
        let srgba = src.rgba64_at(sx, sy)
        dst.pix[i] = ((srgba.r.to_uint() * ma / M) >> 8).to_byte()
        dst.pix[i + 1] = ((srgba.g.to_uint() * ma / M) >> 8).to_byte()
        dst.pix[i + 2] = ((srgba.b.to_uint() * ma / M) >> 8).to_byte()
        dst.pix[i + 3] = ((srgba.a.to_uint() * ma / M) >> 8).to_byte()
        i += di
        mx += dx
      }
      i0 += dy * dst.stride
      sy += dy
      my += dy
    }
  }
}

///|
fn clamp16(i : Int32) -> Int32 {
  if i < 0 {
    0
  } else if i > 0xFFFF {
    0xFFFF
  } else {
    i
  }
}

///|
fn sq_diff_i32(x : Int32, y : Int32) -> UInt32 {
  let d = (x - y).reinterpret_as_uint()
  (d * d) >> 2
}

///|
/// Draw `src` into paletted image `dst` over rectangle `r`, optionally using
/// Floyd-Steinberg error diffusion (`dither=true`), matching Go's
/// `image/draw.FloydSteinberg` / `drawPaletted`.
pub fn draw_paletted(
  dst : @images.Paletted,
  r : @images.Rectangle,
  src : @images.Image,
  sp : @images.Point,
  dither~ : Bool = false,
) -> Unit {
  let (cr, sp, _) = clip(dst.rect, r, src.bounds(), sp, None, { x: 0, y: 0, })
  if cr.is_empty() || dst.palette.length() == 0 {
    return
  }
  let n_pal = dst.palette.length().min(256)
  let pal_r = FixedArray::make(n_pal, 0)
  let pal_g = FixedArray::make(n_pal, 0)
  let pal_b = FixedArray::make(n_pal, 0)
  let pal_a = FixedArray::make(n_pal, 0)
  for i = 0; i < n_pal; i = i + 1 {
    let c = dst.palette.at(i).to_rgba64()
    pal_r[i] = c.r.to_int()
    pal_g[i] = c.g.to_int()
    pal_b[i] = c.b.to_int()
    pal_a[i] = c.a.to_int()
  }
  let w = cr.dx()
  let h = cr.dy()
  let err_len64 = if dither { (w.to_int64() + 2L) * 4L } else { 0L }
  if err_len64 * 4L > 0x3FFF_FF00L {
    abort("draw: dithering row buffer exceeds maximum capacity")
  }
  let err_len = err_len64.to_int()
  let mut err_curr = FixedArray::make(err_len, 0)
  let mut err_next = FixedArray::make(err_len, 0)
  let base_off = dst.pix_offset(cr.min.x, cr.min.y)
  for y = 0; y < h; y = y + 1 {
    let row_off = base_off + y * dst.stride
    for x = 0; x < w; x = x + 1 {
      let srgba = src.rgba64_at(sp.x + x, sp.y + y)
      let mut er = srgba.r.to_int()
      let mut eg = srgba.g.to_int()
      let mut eb = srgba.b.to_int()
      let mut ea = srgba.a.to_int()
      if dither {
        let eoff = (x + 1) * 4
        er = clamp16(er + err_curr[eoff] / 16)
        eg = clamp16(eg + err_curr[eoff + 1] / 16)
        eb = clamp16(eb + err_curr[eoff + 2] / 16)
        ea = clamp16(ea + err_curr[eoff + 3] / 16)
      }
      let mut best_index = 0
      let mut best_sum = 0xFFFF_FFFFU
      for idx = 0; idx < n_pal; idx = idx + 1 {
        let sum = sq_diff_i32(er, pal_r[idx]) +
          sq_diff_i32(eg, pal_g[idx]) +
          sq_diff_i32(eb, pal_b[idx]) +
          sq_diff_i32(ea, pal_a[idx])
        if sum < best_sum {
          best_index = idx
          best_sum = sum
          if sum == 0U {
            break
          }
        }
      }
      dst.pix[row_off + x] = best_index.to_byte()
      if dither {
        er -= pal_r[best_index]
        eg -= pal_g[best_index]
        eb -= pal_b[best_index]
        ea -= pal_a[best_index]
        let n0 = x * 4
        let n1 = (x + 1) * 4
        let n2 = (x + 2) * 4
        err_next[n0] += er * 3
        err_next[n0 + 1] += eg * 3
        err_next[n0 + 2] += eb * 3
        err_next[n0 + 3] += ea * 3
        err_next[n1] += er * 5
        err_next[n1 + 1] += eg * 5
        err_next[n1 + 2] += eb * 5
        err_next[n1 + 3] += ea * 5
        err_next[n2] += er
        err_next[n2 + 1] += eg
        err_next[n2 + 2] += eb
        err_next[n2 + 3] += ea
        err_curr[n2] += er * 7
        err_curr[n2 + 1] += eg * 7
        err_curr[n2 + 2] += eb * 7
        err_curr[n2 + 3] += ea * 7
      }
    }
    if dither {
      let tmp = err_curr
      err_curr = err_next
      err_next = tmp
      err_next.fill(0)
    }
  }
}
