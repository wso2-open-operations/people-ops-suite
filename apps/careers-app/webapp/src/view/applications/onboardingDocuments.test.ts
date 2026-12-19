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
import { AxiosError, type InternalAxiosRequestConfig } from "axios";
import { describe, expect, it } from "vitest";

import type { DocumentFile, OnboardingDocuments, PersonalDetails } from "@/types/types";
import {
  MAX_FILES,
  MAX_FILE_BYTES,
  canMarkComplete,
  documentsErrorMessage,
  draftDetailsProblems,
  fileProblem,
  isEditable,
  personalDetailsProblems,
  prepareUploads,
  uploadPlan,
} from "@view/applications/onboardingDocuments";

const file = (name: string, size = 10) => {
  const f = new File(["x"], name);
  Object.defineProperty(f, "size", { value: size });
  return f;
};

const complete = (overrides: Partial<PersonalDetails> = {}): PersonalDetails => ({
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
  ...overrides,
});

const docs = (overrides: Partial<OnboardingDocuments> = {}): OnboardingDocuments => ({
  status: "IN_PROGRESS",
  personalDetails: complete(),
  files: [{ name: "id.pdf", size: 1, uploadedOn: "2026-12-20 10:00:00" }],
  ...overrides,
});

describe("uploadPlan", () => {
  it("plans uploads one at a time, replacing only names that exist", () => {
    const existing: DocumentFile[] = [
      { name: "id.pdf", size: 1, uploadedOn: "2026-12-20 10:00:00" },
    ];
    const a = file("id.pdf");
    const b = file("passport.pdf");
    expect(uploadPlan([a, b], existing)).toEqual([
      { file: a, replace: true },
      { file: b, replace: false },
    ]);
  });
});

describe("fileProblem", () => {
  it("accepts a small PDF", () => {
    expect(fileProblem(file("id.PDF"), 0)).toBeNull();
  });

  it("refuses an 11 MB PDF", () => {
    expect(fileProblem(file("id.pdf", 11 * 1024 * 1024), 0)).toMatch(/10 MB/);
    expect(fileProblem(file("id.pdf", MAX_FILE_BYTES), 0)).toBeNull();
  });

  it("refuses a zip", () => {
    expect(fileProblem(file("all.zip"), 0)).toMatch(/PDF, JPG, PNG, DOCX or XLSX/);
    expect(fileProblem(file("noextension"), 0)).not.toBeNull();
  });

  it("refuses the 31st file", () => {
    expect(fileProblem(file("id.pdf"), MAX_FILES - 1)).toBeNull();
    expect(fileProblem(file("id.pdf"), MAX_FILES)).toMatch(/30 files/);
  });
});

describe("personalDetailsProblems", () => {
  it("finds nothing wrong with complete details", () => {
    expect(personalDetailsProblems(complete())).toEqual({});
  });

  it("flags a missing nationality", () => {
    expect(personalDetailsProblems(complete({ nationality: " " }))).toHaveProperty("nationality");
  });

  it("flags a bad NIC", () => {
    expect(personalDetailsProblems(complete({ nicOrPassport: "12" }))).toHaveProperty(
      "nicOrPassport",
    );
    expect(personalDetailsProblems(complete({ nicOrPassport: "N12$4567" }))).toHaveProperty(
      "nicOrPassport",
    );
  });

  it("flags an impossible date of birth, an unknown title and a bad phone", () => {
    const problems = personalDetailsProblems(
      complete({ dob: "2026-02-30", title: "Sir", personalPhone: "abc" }),
    );
    expect(Object.keys(problems).sort()).toEqual(["dob", "personalPhone", "title"]);
  });

  it("flags emergency contacts that are incomplete or share a mobile", () => {
    const contact = { name: "John Doe", relationship: "Father", mobile: "0771234567" };
    expect(
      personalDetailsProblems(complete({ emergencyContacts: [{ ...contact, mobile: "" }] })),
    ).toHaveProperty("emergencyContacts");
    expect(
      personalDetailsProblems(complete({ emergencyContacts: [contact, { ...contact }] })),
    ).toHaveProperty("emergencyContacts");
    expect(personalDetailsProblems(complete({ emergencyContacts: [contact] }))).toEqual({});
  });
});

