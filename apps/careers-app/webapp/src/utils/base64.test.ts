// Copyright (c) 2026 WSO2 LLC. (https://www.wso2.com).
//
// WSO2 LLC. licenses this file to you under the Apache License,
// Version 2.0 (the "License"); you may not use this file except
// in compliance with the License.
// You may obtain a copy of the License at
//
// http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing,
// software distributed under the License is distributed on an
// "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
// KIND, either express or implied.  See the License for the
// specific language governing permissions and limitations
// under the License.
// Buffer is Node's, so the test needs its types, which tsconfig leaves out.
/// <reference types="node" />
import { describe, expect, it } from "vitest";

import { bytesToBase64 } from "@utils/base64";

describe("bytesToBase64", () => {
  it("encodes bytes above 127 as standard base64", () => {
    expect(bytesToBase64(new Uint8Array([0, 1, 127, 128, 255]))).toBe("AAF/gP8=");
  });

  it("encodes nothing as an empty string", () => {
    expect(bytesToBase64(new Uint8Array())).toBe("");
  });

  it("matches Node's encoding for a large array, which spans several chunks", () => {
    const bytes = new Uint8Array(100_000).map(() => Math.floor(Math.random() * 256));
    expect(bytesToBase64(bytes)).toBe(Buffer.from(bytes).toString("base64"));
  });
});
