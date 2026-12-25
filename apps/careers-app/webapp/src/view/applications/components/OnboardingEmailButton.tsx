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
  Dialog,
  DialogActions,
  DialogContent,
  DialogTitle,
  Typography,
} from "@wso2/oxygen-ui";
import { Mail } from "@wso2/oxygen-ui-icons-react";

import { useRef, useState } from "react";

import type { OnboardingEmail } from "@/types/types";
import CenteredSpinner from "@component/common/CenteredSpinner";
import { fetchOnboardingEmail } from "@utils/careersApi";
import { pillButtonSx } from "@utils/styles";

// The frame settings that keep scripts in the email from running, the same as the offer letter's.
const EMAIL_FRAME_SANDBOX = "allow-same-origin";

// Undefined while it loads, null when it isn't available here, "failed" when it could not be loaded.
type LoadedEmail = OnboardingEmail | null | undefined | "failed";

// What the dialog shows: the email as it was sent, or why it can't be shown.
export const OnboardingEmailContent = ({ email }: { email: LoadedEmail }) => {
  if (email === undefined) return <CenteredSpinner py={4} />;
  if (email === "failed") {
    return (
      <Typography fontSize="0.95rem" color="text.primary">
        We could not load your onboarding email. Please try again.
      </Typography>
    );
  }
  if (email === null) {
    return (
      <Typography fontSize="0.95rem" color="text.primary">
        Your onboarding email is not available here. Please use the email sent to you.
      </Typography>
    );
  }
  return (
    <>
      <Typography fontSize="0.9rem" color="text.secondary" mb={2}>
        {email.subject}
      </Typography>
      <Box
        component="iframe"
        title="Onboarding email"
        sandbox={EMAIL_FRAME_SANDBOX}
        srcDoc={email.body}
        sx={{
          width: "100%",
          height: "65vh",
          border: "1px solid",
          borderColor: "divider",
          borderRadius: "8px",
        }}
      />
      {email.attachments.length > 0 && (
        <Typography fontSize="0.85rem" color="text.secondary" mt={1.5}>
          Attached to the email: {email.attachments.join(", ")}
        </Typography>
      )}
    </>
  );
};

// A button that opens the onboarding email the candidate was sent, with the list of what to upload.
const OnboardingEmailButton = ({ applicationId }: { applicationId: string }) => {
  const [open, setOpen] = useState(false);
  const [email, setEmail] = useState<LoadedEmail>(undefined);
  const attempt = useRef(0);

  const show = () => {
    const current = ++attempt.current;
    setEmail(undefined);
    setOpen(true);
    fetchOnboardingEmail(applicationId)
      .then((loaded) => {
        if (attempt.current === current) setEmail(loaded);
      })
      .catch(() => {
        if (attempt.current === current) setEmail("failed");
      });
  };

  const close = () => {
    attempt.current += 1;
    setOpen(false);
    setEmail(undefined);
  };

  return (
    <>
      <Button
        variant="outlined"
        startIcon={<Mail size={16} />}
        onClick={show}
        sx={{ ...pillButtonSx, px: 3 }}
      >
        View onboarding email
      </Button>
      <Dialog
        open={open}
        onClose={close}
        aria-labelledby="onboarding-email-title"
        fullWidth
        maxWidth="md"
        PaperProps={{ sx: { borderRadius: "16px" } }}
      >
        <DialogTitle
          id="onboarding-email-title"
          sx={{ fontWeight: 800, fontSize: "1.3rem", pt: 3, pb: 0 }}
        >
          Your onboarding email
        </DialogTitle>
        <DialogContent sx={{ pt: 1 }}>
          <OnboardingEmailContent email={email} />
        </DialogContent>
        <DialogActions sx={{ justifyContent: "flex-end", gap: 1, pb: 2, px: 3 }}>
          <Button onClick={close} sx={{ fontWeight: 600 }}>
            Close
          </Button>
          {email === "failed" && (
            <Button variant="contained" onClick={show} sx={{ ...pillButtonSx, px: 3 }}>
              Retry
            </Button>
          )}
        </DialogActions>
      </Dialog>
    </>
  );
};

export default OnboardingEmailButton;
