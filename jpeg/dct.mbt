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
// 60-bit fixed-point trigonometric constants from Go 1.26.5 image/jpeg/dct.go.
const COS1 : UInt64 = 1130768441178740757UL

///|
const SIN1 : UInt64 = 224923827593068887UL

///|
const COS3 : UInt64 = 958619196450722178UL

///|
const SIN3 : UInt64 = 640528868967736374UL

///|
const SQRT2 : UInt64 = 1630477228166597777UL

///|
const SQRT2_COS6 : UInt64 = 623956622067911264UL

///|
const SQRT2_SIN6 : UInt64 = 1506364539328854985UL

///|
const SQRT2INV : UInt64 = 815238614083298888UL

///|
const SQRT2INV_COS6 : UInt64 = 311978311033955632UL

///|
const SQRT2INV_SIN6 : UInt64 = 753182269664427492UL

///|
fn c_fix(x : UInt64, bits : Int32) -> Int32 {
  ((x + (1UL << (59 - bits))) >> (60 - bits)).to_int()
}

///|
fn dct_box(
  x0 : Int32,
  x1 : Int32,
  kcos : Int32,
  ksin : Int32,
) -> (Int32, Int32) {
  let ksum = kcos * (x0 + x1)
  (ksum + (ksin - kcos) * x1, ksum - (kcos + ksin) * x0)
}