describe("isEditable", () => {
  it.each([
    ["NOT_STARTED", true],
    ["IN_PROGRESS", true],
    ["READY", true],
    ["NOT_OPEN", false],
    ["VERIFIED", false],
  ] as const)("is %s -> %s", (status, editable) => {
    expect(isEditable(status)).toBe(editable);
  });
});

describe("canMarkComplete", () => {
  it("is true with complete details and a file", () => {
    expect(canMarkComplete(docs())).toBe(true);
  });

  it("is false with no files", () => {
    expect(canMarkComplete(docs({ files: [] }))).toBe(false);
  });

  it("is false with no details or a required field missing", () => {
    expect(canMarkComplete(docs({ personalDetails: null }))).toBe(false);
    expect(canMarkComplete(docs({ personalDetails: complete({ gender: "" }) }))).toBe(false);
  });
});

describe("documentsErrorMessage", () => {
  const refused = (status: number, data: unknown) =>
    new AxiosError("failed", "ERR_BAD_REQUEST", {} as InternalAxiosRequestConfig, null, {
      status,
      data,
      statusText: "",
      headers: {},
      config: {} as InternalAxiosRequestConfig,
    });

  it.each([400, 404, 409, 413])("gives the backend's message on a %i", (status) => {
    expect(documentsErrorMessage(refused(status, { message: "Nope, because." }))).toBe(
      "Nope, because.",
    );
  });

  it("gives a generic line otherwise", () => {
    const generic = documentsErrorMessage(new Error("network"));
    expect(generic).toMatch(/try again/i);
    expect(documentsErrorMessage(refused(500, { message: "internal" }))).toBe(generic);
    expect(documentsErrorMessage(refused(409, {}))).toBe(generic);
  });
});

describe("draftDetailsProblems", () => {
  const blank = complete({
    title: "",
    firstName: "",
    lastName: "",
    fullName: "",
    nicOrPassport: "",
    dob: "",
    gender: "",
    nationality: "",
  });

  it("allows every required field to be empty in a draft", () => {
    expect(draftDetailsProblems(blank)).toEqual({});
    expect(Object.keys(personalDetailsProblems(blank))).toContain("nationality");
  });

  it("flags a bad phone number", () => {
    expect(draftDetailsProblems(complete({ personalPhone: "call me" })).personalPhone).toMatch(
      /invalid/i,
    );
  });

  it("flags a bad NIC and an impossible date that were typed", () => {
    const problems = draftDetailsProblems(complete({ nicOrPassport: "12", dob: "1995-02-30" }));
    expect(problems.nicOrPassport).toMatch(/NIC/);
    expect(problems.dob).toMatch(/valid date/);
  });
});

describe("prepareUploads", () => {
  const stored = (name: string): DocumentFile => ({
    name,
    size: 1,
    uploadedOn: "2026-01-01 00:00:00",
  });

  it("uploads a name picked twice once, keeping the later pick", () => {
    const first = file("a.pdf", 1);
    const second = file("a.pdf", 2);
    const { plan } = prepareUploads([first, second], []);
    expect(plan).toHaveLength(1);
    expect(plan[0].file).toBe(second);
  });

  it("lets a replacement through at the file cap, but not a new file", () => {
    const existing = Array.from({ length: MAX_FILES }, (_, i) => stored(`f${i}.pdf`));
    const replacing = prepareUploads([file("f3.pdf")], existing);
    expect(replacing.problems).toEqual([]);
    expect(replacing.plan).toEqual([{ file: expect.any(File), replace: true }]);
    const adding = prepareUploads([file("new.pdf")], existing);
    expect(adding.plan).toEqual([]);
    expect(adding.problems[0]).toMatch(/new\.pdf.*30 files/);
  });

  it("counts the new files of the batch against the cap", () => {
    const existing = Array.from({ length: MAX_FILES - 1 }, (_, i) => stored(`f${i}.pdf`));
    const { plan, problems } = prepareUploads([file("x.pdf"), file("y.pdf")], existing);
    expect(plan.map((p) => p.file.name)).toEqual(["x.pdf"]);
    expect(problems).toHaveLength(1);
  });

  it("names the file that has a problem and keeps the others", () => {
    const { plan, problems } = prepareUploads([file("a.zip"), file("b.pdf")], []);
    expect(plan.map((p) => p.file.name)).toEqual(["b.pdf"]);
    expect(problems[0]).toMatch(/^a\.zip: /);
  });
});
