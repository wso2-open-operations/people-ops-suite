## Overview

A plain Google Drive client. It makes folders, lists what is directly inside a folder, reads files,
uploads files and moves files or folders to trash. It works by folder link and file ID, and knows
nothing about what the files are for: the People App's onboarding code decides which drive and folder
to use and keeps the links.

## Settings

| Setting | Holds |
|:--|:--|
| `[people.drive.driveConfig]` | `clientId`, `clientSecret` and `refreshToken` of the Google account the files are read and written as |

The refresh token needs the full Drive scope (`https://www.googleapis.com/auth/drive`), so the app can read
files people add in Drive themselves. Left empty, the People App still starts and every call here fails
with "Google Drive is not configured".

## Behaviour

- **Folders are links.** `folderLink(id)` gives `https://drive.google.com/drive/folders/<id>`, and
  `folderId(link)` accepts only such a link. Every ID is letters, digits, `_` and `-` before it goes into a
  request.
- **Shared Drives.** Every call sends `supportsAllDrives=true`, and listings also
  `includeItemsFromAllDrives=true`.
- **Listings** hold the files directly inside the folder, not in trash, sorted by name and then newest
  first. Folders, shortcuts and Google formats other than Docs, Sheets, Slides and Drawings are left out.
  Those four are shown with `.pdf` added to the name (unless it already ends in `.pdf`), with size 0, and
  `readFile` exports them as PDF.
- **Same names.** Drive allows two files with the same name. `filesNamed` gives every match, the newest
  first; `uploadFile` never replaces one. After an upload, `trashReplaced` moves the older files of that
  name to trash. It carries on past one that won't go and returns why, rather than failing, because the
  new file is already in.
- **Uploads** use Drive's resumable upload. The first request carries the name and the folder, so the file
  never lands anywhere else first; the second carries the bytes. The upload address Drive returns must be
  on `https://www.googleapis.com/upload/`.
- **Trash, not delete.** `trash` moves a file or folder to Drive's trash, where a manager of its Shared
  Drive can restore it for 30 days. One that is already gone counts as trashed. The account only needs
  the Content manager role.
- **Errors** carry Drive's own message and status, never a token.

## Why not `ballerinax/googleapis.drive`

That library's byte upload first creates an unnamed file in the signed-in account's own My Drive and then
moves it into the folder, so a failed second step leaves a stray copy outside the Shared Drive. Its folder
search matches any name that contains the text, across every drive. The REST API needs only a few calls,
and calling it directly keeps the Shared Drive flags, uploads and errors in our hands.