///|
/// Forward 8x8 2D DCT matching Go 1.26.5 `image/jpeg.fdct`.
/// Inputs are in `[0, 255]`, shifted by `-128` inside the transform.
fn fdct(b : FixedArray[Int32]) -> Unit {
  // Columns
  let c_cos3_18 = c_fix(COS3, 18)
  let c_sin3_18 = c_fix(SIN3, 18)
  let c_cos1_18 = c_fix(COS1, 18)
  let c_sin1_18 = c_fix(SIN1, 18)
  let c_s2c6_18 = c_fix(SQRT2_COS6, 18)
  let c_s2s6_18 = c_fix(SQRT2_SIN6, 18)
  let c_s2_12 = c_fix(SQRT2, 12)
  for i = 0; i < 8; i = i + 1 {
    let mut x0 = b[0 * 8 + i]
    let mut x1 = b[1 * 8 + i]
    let mut x2 = b[2 * 8 + i]
    let mut x3 = b[3 * 8 + i]
    let mut x4 = b[4 * 8 + i]
    let mut x5 = b[5 * 8 + i]
    let mut x6 = b[6 * 8 + i]
    let mut x7 = b[7 * 8 + i]

    let t0 = x0 + x7
    x7 = x0 - x7
    x0 = t0
    let t1 = x1 + x6
    x6 = x1 - x6
    x1 = t1
    let t2 = x2 + x5
    x5 = x2 - x5
    x2 = t2
    let t3 = x3 + x4
    x4 = x3 - x4
    x3 = t3

    let (nx4, nx7) = dct_box(x4, x7, c_cos3_18, c_sin3_18)
    x4 = nx4
    x7 = nx7
    let (nx5, nx6) = dct_box(x5, x6, c_cos1_18, c_sin1_18)
    x5 = nx5
    x6 = nx6

    let s0 = x0 + x3
    x3 = x0 - x3
    x0 = s0
    let s1 = x1 + x2
    x2 = x1 - x2
    x1 = s1

    let (nx2, nx3) = dct_box(x2, x3, c_s2c6_18, c_s2s6_18)
    x2 = nx2
    x3 = nx3

    let u0 = x0 + x1
    x1 = x0 - x1
    x0 = u0

    b[0 * 8 + i] = (x0 - 128 * 8) << 18
    b[4 * 8 + i] = x1 << 18
    b[2 * 8 + i] = x2
    b[6 * 8 + i] = x3

    let v4 = x4 + x6
    x6 = x4 - x6
    x4 = v4
    let v7 = x7 + x5
    x5 = x7 - x5
    x7 = v7

    x5 = (x5 >> 12) * c_s2_12
    x6 = (x6 >> 12) * c_s2_12
    let w7 = x7 + x4
    x4 = x7 - x4
    x7 = w7

    b[1 * 8 + i] = x7
    b[3 * 8 + i] = x5
    b[5 * 8 + i] = x6
    b[7 * 8 + i] = x4
  }
  // Rows
  let c_cos3_14 = c_fix(COS3, 14)
  let c_sin3_14 = c_fix(SIN3, 14)
  let c_cos1_14 = c_fix(COS1, 14)
  let c_sin1_14 = c_fix(SIN1, 14)
  let c_s2c6_14 = c_fix(SQRT2_COS6, 14)
  let c_s2s6_14 = c_fix(SQRT2_SIN6, 14)
  let c_s2_14 = c_fix(SQRT2, 14)
  for i = 0; i < 8; i = i + 1 {
    let base = i * 8
    let mut x0 = b[base]
    let mut x1 = b[base + 1]
    let mut x2 = b[base + 2]
    let mut x3 = b[base + 3]
    let mut x4 = b[base + 4]
    let mut x5 = b[base + 5]
    let mut x6 = b[base + 6]
    let mut x7 = b[base + 7]

    let t0 = x0 + x7
    x7 = x0 - x7
    x0 = t0
    let t1 = x1 + x6
    x6 = x1 - x6
    x1 = t1
    let t2 = x2 + x5
    x5 = x2 - x5
    x2 = t2
    let t3 = x3 + x4
    x4 = x3 - x4
    x3 = t3

    let (nx4, nx7) = dct_box(x4 >> 14, x7 >> 14, c_cos3_14, c_sin3_14)
    x4 = nx4
    x7 = nx7
    let (nx5, nx6) = dct_box(x5 >> 14, x6 >> 14, c_cos1_14, c_sin1_14)
    x5 = nx5
    x6 = nx6

    let s0 = x0 + x3
    x3 = x0 - x3
    x0 = s0
    let s1 = x1 + x2
    x2 = x1 - x2
    x1 = s1

    let (nx2, nx3) = dct_box(x2 >> 14, x3 >> 14, c_s2c6_14, c_s2s6_14)
    x2 = nx2
    x3 = nx3

    let u0 = x0 + x1
    x1 = x0 - x1
    x0 = u0
    let v4 = x4 + x6
    x6 = x4 - x6
    x4 = v4
    let v7 = x7 + x5
    x5 = x7 - x5
    x7 = v7

    x5 = (x5 >> 14) * c_s2_14
    x6 = (x6 >> 14) * c_s2_14
    let w7 = x7 + x4
    x4 = x7 - x4
    x7 = w7

    b[base] = (x0 + (1 << 17)) >> 18
    b[base + 1] = (x7 + (1 << 17)) >> 18
    b[base + 2] = (x2 + (1 << 17)) >> 18
    b[base + 3] = (x5 + (1 << 17)) >> 18
    b[base + 4] = (x1 + (1 << 17)) >> 18
    b[base + 5] = (x6 + (1 << 17)) >> 18
    b[base + 6] = (x3 + (1 << 17)) >> 18
    b[base + 7] = (x4 + (1 << 17)) >> 18
  }
}

