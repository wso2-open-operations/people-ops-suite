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
import { Box, Button, Chip, Skeleton, Stack, Typography } from "@wso2/oxygen-ui";
import { FileUp } from "@wso2/oxygen-ui-icons-react";
import axios from "axios";

import { useEffect, useState } from "react";

import type { OnboardingDocuments, PersonalDetails } from "@/types/types";
import StatusDialog from "@component/common/StatusDialog";
import { SnackMessage } from "@config/constant";
import { enqueueSnackbarMessage } from "@slices/commonSlice/common";
import { useAppDispatch } from "@slices/store";
import {
  completeDocuments,
  deleteDocument,
  savePersonalDetails,
  uploadDocument,
} from "@utils/careersApi";
import { warnBeforeLeaving } from "@utils/leaveWarning";
import { cardSx, dialogCancelButtonSx, dialogConfirmButtonSx, pillButtonSx } from "@utils/styles";
import DocumentFiles from "@view/applications/components/DocumentFiles";
import PersonalDetailsForm from "@view/applications/components/PersonalDetailsForm";
import {
  canMarkComplete,
  documentsErrorMessage,
  draftDetailsProblems,
  isEditable,
  personalDetailsProblems,
  prepareUploads,
} from "@view/applications/onboardingDocuments";
import {
  type Upload,
  type UploadRow,
  isInFlight,
  runUploads,
} from "@view/applications/uploadProgress";

const emptyDetails = (firstName: string, lastName: string): PersonalDetails => ({
  title: "",
  firstName,
  lastName,
  fullName: "",
  nicOrPassport: "",
  dob: "",
  gender: "",
  nationality: "",
  personalPhone: null,
  residentNumber: null,
  addressLine1: null,
  addressLine2: null,
  city: null,
  stateOrProvince: null,
  postalCode: null,
  country: null,
});

// Why Mark as complete is not available yet, or null when it is.
function completeHint(documents: OnboardingDocuments, unsaved: boolean): string | null {
  if (unsaved) return "Save your details to mark your documents as complete.";
  const details = documents.personalDetails;
  if (!details || Object.keys(personalDetailsProblems(details)).length > 0) {
    return "Fill in every required detail (marked *) and save them to mark your documents as complete.";
  }
  if (documents.files.length < 1)
    return "Upload at least one document to mark your documents as complete.";
  return null;
}

interface ReplaceDialogProps {
  names: string[];
  onConfirm: () => void;
  onCancel: () => void;
}

// Asks before uploads that would replace files already uploaded.
const ReplaceDialog = ({ names, onConfirm, onCancel }: ReplaceDialogProps) => (
  <StatusDialog
    open
    onClose={onCancel}
    tone="brand"
    icon={<FileUp size={32} />}
    title={`Replace ${names.join(", ")}?`}
    actions={
      <>
        <Button variant="outlined" onClick={onCancel} sx={dialogCancelButtonSx}>
          Cancel
        </Button>
        <Button variant="contained" onClick={onConfirm} sx={dialogConfirmButtonSx}>
          Replace
        </Button>
      </>
    }
  >
    <Typography fontSize="1rem" lineHeight={1.7} color="text.secondary">
      {names.length === 1 ? "A file with this name is" : "Files with these names are"} already
      uploaded. The new {names.length === 1 ? "file takes" : "files take"} its place.
    </Typography>
  </StatusDialog>
);

interface BodyProps {
  applicationId: string;
  documents: OnboardingDocuments;
  applicant?: { firstName: string; lastName: string };
  onChange: (next: OnboardingDocuments) => void;
  onRetry: () => void;
  // Loads the documents again without clearing the screen, so what was typed stays.
  onRefresh: () => void;
}

