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
/// An `(x, y)` integer coordinate pair. The axes increase right and down.
#derive(Eq, @debug.Debug)
pub(all) struct Point {
  x : Int32
  y : Int32
}

///|
/// Shorthand constructor for `Point::{ x, y }`.
pub fn pt(x : Int32, y : Int32) -> Point {
  { x, y, }
}

///|
/// Return the vector `self + q`.
pub fn Point::add(self : Point, q : Point) -> Point {
  { x: self.x + q.x, y: self.y + q.y, }
}

///|
/// Return the vector `self - q`.
pub fn Point::sub(self : Point, q : Point) -> Point {
  { x: self.x - q.x, y: self.y - q.y, }
}

///|
/// Return the vector `self * k`.
pub fn Point::mul(self : Point, k : Int32) -> Point {
  { x: self.x * k, y: self.y * k, }
}

///|
/// Return the vector `self / k`.
pub fn Point::div(self : Point, k : Int32) -> Point {
  { x: self.x / k, y: self.y / k, }
}

///|
/// Report whether `self` is within `r` (`r.min.x <= self.x < r.max.x` and
/// `r.min.y <= self.y < r.max.y`).
pub fn Point::in_rect(self : Point, r : Rectangle) -> Bool {
  r.min.x <= self.x && self.x < r.max.x && r.min.y <= self.y && self.y < r.max.y
}

///|
/// A half-open rectangle containing points `(x, y)` with
/// `min.x <= x < max.x` and `min.y <= y < max.y`.
#derive(Eq, @debug.Debug)
pub(all) struct Rectangle {
  min : Point
  max : Point
}

///|
/// Shorthand constructor for a canonical `Rectangle` from `(x0, y0)` to `(x1, y1)`.
/// Swaps coordinates if `x0 > x1` or `y0 > y1`, matching Go's `image.Rect`.
pub fn rect(x0 : Int32, y0 : Int32, x1 : Int32, y1 : Int32) -> Rectangle {
  let (x0, x1) = if x0 > x1 { (x1, x0) } else { (x0, x1) }
  let (y0, y1) = if y0 > y1 { (y1, y0) } else { (y0, y1) }
  { min: { x: x0, y: y0, }, max: { x: x1, y: y1, }, }
}

///|
/// Return the width of `self`.
pub fn Rectangle::dx(self : Rectangle) -> Int32 {
  self.max.x - self.min.x
}

///|
/// Return the height of `self`.
pub fn Rectangle::dy(self : Rectangle) -> Int32 {
  self.max.y - self.min.y
}

///|
/// Return the width and height of `self` as a `Point`.
pub fn Rectangle::size(self : Rectangle) -> Point {
  { x: self.max.x - self.min.x, y: self.max.y - self.min.y, }
}

///|
/// Report whether `self` contains no points.
pub fn Rectangle::is_empty(self : Rectangle) -> Bool {
  self.min.x >= self.max.x || self.min.y >= self.max.y
}

///|
/// Return `self` translated by `p`.
pub fn Rectangle::add(self : Rectangle, p : Point) -> Rectangle {
  {
    min: { x: self.min.x + p.x, y: self.min.y + p.y, },
    max: { x: self.max.x + p.x, y: self.max.y + p.y, },
  }
}

///|
/// Return `self` translated by `-p`.
pub fn Rectangle::sub(self : Rectangle, p : Point) -> Rectangle {
  {
    min: { x: self.min.x - p.x, y: self.min.y - p.y, },
    max: { x: self.max.x - p.x, y: self.max.y - p.y, },
  }
}

///|
/// Return `self` inset by `n` (which may be negative). If `self.dx() < 2 * n`,
/// the returned rectangle is centered horizontally; similarly vertically.
pub fn Rectangle::inset(self : Rectangle, n : Int32) -> Rectangle {
  let (min_x, max_x) = if self.dx() < 2 * n {
    let mid = (self.min.x + self.max.x) / 2
    (mid, mid)
  } else {
    (self.min.x + n, self.max.x - n)
  }
  let (min_y, max_y) = if self.dy() < 2 * n {
    let mid = (self.min.y + self.max.y) / 2
    (mid, mid)
  } else {
    (self.min.y + n, self.max.y - n)
  }
  { min: { x: min_x, y: min_y, }, max: { x: max_x, y: max_y, }, }
}

///|
/// Return the largest rectangle contained by both `self` and `s`.
/// Returns the zero rectangle if they do not overlap.
pub fn Rectangle::intersect(self : Rectangle, s : Rectangle) -> Rectangle {
  let min_x = if self.min.x < s.min.x { s.min.x } else { self.min.x }
  let min_y = if self.min.y < s.min.y { s.min.y } else { self.min.y }
  let max_x = if self.max.x > s.max.x { s.max.x } else { self.max.x }
  let max_y = if self.max.y > s.max.y { s.max.y } else { self.max.y }
  if min_x >= max_x || min_y >= max_y {
    { min: { x: 0, y: 0, }, max: { x: 0, y: 0, }, }
  } else {
    { min: { x: min_x, y: min_y, }, max: { x: max_x, y: max_y, }, }
  }
}

///|
/// Return the smallest rectangle that contains both `self` and `s`.
pub fn Rectangle::union(self : Rectangle, s : Rectangle) -> Rectangle {
  if self.is_empty() {
    return s
  }
  if s.is_empty() {
    return self
  }
  let min_x = if self.min.x > s.min.x { s.min.x } else { self.min.x }
  let min_y = if self.min.y > s.min.y { s.min.y } else { self.min.y }
  let max_x = if self.max.x < s.max.x { s.max.x } else { self.max.x }
  let max_y = if self.max.y < s.max.y { s.max.y } else { self.max.y }
  { min: { x: min_x, y: min_y, }, max: { x: max_x, y: max_y, }, }
}

///|
/// Report whether `self` and `s` have a non-empty intersection.
pub fn Rectangle::overlaps(self : Rectangle, s : Rectangle) -> Bool {
  !self.is_empty() &&
  !s.is_empty() &&
  self.min.x < s.max.x &&
  s.min.x < self.max.x &&
  self.min.y < s.max.y &&
  s.min.y < self.max.y
}

///|
/// Return the canonical version of `self`, swapping `min` and `max` coordinates
/// if necessary so `min.x <= max.x` and `min.y <= max.y`.
pub fn Rectangle::canon(self : Rectangle) -> Rectangle {
  rect(self.min.x, self.min.y, self.max.x, self.max.y)
}

///|
/// Report whether every point in `self` is also in `s`.
pub fn Rectangle::in_rect(self : Rectangle, s : Rectangle) -> Bool {
  if self.is_empty() {
    return true
  }
  s.min.x <= self.min.x &&
  self.max.x <= s.max.x &&
  s.min.y <= self.min.y &&
  self.max.y <= s.max.y
}
