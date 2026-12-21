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
import { describe, expect, it } from "vitest";

import type { DocumentFile } from "@/types/types";
import DocumentFiles from "@view/applications/components/DocumentFiles";
import type { UploadRow, UploadState } from "@view/applications/uploadProgress";

const uploaded: DocumentFile[] = [
  { name: "id.pdf", size: 2048, uploadedOn: "2026-12-20 00:00:00" },
];

const upload = (name: string, state: UploadState, replace = false): UploadRow => ({
  name,
  size: 3 * 1024 * 1024,
  replace,
  state,
});

const render = (uploads: UploadRow[], files: DocumentFile[] = uploaded) =>
  renderToStaticMarkup(
    <DocumentFiles
      files={files}
      uploads={uploads}
      disabled={uploads.length > 0}
      editable
      onPick={() => undefined}
      onDelete={() => undefined}
      onDismiss={() => undefined}
    />,
  );

// Whether the markup has a progress bar at this percent.
const bar = (html: string, percent: number) => html.includes(`aria-valuenow="${percent}"`);

describe("DocumentFiles", () => {
  it("shows a file on its way with its size, its percent and a progress bar", () => {
    const html = render([upload("cv.pdf", { kind: "sending", percent: 45 })]);
    expect(html).toContain("cv.pdf");
    expect(html).toContain("3.0 MB");
    expect(html).toContain("45%");
    expect(bar(html, 45)).toBe(true);
    expect(html).toContain('aria-label="Uploading cv.pdf"');
    expect(html).not.toContain("Delete cv.pdf");
  });

  it("says Saving… once all of a file is sent", () => {
    const html = render([upload("cv.pdf", { kind: "saving" })]);
    expect(html).toContain("Saving…");
    expect(html).toContain('aria-label="Uploading cv.pdf"');
  });

  it("says Waiting for a file still in the queue", () => {
    const html = render([upload("cv.pdf", { kind: "waiting" })]);
    expect(html).toContain("Waiting");
    expect(html).not.toContain('aria-label="Uploading cv.pdf"');
  });

  it("shows why a file was not uploaded, with a button to clear the line", () => {
    const html = render([upload("cv.pdf", { kind: "failed", reason: "The file is too big." })]);
    expect(html).toContain("Not uploaded: The file is too big.");
    expect(html).toContain('aria-label="Clear cv.pdf"');
    expect(html).not.toContain("Delete cv.pdf");
  });

  it("says Not uploaded for a file left after a failure, with a button to clear the line", () => {
    const html = render([upload("cv.pdf", { kind: "skipped" })]);
    expect(html).toContain("Not uploaded");
    expect(html).toContain('aria-label="Clear cv.pdf"');
  });

  it("shows a replacement's progress on the file it replaces, with that file's size", () => {
    const html = render([upload("id.pdf", { kind: "sending", percent: 70 }, true)]);
    expect(html.match(/id\.pdf<\/p>/g)).toHaveLength(1);
    expect(html).toContain("2 KB");
    expect(bar(html, 70)).toBe(true);
    expect(html).not.toContain("Delete id.pdf");
  });

  it("reads Uploading… on the button while files are on their way", () => {
    const html = render([upload("cv.pdf", { kind: "waiting" })]);
    expect(html).toContain("Uploading…");
    expect(html).not.toContain("Upload files");
  });

  it("reads Upload files on the button once nothing is on its way", () => {
    const html = render([upload("cv.pdf", { kind: "skipped" })]);
    expect(html).toContain("Upload files");
    expect(html).not.toContain("Uploading…");
  });

  it("does not say no files are uploaded while the first one is on its way", () => {
    const html = render([upload("cv.pdf", { kind: "waiting" })], []);
    expect(html).not.toContain("No files uploaded yet.");
    expect(render([], [])).toContain("No files uploaded yet.");
  });

  it("shows uploaded files with a delete button and no progress", () => {
    const html = render([]);
    expect(html).toContain("Delete id.pdf");
    expect(html).not.toContain("progressbar");
  });
});