// The form, the files and Mark as complete, for a documents step that has opened.
const DocumentsBody = ({ applicationId, documents, applicant, onChange, onRefresh }: BodyProps) => {
  const dispatch = useAppDispatch();
  const [draft, setDraft] = useState<PersonalDetails>(
    () =>
      documents.personalDetails ??
      emptyDetails(applicant?.firstName ?? "", applicant?.lastName ?? ""),
  );
  const [showErrors, setShowErrors] = useState(false);
  // True while a request is in flight; the actions are off until it ends.
  const [busy, setBusy] = useState(false);
  const [pendingUploads, setPendingUploads] = useState<Upload[] | null>(null);
  // The picked files not uploaded yet, with how far each one is.
  const [uploads, setUploads] = useState<UploadRow[]>([]);
  const uploading = uploads.some(isInFlight);

  // Closing or reloading the page would drop the uploads on their way, so the browser asks first.
  useEffect(() => (uploading ? warnBeforeLeaving() : undefined), [uploading]);

  // The names of the application arrive with the profile; they are taken only while nothing was saved or typed.
  useEffect(() => {
    if (documents.personalDetails || !applicant) return;
    setDraft((current) =>
      current.firstName || current.lastName
        ? current
        : { ...current, firstName: applicant.firstName, lastName: applicant.lastName },
    );
  }, [applicant, documents.personalDetails]);

  const verified = documents.status === "VERIFIED";
  const editable = isEditable(documents.status);
  const unsaved = JSON.stringify(draft) !== JSON.stringify(documents.personalDetails);
  const errors = showErrors ? draftDetailsProblems(draft) : {};
  const hint = completeHint(documents, unsaved);

  const toast = (message: string, type: "success" | "error") =>
    dispatch(enqueueSnackbarMessage({ message, type }));

  // Shows what the backend refused with, and loads the documents again after a conflict so the screen is true.
  const fail = (error: unknown) => {
    toast(documentsErrorMessage(error), "error");
    if (axios.isAxiosError(error) && error.response?.status === 409) onRefresh();
  };

  // Runs one request: its answer is the documents as they are afterwards.
  const run = async (request: () => Promise<OnboardingDocuments>, success: string) => {
    setBusy(true);
    try {
      const next = await request();
      onChange(next);
      toast(success, "success");
      return next;
    } catch (error) {
      fail(error);
      return null;
    } finally {
      setBusy(false);
    }
  };

  const save = async () => {
    if (Object.keys(draftDetailsProblems(draft)).length > 0) {
      setShowErrors(true);
      return;
    }
    setShowErrors(false);
    const next = await run(
      () => savePersonalDetails(applicationId, draft),
      SnackMessage.success.detailsSaved,
    );
    if (next?.personalDetails) setDraft(next.personalDetails);
  };

  // Uploads one file after another, showing how far each one is, and stops at the first that fails.
  const upload = async (plan: Upload[]) => {
    setBusy(true);
    try {
      const failure = await runUploads(
        plan,
        ({ file, replace }, onProgress) => uploadDocument(applicationId, file, replace, onProgress),
        setUploads,
        onChange,
        documentsErrorMessage,
      );
      if (failure) fail(failure.error);
      else toast(SnackMessage.success.fileUploaded, "success");
    } finally {
      setBusy(false);
    }
  };

  // A new pick clears the lines of files that were not uploaded before.
  const pick = (picked: File[]) => {
    setUploads([]);
    const { plan, problems } = prepareUploads(picked, documents.files);
    if (problems.length) toast(problems.join(" "), "error");
    if (plan.some((step) => step.replace)) setPendingUploads(plan);
    else if (plan.length) void upload(plan);
  };

  return (
    <>
      {pendingUploads && (
        <ReplaceDialog
          names={pendingUploads.filter((step) => step.replace).map((step) => step.file.name)}
          onCancel={() => setPendingUploads(null)}
          onConfirm={() => {
            const plan = pendingUploads;
            setPendingUploads(null);
            void upload(plan);
          }}
        />
      )}

      {documents.status === "READY" && (
        <Box sx={{ px: 3, pt: 2 }}>
          <Chip label="Sent for review" color="success" size="small" />
          <Typography variant="body2" color="text.secondary" sx={{ pt: 1 }}>
            Changing anything takes your documents back from review. Press Mark as complete again
            when you're done.
          </Typography>
        </Box>
      )}
      {verified && (
        <Typography fontSize="0.9rem" fontWeight={600} color="text.primary" sx={{ px: 3, pt: 2 }}>
          People Ops have verified your documents.
        </Typography>
      )}

      <PersonalDetailsForm
        details={draft}
        onChange={setDraft}
        errors={errors}
        disabled={!editable || busy}
      />
      {editable && (
        <Box sx={{ px: 3, pb: 3 }}>
          <Button
            variant="outlined"
            onClick={() => void save()}
            disabled={busy || !unsaved}
            sx={{ ...pillButtonSx, px: 3 }}
          >
            Save details
          </Button>
        </Box>
      )}

      <Box sx={{ borderTop: "1px solid", borderColor: "divider" }}>
        <DocumentFiles
          files={documents.files}
          uploads={uploads}
          editable={editable}
          disabled={busy}
          onPick={pick}
          onDelete={(name) =>
            void run(() => deleteDocument(applicationId, name), SnackMessage.success.fileDeleted)
          }
          onDismiss={(name) => setUploads((rows) => rows.filter((row) => row.name !== name))}
        />
      </Box>

      {editable && (
        <Box sx={{ p: 3, borderTop: "1px solid", borderColor: "divider" }}>
          <Button
            variant="contained"
            disabled={busy || !canMarkComplete(documents) || unsaved}
            onClick={() =>
              void run(
                () => completeDocuments(applicationId),
                SnackMessage.success.documentsCompleted,
              )
            }
            sx={{ ...pillButtonSx, px: 3 }}
          >
            Mark as complete
          </Button>
          {hint && (
            <Typography fontSize="0.85rem" color="text.secondary" mt={1}>
              {hint}
            </Typography>
          )}
        </Box>
      )}
    </>
  );
};

