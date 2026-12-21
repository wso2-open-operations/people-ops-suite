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
import {
  AxiosError,
  type AxiosProgressEvent,
  type AxiosResponse,
  type InternalAxiosRequestConfig,
} from "axios";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import { APIService } from "@utils/apiService";
import {
  completeDocuments,
  deleteDocument,
  fetchOfferLetter,
  fetchOnboardingDocuments,
  fetchOnboardingEmail,
  respondToOffer,
  savePersonalDetails,
  uploadDocument,
} from "@utils/careersApi";

// The calls read the app's config when they load, which needs a browser window.
vi.mock("@config/config", () => ({
  AppConfig: {
    serviceUrls: {
      candidates: "/candidates",
      applications: "/applications",
    },
  },
}));

// Stands in for the network: records each request and answers with the status the test gives.
const adapter = vi.fn<(config: InternalAxiosRequestConfig) => Promise<AxiosResponse>>();
const respondWith = (status: number, data: unknown = null) =>
  adapter.mockImplementation((config) => {
    const response = { data, status, statusText: String(status), headers: {}, config };
    return status < 400
      ? Promise.resolve(response)
      : Promise.reject(
          new AxiosError(String(status), AxiosError.ERR_BAD_REQUEST, config, null, response),
        );
  });
const sent = () => {
  const [config] = adapter.mock.calls[0];
  return {
    method: config.method,
    url: config.url,
    body: typeof config.data === "string" ? JSON.parse(config.data) : config.data,
    token: config.headers.get("Authorization"),
  };
};

// A browser's report of how much of an upload was sent.
const progressEvent = (event: Partial<AxiosProgressEvent>): AxiosProgressEvent => ({
  loaded: 0,
  bytes: 0,
  upload: true,
  lengthComputable: true,
  ...event,
});

beforeEach(() => {
  adapter.mockReset();
  APIService.getInstance().defaults.adapter = adapter;
  APIService.setTokenProvider(() => Promise.resolve("token"));
});

afterEach(() => {
  APIService.setTokenProvider(null);
});

describe("an answer to an offer", () => {
  beforeEach(() => {
    respondWith(201);
  });

  it("sends an acceptance to the decision address, with the candidate's token", async () => {
    await respondToOffer("a 1", { response: "accepted" });
    expect(sent()).toEqual({
      method: "post",
      url: "/applications/a%201/offer/decision",
      body: { decision: "ACCEPTED" },
      token: "Bearer token",
    });
  });

  it("sends a decline with its reason and the additional reason", async () => {
    await respondToOffer("a1", {
      response: "declined",
      reason: "Compensation",
      comment: "Too low",
    });
    expect(sent().body).toEqual({
      decision: "DECLINED",
      declineReason: "Compensation",
      declineReasonAdditional: "Too low",
    });
  });

  it("leaves out an empty additional reason", async () => {
    await respondToOffer("a1", { response: "declined", reason: "Other", comment: "" });
    expect(sent().body).toEqual({ decision: "DECLINED", declineReason: "Other" });
  });

  it.each([
    [404, "OfferNotFoundError"],
    [409, "OfferConflictError"],
    [410, "OfferExpiredError"],
  ])("turns a %i into %s", async (status, name) => {
    respondWith(status);
    await expect(respondToOffer("a1", { response: "accepted" })).rejects.toMatchObject({ name });
  });

  it("keeps the message the backend gives for a 400", async () => {
    respondWith(400, { message: "Choose a reason for declining." });
    await expect(respondToOffer("a1", { response: "accepted" })).rejects.toMatchObject({
      name: "OfferInvalidError",
      message: "Choose a reason for declining.",
    });
  });
});

describe("an offer letter", () => {
  it("is null when the application has none", async () => {
    respondWith(404);
    await expect(fetchOfferLetter("a1")).resolves.toBeNull();
  });
});

describe("the onboarding email", () => {
  it("loads it from the onboarding email address", async () => {
    const email = { subject: "Welcome", body: "<p>Hi</p>", attachments: ["form.docx"] };
    respondWith(200, email);
    await expect(fetchOnboardingEmail("a1")).resolves.toEqual(email);
    expect(sent()).toMatchObject({ method: "get", url: "/applications/a1/onboarding-email" });
  });

  it("is null until it is sent", async () => {
    respondWith(404);
    await expect(fetchOnboardingEmail("a1")).resolves.toBeNull();
  });
});

describe("the onboarding documents", () => {
  const docs = { status: "IN_PROGRESS", personalDetails: null, files: [] };
  beforeEach(() => {
    respondWith(200, docs);
  });

  it("loads them from the documents address", async () => {
    await expect(fetchOnboardingDocuments("a1")).resolves.toEqual(docs);
    expect(sent()).toMatchObject({ method: "get", url: "/applications/a1/documents" });
  });

  it("saves the personal details as a JSON body", async () => {
    const details = { title: "Ms" } as never;
    await savePersonalDetails("a1", details);
    expect(sent()).toMatchObject({
      method: "put",
      url: "/applications/a1/documents/personal-details",
      body: details,
    });
  });

  it("uploads a file as JSON with its name and its base64 content, with no replace flag for a new one", async () => {
    await uploadDocument("a1", new File(["x"], "id.pdf"), false);
    const [config] = adapter.mock.calls[0];
    expect(config.method).toBe("post");
    expect(config.url).toBe("/applications/a1/documents/files");
    expect(config.params).toBeUndefined();
    expect(config.timeout).toBe(120_000);
    const body = typeof config.data === "string" ? JSON.parse(config.data) : config.data;
    expect(body).toEqual({ name: "id.pdf", content: "eA==" });
  });

  it("asks to replace a file that exists", async () => {
    await uploadDocument("a1", new File(["x"], "id.pdf"), true);
    expect(adapter.mock.calls[0][0].params).toEqual({ replace: true });
  });

  it("reports the share of the file sent as it uploads", async () => {
    adapter.mockImplementation(async (config) => {
      config.onUploadProgress?.(progressEvent({ loaded: 1, total: 4, progress: 0.25 }));
      config.onUploadProgress?.(progressEvent({ loaded: 4, total: 4, progress: 1 }));
      return { data: null, status: 200, statusText: "200", headers: {}, config };
    });
    const shares: number[] = [];
    await uploadDocument("a1", new File(["x"], "id.pdf"), false, (share) => shares.push(share));
    expect(shares).toEqual([0.25, 1]);
  });

  it("reports no share when the size of the upload is unknown", async () => {
    adapter.mockImplementation(async (config) => {
      config.onUploadProgress?.(progressEvent({ loaded: 1, lengthComputable: false }));
      return { data: null, status: 200, statusText: "200", headers: {}, config };
    });
    const shares: number[] = [];
    await uploadDocument("a1", new File(["x"], "id.pdf"), false, (share) => shares.push(share));
    expect(shares).toEqual([]);
  });

  it("deletes a file by its name as one encoded path segment", async () => {
    await deleteDocument("a1", "my id/scan.pdf");
    expect(sent()).toMatchObject({
      method: "delete",
      url: "/applications/a1/documents/files/my%20id%2Fscan.pdf",
    });
  });

  it("marks them complete", async () => {
    await completeDocuments("a1");
    expect(sent()).toMatchObject({ method: "post", url: "/applications/a1/documents/complete" });
  });

  it("keeps the backend's message when it answers 409", async () => {
    respondWith(409, { message: "These documents have been verified" });
    await expect(completeDocuments("a1")).rejects.toMatchObject({
      response: { status: 409, data: { message: "These documents have been verified" } },
    });
  });
});
