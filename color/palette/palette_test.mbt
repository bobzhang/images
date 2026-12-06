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
test "Plan9 and WebSafe palette dimensions and spot checks" {
  let p9 = @palette.plan9()
  inspect(p9.length(), content="256")
  // First entry is black, last entry is white in Go's palette.Plan9
  @test.assert_eq(p9.at(0).to_rgba(), {
    r: b'\x00',
    g: b'\x00',
    b: b'\x00',
    a: b'\xFF',
  })
  @test.assert_eq(p9.at(255).to_rgba(), {
    r: b'\xFF',
    g: b'\xFF',
    b: b'\xFF',
    a: b'\xFF',
  })
  // Spot check Plan9[1] = 0x00, 0x00, 0x44; Plan9[16] = 0x00, 0xdd, 0xdd; Plan9[17] = 0x11, 0x11, 0x11
  @test.assert_eq(p9.at(1).to_rgba(), {
    r: b'\x00',
    g: b'\x00',
    b: b'\x44',
    a: b'\xFF',
  })
  @test.assert_eq(p9.at(16).to_rgba(), {
    r: b'\x00',
    g: b'\xDD',
    b: b'\xDD',
    a: b'\xFF',
  })
  @test.assert_eq(p9.at(17).to_rgba(), {
    r: b'\x11',
    g: b'\x11',
    b: b'\x11',
    a: b'\xFF',
  })
  let ws = @palette.websafe()
  inspect(ws.length(), content="216")
  @test.assert_eq(ws.at(0).to_rgba(), {
    r: b'\x00',
    g: b'\x00',
    b: b'\x00',
    a: b'\xFF',
  })
  @test.assert_eq(ws.at(215).to_rgba(), {
    r: b'\xFF',
    g: b'\xFF',
    b: b'\xFF',
    a: b'\xFF',
  })
  @test.assert_eq(ws.at(36).to_rgba(), {
    r: b'\x33',
    g: b'\x00',
    b: b'\x00',
    a: b'\xFF',
  })
}
