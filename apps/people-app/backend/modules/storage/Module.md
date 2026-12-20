# Module Overview

Reads the onboarding email's attachments from a private Azure Blob container
(`onboardingStorageConfig`), over REST with a container SAS token that allows read, add, create, write,
delete and list.
`listFiles` lists the files directly inside a template's folder (`document_link`, e.g.
`LK/Permanent/`) and `readFile` reads one. Folders and file names are checked, so a bad template
row cannot reach other files, and the SAS token never appears in an error. `writeTemplateFile` and
`deleteTemplateFile` add and remove files in a template's folder (a missing file counts as deleted);
`templateFolder` makes that folder, `<country>/<type>/`, replacing any character other than a letter,
digit, space or hyphen with `-`.

It also keeps candidates' onboarding documents in the Careers app's container
(`documentsStorageConfig`, a read, write, list and delete SAS), under `onboarding/<candidateVacancyId>/`:
`listDocuments`, `readDocument`, `writeDocument` and `deleteDocument` (a missing document counts as
deleted). `documentNameProblem` says why a name is refused: it must stay in its folder, so no `/`, `\`
or control characters, not `.` or `..`, at most 200 characters. With no settings these calls fail
with "Documents storage is not configured".
