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
import { describe, expect, it } from "vitest";

import { warnBeforeLeaving } from "@utils/leaveWarning";

const leave = (target: EventTarget) => {
  const event = new Event("beforeunload", { cancelable: true });
  target.dispatchEvent(event);
  return event;
};

describe("warnBeforeLeaving", () => {
  it("asks before the page is left until it is stopped", () => {
    const target = new EventTarget();
    const stop = warnBeforeLeaving(target);
    expect(leave(target).defaultPrevented).toBe(true);
    stop();
    expect(leave(target).defaultPrevented).toBe(false);
  });
});
