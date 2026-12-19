# Module Overview

The rules for a new joiner's documents step, with no database, storage or configuration of its own,
so the candidate-facing and employee-facing endpoints share them and its tests need no `Config.toml`.

- **Statuses and messages:** `NOT_OPEN`, `NOT_STARTED`, `IN_PROGRESS`, `READY`, `VERIFIED`, the
  limits (`MAX_FILE_BYTES` 10 MB, `MAX_FILES` 30) and the refusal messages. `statusOf` gives the
  step's status: nothing opens until the onboarding email is `SENT`.
- **Personal details:** `PersonalDetails` and `EmergencyContact`. `savedDetailsProblem` checks the
  format as One WSO2's onboarding wizard does (lengths, NIC pattern, `yyyy-MM-dd` date of birth,
  title and gender lists, email and phone formats, at most 4 contacts) and allows empty required
  fields, so a partial save works. `missingForComplete` names the empty required fields by their
  wizard labels and asks for at least one file.
- **Files:** `fileTypeOf` returns a content type only when the bytes and the extension agree
  (PDF, JPG/JPEG, PNG, DOCX, XLSX; extension compared ignoring case), else `()`. `uploadedOn` turns
  the blob listing's RFC 1123 time into `YYYY-MM-DD HH:mm:ss` (UTC).
- **Other:** `emailMatches` compares the application's and the candidate's email ignoring case and
  spaces; an empty address never matches.
