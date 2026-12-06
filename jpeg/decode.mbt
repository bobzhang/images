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
const DC_TABLE : Int32 = 0

///|
const AC_TABLE : Int32 = 1

///|
const MAX_TC : Int32 = 1

///|
const MAX_TH : Int32 = 3

///|
const MAX_TQ : Int32 = 3

///|
const MAX_COMPONENTS : Int32 = 4

///|
const MAX_CODE_LENGTH : Int32 = 16

///|
const MAX_N_CODES : Int32 = 256

///|
const LUT_SIZE : Int32 = 8

///|
priv struct Component {
  mut h : Int32
  mut v : Int32
  mut c : Int32
  mut tq : Int32
}

///|
priv struct HuffmanTable {
  mut n_codes : Int32
  lut : FixedArray[UInt16]
  vals : FixedArray[Byte]
  min_codes : FixedArray[Int32]
  max_codes : FixedArray[Int32]
  vals_indices : FixedArray[Int32]
}

///|
fn HuffmanTable::new() -> HuffmanTable {
  {
    n_codes: 0,
    lut: FixedArray::make(1 << LUT_SIZE, 0),
    vals: FixedArray::make(MAX_N_CODES, b'\x00'),
    min_codes: FixedArray::make(MAX_CODE_LENGTH, -1),
    max_codes: FixedArray::make(MAX_CODE_LENGTH, -1),
    vals_indices: FixedArray::make(MAX_CODE_LENGTH, -1),
  }
}

///|
priv struct BitReader {
  mut a : UInt32
  mut m : UInt32
  mut n : Int32
}

///|
fn BitReader::reset(self : BitReader) -> Unit {
  self.a = 0U
  self.m = 0U
  self.n = 0
}

///|
priv enum StuffResult {
  ByteVal(Byte)
  MissingFF00
  ShortData
}

///|
const MAX_DECODE_BYTES : Int64 = 512L * 1024L * 1024L

///|
const MAX_PROGRESSIVE_SCANS : Int32 = 128

///|
priv struct Decoder {
  src : BytesView
  mut pos : Int32
  mut n_unreadable : Int32
  bits : BitReader
  mut width : Int32
  mut height : Int32
  mut img1 : @images.Gray?
  mut img3 : @images.YCbCr?
  mut black_pix : FixedArray[Byte]?
  mut black_stride : Int32
  mut ri : Int32
  mut n_comp : Int32
  mut baseline : Bool
  mut progressive : Bool
  mut jfif : Bool
  mut adobe_transform_valid : Bool
  mut adobe_transform : Int32
  mut eob_run : Int32
  mut scan_count : Int32
  mut seen_seq_comp_mask : Int32
  mut alloc_bytes : Int64
  comp : FixedArray[Component]
  prog_coeffs : FixedArray[FixedArray[Int32]?]
  huff : FixedArray[FixedArray[HuffmanTable]]
  quant : FixedArray[FixedArray[Int32]]
  max_pixels : Int32
}

///|
fn Decoder::new(src : BytesView, max_pixels : Int32) -> Decoder {
  let comp = FixedArray::makei(MAX_COMPONENTS, _ => { h: 0, v: 0, c: 0, tq: 0, })
  let huff = FixedArray::makei(MAX_TC + 1, _ => {
    FixedArray::makei(MAX_TH + 1, _ => HuffmanTable::new())
  })
  let quant = FixedArray::makei(MAX_TQ + 1, _ => FixedArray::make(BLOCK_SIZE, 0))
  {
    src,
    pos: 0,
    n_unreadable: 0,
    bits: { a: 0U, m: 0U, n: 0, },
    width: 0,
    height: 0,
    img1: None,
    img3: None,
    black_pix: None,
    black_stride: 0,
    ri: 0,
    n_comp: 0,
    baseline: false,
    progressive: false,
    jfif: false,
    adobe_transform_valid: false,
    adobe_transform: 0,
    eob_run: 0,
    scan_count: 0,
    seen_seq_comp_mask: 0,
    alloc_bytes: 0L,
    comp,
    prog_coeffs: FixedArray::make(MAX_COMPONENTS, None),
    huff,
    quant,
    max_pixels,
  }
}

///|
fn Decoder::reserve_bytes(
  self : Decoder,
  bytes : Int64,
) -> Unit raise JpegError {
  if bytes < 0L ||
    bytes > 0x3FFF_FF00L ||
    self.alloc_bytes + bytes > MAX_DECODE_BYTES {
    raise JpegError(Format("image exceeds maximum decode memory budget"))
  }
  self.alloc_bytes += bytes
}

///|
fn Decoder::unread_byte_stuffed_byte(self : Decoder) -> Unit {
  self.pos -= self.n_unreadable
  self.n_unreadable = 0
  if self.bits.n >= 8 {
    self.bits.a = self.bits.a >> 8
    self.bits.n -= 8
    self.bits.m = self.bits.m >> 8
  }
}

///|
fn Decoder::prepare_raw_read(self : Decoder) -> Unit {
  if self.n_unreadable != 0 {
    if self.bits.n >= 8 {
      self.unread_byte_stuffed_byte()
    }
    self.n_unreadable = 0
  }
}

///|
fn Decoder::read_byte(self : Decoder) -> Byte raise JpegError {
  if self.pos >= self.src.length() {
    raise JpegError(Format("unexpected EOF"))
  }
  let x = self.src[self.pos]
  self.pos += 1
  self.n_unreadable = 0
  x
}

///|
fn Decoder::read_slice(self : Decoder, n : Int32) -> BytesView raise JpegError {
  self.prepare_raw_read()
  if n < 0 || n > self.src.length() - self.pos {
    raise JpegError(Format("unexpected EOF"))
  }
  let s = self.src[self.pos:self.pos + n]
  self.pos += n
  s
}

///|
fn Decoder::ignore_bytes(self : Decoder, n : Int32) -> Unit raise JpegError {
  self.prepare_raw_read()
  if n < 0 || n > self.src.length() - self.pos {
    raise JpegError(Format("unexpected EOF"))
  }
  self.pos += n
}

