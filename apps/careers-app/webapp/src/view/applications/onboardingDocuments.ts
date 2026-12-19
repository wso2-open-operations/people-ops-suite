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
import axios from "axios";

import type {
  DocumentFile,
  DocumentsStep,
  EmergencyContact,
  OnboardingDocuments,
  PersonalDetails,
} from "@/types/types";

// The limits on what a new joiner uploads. The backend checks the same limits, and the bytes of each file too.
export const MAX_FILE_BYTES = 10 * 1024 * 1024;
export const MAX_FILES = 30;
export const ACCEPTED_FILES = ".pdf,.jpg,.jpeg,.png,.docx,.xlsx";

export const MAX_CONTACTS = 4;
export const TITLES = ["Mr", "Mrs", "Miss", "Ms", "Dr", "Prof"];
export const GENDERS = ["Male", "Female", "Not Specified"];
const NIC_PATTERN = /^[A-Za-z0-9\- ]{5,20}$/;
const PHONE_PATTERN = /^[0-9+\-()\s]*[0-9][0-9+\-()\s]*$/;

const FILE_TYPE_MESSAGE = "Upload a PDF, JPG, PNG, DOCX or XLSX file";
const FILE_SIZE_MESSAGE = "Each file can be up to 10 MB";
const FILE_COUNT_MESSAGE = "You can upload up to 30 files";
const GENERIC_ERROR = "Something went wrong. Please try again.";

export type Problems = Partial<Record<keyof PersonalDetails, string>>;

// Counts characters as the backend does, by code point.
const lengthOf = (value: string) => Array.from(value).length;

const tooLong = (label: string, value: string, max: number) =>
  lengthOf(value) > max ? `${label} must be at most ${max} characters` : null;

// Whether a yyyy-MM-dd text is a day that exists.
function isDate(value: string): boolean {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value);
  if (!match) return false;
  const [year, month, day] = match.slice(1).map(Number);
  const date = new Date(Date.UTC(year, month - 1, day));
  return (
    date.getUTCFullYear() === year && date.getUTCMonth() === month - 1 && date.getUTCDate() === day
  );
}

// The first problem with the emergency contacts, as the backend words it, or null.
function contactsProblem(contacts: EmergencyContact[]): string | null {
  if (contacts.length > MAX_CONTACTS) {
    return `Remove contacts until there are ${MAX_CONTACTS} or fewer to save.`;
  }
  if (contacts.some((c) => !c.name.trim() || !c.relationship.trim() || !c.mobile.trim())) {
    return "Fill in every required field (name, relationship, mobile) to save.";
  }
  for (const c of contacts) {
    const mobile = c.mobile.trim();
    const telephone = (c.telephone ?? "").trim();
    if (!PHONE_PATTERN.test(mobile)) return "Invalid mobile number format";
    if (telephone && !PHONE_PATTERN.test(telephone)) return "Invalid telephone number format";
    if (lengthOf(c.name.trim()) > 150) return "Name must be at most 150 characters";
    if (lengthOf(c.relationship.trim()) > 100) return "Relationship must be at most 100 characters";
    if (lengthOf(mobile) > 20) return "Mobile must be at most 20 characters";
    if (lengthOf(telephone) > 20) return "Telephone must be at most 20 characters";
  }
  const mobiles = contacts.map((c) => c.mobile.trim());
  if (new Set(mobiles).size !== mobiles.length) {
    return "Each emergency contact needs a different mobile number";
  }
  return null;
}

const REQUIRED_FIELDS = (
  d: PersonalDetails,
): [keyof PersonalDetails, string, string, number | null][] => [
  ["title", "Title", d.title, null],
  ["firstName", "First name", d.firstName, 100],
  ["lastName", "Last name", d.lastName, 100],
  ["nicOrPassport", "NIC/Passport", d.nicOrPassport, null],
  ["fullName", "Full name", d.fullName, 255],
  ["dob", "Date of birth", d.dob, null],
  ["gender", "Gender", d.gender, null],
  ["nationality", "Nationality", d.nationality, 100],
];

