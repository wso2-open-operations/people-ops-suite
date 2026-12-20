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
import { configureStore } from "@reduxjs/toolkit";
import { renderToStaticMarkup } from "react-dom/server";
import { Provider } from "react-redux";
import { describe, expect, it, vi } from "vitest";

import type { DocumentsStep, OnboardingDocuments, PersonalDetails } from "@/types/types";
import commonReducer from "@slices/commonSlice/common";
import DocumentsSection from "@view/applications/components/DocumentsSection";

// The calls read the app's config when they load, which needs a browser window; these tests make no calls.
vi.mock("@utils/careersApi", () => ({
  completeDocuments: vi.fn(),
  deleteDocument: vi.fn(),
  savePersonalDetails: vi.fn(),
  uploadDocument: vi.fn(),
}));

const details: PersonalDetails = {
  title: "Ms",
  firstName: "Jane",
  lastName: "Doe",
  fullName: "Jane Doe",
  nicOrPassport: "N1234567",
  dob: "1995-04-12",
  gender: "Female",
  nationality: "Sri Lankan",
  personalPhone: null,
  residentNumber: null,
  addressLine1: null,
  addressLine2: null,
  city: null,
  stateOrProvince: null,
  postalCode: null,
  country: null,
  emergencyContacts: [],
};

const documents = (
  status: DocumentsStep,
  overrides: Partial<OnboardingDocuments> = {},
): OnboardingDocuments => ({
  status,
  personalDetails: details,
  files: [{ name: "passport.pdf", size: 2048, uploadedOn: "2026-01-01 00:00:00" }],
  ...overrides,
});

const render = (value: OnboardingDocuments | null | undefined) =>
  renderToStaticMarkup(
    <Provider store={configureStore({ reducer: { common: commonReducer } })}>
      <DocumentsSection
        applicationId="1"
        documents={value}
        onChange={() => undefined}
        onRetry={() => undefined}
        onRefresh={() => undefined}
      />
    </Provider>,
  );

// Whether the button with this text is disabled.
const buttonDisabled = (html: string, text: string) => {
  const match = new RegExp(`<button([^>]*)>(?:(?!</button>).)*${text}`).exec(html);
  expect(match, `a ${text} button`).not.toBeNull();
  return /disabled/.test(match![1]);
};

describe("DocumentsSection", () => {
  it("shows a skeleton while the documents load", () => {
    const html = render(undefined);
    expect(html).toContain("MuiSkeleton");
    expect(html).not.toContain("Mark as complete");
  });

  it("offers Try again when the documents could not be loaded", () => {
    const html = render(null);
    expect(html).toContain("We couldn&#x27;t load your documents.");
    expect(html).toContain("Try again");
  });

  it("says the step has not opened yet", () => {
    const html = render({ status: "NOT_OPEN", personalDetails: null, files: [] });
    expect(html).toContain("Your documents step opens when People Ops send your onboarding email.");
    expect(html).not.toContain("Mark as complete");
  });

  it.each<DocumentsStep>(["NOT_STARTED", "IN_PROGRESS"])(
    "shows the form, the files and Mark as complete when %s",
    (status) => {
      const html = render(documents(status));
      expect(html).toContain("Emergency contacts");
      expect(html).toContain("passport.pdf");
      expect(html).toContain("Upload files");
      expect(html).toContain("Mark as complete");
      expect(html).not.toContain("Sent for review");
      expect(buttonDisabled(html, "Mark as complete")).toBe(false);
    },
  );

  it("adds a Sent for review chip when READY", () => {
    const html = render(documents("READY"));
    expect(html).toContain("Sent for review");
    expect(html).toContain("Mark as complete");
  });

  it("tells the candidate in READY that a change takes their documents back from review", () => {
    const html = render(documents("READY"));
    expect(html).toContain("Changing anything takes your documents back from review.");
    expect(html).toContain("Press Mark as complete again when you");
  });

  it("does not show the take-back line while IN_PROGRESS or once VERIFIED", () => {
    expect(render(documents("IN_PROGRESS"))).not.toContain("takes your documents back");
    expect(render(documents("VERIFIED"))).not.toContain("takes your documents back");
  });

  it("is read-only once VERIFIED", () => {
    const html = render(documents("VERIFIED"));
    expect(html).toContain("People Ops have verified your documents");
    expect(html).toContain("passport.pdf");
    expect(html).not.toContain("Mark as complete");
    expect(html).not.toContain("Upload files");
    expect(html).not.toContain("Save details");
    expect(html).not.toContain("Delete passport.pdf");
  });

  it("keeps Mark as complete disabled without a file, and says why", () => {
    const html = render(documents("IN_PROGRESS", { files: [] }));
    expect(buttonDisabled(html, "Mark as complete")).toBe(true);
    expect(html).toContain("Upload at least one document");
  });

  it("keeps Mark as complete disabled while a required detail is missing", () => {
    const html = render(
      documents("IN_PROGRESS", { personalDetails: { ...details, nationality: "" } }),
    );
    expect(buttonDisabled(html, "Mark as complete")).toBe(true);
    expect(html).toContain("Fill in every required detail");
  });

  it("keeps the form on screen while the documents are refreshed", () => {
    // A refresh after a 409 leaves the current documents in place; only a failed load (null) shows Try again.
    const html = render(documents("IN_PROGRESS"));
    expect(html).toContain("Emergency contacts");
    expect(html).not.toContain("MuiSkeleton");
    expect(html).not.toContain("Try again");
  });
});
