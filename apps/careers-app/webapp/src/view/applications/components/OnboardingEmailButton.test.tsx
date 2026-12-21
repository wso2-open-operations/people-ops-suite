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

import OnboardingEmailButton, {
  OnboardingEmailContent,
} from "@view/applications/components/OnboardingEmailButton";

// The calls read the app's config when they load, which needs a browser window; these tests make no calls.
vi.mock("@utils/careersApi", () => ({ fetchOnboardingEmail: vi.fn() }));

const email = {
  subject: "Welcome Aboard - Jane Doe",
  body: "<p>Dear Jane, please bring your NIC.</p>",
  attachments: ["HR profiles template.docx", "New Joinee Information.xlsx"],
};

describe("OnboardingEmailButton", () => {
  it("is a View onboarding email button", () => {
    expect(renderToStaticMarkup(<OnboardingEmailButton applicationId="1" />)).toContain(
      "View onboarding email",
    );
  });
});

describe("OnboardingEmailContent", () => {
  it("shows the subject and the email in a frame where no scripts run", () => {
    const html = renderToStaticMarkup(<OnboardingEmailContent email={email} />);
    expect(html).toContain("Welcome Aboard - Jane Doe");
    expect(html).toMatch(/<iframe[^>]*title="Onboarding email"/);
    expect(html).toMatch(/<iframe[^>]*sandbox="allow-same-origin"/);
    expect(html).toContain("Dear Jane, please bring your NIC.");
  });

  it("names the files attached to the email", () => {
    const html = renderToStaticMarkup(<OnboardingEmailContent email={email} />);
    expect(html).toContain(
      "Attached to the email: HR profiles template.docx, New Joinee Information.xlsx",
    );
  });

  it("leaves out the attachments when nothing was attached", () => {
    const html = renderToStaticMarkup(
      <OnboardingEmailContent email={{ ...email, attachments: [] }} />,
    );
    expect(html).not.toContain("Attached to the email");
  });

  it("shows a spinner while it loads", () => {
    const html = renderToStaticMarkup(<OnboardingEmailContent email={undefined} />);
    expect(html).toContain("Loading...");
    expect(html).not.toContain("<iframe");
  });

  it("says when it could not be loaded", () => {
    const html = renderToStaticMarkup(<OnboardingEmailContent email="failed" />);
    expect(html).toContain("We could not load your onboarding email. Please try again.");
  });

  it("points to the inbox when it is not available here", () => {
    const html = renderToStaticMarkup(<OnboardingEmailContent email={null} />);
    expect(html).toContain(
      "Your onboarding email is not available here. Please use the email sent to you.",
    );
  });
});