///|
/// Inverse 8x8 2D DCT matching Go 1.26.5 `image/jpeg.idct`.
fn idct(b : FixedArray[Int32]) -> Unit {
  // Rows
  let c_s2ic6_18 = c_fix(SQRT2INV_COS6, 18)
  let c_s2is6_18 = -c_fix(SQRT2INV_SIN6, 18)
  let c_s2i_8 = c_fix(SQRT2INV, 8)
  let c_cos3_12 = c_fix(COS3, 12)
  let c_sin3_12 = -c_fix(SIN3, 12)
  let c_cos1_12 = c_fix(COS1, 12)
  let c_sin1_12 = -c_fix(SIN1, 12)
  for i = 0; i < 8; i = i + 1 {
    let base = i * 8
    let mut x0 = b[base]
    let mut x7 = b[base + 1]
    let mut x2 = b[base + 2]
    let mut x5 = b[base + 3]
    let mut x1 = b[base + 4]
    let mut x6 = b[base + 5]
    let mut x3 = b[base + 6]
    let mut x4 = b[base + 7]

    x0 = x0 << 17
    x1 = x1 << 17
    let t0 = x0 + x1
    x1 = x0 - x1
    x0 = t0

    let (nx2, nx3) = dct_box(x2, x3, c_s2ic6_18, c_s2is6_18)
    x2 = nx2
    x3 = nx3
    let t1 = x1 + x2
    x2 = x1 - x2
    x1 = t1
    let t2 = x0 + x3
    x3 = x0 - x3
    x0 = t2

    x4 = x4 << 7
    x7 = x7 << 7
    let t7 = x7 + x4
    x4 = x7 - x4
    x7 = t7

    x6 = x6 * c_s2i_8
    x5 = x5 * c_s2i_8
    let u7 = x7 + x5
    x5 = x7 - x5
    x7 = u7
    let u4 = x4 + x6
    x6 = x4 - x6
    x4 = u4

    let (nx4, nx7) = dct_box(x4 >> 2, x7 >> 2, c_cos3_12, c_sin3_12)
    x4 = nx4
    x7 = nx7
    let (nx5, nx6) = dct_box(x5 >> 2, x6 >> 2, c_cos1_12, c_sin1_12)
    x5 = nx5
    x6 = nx6

    b[base] = x0 + x7
    b[base + 1] = x1 + x6
    b[base + 2] = x2 + x5
    b[base + 3] = x3 + x4
    b[base + 4] = x3 - x4
    b[base + 5] = x2 - x5
    b[base + 6] = x1 - x6
    b[base + 7] = x0 - x7
  }
  // Columns
  let c_s2ic6_12 = c_fix(SQRT2INV_COS6, 12)
  let c_s2is6_12 = -c_fix(SQRT2INV_SIN6, 12)
  let c_s2i_14 = c_fix(SQRT2INV, 14)
  for i = 0; i < 8; i = i + 1 {
    let mut x0 = b[0 * 8 + i] + (1 << 19)
    let mut x7 = b[1 * 8 + i]
    let mut x2 = b[2 * 8 + i]
    let mut x5 = b[3 * 8 + i]
    let mut x1 = b[4 * 8 + i]
    let mut x6 = b[5 * 8 + i]
    let mut x3 = b[6 * 8 + i]
    let mut x4 = b[7 * 8 + i]

    let t0 = (x0 + x1) >> 2
    x1 = (x0 - x1) >> 2
    x0 = t0

    let (nx2, nx3) = dct_box(x2 >> 13, x3 >> 13, c_s2ic6_12, c_s2is6_12)
    x2 = nx2
    x3 = nx3
    let t1 = x1 + x2
    x2 = x1 - x2
    x1 = t1
    let t2 = x0 + x3
    x3 = x0 - x3
    x0 = t2

    let t7 = x7 + x4
    x4 = x7 - x4
    x7 = t7

    x5 = (x5 >> 13) * c_s2i_14
    x6 = (x6 >> 13) * c_s2i_14
    let u7 = x7 + x5
    x5 = x7 - x5
    x7 = u7
    let u4 = x4 + x6
    x6 = x4 - x6
    x4 = u4

    let (nx4, nx7) = dct_box(x4 >> 14, x7 >> 14, c_cos3_12, c_sin3_12)
    x4 = nx4
    x7 = nx7
    let (nx5, nx6) = dct_box(x5 >> 14, x6 >> 14, c_cos1_12, c_sin1_12)
    x5 = nx5
    x6 = nx6

    b[0 * 8 + i] = (x0 + x7) >> 18
    b[1 * 8 + i] = (x1 + x6) >> 18
    b[2 * 8 + i] = (x2 + x5) >> 18
    b[3 * 8 + i] = (x3 + x4) >> 18
    b[4 * 8 + i] = (x3 - x4) >> 18
    b[5 * 8 + i] = (x2 - x5) >> 18
    b[6 * 8 + i] = (x1 - x6) >> 18
    b[7 * 8 + i] = (x0 - x7) >> 18
  }
}
