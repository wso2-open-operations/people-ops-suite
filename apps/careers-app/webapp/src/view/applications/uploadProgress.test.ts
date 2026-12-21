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
import { describe, expect, it, vi } from "vitest";

import type { DocumentFile, OnboardingDocuments } from "@/types/types";
import {
  type UploadRow,
  type UploadState,
  fileListItems,
  isInFlight,
  runUploads,
  sendingState,
} from "@view/applications/uploadProgress";

const file = (name: string, size = 10) => {
  const f = new File(["x"], name);
  Object.defineProperty(f, "size", { value: size });
  return f;
};

const docs = (names: string[]): OnboardingDocuments => ({
  status: "IN_PROGRESS",
  personalDetails: null,
  files: names.map((name) => ({ name, size: 10, uploadedOn: "2026-12-20 00:00:00" })),
});

// A row as a short line, such as "b.pdf: 45%".
const line = ({ name, state }: UploadRow) => {
  switch (state.kind) {
    case "sending":
      return `${name}: ${state.percent}%`;
    case "failed":
      return `${name}: failed (${state.reason})`;
    default:
      return `${name}: ${state.kind}`;
  }
};

// Runs the uploads with a send that reports the shares given for each file, or fails for the files named in failing.
async function run(
  names: string[],
  shares: number[] = [],
  failing: string[] = [],
): Promise<{
  shown: string[][];
  sent: string[];
  uploaded: OnboardingDocuments[];
  result: unknown;
}> {
  const shown: string[][] = [];
  const sent: string[] = [];
  const uploaded: OnboardingDocuments[] = [];
  const result = await runUploads(
    names.map((name) => ({ file: file(name), replace: false })),
    async ({ file: f }, onProgress) => {
      sent.push(f.name);
      shares.forEach(onProgress);
      if (failing.includes(f.name)) throw new Error(`refused ${f.name}`);
      return docs(sent);
    },
    (rows) => shown.push(rows.map(line)),
    (next) => uploaded.push(next),
    (error) => (error as Error).message,
  );
  return { shown, sent, uploaded, result };
}

describe("sendingState", () => {
  it.each<[number, UploadState]>([
    [0, { kind: "sending", percent: 0 }],
    [0.456, { kind: "sending", percent: 45 }],
    [0.999, { kind: "sending", percent: 99 }],
    [1, { kind: "saving" }],
  ])("turns a share of %s into %o", (share, state) => {
    expect(sendingState(share)).toEqual(state);
  });
});

describe("runUploads", () => {
  it("shows every file waiting, then each one's progress, and drops a file's row once it is uploaded", async () => {
    const { shown, sent, uploaded, result } = await run(["a.pdf", "b.pdf"], [0.5, 1]);
    expect(shown).toEqual([
      ["a.pdf: waiting", "b.pdf: waiting"],
      ["a.pdf: 0%", "b.pdf: waiting"],
      ["a.pdf: 50%", "b.pdf: waiting"],
      ["a.pdf: saving", "b.pdf: waiting"],
      ["b.pdf: waiting"],
      ["b.pdf: 0%"],
      ["b.pdf: 50%"],
      ["b.pdf: saving"],
      [],
    ]);
    expect(sent).toEqual(["a.pdf", "b.pdf"]);
    expect(uploaded.map((d) => d.files.map((f) => f.name))).toEqual([
      ["a.pdf"],
      ["a.pdf", "b.pdf"],
    ]);
    expect(result).toBeNull();
  });

  it("shows a percent only when it changes", async () => {
    const { shown } = await run(["a.pdf"], [0.501, 0.509, 0.52]);
    expect(shown.map((rows) => rows[0])).toEqual([
      "a.pdf: waiting",
      "a.pdf: 0%",
      "a.pdf: 50%",
      "a.pdf: 52%",
      undefined,
    ]);
  });

  it("stops at the first failure: that file shows why, and the files after it are not uploaded", async () => {
    const { shown, sent, uploaded, result } = await run(["a.pdf", "b.pdf", "c.pdf"], [], ["b.pdf"]);
    expect(sent).toEqual(["a.pdf", "b.pdf"]);
    expect(uploaded).toHaveLength(1);
    expect(shown.at(-1)).toEqual(["b.pdf: failed (refused b.pdf)", "c.pdf: skipped"]);
    expect((result as { error: Error }).error.message).toBe("refused b.pdf");
  });

  it("keeps each file's size and whether it replaces one", async () => {
    const show = vi.fn();
    await runUploads(
      [{ file: file("a.pdf", 2048), replace: true }],
      async () => docs(["a.pdf"]),
      show,
      () => undefined,
      () => "",
    );
    expect(show.mock.calls[0][0]).toEqual([
      { name: "a.pdf", size: 2048, replace: true, state: { kind: "waiting" } },
    ]);
  });
});

describe("isInFlight", () => {
  const row = (state: UploadState): UploadRow => ({
    name: "a.pdf",
    size: 1,
    replace: false,
    state,
  });

  it.each<UploadState>([{ kind: "waiting" }, { kind: "sending", percent: 3 }, { kind: "saving" }])(
    "is true while %o",
    (state) => expect(isInFlight(row(state))).toBe(true),
  );

  it.each<UploadState>([{ kind: "failed", reason: "x" }, { kind: "skipped" }])(
    "is false once %o",
    (state) => expect(isInFlight(row(state))).toBe(false),
  );
});

describe("fileListItems", () => {
  const uploaded: DocumentFile[] = [
    { name: "id.pdf", size: 2048, uploadedOn: "2026-12-20 00:00:00" },
  ];
  const upload = (name: string, replace: boolean, state: UploadState, size = 5000): UploadRow => ({
    name,
    size,
    replace,
    state,
  });

  it("lists the uploaded files, then the picked files on their way", () => {
    expect(fileListItems(uploaded, [upload("cv.pdf", false, { kind: "waiting" })])).toEqual([
      { key: "file:id.pdf", name: "id.pdf", size: 2048, upload: null },
      { key: "upload:cv.pdf", name: "cv.pdf", size: 5000, upload: { kind: "waiting" } },
    ]);
  });

  it("shows a replacement on the file it replaces while it is on its way", () => {
    const sending: UploadState = { kind: "sending", percent: 40 };
    expect(fileListItems(uploaded, [upload("id.pdf", true, sending)])).toEqual([
      { key: "file:id.pdf", name: "id.pdf", size: 2048, upload: sending },
    ]);
  });

  it("shows a replacement that was not uploaded on its own line, under the file it would have replaced", () => {
    const failed: UploadState = { kind: "failed", reason: "Too big" };
    expect(fileListItems(uploaded, [upload("id.pdf", true, failed)])).toEqual([
      { key: "file:id.pdf", name: "id.pdf", size: 2048, upload: null },
      { key: "upload:id.pdf", name: "id.pdf", size: 5000, upload: failed },
    ]);
  });
});