// What is wrong with each field of a draft, by field name; empty when there is nothing wrong. Only what was typed is
// checked, so a draft may leave the required fields empty; this is what a save is held to.
export function draftDetailsProblems(d: PersonalDetails): Problems {
  const problems: Problems = {};
  const flag = (field: keyof PersonalDetails, problem: string | null) => {
    if (problem && !problems[field]) problems[field] = problem;
  };

  for (const [field, label, value, max] of REQUIRED_FIELDS(d)) {
    if (max !== null) flag(field, tooLong(label, value.trim(), max));
  }

  const title = d.title.trim();
  if (title && !TITLES.includes(title)) flag("title", "Invalid title selected");
  const nic = d.nicOrPassport.trim();
  if (nic && !NIC_PATTERN.test(nic)) {
    flag(
      "nicOrPassport",
      "NIC/Passport must contain only letters, numbers, hyphens, or spaces (5-20 characters)",
    );
  }
  const dob = d.dob.trim();
  if (dob && !isDate(dob)) flag("dob", "Date of birth must be a valid date (yyyy-MM-dd)");
  const gender = d.gender.trim();
  if (gender && !GENDERS.includes(gender)) flag("gender", "Invalid gender selected");

  const phones: [keyof PersonalDetails, string, string | null][] = [
    ["personalPhone", "personal phone number", d.personalPhone],
    ["residentNumber", "resident number", d.residentNumber],
  ];
  for (const [field, label, number] of phones) {
    const value = (number ?? "").trim();
    if (lengthOf(value) > 100) {
      flag(field, `${label[0].toUpperCase()}${label.slice(1)} must be at most 100 characters`);
    } else if (value && !PHONE_PATTERN.test(value)) {
      flag(field, `Invalid ${label} format`);
    }
  }

  const optional: [keyof PersonalDetails, string, string | null, number][] = [
    ["addressLine1", "Address line 1", d.addressLine1, 255],
    ["addressLine2", "Address line 2", d.addressLine2, 255],
    ["city", "City", d.city, 100],
    ["stateOrProvince", "State/Province", d.stateOrProvince, 100],
    ["postalCode", "Postal code", d.postalCode, 20],
    ["country", "Country", d.country, 100],
  ];
  for (const [field, label, value, max] of optional)
    flag(field, tooLong(label, (value ?? "").trim(), max));

  flag("emergencyContacts", contactsProblem(d.emergencyContacts));
  return problems;
}

// What is wrong with each field once the documents are to be marked complete: the draft's problems, and every required
// field that is still empty.
export function personalDetailsProblems(d: PersonalDetails): Problems {
  const problems = draftDetailsProblems(d);
  for (const [field, label, value] of REQUIRED_FIELDS(d)) {
    if (!value.trim()) problems[field] = `${label} is required`;
  }
  return problems;
}

const extensionOf = (name: string) => {
  const dot = name.lastIndexOf(".");
  return dot < 0 ? "" : name.slice(dot).toLowerCase();
};

// Why a file can't be uploaded, or null. fileCount is how many files are already uploaded.
export function fileProblem(file: File, fileCount: number): string | null {
  if (!ACCEPTED_FILES.split(",").includes(extensionOf(file.name))) return FILE_TYPE_MESSAGE;
  if (file.size > MAX_FILE_BYTES) return FILE_SIZE_MESSAGE;
  if (fileCount >= MAX_FILES) return FILE_COUNT_MESSAGE;
  return null;
}

// The uploads to make, in order. A file replaces one already uploaded only when it has the same name.
export function uploadPlan(
  files: File[],
  existing: DocumentFile[],
): { file: File; replace: boolean }[] {
  const names = new Set(existing.map((f) => f.name));
  return files.map((file) => ({ file, replace: names.has(file.name) }));
}

// The uploads to make for the files picked, and why any file is left out. A name picked twice is uploaded once, from
// its later pick. A replacement keeps the count of files as it is, so it is allowed at the cap; each new name adds one.
export function prepareUploads(
  picked: File[],
  existing: DocumentFile[],
): { plan: { file: File; replace: boolean }[]; problems: string[] } {
  const lastOfName = new Map(picked.map((file) => [file.name, file]));
  const plan: { file: File; replace: boolean }[] = [];
  const problems: string[] = [];
  let count = existing.length;
  for (const step of uploadPlan([...lastOfName.values()], existing)) {
    const problem = fileProblem(step.file, step.replace ? 0 : count);
    if (problem) {
      problems.push(`${step.file.name}: ${problem}`);
      continue;
    }
    if (!step.replace) count += 1;
    plan.push(step);
  }
  return { plan, problems };
}

// Whether the new joiner can still change the details and files.
export const isEditable = (status: DocumentsStep): boolean =>
  status === "NOT_STARTED" || status === "IN_PROGRESS" || status === "READY";

// Whether the documents can be marked complete: every required detail filled in and at least one file uploaded.
export function canMarkComplete(docs: OnboardingDocuments): boolean {
  const details = docs.personalDetails;
  if (!details || docs.files.length < 1) return false;
  const problems = personalDetailsProblems(details);
  return Object.keys(problems).length === 0;
}

// The reason the backend gave when it refused a documents request (400, 404, 409 or 413), otherwise a generic line.
export function documentsErrorMessage(error: unknown): string {
  if (axios.isAxiosError(error) && [400, 404, 409, 413].includes(error.response?.status ?? 0)) {
    const message = (error.response?.data as { message?: unknown } | undefined)?.message;
    if (typeof message === "string" && message) return message;
  }
  return GENERIC_ERROR;
}