///|
fn Decoder::read_byte_stuffed(self : Decoder) -> StuffResult {
  if self.pos >= self.src.length() {
    self.n_unreadable = 0
    return ShortData
  }
  let x = self.src[self.pos]
  self.pos += 1
  self.n_unreadable = 1
  if x != b'\xFF' {
    return ByteVal(x)
  }
  if self.pos >= self.src.length() {
    return ShortData
  }
  if self.src[self.pos] != b'\x00' {
    return MissingFF00
  }
  self.pos += 1
  self.n_unreadable = 2
  ByteVal(b'\xFF')
}

///|
fn Decoder::ensure_n_bits_res(self : Decoder, n : Int32) -> StuffResult {
  while true {
    match self.read_byte_stuffed() {
      ByteVal(c) => {
        self.bits.a = (self.bits.a << 8) | c.to_uint()
        self.bits.n += 8
        if self.bits.m == 0U {
          self.bits.m = 1U << 7
        } else {
          self.bits.m = self.bits.m << 8
        }
        if self.bits.n >= n {
          return ByteVal(b'\x00')
        }
      }
      err => return err
    }
  }
  ByteVal(b'\x00')
}

///|
fn Decoder::ensure_n_bits(self : Decoder, n : Int32) -> Unit raise JpegError {
  match self.ensure_n_bits_res(n) {
    ByteVal(_) => ()
    MissingFF00 => raise JpegError(Format("missing 0xff00 sequence"))
    ShortData => raise JpegError(Format("short Huffman data"))
  }
}

///|
fn Decoder::receive_extend(self : Decoder, t : Int32) -> Int32 raise JpegError {
  if t == 0 {
    return 0
  }
  if self.bits.n < t {
    self.ensure_n_bits(t)
  }
  self.bits.n -= t
  self.bits.m = self.bits.m >> t
  let s = 1 << t
  let mut x = ((self.bits.a >> self.bits.n) & (s - 1).reinterpret_as_uint()).reinterpret_as_int()
  if x < s >> 1 {
    x += (-1 << t) + 1
  }
  x
}

///|
fn Decoder::decode_bit(self : Decoder) -> Bool raise JpegError {
  if self.bits.n == 0 {
    self.ensure_n_bits(1)
  }
  let ret = (self.bits.a & self.bits.m) != 0U
  self.bits.n -= 1
  self.bits.m = self.bits.m >> 1
  ret
}

///|
fn Decoder::decode_bits(self : Decoder, n : Int32) -> UInt32 raise JpegError {
  if self.bits.n < n {
    self.ensure_n_bits(n)
  }
  let ret = (self.bits.a >> (self.bits.n - n)) & ((1U << n) - 1U)
  self.bits.n -= n
  self.bits.m = self.bits.m >> n
  ret
}

///|
fn Decoder::decode_huffman(
  self : Decoder,
  h : HuffmanTable,
) -> Int32 raise JpegError {
  if h.n_codes == 0 {
    raise JpegError(Format("uninitialized Huffman table"))
  }
  let mut try_lut = true
  if self.bits.n < 8 {
    match self.ensure_n_bits_res(8) {
      ByteVal(_) => ()
      MissingFF00 | ShortData => {
        if self.n_unreadable != 0 {
          self.unread_byte_stuffed_byte()
        }
        try_lut = false
      }
    }
  }
  if try_lut {
    let idx = ((self.bits.a >> (self.bits.n - LUT_SIZE)) & 0xFFU).reinterpret_as_int()
    let v = h.lut.unsafe_get(idx).to_uint()
    if v != 0U {
      let n = (v & 0xFFU).reinterpret_as_int() - 1
      self.bits.n -= n
      self.bits.m = self.bits.m >> n
      return (v >> 8).reinterpret_as_int()
    }
  }
  let mut code = 0
  for i = 0; i < MAX_CODE_LENGTH; i = i + 1 {
    if self.bits.n == 0 {
      self.ensure_n_bits(1)
    }
    if (self.bits.a & self.bits.m) != 0U {
      code = code | 1
    }
    self.bits.n -= 1
    self.bits.m = self.bits.m >> 1
    let min_c = h.min_codes.unsafe_get(i)
    let max_c = h.max_codes.unsafe_get(i)
    if max_c >= 0 && code >= min_c && code <= max_c {
      let vi = h.vals_indices.unsafe_get(i) + code - min_c
      if vi < 0 || vi >= h.n_codes {
        raise JpegError(Format("bad Huffman code"))
      }
      return h.vals.unsafe_get(vi).to_int()
    }
    code = code << 1
  }
  raise JpegError(Format("bad Huffman code"))
}

///|
fn Decoder::process_dht(self : Decoder, n_init : Int32) -> Unit raise JpegError {
  let mut n = n_init
  while n > 0 {
    if n < 17 {
      raise JpegError(Format("DHT has wrong length"))
    }
    let hdr = self.read_slice(17)
    let tc = hdr[0].to_int() >> 4
    if tc > MAX_TC {
      raise JpegError(Format("bad Tc value"))
    }
    let th = hdr[0].to_int() & 0x0F
    if th > MAX_TH || (self.baseline && th > 1) {
      raise JpegError(Format("bad Th value"))
    }
    let h = self.huff[tc][th]
    h.n_codes = 0
    let n_codes = FixedArray::make(MAX_CODE_LENGTH, 0)
    for i = 0; i < MAX_CODE_LENGTH; i = i + 1 {
      let cnt = hdr[i + 1].to_int()
      n_codes[i] = cnt
      h.n_codes += cnt
    }
    if h.n_codes == 0 {
      raise JpegError(Format("Huffman table has zero length"))
    }
    if h.n_codes > MAX_N_CODES {
      raise JpegError(Format("Huffman table has excessive length"))
    }
    n -= h.n_codes + 17
    if n < 0 {
      raise JpegError(Format("DHT has wrong length"))
    }
    let vals = self.read_slice(h.n_codes)
    for i = 0; i < h.n_codes; i = i + 1 {
      h.vals[i] = vals[i]
    }
    h.lut.fill(0)
    let mut x = 0
    let mut code = 0U
    for i = 0; i < LUT_SIZE; i = i + 1 {
      code = code << 1
      for _j = 0; _j < n_codes[i]; _j = _j + 1 {
        let base = ((code << (7 - i)) & 0xFFU).reinterpret_as_int()
        let lut_val = ((h.vals[x].to_uint() << 8) |
        (2 + i).reinterpret_as_uint()).to_uint16()
        let span = 1 << (7 - i)
        for k = 0; k < span; k = k + 1 {
          h.lut[base | k] = lut_val
        }
        code += 1U
        x += 1
      }
    }
    let mut c = 0
    let mut index = 0
    for i = 0; i < MAX_CODE_LENGTH; i = i + 1 {
      let cnt = n_codes[i]
      if cnt == 0 {
        h.min_codes[i] = -1
        h.max_codes[i] = -1
        h.vals_indices[i] = -1
      } else {
        if c + cnt > 1 << (i + 1) {
          raise JpegError(Format("oversubscribed Huffman table"))
        }
        h.min_codes[i] = c
        h.max_codes[i] = c + cnt - 1
        h.vals_indices[i] = index
        c += cnt
        index += cnt
      }
      c = c << 1
    }
  }
}

