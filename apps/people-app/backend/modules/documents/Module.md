# Module Overview

The rules for a new joiner's documents step, with no database, file store or configuration of its own,
so the candidate-facing and employee-facing endpoints share them and its tests need no `Config.toml`.

- **Statuses and messages:** `NOT_OPEN`, `NOT_STARTED`, `IN_PROGRESS`, `READY`, `VERIFIED`, the
  limits (`MAX_FILE_BYTES` 10 MB, `MAX_FILES` 30) and the refusal messages. `statusOf` gives the
  step's status: nothing opens until the onboarding email is `SENT`.
- **Personal details:** `PersonalDetails`. `savedDetailsProblem` checks the
  format as One WSO2's onboarding wizard does (lengths, NIC pattern, `yyyy-MM-dd` date of birth,
  title and gender lists, phone formats) and allows empty required
  fields, so a partial save works. `missingForComplete` names the empty required fields by their
  wizard labels and asks for at least one file.
- **Files:** `fileTypeOf` returns a content type only when the bytes and the extension agree
  (PDF, JPG/JPEG, PNG, DOCX, XLSX; extension compared ignoring case), else `()`. `uploadedOn` turns
  Google Drive's RFC 3339 `modifiedTime` into `YYYY-MM-DD HH:mm:ss` (UTC). `documentNameProblem`
  keeps a file name inside its folder: no `/`, `\` or control characters, not `.` or `..`, and at
  most 200 characters.
- **Other:** `emailMatches` compares the application's and the candidate's email ignoring case and
  spaces; an empty address never matches.
