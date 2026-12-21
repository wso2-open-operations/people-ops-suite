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
import axios from "axios";

import {
  Application,
  ApplicationInterview,
  CandidateProfile,
  EditableProfileFields,
  OfferAnswer,
  OfferLetter,
  OnboardingDocuments,
  OnboardingEmail,
  PersonalDetails,
} from "@/types/types";
import { AppConfig } from "@config/config";
import {
  OFFER_CONFLICT_ERROR,
  OFFER_EXPIRED_ERROR,
  OFFER_INVALID_ERROR,
  OFFER_NOT_FOUND_ERROR,
} from "@config/constant";
import { APIService } from "@utils/apiService";
import { bytesToBase64 } from "@utils/base64";

// The calls to the careers backend. Each goes through the app's one HTTP client, which adds the candidate's ID token
// and renews it when the backend refuses it.

const api = () => APIService.getInstance();

const applicationUrl = (applicationId: string) =>
  `${AppConfig.serviceUrls.applications}/${encodeURIComponent(applicationId)}`;

// The signed-in candidate's own profile.
export async function fetchProfile(): Promise<CandidateProfile> {
  return (await api().get<CandidateProfile>(`${AppConfig.serviceUrls.candidates}/me`)).data;
}

// Saves the changes to the candidate's editable details.
export async function saveProfile(
  changes: Partial<EditableProfileFields>,
): Promise<CandidateProfile> {
  return (await api().patch<CandidateProfile>(`${AppConfig.serviceUrls.candidates}/me`, changes))
    .data;
}

const refused = (name: string, message: string) => Object.assign(new Error(message), { name });

// Records the candidate's answer to an offer. A 400 (with the reason the backend gives), a 404, a 409 and a 410 each
// become an error of their own.
export async function respondToOffer(applicationId: string, answer: OfferAnswer): Promise<void> {
  const body =
    answer.response === "accepted"
      ? { decision: "ACCEPTED" }
      : {
          decision: "DECLINED",
          declineReason: answer.reason,
          declineReasonAdditional: answer.comment || undefined,
        };
  try {
    await api().post(`${applicationUrl(applicationId)}/offer/decision`, body);
  } catch (error) {
    const status = axios.isAxiosError(error) ? error.response?.status : undefined;
    if (status === 400) {
      const reason = axios.isAxiosError(error)
        ? (error.response?.data as { message?: unknown })?.message
        : undefined;
      throw refused(
        OFFER_INVALID_ERROR,
        typeof reason === "string" && reason ? reason : "The answer was not accepted.",
      );
    }
    if (status === 404) throw refused(OFFER_NOT_FOUND_ERROR, "There is no offer to answer.");
    if (status === 409) throw refused(OFFER_CONFLICT_ERROR, "The offer cannot be answered.");
    if (status === 410) throw refused(OFFER_EXPIRED_ERROR, "The offer has expired.");
    throw error;
  }
}

// The letter of the offer of one of the candidate's applications; null when there is no letter to show.
export async function fetchOfferLetter(applicationId: string): Promise<OfferLetter | null> {
  try {
    return (await api().get<OfferLetter>(`${applicationUrl(applicationId)}/offer/letter`)).data;
  } catch (error) {
    if (axios.isAxiosError(error) && error.response?.status === 404) return null;
    throw error;
  }
}

// The onboarding email the candidate was sent for an accepted offer; null until it is sent.
export async function fetchOnboardingEmail(applicationId: string): Promise<OnboardingEmail | null> {
  try {
    return (await api().get<OnboardingEmail>(`${applicationUrl(applicationId)}/onboarding-email`))
      .data;
  } catch (error) {
    if (axios.isAxiosError(error) && error.response?.status === 404) return null;
    throw error;
  }
}

// The interviews of one of the candidate's applications, in the order they take place.
export async function fetchInterviews(applicationId: string): Promise<ApplicationInterview[]> {
  return (await api().get<ApplicationInterview[]>(`${applicationUrl(applicationId)}/interviews`))
    .data;
}

// How long an upload waits for the reply.
const DOCUMENT_UPLOAD_TIMEOUT_MS = 120_000;

const documentsUrl = (applicationId: string) => `${applicationUrl(applicationId)}/documents`;

// The new joiner's documents step for one of their accepted offers: its status, saved details and uploaded files.
export async function fetchOnboardingDocuments(
  applicationId: string,
): Promise<OnboardingDocuments> {
  return (await api().get<OnboardingDocuments>(documentsUrl(applicationId))).data;
}

// Saves the personal details. Each of these calls answers with the documents as they are afterwards.
export async function savePersonalDetails(
  applicationId: string,
  details: PersonalDetails,
): Promise<OnboardingDocuments> {
  return (
    await api().put<OnboardingDocuments>(`${documentsUrl(applicationId)}/personal-details`, details)
  ).data;
}

// Uploads one file as JSON with its name and its bytes in base64, because Cloudflare challenges a request body of raw
// binary. replace is true when a file of that name is already there. onProgress hears the share of the request sent so
// far, from 0 to 1, when the browser knows its size.
export async function uploadDocument(
  applicationId: string,
  file: File,
  replace: boolean,
  onProgress?: (share: number) => void,
): Promise<OnboardingDocuments> {
  const content = bytesToBase64(new Uint8Array(await file.arrayBuffer()));
  return (
    await api().post<OnboardingDocuments>(
      `${documentsUrl(applicationId)}/files`,
      { name: file.name, content },
      {
        timeout: DOCUMENT_UPLOAD_TIMEOUT_MS,
        ...(replace ? { params: { replace: true } } : {}),
        onUploadProgress: ({ progress }) => {
          if (progress !== undefined) onProgress?.(progress);
        },
      },
    )
  ).data;
}

// Deletes an uploaded file by its name, sent as one path segment.
export async function deleteDocument(
  applicationId: string,
  name: string,
): Promise<OnboardingDocuments> {
  return (
    await api().delete<OnboardingDocuments>(
      `${documentsUrl(applicationId)}/files/${encodeURIComponent(name)}`,
    )
  ).data;
}

// Marks the documents step complete, ready for HR to verify.
export async function completeDocuments(applicationId: string): Promise<OnboardingDocuments> {
  return (await api().post<OnboardingDocuments>(`${documentsUrl(applicationId)}/complete`)).data;
}

// The signed-in candidate's own applications.
export async function fetchApplications(): Promise<Application[]> {
  return (await api().get<Application[]>(AppConfig.serviceUrls.applications)).data;
}
