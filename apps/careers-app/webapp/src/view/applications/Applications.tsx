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
import { Button, Typography } from "@wso2/oxygen-ui";
import { ArrowLeft } from "@wso2/oxygen-ui-icons-react";
import { useNavigate, useParams } from "react-router-dom";

import { useEffect, useRef, useState } from "react";

import {
  type ApplicationInterview,
  type OfferAnswer,
  type OnboardingDocuments,
  State,
} from "@/types/types";
import CenteredSpinner from "@component/common/CenteredSpinner";
import PageContainer from "@component/common/PageContainer";
import { CareersSiteUrl } from "@config/config";
import {
  ApplicationStatus,
  OFFER_CONFLICT_ERROR,
  OFFER_EXPIRED_ERROR,
  OFFER_INVALID_ERROR,
  OFFER_NOT_FOUND_ERROR,
  SnackMessage,
} from "@config/constant";
import {
  type ApplicationExtras,
  type LoadedMark,
  extrasVersionOf,
  isExtrasFresh,
  refreshApplications,
  respondToOffer,
  retryApplications,
  setApplicationExtras,
} from "@slices/careersSlice/careers";
import { enqueueSnackbarMessage } from "@slices/commonSlice/common";
import { RootState, useAppDispatch, useAppSelector } from "@slices/store";
import { fetchInterviews, fetchOnboardingDocuments } from "@utils/careersApi";
import { pillButtonSx } from "@utils/styles";
import AcceptOfferDialog from "@view/applications/components/AcceptOfferDialog";
import ApplicationDetails from "@view/applications/components/ApplicationDetails";
import ApplicationList from "@view/applications/components/ApplicationList";
import DeclineOfferDialog from "@view/applications/components/DeclineOfferDialog";
import WelcomeDialog from "@view/applications/components/WelcomeDialog";

const NO_INTERVIEWS: ApplicationInterview[] = [];

// The shortest time between two reloads started by the candidate coming back to the page.
const REFRESH_MIN_GAP_MS = 5_000;

