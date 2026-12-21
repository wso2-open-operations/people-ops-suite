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

import { ApplicationStatus } from "@config/constant";

export enum State {
  failed = "failed",
  success = "success",
  loading = "loading",
  idle = "idle",
}

export interface PreLoaderProps {
  message?: string;
  isLoading?: boolean;
}

// A candidate's profile.
export interface CandidateProfile {
  firstName: string;
  lastName: string;
  gender: string;
  personalEmail: string;
  contactNo: string;
  address: string | null;
  university: string | null;
  // False when no application backs the profile; absent means editable.
  editable?: boolean;
}

// The details a candidate can change themselves.
export type EditableProfileFields = Pick<
  CandidateProfile,
  "firstName" | "lastName" | "gender" | "contactNo" | "address" | "university"
>;

interface ApplicationTimelineEvent {
  stage: ApplicationStatus;
  date: string;
}

export interface ApplicationInterview {
  id: string;
  round: string;
  // ISO date-time of the interview.
  dateTime: string;
  mode: "Video" | "Phone" | "Onsite";
  // Where the interview takes place: a link, a number or an address, by mode.
  location: string;
  status: "Upcoming" | "Completed" | "Cancelled";
}

// A candidate's application and its progress.
export interface Application {
  id: string;
  jobId: string;
  jobTitle: string;
  appliedDate: string;
  // When the application last changed, which is when it reached its current status.
  updatedDate?: string;
  status: ApplicationStatus;
  // The last day the candidate can answer an offer, anywhere on Earth.
  offerExpiresOn?: string;
  // The subject of the offer email, so the candidate can find it; only present while the offer is open.
  offerEmailSubject?: string;
  timeline?: ApplicationTimelineEvent[];
  // Only present when the list of applications carries the interviews.
  interviews?: ApplicationInterview[];
}

// A candidate's answer to an offer; a decline always carries its reason, and may carry more feedback.
export type OfferAnswer = { response: "accepted" } | { response: "declined"; reason: string; comment?: string };

// The letter that was sent for an offer, as HTML.
export interface OfferLetter {
  offerId: number;
  status: string;
  vacancyTitle: string;
  html: string;
}

// The onboarding email a new joiner was sent, as the Careers app shows it to them: no addresses.
export interface OnboardingEmail {
  subject: string;
  // The HTML, as sent.
  body: string;
  // The names of the files attached.
  attachments: string[];
}

// Where a new joiner's documents step stands.
export type DocumentsStep = "NOT_OPEN" | "NOT_STARTED" | "IN_PROGRESS" | "READY" | "VERIFIED";

// The personal details a new joiner fills in after accepting an offer. A saved draft may leave a required text empty.
export interface PersonalDetails {
  title: string;
  firstName: string;
  lastName: string;
  fullName: string;
  // The national identity card or passport number.
  nicOrPassport: string;
  // The date of birth as yyyy-mm-dd.
  dob: string;
  gender: string;
  nationality: string;
  personalPhone: string | null;
  residentNumber: string | null;
  addressLine1: string | null;
  addressLine2: string | null;
  city: string | null;
  stateOrProvince: string | null;
  postalCode: string | null;
  country: string | null;
}

// A file the new joiner uploaded.
export interface DocumentFile {
  name: string;
  // In bytes.
  size: number;
  // YYYY-MM-DD HH:mm:ss, in UTC.
  uploadedOn: string;
}

// What the backend says about a new joiner's documents step.
export interface OnboardingDocuments {
  status: DocumentsStep;
  personalDetails: PersonalDetails | null;
  files: DocumentFile[];
}