///|
fn Decoder::process_dqt(self : Decoder, n_init : Int32) -> Unit raise JpegError {
  let mut n = n_init
  while n > 0 {
    n -= 1
    let x = self.read_slice(1)[0].to_int()
    let tq = x & 0x0F
    if tq > MAX_TQ {
      raise JpegError(Format("bad Tq value"))
    }
    let pq = x >> 4
    if pq == 0 {
      if n < BLOCK_SIZE {
        raise JpegError(Format("DQT has wrong length"))
      }
      n -= BLOCK_SIZE
      let tbl = self.read_slice(BLOCK_SIZE)
      for i = 0; i < BLOCK_SIZE; i = i + 1 {
        self.quant[tq][i] = tbl[i].to_int()
      }
    } else if pq == 1 {
      if n < 2 * BLOCK_SIZE {
        raise JpegError(Format("DQT has wrong length"))
      }
      n -= 2 * BLOCK_SIZE
      let tbl = self.read_slice(2 * BLOCK_SIZE)
      for i = 0; i < BLOCK_SIZE; i = i + 1 {
        self.quant[tq][i] = (tbl[2 * i].to_int() << 8) | tbl[2 * i + 1].to_int()
      }
    } else {
      raise JpegError(Format("bad Pq value"))
    }
  }
  if n != 0 {
    raise JpegError(Format("DQT has wrong length"))
  }
}

///|
fn Decoder::process_dri(self : Decoder, n : Int32) -> Unit raise JpegError {
  if n != 2 {
    raise JpegError(Format("DRI has wrong length"))
  }
  let s = self.read_slice(2)
  self.ri = (s[0].to_int() << 8) | s[1].to_int()
}

///|
fn Decoder::process_app0(self : Decoder, n : Int32) -> Unit raise JpegError {
  if n < 5 {
    self.ignore_bytes(n)
    return
  }
  let s = self.read_slice(5)
  if s[0] == b'J' &&
    s[1] == b'F' &&
    s[2] == b'I' &&
    s[3] == b'F' &&
    s[4] == b'\x00' {
    self.jfif = true
  }
  if n > 5 {
    self.ignore_bytes(n - 5)
  }
}

///|
fn Decoder::process_app14(self : Decoder, n : Int32) -> Unit raise JpegError {
  if n < 12 {
    self.ignore_bytes(n)
    return
  }
  let s = self.read_slice(12)
  if s[0] == b'A' &&
    s[1] == b'd' &&
    s[2] == b'o' &&
    s[3] == b'b' &&
    s[4] == b'e' {
    self.adobe_transform_valid = true
    self.adobe_transform = s[11].to_int()
  }
  if n > 12 {
    self.ignore_bytes(n - 12)
  }
}

///|
fn Decoder::process_sof(self : Decoder, n : Int32) -> Unit raise JpegError {
  if self.n_comp != 0 {
    raise JpegError(Format("multiple SOF markers"))
  }
  match n {
    9 => self.n_comp = 1
    15 => self.n_comp = 3
    18 => self.n_comp = 4
    _ => raise JpegError(Unsupported("number of components"))
  }
  let s = self.read_slice(n)
  if s[0].to_int() != 8 {
    raise JpegError(Unsupported("precision"))
  }
  self.height = (s[1].to_int() << 8) | s[2].to_int()
  self.width = (s[3].to_int() << 8) | s[4].to_int()
  if s[5].to_int() != self.n_comp {
    raise JpegError(Format("SOF has wrong length"))
  }
  for i = 0; i < self.n_comp; i = i + 1 {
    let cid = s[6 + 3 * i].to_int()
    self.comp[i].c = cid
    for j = 0; j < i; j = j + 1 {
      if self.comp[j].c == cid {
        raise JpegError(Format("repeated component identifier"))
      }
    }
    let tq = s[8 + 3 * i].to_int()
    if tq > MAX_TQ {
      raise JpegError(Format("bad Tq value"))
    }
    self.comp[i].tq = tq
    let hv = s[7 + 3 * i].to_int()
    let mut h = hv >> 4
    let mut v = hv & 0x0F
    if h < 1 || h > 4 || v < 1 || v > 4 {
      raise JpegError(Format("luma/chroma subsampling ratio"))
    }
    if h == 3 || v == 3 {
      raise JpegError(Unsupported("luma/chroma subsampling ratio"))
    }
    match self.n_comp {
      1 => {
        h = 1
        v = 1
      }
      3 =>
        match i {
          0 =>
            if v == 4 {
              raise JpegError(Unsupported("luma/chroma subsampling ratio"))
            }
          1 =>
            if self.comp[0].h % h != 0 || self.comp[0].v % v != 0 {
              raise JpegError(Unsupported("luma/chroma subsampling ratio"))
            }
          2 =>
            if self.comp[1].h != h || self.comp[1].v != v {
              raise JpegError(Unsupported("luma/chroma subsampling ratio"))
            }
          _ => ()
        }
      4 =>
        match i {
          0 =>
            if hv != 0x11 && hv != 0x22 {
              raise JpegError(Unsupported("luma/chroma subsampling ratio"))
            }
          1 | 2 =>
            if hv != 0x11 {
              raise JpegError(Unsupported("luma/chroma subsampling ratio"))
            }
          3 =>
            if self.comp[0].h != h || self.comp[0].v != v {
              raise JpegError(Unsupported("luma/chroma subsampling ratio"))
            }
          _ => ()
        }
      _ => ()
    }
    self.comp[i].h = h
    self.comp[i].v = v
  }
}