const Applications = () => {
  const navigate = useNavigate();
  const dispatch = useAppDispatch();
  const applications = useAppSelector((state: RootState) => state.careers.applications);
  const applicationsState = useAppSelector((state: RootState) => state.careers.applicationsState);
  // The email the candidate signed in with, which the applications are found by.
  const signedInEmail = useAppSelector(
    (state: RootState) => state.auth.userInfo?.email ?? state.auth.userInfo?.username,
  );

  // The candidate's name, once the profile has loaded, for the documents form to start with.
  const profile = useAppSelector((state: RootState) => state.careers.profile);
  const profileState = useAppSelector((state: RootState) => state.careers.profileState);
  const applicant =
    profileState === State.success
      ? { firstName: profile.firstName, lastName: profile.lastName }
      : undefined;

  // The list, or one application's details when the URL has an id.
  const { id: applicationId } = useParams<{ id: string }>();

  const selectedApplication = applicationId
    ? applications.find((a) => a.id === applicationId)
    : undefined;
  const stillLoading = applicationsState === State.idle || applicationsState === State.loading;

  // What was loaded for the opened application, kept in the store so the page shows it at once when opened again.
  const selectedId = selectedApplication?.id;
  const extras = useAppSelector((state: RootState) =>
    selectedId ? state.careers.applicationExtras[selectedId] : undefined,
  );
  const generation = useAppSelector((state: RootState) => state.careers.sessionGeneration);
  const interviews = extras?.interviews ?? NO_INTERVIEWS;
  // Undefined while the documents are loading, null when they failed.
  const documents: OnboardingDocuments | null | undefined = extras?.documents;
  const keep = (id: string, loaded: ApplicationExtras) =>
    dispatch(setApplicationExtras({ id, generation, extras: loaded }));

  // What was loaded is used as it is until the application moves on or the time limit passes; any other visit only
  // shows it, and the page asks the backend again when it is missing, failed or out of date.
  const version = selectedApplication ? extrasVersionOf(selectedApplication) : "";
  const markLoaded = (): LoadedMark => ({ at: Date.now(), version });

  // The interviews of the opened application, past and upcoming; none when they cannot be loaded.
  useEffect(() => {
    if (!selectedId || isExtrasFresh(extras, "interviews", version)) return;
    let cancelled = false;
    fetchInterviews(selectedId)
      .then((loaded) => {
        if (!cancelled)
          keep(selectedId, { interviews: loaded, loaded: { interviews: markLoaded() } });
      })
      .catch(() => undefined);
    return () => {
      cancelled = true;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [selectedId, generation, version]);

  // Raised to ask for the documents again after they failed to load.
  const [documentsAttempt, setDocumentsAttempt] = useState(0);
  // The documents step belongs to an accepted offer.
  const hasAcceptedOffer = selectedApplication?.status === ApplicationStatus.OfferAccepted;

  // A retry shows the loading state again, for the opened application only.
  const retryDocuments = () => {
    if (selectedId) keep(selectedId, { documents: undefined });
    setDocumentsAttempt((current) => current + 1);
  };

  // Loads the documents again with the current ones left on screen, for after the backend refused a change as out of
  // date. The form stays mounted, so what the candidate typed and has not saved is kept.
  const refreshDocuments = () => {
    if (!selectedId) return;
    fetchOnboardingDocuments(selectedId)
      .then((loaded) =>
        keep(selectedId, { documents: loaded, loaded: { documents: markLoaded() } }),
      )
      .catch(() => undefined);
  };

  // The documents step. What is already known stays on screen while it is loaded again.
  useEffect(() => {
    if (!selectedId || !hasAcceptedOffer || isExtrasFresh(extras, "documents", version)) return;
    let cancelled = false;
    fetchOnboardingDocuments(selectedId)
      .then((loaded) => {
        if (!cancelled)
          keep(selectedId, { documents: loaded, loaded: { documents: markLoaded() } });
      })
      // A failed load is kept apart from a step that has not opened, and can be tried again.
      .catch(() => {
        if (!cancelled) keep(selectedId, { documents: null });
      });
    return () => {
      cancelled = true;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [selectedId, hasAcceptedOffer, generation, documentsAttempt, version]);

  // Reloads the applications when the candidate opens this page or returns to the tab, the window or the connection.
  const lastRefreshAt = useRef(0);
  useEffect(() => {
    const refresh = () => {
      if (document.visibilityState !== "visible") return;
      // Skips a reload started within a few seconds of the last one.
      if (Date.now() - lastRefreshAt.current < REFRESH_MIN_GAP_MS) return;
      lastRefreshAt.current = Date.now();
      dispatch(refreshApplications());
    };
    refresh();
    document.addEventListener("visibilitychange", refresh);
    window.addEventListener("focus", refresh);
    window.addEventListener("online", refresh);
    return () => {
      document.removeEventListener("visibilitychange", refresh);
      window.removeEventListener("focus", refresh);
      window.removeEventListener("online", refresh);
    };
  }, [dispatch]);

  // A dialog belongs to the application it was opened for, so it never follows the candidate to another one.
  const [offerDialog, setOfferDialog] = useState<{
    kind: "accept" | "decline" | "welcome";
    applicationId: string;
  } | null>(null);
  const dialogKind =
    offerDialog && offerDialog.applicationId === selectedApplication?.id ? offerDialog.kind : null;
  const [respondingToOffer, setRespondingToOffer] = useState(false);

  const handleOfferAnswer = async (answer: OfferAnswer) => {
    if (!selectedApplication) return;
    const answeredId = selectedApplication.id;
    setRespondingToOffer(true);
    try {
      await dispatch(respondToOffer({ applicationId: answeredId, answer })).unwrap();
      // The status, the dates and the deadline come from the backend, so the applications are loaded again.
      dispatch(refreshApplications());
      if (answer.response === "accepted") {
        setOfferDialog({ kind: "welcome", applicationId: answeredId });
      } else {
        setOfferDialog(null);
        dispatch(
          enqueueSnackbarMessage({ message: SnackMessage.success.offerDeclined, type: "success" }),
        );
      }
    } catch (error) {
      const name = (error as { name?: string }).name;
      if (
        name === OFFER_CONFLICT_ERROR ||
        name === OFFER_EXPIRED_ERROR ||
        name === OFFER_NOT_FOUND_ERROR
      ) {
        // Closes the dialog and loads the real state.
        setOfferDialog(null);
        dispatch(refreshApplications());
        const message =
          name === OFFER_EXPIRED_ERROR
            ? SnackMessage.error.offerExpired
            : name === OFFER_NOT_FOUND_ERROR
              ? SnackMessage.error.offerNotFound
              : SnackMessage.error.offerConflict;
        dispatch(enqueueSnackbarMessage({ message, type: "error" }));
      } else if (name === OFFER_INVALID_ERROR) {
        // The dialog stays open, and the message says what to correct.
        dispatch(enqueueSnackbarMessage({ message: (error as Error).message, type: "error" }));
      } else {
        dispatch(
          enqueueSnackbarMessage({ message: SnackMessage.error.respondToOffer, type: "error" }),
        );
      }
    } finally {
      setRespondingToOffer(false);
    }
  };

  return (
    <PageContainer>
      {selectedApplication && dialogKind === "accept" && (
        <AcceptOfferDialog
          jobTitle={selectedApplication.jobTitle}
          sending={respondingToOffer}
          onConfirm={() => handleOfferAnswer({ response: "accepted" })}
          onClose={() => setOfferDialog(null)}
        />
      )}
      {selectedApplication && dialogKind === "decline" && (
        <DeclineOfferDialog
          jobTitle={selectedApplication.jobTitle}
          sending={respondingToOffer}
          onDecline={handleOfferAnswer}
          onClose={() => setOfferDialog(null)}
        />
      )}
      {selectedApplication && dialogKind === "welcome" && (
        <WelcomeDialog
          jobTitle={selectedApplication.jobTitle}
          onClose={() => setOfferDialog(null)}
        />
      )}
      {applicationId ? (
        <>
          <Button
            variant="outlined"
            startIcon={<ArrowLeft size={16} />}
            onClick={() => navigate("/applications")}
            sx={{ ...pillButtonSx, mb: 2, px: 2.5 }}
          >
            Applications
          </Button>

          {selectedApplication ? (
            <ApplicationDetails
              application={selectedApplication}
              onAcceptOffer={() =>
                setOfferDialog({ kind: "accept", applicationId: selectedApplication.id })
              }
              onDeclineOffer={() =>
                setOfferDialog({ kind: "decline", applicationId: selectedApplication.id })
              }
              interviews={interviews}
              documents={documents}
              applicant={applicant}
              onDocumentsChange={(next) =>
                keep(selectedApplication.id, {
                  documents: next,
                  loaded: { documents: markLoaded() },
                })
              }
              onRetryDocuments={retryDocuments}
              onRefreshDocuments={refreshDocuments}
            />
          ) : stillLoading ? (
            <CenteredSpinner />
          ) : (
            <Typography color="text.secondary">We couldn&apos;t find this application.</Typography>
          )}
        </>
      ) : (
        <ApplicationList
          applications={applications}
          applicationsState={applicationsState}
          signedInEmail={signedInEmail}
          onView={(id) => navigate(`/applications/${id}`)}
          onBrowseJobs={() => window.open(CareersSiteUrl, "_blank", "noopener,noreferrer")}
          onRetry={() => dispatch(retryApplications())}
        />
      )}
    </PageContainer>
  );
};

export default Applications;
