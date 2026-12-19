# Module Overview

Reads the onboarding email's attachments from a private Azure Blob container
(`onboardingStorageConfig`), over REST with a container SAS token that can only read and list.
`listFiles` lists the files directly inside a template's folder (`document_link`, e.g.
`LK/Permanent/`) and `readFile` reads one. Folders and file names are checked, so a bad template
row cannot reach other files, and the SAS token never appears in an error.

It also keeps candidates' onboarding documents in the Careers app's container
(`documentsStorageConfig`, a read, write, list and delete SAS), under `onboarding/<candidateVacancyId>/`:
`listDocuments`, `readDocument`, `writeDocument` and `deleteDocument` (a missing document counts as
deleted). `documentNameProblem` says why a name is refused: it must stay in its folder, so no `/`, `\`
or control characters, not `.` or `..`, at most 200 characters. With no settings these calls fail
with "Documents storage is not configured".