///|
fn Decoder::img_bytes(
  self : Decoder,
  mxx : Int32,
  myy : Int32,
) -> Int64 raise JpegError {
  if self.width.to_int64() * self.height.to_int64() > self.max_pixels.to_int64() {
    raise JpegError(Format("image dimensions exceed max_pixels limit"))
  }
  if self.n_comp == 1 {
    return (8 * mxx).to_int64() * (8 * myy).to_int64()
  }
  let h0 = self.comp[0].h
  let v0 = self.comp[0].v
  let h_ratio = h0 / self.comp[1].h
  let v_ratio = v0 / self.comp[1].v
  match (h_ratio << 4) | v_ratio {
    0x11 | 0x12 | 0x21 | 0x22 | 0x41 | 0x42 => ()
    _ => raise JpegError(Unsupported("luma/chroma subsampling ratio"))
  }
  let yw = 8 * h0 * mxx
  let yh = 8 * v0 * myy
  let cw = yw / h_ratio
  let ch = yh / v_ratio
  let y_bytes = yw.to_int64() * yh.to_int64()
  let c_bytes = cw.to_int64() * ch.to_int64()
  let out_bytes = self.width.to_int64() * self.height.to_int64() * 4L
  if out_bytes > 0x3FFF_FF00L {
    raise JpegError(Format("image dimensions exceed maximum buffer size"))
  }
  let mut total = y_bytes + 2L * c_bytes
  if self.n_comp == 4 {
    let bw = 8 * self.comp[3].h * mxx
    let bh = 8 * self.comp[3].v * myy
    total += bw.to_int64() * bh.to_int64()
  }
  total
}

///|
fn Decoder::make_img(
  self : Decoder,
  mxx : Int32,
  myy : Int32,
) -> Unit raise JpegError {
  let needed = self.img_bytes(mxx, myy)
  self.reserve_bytes(needed)
  let rect = @images.rect(0, 0, self.width, self.height)
  if self.n_comp == 1 {
    let pw = 8 * mxx
    let ph = 8 * myy
    let full = @images.Gray::new(@images.rect(0, 0, pw, ph))
    self.img1 = Some({ pix: full.pix, stride: full.stride, rect, })
    return
  }
  let h0 = self.comp[0].h
  let v0 = self.comp[0].v
  let h_ratio = h0 / self.comp[1].h
  let v_ratio = v0 / self.comp[1].v
  let ratio : @images.YCbCrSubsampleRatio = match (h_ratio << 4) | v_ratio {
    0x11 => Ratio444
    0x12 => Ratio440
    0x21 => Ratio422
    0x22 => Ratio420
    0x41 => Ratio411
    0x42 => Ratio410
    _ => raise JpegError(Unsupported("luma/chroma subsampling ratio"))
  }
  let yw = 8 * h0 * mxx
  let yh = 8 * v0 * myy
  let full = @images.YCbCr::new(@images.rect(0, 0, yw, yh), ratio)
  self.img3 = Some({
    y: full.y,
    cb: full.cb,
    cr: full.cr,
    y_stride: full.y_stride,
    c_stride: full.c_stride,
    subsample_ratio: ratio,
    rect,
  })
  if self.n_comp == 4 {
    let h3 = self.comp[3].h
    let v3 = self.comp[3].v
    let bw = 8 * h3 * mxx
    let bh = 8 * v3 * myy
    let b_len = bw.to_int64() * bh.to_int64()
    self.black_pix = Some(FixedArray::make(b_len.to_int(), b'\x00'))
    self.black_stride = bw
  }
}

///|
fn Decoder::reconstruct_block(
  self : Decoder,
  b : FixedArray[Int32],
  bx : Int32,
  by : Int32,
  comp_idx : Int32,
) -> Unit raise JpegError {
  let qt = self.quant[self.comp[comp_idx].tq]
  for zig = 0; zig < BLOCK_SIZE; zig = zig + 1 {
    let u = unzig.unsafe_get(zig)
    b.unsafe_set(u, b.unsafe_get(u) * qt.unsafe_get(zig))
  }
  idct(b)
  let (dst, base_off, stride) : (FixedArray[Byte], Int32, Int32) = if self.n_comp ==
    1 {
    match self.img1 {
      Some(g) => (g.pix, 8 * (by * g.stride + bx), g.stride)
      None => raise JpegError(Format("missing image buffer"))
    }
  } else {
    match (self.img3, comp_idx) {
      (Some(y), 0) => (y.y, 8 * (by * y.y_stride + bx), y.y_stride)
      (Some(y), 1) => (y.cb, 8 * (by * y.c_stride + bx), y.c_stride)
      (Some(y), 2) => (y.cr, 8 * (by * y.c_stride + bx), y.c_stride)
      (_, 3) =>
        match self.black_pix {
          Some(bp) => (bp, 8 * (by * self.black_stride + bx), self.black_stride)
          None => raise JpegError(Format("missing black plane"))
        }
      _ => raise JpegError(Unsupported("too many components"))
    }
  }
  for y = 0; y < 8; y = y + 1 {
    let y8 = y * 8
    let row_off = base_off + y * stride
    for x = 0; x < 8; x = x + 1 {
      let mut c = b.unsafe_get(y8 + x)
      if c < -128 {
        c = 0
      } else if c > 127 {
        c = 255
      } else {
        c += 128
      }
      dst.unsafe_set(row_off + x, c.to_byte())
    }
  }
}

