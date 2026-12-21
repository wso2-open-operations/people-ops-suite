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
  Box,
  Button,
  CircularProgress,
  IconButton,
  LinearProgress,
  Stack,
  Tooltip,
  Typography,
} from "@wso2/oxygen-ui";
import { FileUp, Trash2, X } from "@wso2/oxygen-ui-icons-react";

import { useRef } from "react";

import type { DocumentFile } from "@/types/types";
import { pillButtonSx } from "@utils/styles";
import { ACCEPTED_FILES, MAX_FILES } from "@view/applications/onboardingDocuments";
import {
  type UploadRow,
  type UploadState,
  fileListItems,
  isInFlight,
} from "@view/applications/uploadProgress";

const MEGABYTE = 1024 * 1024;

const sizeText = (bytes: number) =>
  bytes < MEGABYTE
    ? `${Math.max(1, Math.round(bytes / 1024))} KB`
    : `${(bytes / MEGABYTE).toFixed(1)} MB`;

interface UploadStatusProps {
  name: string;
  upload: UploadState;
  onDismiss: (name: string) => void;
}

// Where a picked file's upload is, at the end of its line. A file that was not uploaded gets a button to clear the line.
const UploadStatus = ({ name, upload, onDismiss }: UploadStatusProps) => {
  const text = (value: string, color = "text.secondary") => (
    <Typography fontSize="0.85rem" color={color}>
      {value}
    </Typography>
  );
  switch (upload.kind) {
    case "waiting":
      return text("Waiting");
    case "sending":
      return text(`${upload.percent}%`, "text.primary");
    case "saving":
      return text("Saving…", "text.primary");
    default:
      return (
        <Stack direction="row" alignItems="center" gap={0.5}>
          {upload.kind === "failed"
            ? text(`Not uploaded: ${upload.reason}`, "error")
            : text("Not uploaded")}
          <Tooltip title="Clear">
            <IconButton size="small" aria-label={`Clear ${name}`} onClick={() => onDismiss(name)}>
              <X size={16} />
            </IconButton>
          </Tooltip>
        </Stack>
      );
  }
};

interface DocumentFilesProps {
  files: DocumentFile[];
  // The picked files not uploaded yet: on their way, or not uploaded after a failure.
  uploads: UploadRow[];
  // False when the files can no longer be changed, or a request is in flight.
  disabled: boolean;
  // Whether the files can be added and deleted at all; false once they are verified.
  editable: boolean;
  onPick: (files: File[]) => void;
  onDelete: (name: string) => void;
  // Clears the line of a file that was not uploaded.
  onDismiss: (name: string) => void;
}

// The uploaded files, with a button to add more and one to delete each, and the picked files with how far each upload is.
const DocumentFiles = ({
  files,
  uploads,
  disabled,
  editable,
  onPick,
  onDelete,
  onDismiss,
}: DocumentFilesProps) => {
  const input = useRef<HTMLInputElement>(null);
  const items = fileListItems(files, uploads);
  const uploading = uploads.some(isInFlight);
  return (
    <Box sx={{ p: 3 }}>
      <Stack
        direction="row"
        alignItems="flex-start"
        justifyContent="space-between"
        gap={2}
        flexWrap="wrap"
      >
        <Box>
          <Typography fontWeight={700} fontSize="1rem" color="text.primary">
            Documents
          </Typography>
          <Typography fontSize="0.85rem" color="text.secondary" mt={0.25}>
            Upload the documents People Ops asked for in your onboarding email. PDF, JPG, PNG, DOCX
            or XLSX, up to 10 MB each and {MAX_FILES} files.
          </Typography>
        </Box>
        {editable && (
          <>
            <input
              ref={input}
              type="file"
              multiple
              hidden
              accept={ACCEPTED_FILES}
              data-testid="document-input"
              onChange={(event) => {
                const picked = Array.from(event.target.files ?? []);
                // Lets the same file be picked again.
                event.target.value = "";
                if (picked.length) onPick(picked);
              }}
            />
            <Button
              variant="outlined"
              startIcon={
                uploading ? <CircularProgress size={16} color="inherit" /> : <FileUp size={16} />
              }
              disabled={disabled}
              onClick={() => input.current?.click()}
              sx={{ ...pillButtonSx, px: 2.5 }}
            >
              {uploading ? "Uploading…" : "Upload files"}
            </Button>
          </>
        )}
      </Stack>

      {items.length === 0 ? (
        <Typography fontSize="0.9rem" color="text.secondary" mt={2}>
          No files uploaded yet.
        </Typography>
      ) : (
        <Stack
          divider={<Box sx={{ borderTop: "1px solid", borderColor: "divider" }} />}
          sx={{ mt: 2 }}
        >
          {items.map(({ key, name, size, upload }) => (
            <Stack
              key={key}
              direction="row"
              alignItems="center"
              justifyContent="space-between"
              gap={2}
              sx={{ py: 1.25 }}
            >
              <Box sx={{ minWidth: 0, flex: 1 }}>
                <Typography fontSize="0.9rem" fontWeight={600} color="text.primary" noWrap>
                  {name}
                </Typography>
                <Typography fontSize="0.8rem" color="text.secondary">
                  {sizeText(size)}
                </Typography>
                {(upload?.kind === "sending" || upload?.kind === "saving") && (
                  <LinearProgress
                    aria-label={`Uploading ${name}`}
                    variant={upload.kind === "sending" ? "determinate" : "indeterminate"}
                    value={upload.kind === "sending" ? upload.percent : undefined}
                    sx={{ mt: 1, maxWidth: 360, borderRadius: 1 }}
                  />
                )}
              </Box>
              {upload ? (
                <UploadStatus name={name} upload={upload} onDismiss={onDismiss} />
              ) : (
                editable && (
                  <Tooltip title="Delete file">
                    <span>
                      <IconButton
                        aria-label={`Delete ${name}`}
                        disabled={disabled}
                        onClick={() => onDelete(name)}
                      >
                        <Trash2 size={18} />
                      </IconButton>
                    </span>
                  </Tooltip>
                )
              )}
            </Stack>
          ))}
        </Stack>
      )}
    </Box>
  );
};

export default DocumentFiles;
