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
import { Box, Button, IconButton, Stack, Tooltip, Typography } from "@wso2/oxygen-ui";
import { FileUp, Trash2 } from "@wso2/oxygen-ui-icons-react";

import { useRef } from "react";

import type { DocumentFile } from "@/types/types";
import { pillButtonSx } from "@utils/styles";
import { ACCEPTED_FILES, MAX_FILES } from "@view/applications/onboardingDocuments";

const MEGABYTE = 1024 * 1024;

const sizeText = (bytes: number) =>
  bytes < MEGABYTE
    ? `${Math.max(1, Math.round(bytes / 1024))} KB`
    : `${(bytes / MEGABYTE).toFixed(1)} MB`;

interface DocumentFilesProps {
  files: DocumentFile[];
  // False when the files can no longer be changed, or a request is in flight.
  disabled: boolean;
  // Whether the files can be added and deleted at all; false once they are verified.
  editable: boolean;
  onPick: (files: File[]) => void;
  onDelete: (name: string) => void;
}

// The uploaded files, with a button to add more and one to delete each.
const DocumentFiles = ({ files, disabled, editable, onPick, onDelete }: DocumentFilesProps) => {
  const input = useRef<HTMLInputElement>(null);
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
              startIcon={<FileUp size={16} />}
              disabled={disabled}
              onClick={() => input.current?.click()}
              sx={{ ...pillButtonSx, px: 2.5 }}
            >
              Upload files
            </Button>
          </>
        )}
      </Stack>

      {files.length === 0 ? (
        <Typography fontSize="0.9rem" color="text.secondary" mt={2}>
          No files uploaded yet.
        </Typography>
      ) : (
        <Stack
          divider={<Box sx={{ borderTop: "1px solid", borderColor: "divider" }} />}
          sx={{ mt: 2 }}
        >
          {files.map((file) => (
            <Stack
              key={file.name}
              direction="row"
              alignItems="center"
              justifyContent="space-between"
              gap={2}
              sx={{ py: 1.25 }}
            >
              <Box sx={{ minWidth: 0 }}>
                <Typography fontSize="0.9rem" fontWeight={600} color="text.primary" noWrap>
                  {file.name}
                </Typography>
                <Typography fontSize="0.8rem" color="text.secondary">
                  {sizeText(file.size)}
                </Typography>
              </Box>
              {editable && (
                <Tooltip title="Delete file">
                  <span>
                    <IconButton
                      aria-label={`Delete ${file.name}`}
                      disabled={disabled}
                      onClick={() => onDelete(file.name)}
                    >
                      <Trash2 size={18} />
                    </IconButton>
                  </span>
                </Tooltip>
              )}
            </Stack>
          ))}
        </Stack>
      )}
    </Box>
  );
};

export default DocumentFiles;