///|
fn Decoder::refine_non_zeroes(
  self : Decoder,
  b : FixedArray[Int32],
  zig_init : Int32,
  zig_end : Int32,
  nz_init : Int32,
  delta : Int32,
) -> Int32 raise JpegError {
  let mut zig = zig_init
  let mut nz = nz_init
  while zig <= zig_end {
    let u = unzig.unsafe_get(zig)
    if b.unsafe_get(u) == 0 {
      if nz == 0 {
        break
      }
      nz -= 1
      zig += 1
      continue
    }
    if self.decode_bit() {
      let v = b.unsafe_get(u)
      if v >= 0 {
        b.unsafe_set(u, v + delta)
      } else {
        b.unsafe_set(u, v - delta)
      }
    }
    zig += 1
  }
  zig
}

///|
fn Decoder::refine(
  self : Decoder,
  b : FixedArray[Int32],
  h : HuffmanTable,
  zig_start : Int32,
  zig_end : Int32,
  delta : Int32,
) -> Unit raise JpegError {
  if zig_start == 0 {
    if self.decode_bit() {
      b[0] = b[0] | delta
    }
    return
  }
  let mut zig = zig_start
  if self.eob_run == 0 {
    while zig <= zig_end {
      let mut z = 0
      let value = self.decode_huffman(h)
      let val0 = value >> 4
      let val1 = value & 0x0F
      if val1 == 0 {
        if val0 != 0x0F {
          self.eob_run = 1 << val0
          if val0 != 0 {
            let bits = self.decode_bits(val0)
            self.eob_run = self.eob_run | bits.reinterpret_as_int()
          }
          break
        }
      } else if val1 == 1 {
        z = delta
        if !self.decode_bit() {
          z = -z
        }
      } else {
        raise JpegError(Format("unexpected Huffman code"))
      }
      zig = self.refine_non_zeroes(b, zig, zig_end, val0, delta)
      if zig > zig_end {
        raise JpegError(Format("too many coefficients"))
      }
      if z != 0 {
        b[unzig[zig]] = z
      }
      zig += 1
    }
  }
  if self.eob_run > 0 {
    self.eob_run -= 1
    ignore(self.refine_non_zeroes(b, zig, zig_end, -1, delta))
  }
}

///|
fn Decoder::find_rst(
  self : Decoder,
  expected_rst : Byte,
  b0 : Byte,
  b1 : Byte,
) -> Unit raise JpegError {
  let mut t0 = b0
  let mut t1 = b1
  while true {
    if t0 == b'\xFF' {
      if t1 == expected_rst {
        return
      } else if t1 == b'\xFF' {
        t1 = self.read_byte()
        continue
      } else if t1 != b'\x00' {
        raise JpegError(Format("bad RST marker"))
      }
    } else if t1 == b'\xFF' {
      t0 = b'\xFF'
      t1 = self.read_byte()
      continue
    }
    let next = self.read_slice(2)
    t0 = next[0]
    t1 = next[1]
  }
}

