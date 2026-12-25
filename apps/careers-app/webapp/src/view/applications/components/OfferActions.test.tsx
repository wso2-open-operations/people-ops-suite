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
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it, vi } from "vitest";

import { AcceptedOfferLetters } from "@view/applications/components/OfferActions";

// The calls read the app's config when they load, which needs a browser window; these tests make no calls.
vi.mock("@utils/careersApi", () => ({ fetchOfferLetter: vi.fn(), fetchOnboardingEmail: vi.fn() }));

describe("AcceptedOfferLetters", () => {
  it("shows the onboarding email after the offer letter once it is sent", () => {
    const html = renderToStaticMarkup(
      <AcceptedOfferLetters applicationId="1" jobTitle="Engineer" emailSent />,
    );
    expect(html).toContain("View offer letter");
    expect(html.indexOf("View onboarding email")).toBeGreaterThan(
      html.indexOf("View offer letter"),
    );
  });

  it("shows only the offer letter before the email is sent", () => {
    const html = renderToStaticMarkup(
      <AcceptedOfferLetters applicationId="1" jobTitle="Engineer" emailSent={false} />,
    );
    expect(html).toContain("View offer letter");
    expect(html).not.toContain("View onboarding email");
  });
});