interface DocumentsSectionProps {
  applicationId: string;
  // Undefined while loading, null when it could not be loaded.
  documents: OnboardingDocuments | null | undefined;
  // The candidate's name, which a first form starts with.
  applicant?: { firstName: string; lastName: string };
  onChange: (next: OnboardingDocuments) => void;
  // Loads the documents again from a blank screen; for when they could not be loaded.
  onRetry: () => void;
  onRefresh: () => void;
}

// The Documents step of an accepted offer: the personal details, the files, and Mark as complete.
const DocumentsSection = ({
  applicationId,
  documents,
  applicant,
  onChange,
  onRetry,
  onRefresh,
}: DocumentsSectionProps) => (
  <Box sx={{ ...cardSx, mb: 3 }}>
    <Box sx={{ p: 3 }}>
      <Typography component="h2" fontWeight={700} fontSize="1.15rem" color="text.primary">
        Your documents
      </Typography>
    </Box>
    {documents === undefined ? (
      <Stack gap={1.5} sx={{ px: 3, pb: 3 }}>
        <Skeleton variant="rounded" height={48} />
        <Skeleton variant="rounded" height={160} />
      </Stack>
    ) : documents === null ? (
      <Box sx={{ px: 3, pb: 3 }}>
        <Typography fontSize="0.9rem" color="text.primary">
          We couldn&apos;t load your documents.
        </Typography>
        <Button variant="outlined" onClick={onRetry} sx={{ ...pillButtonSx, px: 3, mt: 1.5 }}>
          Try again
        </Button>
      </Box>
    ) : documents.status === "NOT_OPEN" ? (
      <Typography fontSize="0.9rem" color="text.primary" sx={{ px: 3, pb: 3 }}>
        Your documents step opens when People Ops send your onboarding email.
      </Typography>
    ) : (
      // Keyed by the application, so the form never carries one application's details to another.
      <DocumentsBody
        key={applicationId}
        applicationId={applicationId}
        documents={documents}
        applicant={applicant}
        onChange={onChange}
        onRetry={onRetry}
        onRefresh={onRefresh}
      />
    )}
  </Box>
);

export default DocumentsSection;