///|
fn Decoder::process_sos(self : Decoder, n : Int32) -> Unit raise JpegError {
  if self.n_comp == 0 {
    raise JpegError(Format("missing SOF marker"))
  }
  if n < 6 || 4 + 2 * self.n_comp < n || n % 2 != 0 {
    raise JpegError(Format("SOS has wrong length"))
  }
  let s = self.read_slice(n)
  let n_comp = s[0].to_int()
  if n != 4 + 2 * n_comp {
    raise JpegError(Format("SOS length inconsistent with number of components"))
  }
  let scan_ci = FixedArray::make(MAX_COMPONENTS, 0)
  let scan_td = FixedArray::make(MAX_COMPONENTS, 0)
  let scan_ta = FixedArray::make(MAX_COMPONENTS, 0)
  let mut total_hv = 0
  for i = 0; i < n_comp; i = i + 1 {
    let cs = s[1 + 2 * i].to_int()
    let mut comp_idx = -1
    for j = 0; j < self.n_comp; j = j + 1 {
      if cs == self.comp[j].c {
        comp_idx = j
      }
    }
    if comp_idx < 0 {
      raise JpegError(Format("unknown component selector"))
    }
    scan_ci[i] = comp_idx
    for j = 0; j < i; j = j + 1 {
      if scan_ci[j] == comp_idx {
        raise JpegError(Format("repeated component selector"))
      }
    }
    total_hv += self.comp[comp_idx].h * self.comp[comp_idx].v
    let td = s[2 + 2 * i].to_int() >> 4
    if td > MAX_TH || (self.baseline && td > 1) {
      raise JpegError(Format("bad Td value"))
    }
    let ta = s[2 + 2 * i].to_int() & 0x0F
    if ta > MAX_TH || (self.baseline && ta > 1) {
      raise JpegError(Format("bad Ta value"))
    }
    scan_td[i] = td
    scan_ta[i] = ta
  }
  if n_comp > 1 && total_hv > 10 {
    raise JpegError(Format("total sampling factors too large"))
  }
  self.scan_count += 1
  if self.progressive {
    if self.scan_count > MAX_PROGRESSIVE_SCANS {
      raise JpegError(Format("too many progressive scans"))
    }
  } else {
    for i = 0; i < n_comp; i = i + 1 {
      let bit = 1 << scan_ci[i]
      if (self.seen_seq_comp_mask & bit) != 0 {
        raise JpegError(Format("duplicate scan for component"))
      }
      self.seen_seq_comp_mask = self.seen_seq_comp_mask | bit
    }
  }
  let mut zig_start = 0
  let mut zig_end = BLOCK_SIZE - 1
  let mut ah = 0
  let mut al = 0
  if self.progressive {
    zig_start = s[1 + 2 * n_comp].to_int()
    zig_end = s[2 + 2 * n_comp].to_int()
    let ahl = s[3 + 2 * n_comp].to_int()
    ah = ahl >> 4
    al = ahl & 0x0F
    if (zig_start == 0 && zig_end != 0) ||
      zig_start > zig_end ||
      BLOCK_SIZE <= zig_end {
      raise JpegError(Format("bad spectral selection bounds"))
    }
    if zig_start != 0 && n_comp != 1 {
      raise JpegError(
        Format("progressive AC coefficients for more than one component"),
      )
    }
    if ah != 0 && ah != al + 1 {
      raise JpegError(Format("bad successive approximation values"))
    }
  }
  let h0 = self.comp[0].h
  let v0 = self.comp[0].v
  let mxx = (self.width + 8 * h0 - 1) / (8 * h0)
  let myy = (self.height + 8 * v0 - 1) / (8 * v0)
  let total_blocks = if n_comp == 1 {
    let ci = scan_ci[0]
    let bw = 8 * h0 / self.comp[ci].h
    let bh = 8 * v0 / self.comp[ci].v
    let nbx = (self.width + bw - 1) / bw
    let nby = (self.height + bh - 1) / bh
    nbx.to_int64() * nby.to_int64()
  } else {
    mxx.to_int64() * myy.to_int64() * total_hv.to_int64()
  }
  // Reject truncated scans and uninitialized tables BEFORE allocating large planes.
  if total_blocks > 0L {
    if self.width.to_int64() * self.height.to_int64() >
      self.max_pixels.to_int64() {
      raise JpegError(Format("image dimensions exceed max_pixels limit"))
    }
    for i = 0; i < n_comp; i = i + 1 {
      if zig_start == 0 &&
        ah == 0 &&
        self.huff[DC_TABLE][scan_td[i]].n_codes == 0 {
        raise JpegError(Format("uninitialized Huffman table"))
      }
      if zig_end > 0 && self.huff[AC_TABLE][scan_ta[i]].n_codes == 0 {
        raise JpegError(Format("uninitialized Huffman table"))
      }
    }
    let rem_bytes = (self.src.length() - self.pos).to_int64()
    let min_bits = if zig_start == 0 {
      total_blocks
    } else {
      total_blocks / 32767L * 15L +
      (if total_blocks % 32767L > 0L { 1L } else { 0L })
    }
    if rem_bytes < 0L || rem_bytes * 8L < min_bits {
      raise JpegError(Format("short Huffman data"))
    }
  }
  // Pre-validate total pending memory across image planes and progressive buffers
  // before allocating any single buffer.
  let mut pending_bytes : Int64 = 0L
  if self.img1 is None && self.img3 is None {
    pending_bytes += self.img_bytes(mxx, myy)
    if pending_bytes > MAX_DECODE_BYTES - self.alloc_bytes {
      raise JpegError(Format("image exceeds maximum decode memory budget"))
    }
  }
  if self.progressive {
    for i = 0; i < n_comp; i = i + 1 {
      let ci = scan_ci[i]
      if self.prog_coeffs[ci] is None {
        let count64 = mxx.to_int64() *
          myy.to_int64() *
          self.comp[ci].h.to_int64() *
          self.comp[ci].v.to_int64()
        let ints64 = count64 * BLOCK_SIZE.to_int64()
        if ints64 > 0x3FFF_FF00L {
          raise JpegError(
            Format("progressive image exceeds maximum buffer size"),
          )
        }
        let bytes64 = ints64 * 4L
        if bytes64 > MAX_DECODE_BYTES - pending_bytes {
          raise JpegError(Format("image exceeds maximum decode memory budget"))
        }
        pending_bytes += bytes64
      }
    }
  }
  if pending_bytes > MAX_DECODE_BYTES - self.alloc_bytes {
    raise JpegError(Format("image exceeds maximum decode memory budget"))
  }
  if self.img1 is None && self.img3 is None {
    self.make_img(mxx, myy)
  }
  if self.progressive {
    for i = 0; i < n_comp; i = i + 1 {
      let ci = scan_ci[i]
      if self.prog_coeffs[ci] is None {
        let count64 = mxx.to_int64() *
          myy.to_int64() *
          self.comp[ci].h.to_int64() *
          self.comp[ci].v.to_int64()
        let ints64 = count64 * BLOCK_SIZE.to_int64()
        let bytes64 = ints64 * 4L
        self.reserve_bytes(bytes64)
        self.prog_coeffs[ci] = Some(FixedArray::make(ints64.to_int(), 0))
      }
    }
  }
  self.bits.reset()
  self.eob_run = 0
  let mut mcu = 0
  let mut expected_rst = RST0_MARKER
  let dc = FixedArray::make(MAX_COMPONENTS, 0)
  let scratch = FixedArray::make(BLOCK_SIZE, 0)
  let decode_one_block = fn(
    scan_idx : Int32,
    ci : Int32,
    bx : Int32,
    by : Int32,
  ) -> Unit raise JpegError {
    if self.progressive && ah == 0 && zig_start > 0 && self.eob_run > 0 {
      self.eob_run -= 1
      return
    }
    let hi = self.comp[ci].h
    let blk_off = (by * mxx * hi + bx) * BLOCK_SIZE
    if self.progressive {
      match self.prog_coeffs[ci] {
        Some(arr) =>
          for k = 0; k < BLOCK_SIZE; k = k + 1 {
            scratch.unsafe_set(k, arr.unsafe_get(blk_off + k))
          }
        None => raise JpegError(Format("missing progressive buffer"))
      }
    } else {
      scratch.fill(0)
    }
    if ah != 0 {
      self.refine(
        scratch,
        self.huff[AC_TABLE][scan_ta[scan_idx]],
        zig_start,
        zig_end,
        1 << al,
      )
    } else {
      let mut zig = zig_start
      if zig == 0 {
        zig += 1
        let value = self.decode_huffman(self.huff[DC_TABLE][scan_td[scan_idx]])
        if value > 16 {
          raise JpegError(Unsupported("excessive DC component"))
        }
        let dc_delta = self.receive_extend(value)
        dc[ci] += dc_delta
        scratch[0] = dc[ci] << al
      }
      if zig <= zig_end && self.eob_run > 0 {
        self.eob_run -= 1
      } else {
        let huff = self.huff[AC_TABLE][scan_ta[scan_idx]]
        while zig <= zig_end {
          let value = self.decode_huffman(huff)
          let val0 = value >> 4
          let val1 = value & 0x0F
          if val1 != 0 {
            zig += val0
            if zig > zig_end {
              break
            }
            let ac = self.receive_extend(val1)
            scratch[unzig[zig]] = ac << al
          } else {
            if val0 != 0x0F {
              self.eob_run = 1 << val0
              if val0 != 0 {
                let bits = self.decode_bits(val0)
                self.eob_run = self.eob_run | bits.reinterpret_as_int()
              }
              self.eob_run -= 1
              break
            }
            zig += 0x0F
          }
          zig += 1
        }
      }
    }
    if self.progressive {
      match self.prog_coeffs[ci] {
        Some(arr) =>
          for k = 0; k < BLOCK_SIZE; k = k + 1 {
            arr.unsafe_set(blk_off + k, scratch.unsafe_get(k))
          }
        None => ()
      }
    } else {
      self.reconstruct_block(scratch, bx, by, ci)
    }
  }
  let handle_restart = fn(total_mcus : Int32) -> Unit raise JpegError {
    mcu += 1
    if self.ri > 0 && mcu % self.ri == 0 && mcu < total_mcus {
      let rst = self.read_slice(2)
      if rst[0] != b'\xFF' || rst[1].to_int() != expected_rst {
        self.find_rst(expected_rst.to_byte(), rst[0], rst[1])
      }
      expected_rst += 1
      if expected_rst == RST7_MARKER + 1 {
        expected_rst = RST0_MARKER
      }
      self.bits.reset()
      dc.fill(0)
      self.eob_run = 0
    }
  }
  if n_comp == 1 {
    let ci = scan_ci[0]
    let hi = self.comp[ci].h
    let vi = self.comp[ci].v
    let bw = 8 * h0 / hi
    let bh = 8 * v0 / vi
    let nbx = (self.width + bw - 1) / bw
    let nby = (self.height + bh - 1) / bh
    let total_mcus = nbx * nby
    for by = 0; by < nby; by = by + 1 {
      for bx = 0; bx < nbx; bx = bx + 1 {
        decode_one_block(0, ci, bx, by)
        handle_restart(total_mcus)
      }
    }
  } else {
    let total_mcus = mxx * myy
    for my = 0; my < myy; my = my + 1 {
      for mx = 0; mx < mxx; mx = mx + 1 {
        for i = 0; i < n_comp; i = i + 1 {
          let ci = scan_ci[i]
          let hi = self.comp[ci].h
          let vi = self.comp[ci].v
          for j = 0; j < hi * vi; j = j + 1 {
            decode_one_block(i, ci, hi * mx + j % hi, vi * my + j / hi)
          }
        }
        handle_restart(total_mcus)
      }
    }
  }
}

