# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

`people-app` is an HR/People Operations application with four distinct sub-projects:

- **`backend/`** — Ballerina HTTP service (port 9090) for employee data management
- **`webapp/`** — Legacy React SPA (Create React App + react-app-rewired) — the primary admin UI
- **`microapp/`** — Modern embeddable React widget (Vite + React 19) for employee self-service features
- **`people-scheduler/`** — Standalone Ballerina package deployed as a WSO2 Choreo Scheduled Task; runs all scheduled People App background jobs from one `main()` entry point. Job orchestration logic (e.g. `runLeaverTransition()`) lives in root-level files like `functions.bal`, invoked from `main.bal`. All database access (queries, types, functions) lives in `modules/database/`; all email concerns (client, templates, notification-sending) live in `modules/email/`; calls to Google (the People API's directory listing) live in `modules/google/`. Modules are shared across jobs rather than split per job. Currently runs the leaver auto-transition job (transitions "Marked leaver" employees to "Left" once their final day of employment is over, and emails a summary), the scheduled-change job (applies a change once its effective date begins), the joiner activation job (moves "New joiner" employees — onboarded with a future start date — to "Active" once that date begins, and emails a summary naming any still on the `future-joiner@wso2.com` placeholder email), and the thumbnail sync (once a day, in the run at `thumbnailSyncHour` Sri Lanka time, default 2: reads the organization's Google directory — every profile with its email addresses and photo, 1,000 per call — matches every employee who has not left to a profile by work email, and sets or changes `employee.employee_thumbnail` to that profile's photo; the refresh token in `googlePeopleConfig` needs the `directory.readonly` scope; it never clears one — when Google shows no photo, the last one stays — and only a different picture is written: Google hands out a new link to the same picture on every call for some profiles, so where its link differs from the stored one the sync downloads the stored picture and then Google's, ten employees at a time, keeps the stored link when they match, replaces it — without downloading Google's — when it no longer loads, and leaves it for the next day when the two cannot be compared; it downloads only from Google's photo servers (`*.googleusercontent.com`), following at most three redirects and checking each one is still on them, and reads only images of at most 5 MB whose size the server states up front, so a stored link anywhere else, or to anything else, is replaced without being loaded; no summary email). The email client and the database client contact their services when the module starts, so tests in the root module would need live credentials; keep testable logic in `modules/` (each module's tests read a gitignored `tests/Config.toml`). The People API client signs in per run (`google:PeopleClient`), so a Google sign-in failure fails only the thumbnail sync. Every date is read where the employee works: the timezone of their company + work location in `companies_allowed_locations.time_zone`, falling back to `Asia/Colombo` when none matches. The backend uses the same local date to decide New joiner vs Active at onboarding and to accept a scheduled change's date as a future one. No HTTP listener, no in-repo scheduling — Choreo's cron config controls run frequency, and it runs hourly at 35 minutes past (`35 * * * *`): within five minutes of midnight for half-hour offsets like Sri Lanka's and India's, and within 35 minutes everywhere else. Run locally with `cd people-scheduler && bal build` / `bal run`.

---

## Commands

### Backend (Ballerina)

```bash
cd backend
bal build          # compile
bal run            # run service (port 9090)
```

Copy `Config.toml.local` to `Config.toml` and fill in DB credentials and role names before running. The full `Config.toml` also requires `ADMIN_ROLE` and the `[people.wso2_coin]` section (blockchain `transactionEndpoint`, `clientAuthConfig` OAuth credentials, and `parkingSheetConfig` for Google Sheets) — see the checked-in `Config.toml.local` for the complete shape of all required sections.

### Webapp (Legacy CRA)

```bash
cd webapp
yarn install
yarn start         # dev server
yarn build         # production build
yarn test          # run tests (Jest + Testing Library)
yarn test -- --testPathPattern=<file>   # single test file
yarn analyze       # bundle analysis
```

Create `.env` in `webapp/` with: `APP_NAME`, `APP_DOMAIN`, `ASGARDEO_BASE_URL`, `ASGARDEO_CLIENT_ID`, `ASGARDEO_REVOKE_ENDPOINT`, `AUTH_SIGN_IN_REDIRECT_URL`, `AUTH_SIGN_OUT_REDIRECT_URL`, `REACT_APP_BACKEND_BASE_URL`.

ESLint config is inlined in `package.json` (no separate `.eslintrc` file).

### Microapp (Vite)

```bash
cd microapp
npm install
npm run dev        # dev server (port 3000)
npm run build      # production build (tsc -b && vite build)
npm run lint       # eslint
```

Runtime config injected via `window.config`. Required keys: `CLIENT_ID`, `SIGN_IN_REDIRECT_URL`, `SIGN_OUT_REDIRECT_URL`, `ASGARDEO_BASE_URL`, `IS_MICROAPP`, `BACKEND_BASE_URL`.

---

## Architecture

### Backend

- Ballerina 2201.12.7, organized as package `wso2_open_operations/people`
- Nine modules:
  - **`authorization`** — `JwtInterceptor` reads the `x-jwt-assertion` header, decodes the JWT, validates group membership, and stores `CustomJwtPayload` in the request context. Roles configured via `Config.toml`: `EMPLOYEE_ROLE`, `ADMIN_ROLE`, `SERVICE_DESK_ROLE` and `RECRUITMENT_ROLE` (optional; blank means nobody holds it). The Careers app's client-credentials token (`careersAppClientId`, blank lets no client in) is let in only on `careers/` paths, with group `careers-app`; employee sign-ins get 403 there.
  - **`database`** — MySQL client, all DB queries (`db_queries.bal`), DB functions (`db_functions.bal`), types, enums, and utils.
  - **`documents`** — The rules for a new joiner's documents step, with no database, file store or configuration (its tests need no `Config.toml`): statuses (`NOT_OPEN`/`NOT_STARTED`/`IN_PROGRESS`/`READY`/`VERIFIED`) and `statusOf`, the messages and limits (10 MB a file, 30 files), `PersonalDetails`, `savedDetailsProblem` (format only, as One WSO2's wizard checks it, so a partial save works), `missingForComplete` (empty required fields by wizard label, and at least one file), `fileTypeOf` (a content type only when the bytes and the extension agree: PDF, JPG, PNG, DOCX, XLSX), `uploadedOn` (Google Drive's RFC 3339 `modifiedTime` as UTC `YYYY-MM-DD HH:mm:ss`), `documentNameProblem` (no `/`, `\` or control characters, not `.`/`..`, at most 200 characters) and `emailMatches`.
    - **The `careers` endpoints** use these rules; each flow is inline in its resource in `service.bal`, with the shared steps (`uploadedFile`, `candidateNewJoiner`, `candidateDocuments`, `lockOpenDocuments`, `refusedDocumentsChange`) in the root `utils.bal`. The Careers backend calls them with its client-credentials token (group `careers-app` only, else 403) on behalf of a signed-in candidate, whose email comes in `x-candidate-email` and must match the ATS's `candidate_personal_email` for the application, ignoring case and spaces (else 404 "Application not found", as for an application that isn't a new joiner); that email is the `updated_by`. `GET careers/new-joiners/{candidateVacancyId}/documents` gives `{status, personalDetails, files: [{name, size, uploadedOn}]}` (only the status while `NOT_OPEN`); `PUT .../documents/personal-details` saves the form (format checked, 400); `POST .../documents/files` takes one file as JSON `{name, content}` with the content in base64 (Cloudflare challenges a body of raw binary; the body is read bounded, and the file's own size is checked before and after decoding), checked by name, by type and at 10 MB (413), 409 when the name exists unless `?replace=true` (the new file goes in first, then every older file of that name goes to Drive's trash; one that won't go is logged and stays, and the upload still counts), and 400 past 30 files; the first upload makes the joiner's Drive folder; `DELETE .../documents/files/{name}` moves every file of that name to Drive's trash (already gone counts as deleted; the name is a rest parameter, `[string... path]`, because a single path parameter is decoded twice, so `100%25.pdf` is refused and `a%2541.pdf` names `aA.pdf`); `POST .../documents/complete` marks it `READY`, or answers 400 with what is missing (`READY` stays `READY`). Every write locks the `recruit` row (`FOR UPDATE NOWAIT`, so an overlapping change gets 409 "being changed"), needs the onboarding email `SENT` (404 "isn't open yet" otherwise, including no row) and refuses `VERIFIED` (409); a file change sets `IN_PROGRESS` before the Drive upload or trash and commits only when Drive succeeded, so a failure leaves the status as it was (a replaced file that won't go to trash doesn't count as a failure once the new one is in). Every write answers the fresh documents with 200 (POST too). The listener refuses any request body over the base64 of 10 MB + 64 KB (`MAX_REQUEST_BYTES`, 14046552) with 413 before reading it.
  - **`email`** — Client for the shared email service's `POST /send-email` (digiops-infra `operations/email-service`): `EmailPayload` takes `to`, `cc`, a base64 HTML body (`encodeTemplate`) and `attachments` (`{contentName, contentType, attachment: byte[]}`, sent as a JSON byte array). Sends alerts for onboarding events (e.g., failed Asgardeo group assignments). **Debug mode:** a non-blank `emailServiceConfig.debugRecipients` reroutes EVERY People App email to those addresses, drops cc and prefixes the subject `[DEBUG → <real to>, cc <real cc>]`, for staging. The HTTP client is made on the first send, not at module start, because making it fetches an OAuth2 token and an unreachable token endpoint must not stop the app starting. The sent log line carries counts, never addresses (onboarding emails go to candidates' personal addresses).
  - **`qr`** — QR code generation for employees (`qr.bal`, `clients.bal`, `types.bal`).
  - **`scim`** — Asgardeo SCIM client for user and group management in the internal org; used during employee onboarding and bulk provisioning.
  - **`promotion`** — Read-only client for the separate HRIS database (`promotionDbConfig`), supplying approved promotion history to the employee history timeline. Kept apart from `database` because it is a second datasource: its own client, config and types, so the dependency can be replaced or removed without touching the primary database module.
  - **`ats`** — Read-only client for the ATS database (`atsDbConfig`, the `hris` schema), serving `GET new-joiners?startFrom=&startTo=&mine=` (admin or recruitment member, optional inclusive start-date bounds; a recruitment member, or an admin with `mine=true`, gets only the joiners whose onboarding email template names them as `recruiter`): each hired application whose latest offer is accepted, soonest start first. It reads `hris_offer`, `hris_candidate_vacancy`, `hris_candidate`, `hris_vacancy` and `hris_job_requisition` (for the employment type, which always beats the offer's own type; every vacancy has a requisition, so the JOIN is a plain one) with its own read-only user, never the encrypted compensation columns or the sent offer letter, and reads the ATS's nullable text columns through `COALESCE` so one bad row cannot fail the list. The resource adds each joiner's `onboardingEmailStatus` (`DRAFT`, `SENT` or null) from the People App's `recruit` table in one query (`database:getOnboardingEmailStatuses`), as the ATS is another server and can't be joined; a failure there fails the whole list rather than show a sent email as not sent. It also adds `documentsStatus` (null until the email is `SENT`, then `NOT_STARTED`, `IN_PROGRESS`, `READY` or `VERIFIED`) from `database:getDocumentsStatuses`, failing the list the same way. One WSO2's People Ops ▸ Onboarding ▸ New Joiners is its only caller.
  - **`onboarding`** — Builds, checks and applies a new joiner's onboarding email; each endpoint's flow is inline in its resource in `service.bal` (the access check included: `newJoinerAccess` in `utils.bal`), with the shared steps (`buildOnboardingEmail`, `onboardingEmailView`, `readAttachments`, `deliver`, `refusedSend`, …) in the root `utils.bal` and their types in the root `types.bal`. Documents endpoints on `new-joiners/{candidateVacancyId}/documents`, with the same access check: `GET` (`NewJoinerDocuments`: status, details, files, `verifiedBy`, `verifiedOn`, and the template's `recruiter`), `GET .../files/{name}` (one file: `Content-Type` from the bytes, `nosniff`, `inline` for PDF/JPEG/PNG and `attachment` otherwise, `filename*=UTF-8''` RFC 5987-encoded; the name is a rest parameter `[string... path]`, exactly one segment, because a single path parameter is decoded twice), `POST .../verification` (only `READY`, else 409) and `DELETE .../verification` (only `VERIFIED`, else 409; back to `IN_PROGRESS`). Both lock the `recruit` row like the careers writes, and answer 200 with the fresh documents (never 201 or 204). Endpoints on `new-joiners/{candidateVacancyId}/onboarding-email`, each for an admin or the template's recruiter (a recruitment-group member whose email is the joiner's template `recruiter`; others get 403, a non-joiner 404): `GET` (what was sent once sent, else HR's draft over the template, else the template; `status` TEMPLATE/DRAFT/SENT and `debugRecipients` for a banner), `PUT` (save HR's draft: subject, body, cc; To and attachments are always server-side), `DELETE` (reset to the template) and `POST .../send` (send once, from `[people.onboarding] onboardingEmailFrom`, with every file in the template's folder; then it is locked, and save/reset/send give 409). The service finds the joiner with `ats:getNewJoiner` (the list's own query plus the application), the template by `offer_country` + requisition employment type, and the attachments from the template's Google Drive folder (`drive:listFiles`; Google Docs, Sheets and Slides go as PDF); `composeEmail` fills the `<!-- [NAME] -->` placeholders (names HTML-escaped in the body, one line in the subject; `<!-- [DOCUMENTS_LINK] -->` is the Careers app's `/applications/<id>#documents`, from `[people.onboarding] careersAppUrl`, and stays unfilled, so an error, when that is blank), copies the template's `recruiter` on the cc (each address once, ignoring case) and fails on any placeholder it can't fill; `checkDraft` refuses a blank or multi-line subject, a blank body and non-address cc entries. A joiner with no country, no employment type or no matching template gets a 404 whose message says which. **Template endpoints** (admin only, else 403; each inline in `service.bal`, the shared `templateViewOrError` in `utils.bal`; rules in `onboarding/templates.bal`): `GET onboarding-email-templates` (list with `fileCount`, no bodies), `GET .../choices` (hiring-location country codes, requisition employment types, and the country + type pairs whose new joiners from the last 30 days, not `SENT`, have no template), `GET .../{id}` (the template with its files, `Cache-Control: no-store, private`), `POST` (country must be an active hiring location and the type one an ATS requisition uses, else 400; a duplicate pair is 409; 201 with the template, which has no Drive folder until its first file), `PATCH .../{id}` (the `version` the editor opened travels in the body; 200 with the fresh template, 404 when gone, 409 "Someone else changed this template" when the version moved; a save with no changes still moves the version), `DELETE .../{id}?version=` (404, or 409 on a stale version before any file is touched; moves the template's Drive folder to trash, then deletes the row; 204) and `POST .../preview` (fills a subject and body with sample data; 400 naming a placeholder it can't fill). The template's files have three more: `GET .../{id}/files/{name}` (downloads one), `PUT .../{id}/files?replace=` (adds one, JSON `{name, content}` with the content in base64; the first file makes the template's folder; a same-name upload answers 409 unless `replace=true`, which uploads the new file first and then moves every older file of that name to trash, logging and keeping one that won't go; 10 MB per file and 20 MB in total for the template) and `DELETE .../{id}/files/{name}` (moves every file of that name to trash; one that is already gone answers 200). The file's `uploadedOn` is `YYYY-MM-DD HH:mm:ss` in UTC, converted from Drive's `modifiedTime` with `documents:uploadedOn`. **Send is once-only:** it runs in a transaction that locks the joiner's `recruit` row with `FOR UPDATE NOWAIT` (a second Send meanwhile gets 409 at once, never a wait and a second email), sends, then records SENT; any failure rolls back. If the email went out but recording failed, the 500 tells HR not to send it again. The module uses the `ats`, `database` and `drive` types directly (no copies); importing `ats` and `database` makes its tests connect to the local databases, so `modules/onboarding/tests/Config.toml` (local, gitignored) carries `[people.database.dbConfig]` and `[people.ats.atsDbConfig]`, like the `ats` and `database` tests.
  - **`drive`** — A plain Google Drive v3 client over REST, with no onboarding rules of its own, signed in as a non-personal Google account through an OAuth client and refresh token (`[people.drive.driveConfig]`: `clientId`, `clientSecret`, `refreshToken`; full Drive scope, because the folders are made by hand at setup; an account kept for the People App alone). A folder is kept as its link, `https://drive.google.com/drive/folders/<id>` (`folderLink`, `folderId`). `createFolder(parentId, name)` makes one and returns its link, `listFiles(link)` lists the files directly in a folder (every page, nothing trashed, by name then newest first), `readFile(file)` reads one (Google Docs, Sheets, Slides and Drawings are exported as PDF and listed with `.pdf` added to the name), `uploadFile(link, name, content, contentType)` saves one with a resumable upload (Drive's multipart upload stops at 5 MB) and returns its ID, `trash(id)` moves a file or folder to Drive's trash (404 counts as done), `filesNamed(files, name)` finds every file with a name, newest first, as Drive allows two with the same name, and `trashReplaced(files, name, keepId)` trashes the older files of a name after an upload, returning the failures as `error[]` rather than failing. IDs are checked before they go into a URL, the upload address must stay on Google's host, Google's own error message is kept, and 429 and 5xx answers are retried. Unconfigured, the app still starts and each call fails with "Google Drive is not configured". The onboarding rules are in the root `utils.bal`: `[people.onboarding] templatesDriveId` and `documentsDriveId` are the IDs of two folders that the account owns and shares with nobody. Nobody opens them in Google Drive, so only the app puts files there, and a delete is final for People Ops. A template's folder (`<country> - <type>`, saved in `onboarding_email_templates.document_link`) is made on its first file and saved with an UPDATE that only fills an empty link and keeps `updated_on`, so the template's version doesn't move; an upload that loses that race trashes its own folder and uses the saved one. A new joiner's folder (named by the application ID only, saved in `recruit.documents_folder`) is made on their first upload inside the transaction that locks their `recruit` row; if that upload fails, the new folder goes to trash. A NULL link means no files. `documents:documentNameProblem` checks every file name.
  - **`wso2_coin`** — Car park reservation + O2C payment integration. Bundles the blockchain transaction client (`transaction.bal`, `clients.bal`), Google Sheets parking-record sync (`parkingSheet.bal`), shared types/constants, and admin scripts. Exposes config values like `masterWalletAddress`, `reservationWindowStartHour/EndHour`, and `pendingReservationExpiryMinutes` consumed directly from `service.bal`. The microapp's parking booking flow (`/services/parking/*`) is the frontend surface for this module.
- Every resource function in `service.bal` extracts `userInfo` from `ctx` and checks role permissions before executing business logic.
- Privilege levels such as `EMPLOYEE_PRIVILEGE`, `LEAD_PRIVILEGE`, `SERVICE_DESK_PRIVILEGE`, `ADMIN_PRIVILEGE` and `RECRUITMENT_PRIVILEGE` are returned to the frontend in `/user-info`.
- Database schema is managed via SQL files in `backend/resources/` (initial creation script + numbered migration files).
- `companies_allowed_locations.country_code` is the ATS's code for the location's country (`hris_offer.offer_country`, e.g. `LK`), set on active rows only; a country's rows under different companies share it. New joiners are matched to a work location by it, so adding or reactivating a location means setting its code in the same statement.
- `recruit` holds what the People App keeps about each new joiner, one row per ATS application (`candidate_vacancy_id` UNIQUE); each onboarding item gets its own columns. The onboarding email is `onboarding_email` (JSON: a draft's `{subject, body, cc}`, or the email as sent), `onboarding_email_status` (`DRAFT`/`SENT`, NULL when nothing is saved), `onboarding_email_sent_by` and `_sent_on`; CHECKs keep them consistent. Saving a draft is a guarded upsert that never overwrites a SENT row. **Gotcha:** read `onboarding_email` as `CAST(... AS CHAR)` into a `string?` and parse it: the MySQL connector crashes on a NULL JSON column read straight into `json`. v1.6.0 replaced an old, never-used `recruit` table, dropping it only after checking it was empty.
- `onboarding_email_templates` holds one onboarding email per `country_code` + `employment_type` (the ATS's `hris_offer.offer_country` and `jr_employment_type`, e.g. `LK` + `Internship`); `database:getOnboardingEmailTemplate` returns `()` when a pair has none. Admins manage the rows through the template endpoints (below); the real templates' HTML is never committed, as it reuses the private ATS repo's email layout. Call it the onboarding email, never the welcome email, which is the old company-wide announcement in the ATS repo.

### Webapp

**State management:** Redux Toolkit with these slices in `src/slices/`:
- `authSlice` — Asgardeo auth state, roles (`Role.EMPLOYEE | Role.LEAD | Role.ADMIN`), and app mode (`active | maintenance`). The Lead role has permissions between Employee and Admin; exact behavior is driven by backend privilege checks and route guards.
- `userSlice` — logged-in user's employee info fetched from `/user-info`
- `employeeSlice` — employee list, selected employee details
- `employeePersonalInfo` — personal info for selected employee
- `organizationSlice` — org hierarchy data (BUs, teams, sub-teams, etc.). All fetch thunks share a single `state.state` field — any pending thunk sets the entire slice to `loading`.
- `masterDataSlice` — CRUD state for org master data (entities + parent/child mappings) backing the `view/masterData/` admin screens (`MasterDataView`, `EntityTab`, `EntityDialog`, `MappingDialog`, `HierarchyView`).
- `bulkOnboardingSlice` — state for bulk CSV employee upload: tracks created/skipped counts, per-row validation errors, SCIM provisioning errors, and group assignment warnings.
- `commonSlice` — snackbar/notification queue
- `configSlice` — app config from backend

**Auth flow:** `AuthProvider` (Asgardeo) → `AppAuthProvider` (`src/context/AuthContext.tsx`) → dispatches `loadPrivileges` thunk → roles stored in `authSlice` → `AppHandler` renders routes based on roles. Idle timer triggers auto-logout after 30 minutes.

**API service** (`src/utils/apiService.ts`): Singleton Axios instance with retry-axios (3 retries, 401 triggers token refresh). Uses a per-endpoint `CancelToken` map — any new request to the same URL automatically cancels the previous in-flight request to that URL.

**Routing:** `src/route.ts` defines `RouteObjectWithRole[]` where each route has `allowRoles`. `getActiveRoutesV2()` filters routes by user roles. Views in `src/view/` (employees, me, cases, help, reports, masterData).

**Path aliases** (defined in `tsconfig.paths.json`, applied via `config-overrides.js` with react-app-rewired):
- `@src/*` → `src/`
- `@app/*` → `src/app/`
- `@component/*` → `src/component/`
- `@config/*` → `src/config/`
- `@context/*` → `src/context/`
- `@layout/*` → `src/layout/`
- `@slices/*` → `src/slices/`
- `@view/*` → `src/view/`
- `@utils/*` → `src/utils/`

**Runtime config:** All env vars are injected via `window.config` (not `process.env` at build time for the deployed app). `src/config/config.ts` reads from `window.config` with fallback to empty strings.

**UI stack:** MUI v5, Emotion, Tailwind CSS v3, notistack for snackbars, Formik + Yup for forms. Dark/light theme via `src/theme.ts`.

### Microapp

**Purpose:** An embeddable widget that integrates into a host application (via the microapp bridge) rather than operating as a standalone app. It uses `HashRouter` so it can be embedded within another app's URL space.

**Auth:** Does not handle Asgardeo auth directly. Gets the JWT token from the parent React Native host via `src/components/microapp-bridge/` (`window.nativebridge.requestToken()` / `resolveToken()` callback). The `IS_MICROAPP` flag in `window.config` switches between embedded and standalone modes.

**Data fetching:** TanStack React Query (no Redux). `QueryClientProvider` wraps the app in `main.tsx`.

**Routing:** HashRouter with pages for the self-service dashboard (`Home`) and a multi-step parking booking flow: `VehicleManagement` (`/services/vehicles`), `ParkingSlotSelection` (`/services/parking`), `ParkingBookingSummary`, `ParkingBookingConfirmation`, and `MyParkingBookings`. A `ParkingWalletReturnResume` component handles deep-link resume after the O2C wallet flow. The parking flow consumes the backend's `wso2_coin` module endpoints.

**Path alias:** `@/` → `src/` (configured in `vite.config.ts`).

**UI stack:** MUI v7, Tailwind CSS v4, Motion (Framer Motion) for page transitions.

---

## Role-Based Access

### Backend privilege levels

The backend issues these privilege levels, returned as an array in the `/user-info` response:

| Constant | Value | How it is granted |
|---|---|---|
| `EMPLOYEE_PRIVILEGE` | 987 | Every authenticated user |
| `LEAD_PRIVILEGE` | 993 | Dynamically: `database:isLead(email)` — no static IAM group |
| `SERVICE_DESK_PRIVILEGE` | 991 | IAM group membership (`SERVICE_DESK_ROLE` in `Config.toml`) |
| `ADMIN_PRIVILEGE` | 999 | IAM group membership (`ADMIN_ROLE` in `Config.toml`) |
| `RECRUITMENT_PRIVILEGE` | 981 | IAM group membership (`RECRUITMENT_ROLE` in `Config.toml`); works on the new joiners whose template names them as recruiter |

`LEAD_ROLE` is **not** configured in `Config.toml`; lead status is resolved at request time from the DB.

For employee-list endpoints the backend checks `leadOnly` and `directReports` in the request payload. The two flags operate independently:

- **`leadOnly = true`** (always set by `MyTeamTable`, never by the admin view): the backend scopes the query to employees who are subordinates of the caller. Within that scoped result, the `directReports` filter further narrows the set:
  - `directReports = true` — return only *direct* reports of the caller.
  - `directReports = false` (default) — return *all* subordinates of the caller (direct and indirect).
- **`leadOnly = false`** (admin path only): no caller-scoping is applied; all employees matching the other filters are returned. A lead user never sends this value.

### Frontend roles (`Role` enum in `authSlice`)

`loadPrivileges` thunk maps the privilege array → `Role[]`:

- `Role.EMPLOYEE` — always added
- `Role.LEAD` — added when the privileges array contains `LEAD_PRIVILEGE` (993)
- `Role.SERVICE_DESK` — added when the privileges array contains `SERVICE_DESK_PRIVILEGE` (991)
- `Role.ADMIN` — added when the privileges array contains `ADMIN_PRIVILEGE` (999)

A user may hold more than one role simultaneously (e.g., `[EMPLOYEE, LEAD]` or `[EMPLOYEE, LEAD, ADMIN]`).

### Route access matrix

| Route | `allowRoles` | `excludeRoles` | Visible to |
|---|---|---|---|
| `/` (Me) | `ADMIN, EMPLOYEE` | — | Everyone |
| `/employees` (parent) | `ADMIN` | — | Admins |
| `/employees/view` (All) | `ADMIN` | — | Admins |
| `/employees/my-team` *(nested)* | `LEAD` | — | Admin+Lead (nested under Employees sidebar group) |
| `/employees/my-team` *(top-level)* | `LEAD` | `ADMIN` | Lead-only users (shown as top-level sidebar item) |
| `/onboarding` | `ADMIN` | — | Admins |
| `/employees/:employeeId` | `ADMIN, LEAD` | — | Admins and Leads (not in sidebar) |
| `/employees/:employeeId/edit` | `ADMIN` | — | Admins only (not in sidebar) |
| `/reports` (parent) | `ADMIN, SERVICE_DESK` | — | Admins and Service Desk |
| `/reports/active-employees` | `ADMIN` | — | Admins only |
| `/reports/inactive-employees` | `ADMIN` | — | Admins only |
| `/reports/qr-codes` | `ADMIN, SERVICE_DESK` | — | Admins and Service Desk |
| `/master-data` | `ADMIN` | — | Admins only |

The dual `/employees/my-team` route entries ensure that lead+admin users see **My Team** nested under the **Employees** group, while lead-only users see it as a standalone top-level entry. The `excludeRoles` guard on the top-level entry prevents duplication for admin+lead users.

---

## Coding Standards & Reuse Guidelines

### Webapp (React)

- **Reuse components first** — check `src/component/` before creating a new one; use existing MUI components as the base.
- **API endpoints** — always add new URLs to `AppConfig.serviceUrls` in `src/config/config.ts`; never hard-code URLs in components or thunks.
- **HTTP calls** — always use `APIService.getInstance()`; never import raw axios or fetch.
- **Redux thunks** — follow the existing `createAsyncThunk` pattern: check `isCancel(error)` first, dispatch `enqueueSnackbarMessage` on error, return `rejectWithValue`.
- **Async state** — use the existing `State` enum (`idle | loading | success | failed`) for every async operation in a slice.
- **Types** — add new interfaces/types in the relevant slice file alongside existing ones; use `field: T | null` (not `field?: T`) for nullable fields.
- **Path aliases** — always use `@slices/`, `@component/`, `@utils/`, `@view/`, etc.; never use relative `../../` imports.
- **Styling** — MUI `sx` prop + `useTheme()` for component styles; Tailwind utility classes for layout.
- **Forms** — reuse Formik + Yup; do not introduce other form libraries.

### Backend (Ballerina)

- **Config** — every new `configurable` value must be added to `Config.toml.local` (with an empty/default placeholder) in the same commit.
- **Module structure** — keep resource functions in `service.bal`; put business logic in the appropriate module.
- **Helpers** — reuse existing `authorization` and `database` module functions before writing new ones.
