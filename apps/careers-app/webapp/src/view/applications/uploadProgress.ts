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
import type { DocumentFile, OnboardingDocuments } from "@/types/types";

// One file to upload, and whether it replaces an uploaded file of the same name.
export type Upload = { file: File; replace: boolean };

// Where a picked file is: queued, being sent, sent and being stored by the backend, refused, or left out because a file
// before it was refused.
export type UploadState =
  | { kind: "waiting" }
  | { kind: "sending"; percent: number }
  | { kind: "saving" }
  | { kind: "failed"; reason: string }
  | { kind: "skipped" };

// A picked file that is not in the uploaded files yet.
export interface UploadRow {
  name: string;
  // In bytes.
  size: number;
  replace: boolean;
  state: UploadState;
}

// Whether a file is still on its way: queued, being sent or being stored.
export const isInFlight = ({ state }: UploadRow) =>
  state.kind === "waiting" || state.kind === "sending" || state.kind === "saving";

// How far a file is, from the share of it sent: a whole percent while it is sent, then saving while the backend stores it.
export const sendingState = (share: number): UploadState =>
  share >= 1 ? { kind: "saving" } : { kind: "sending", percent: Math.floor(share * 100) };

const sameState = (a: UploadState, b: UploadState) => JSON.stringify(a) === JSON.stringify(b);

// Uploads the files one after another, showing the rows of those not uploaded yet after every change. Each uploaded
// file leaves the rows and its answer goes to uploaded. It stops at the first file that fails: that row says why, the
// files after it are skipped, and the error is returned. Null when every file was uploaded.
export async function runUploads(
  plan: Upload[],
  send: (upload: Upload, onProgress: (share: number) => void) => Promise<OnboardingDocuments>,
  show: (rows: UploadRow[]) => void,
  uploaded: (documents: OnboardingDocuments) => void,
  reasonOf: (error: unknown) => string,
): Promise<{ error: unknown } | null> {
  let rows: UploadRow[] = plan.map(({ file, replace }) => ({
    name: file.name,
    size: file.size,
    replace,
    state: { kind: "waiting" },
  }));
  show(rows);
  const change = (index: number, state: UploadState) => {
    if (sameState(rows[index].state, state)) return;
    rows = rows.map((row, i) => (i === index ? { ...row, state } : row));
    show(rows.filter((_, i) => i >= index));
  };

  for (const [index, upload] of plan.entries()) {
    change(index, sendingState(0));
    try {
      uploaded(await send(upload, (share) => change(index, sendingState(share))));
    } catch (error) {
      const failed: UploadState = { kind: "failed", reason: reasonOf(error) };
      rows = rows.map((row, i) =>
        i < index ? row : { ...row, state: i === index ? failed : { kind: "skipped" } },
      );
      show(rows.slice(index));
      return { error };
    }
    show(rows.slice(index + 1));
  }
  return null;
}

// One line of the file list: an uploaded file, or a picked file and where its upload is.
export interface FileListItem {
  key: string;
  name: string;
  // In bytes.
  size: number;
  // Null for an uploaded file with nothing on its way.
  upload: UploadState | null;
}

// The uploaded files, then the picked files not uploaded yet. A replacement on its way shows on the file it replaces,
// which keeps its size until the new one is stored; one that was not uploaded gets its own line, as that file stays.
export function fileListItems(files: DocumentFile[], uploads: UploadRow[]): FileListItem[] {
  const replacing = new Map(
    uploads.filter((row) => row.replace && isInFlight(row)).map((row) => [row.name, row]),
  );
  return [
    ...files.map(({ name, size }) => ({
      key: `file:${name}`,
      name,
      size,
      upload: replacing.get(name)?.state ?? null,
    })),
    ...uploads
      .filter((row) => !replacing.has(row.name))
      .map(({ name, size, state }) => ({ key: `upload:${name}`, name, size, upload: state })),
  ];
}