///|
fn Decoder::reconstruct_progressive(self : Decoder) -> Unit raise JpegError {
  let h0 = self.comp[0].h
  let mxx = (self.width + 8 * h0 - 1) / (8 * h0)
  let scratch = FixedArray::make(BLOCK_SIZE, 0)
  for i = 0; i < self.n_comp; i = i + 1 {
    match self.prog_coeffs[i] {
      None => ()
      Some(coeffs) => {
        let v = 8 * self.comp[0].v / self.comp[i].v
        let h = 8 * self.comp[0].h / self.comp[i].h
        let stride = mxx * self.comp[i].h
        let mut by = 0
        while by * v < self.height {
          let mut bx = 0
          while bx * h < self.width {
            let blk_off = (by * stride + bx) * BLOCK_SIZE
            for k = 0; k < BLOCK_SIZE; k = k + 1 {
              scratch.unsafe_set(k, coeffs.unsafe_get(blk_off + k))
            }
            self.reconstruct_block(scratch, bx, by, i)
            bx += 1
          }
          by += 1
        }
      }
    }
  }
}

///|
fn Decoder::is_rgb(self : Decoder) -> Bool {
  if self.jfif {
    return false
  }
  if self.adobe_transform_valid &&
    self.adobe_transform == ADOBE_TRANSFORM_UNKNOWN {
    return true
  }
  self.comp[0].c == b'R'.to_int() &&
  self.comp[1].c == b'G'.to_int() &&
  self.comp[2].c == b'B'.to_int()
}

///|
fn Decoder::convert_to_rgb(self : Decoder) -> @images.Image raise JpegError {
  let yimg = match self.img3 {
    Some(y) => y
    None => raise JpegError(Format("missing YCbCr buffer"))
  }
  let c_scale = self.comp[0].h / self.comp[1].h
  let b = yimg.rect
  let img = @images.RGBA::new(b)
  for y = b.min.y; y < b.max.y; y = y + 1 {
    let po = img.pix_offset(b.min.x, y)
    let yo = yimg.y_offset(b.min.x, y)
    let co = yimg.c_offset(b.min.x, y)
    let w = b.dx()
    for i = 0; i < w; i = i + 1 {
      img.pix[po + 4 * i] = yimg.y[yo + i]
      img.pix[po + 4 * i + 1] = yimg.cb[co + i / c_scale]
      img.pix[po + 4 * i + 2] = yimg.cr[co + i / c_scale]
      img.pix[po + 4 * i + 3] = b'\xFF'
    }
  }
  RGBA(img)
}

///|
fn Decoder::apply_black(self : Decoder) -> @images.Image raise JpegError {
  if !self.adobe_transform_valid {
    raise JpegError(
      Unsupported(
        "unknown color model: 4-component JPEG doesn't have Adobe APP14 metadata",
      ),
    )
  }
  let yimg = match self.img3 {
    Some(y) => y
    None => raise JpegError(Format("missing YCbCr buffer"))
  }
  let bp = match self.black_pix {
    Some(p) => p
    None => raise JpegError(Format("missing black plane"))
  }
  let b = yimg.rect
  let img = @images.CMYK::new(b)
  if self.adobe_transform != ADOBE_TRANSFORM_UNKNOWN {
    for y = b.min.y; y < b.max.y; y = y + 1 {
      let row_off = (y - b.min.y) * img.stride
      let b_row = (y - b.min.y) * self.black_stride
      for x = b.min.x; x < b.max.x; x = x + 1 {
        let yc = yimg.at(x, y)
        let (r, g, bl) = @color.ycbcr_to_rgb(yc.y, yc.cb, yc.cr)
        let o = row_off + (x - b.min.x) * 4
        img.pix[o] = r
        img.pix[o + 1] = g
        img.pix[o + 2] = bl
        img.pix[o + 3] = (255 - bp[b_row + (x - b.min.x)].to_int()).to_byte()
      }
    }
    return CMYK(img)
  }
  let sub0 = false
  let sub1 = self.comp[1].h != self.comp[0].h ||
    self.comp[1].v != self.comp[0].v
  let sub2 = self.comp[2].h != self.comp[0].h ||
    self.comp[2].v != self.comp[0].v
  let sub3 = self.comp[3].h != self.comp[0].h ||
    self.comp[3].v != self.comp[0].v
  for y = b.min.y; y < b.max.y; y = y + 1 {
    let ry = y - b.min.y
    let row_off = ry * img.stride
    for x = b.min.x; x < b.max.x; x = x + 1 {
      let rx = x - b.min.x
      let o = row_off + rx * 4
      let (x0, y0) = if sub0 { (rx / 2, ry / 2) } else { (rx, ry) }
      let (x1, y1) = if sub1 { (rx / 2, ry / 2) } else { (rx, ry) }
      let (x2, y2) = if sub2 { (rx / 2, ry / 2) } else { (rx, ry) }
      let (x3, y3) = if sub3 { (rx / 2, ry / 2) } else { (rx, ry) }
      img.pix[o] = (255 - yimg.y[y0 * yimg.y_stride + x0].to_int()).to_byte()
      img.pix[o + 1] = (255 - yimg.cb[y1 * yimg.c_stride + x1].to_int()).to_byte()
      img.pix[o + 2] = (255 - yimg.cr[y2 * yimg.c_stride + x2].to_int()).to_byte()
      img.pix[o + 3] = (255 - bp[y3 * self.black_stride + x3].to_int()).to_byte()
    }
  }
  CMYK(img)
}

///|
fn Decoder::run(
  self : Decoder,
  config_only : Bool,
) -> @images.Image? raise JpegError {
  let soi = self.read_slice(2)
  if soi[0] != b'\xFF' || soi[1].to_int() != SOI_MARKER {
    raise JpegError(Format("missing SOI marker"))
  }
  while true {
    let pair = self.read_slice(2)
    let mut b0 = pair[0]
    let mut b1 = pair[1]
    while b0 != b'\xFF' {
      b0 = b1
      b1 = self.read_byte()
    }
    let mut marker = b1.to_int()
    if marker == 0 {
      continue
    }
    while marker == 0xFF {
      marker = self.read_byte().to_int()
    }
    if marker == EOI_MARKER {
      break
    }
    if RST0_MARKER <= marker && marker <= RST7_MARKER {
      continue
    }
    let len_bytes = self.read_slice(2)
    let n = ((len_bytes[0].to_int() << 8) | len_bytes[1].to_int()) - 2
    if n < 0 {
      raise JpegError(Format("short segment length"))
    }
    match marker {
      SOF0_MARKER | SOF1_MARKER | SOF2_MARKER => {
        self.baseline = marker == SOF0_MARKER
        self.progressive = marker == SOF2_MARKER
        self.process_sof(n)
        if config_only && self.jfif {
          return None
        }
      }
      DHT_MARKER =>
        if config_only {
          self.ignore_bytes(n)
        } else {
          self.process_dht(n)
        }
      DQT_MARKER =>
        if config_only {
          self.ignore_bytes(n)
        } else {
          self.process_dqt(n)
        }
      SOS_MARKER => {
        if config_only {
          return None
        }
        self.process_sos(n)
      }
      DRI_MARKER =>
        if config_only {
          self.ignore_bytes(n)
        } else {
          self.process_dri(n)
        }
      APP0_MARKER => self.process_app0(n)
      APP14_MARKER => self.process_app14(n)
      _ =>
        if (APP0_MARKER <= marker && marker <= APP15_MARKER) ||
          marker == COM_MARKER {
          self.ignore_bytes(n)
        } else if marker < 0xC0 {
          raise JpegError(Format("unknown marker"))
        } else {
          raise JpegError(Unsupported("unknown marker"))
        }
    }
  }
  if config_only {
    return None
  }
  if self.progressive {
    self.reconstruct_progressive()
  }
  match self.img1 {
    Some(g) => return Some(Gray(g))
    None => ()
  }
  match self.img3 {
    Some(y) =>
      if self.black_pix is Some(_) {
        return Some(self.apply_black())
      } else if self.is_rgb() {
        return Some(self.convert_to_rgb())
      } else {
        return Some(YCbCr(y))
      }
    None => raise JpegError(Format("missing SOS marker"))
  }
}

///|
/// Decode only the color model and dimensions of a JPEG image.
pub fn decode_config(input : BytesView) -> @images.Config raise JpegError {
  let d = Decoder::new(input, DEFAULT_MAX_PIXELS)
  ignore(d.run(true))
  let color_model : @images.ColorModel = match d.n_comp {
    1 => Gray
    3 => if d.is_rgb() { RGBA } else { YCbCr }
    4 => CMYK
    _ => raise JpegError(Format("missing SOF marker"))
  }
  { width: d.width, height: d.height, color_model, }
}

///|
/// Decode a baseline, extended sequential, or progressive JPEG image from `input`.
///
/// `max_pixels` guards against memory exhaustion (defaults to 64M pixels).
pub fn decode(
  input : BytesView,
  max_pixels~ : Int32 = DEFAULT_MAX_PIXELS,
) -> @images.Image raise JpegError {
  guard max_pixels > 0 else {
    raise JpegError(Format("max_pixels must be positive"))
  }
  let d = Decoder::new(input, max_pixels)
  match d.run(false) {
    Some(img) => img
    None => raise JpegError(Format("missing image data"))
  }
}
