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
import ballerina/http;
import ballerina/url;

# The account the files are read and written as. Empty by default, so a deployment without these
# settings still starts; only the Drive calls fail.
configurable readonly & DriveConfig driveConfig = {clientId: "", clientSecret: "", refreshToken: ""};

const DRIVE_URL = "https://www.googleapis.com";
const TOKEN_URL = "https://oauth2.googleapis.com/token";
# The address the client is given while there are no settings. It is never called, because every
# call checks the settings first.
const CLOSED_DRIVE_URL = "http://drive.invalid";
const FOLDER_LINK_PREFIX = "https://drive.google.com/drive/folders/";
const UPLOAD_SESSION_PREFIX = "https://www.googleapis.com/upload/";
const NOT_CONFIGURED = "Google Drive is not configured";
const FOLDER_TYPE = "application/vnd.google-apps.folder";
const GOOGLE_TYPE_PREFIX = "application/vnd.google-apps.";
const PDF = "application/pdf";
const DEFAULT_CONTENT_TYPE = "application/octet-stream";
const LIST_FIELDS = "nextPageToken,files(id,name,mimeType,size,modifiedTime)";
const decimal DRIVE_TIMEOUT_SECONDS = 60;

# The Google formats that are read by exporting them as a PDF. Every other Google format, such as
# folders, shortcuts and forms, is left out of a listing.
final readonly & string[] EXPORTED_TYPES = [
    "application/vnd.google-apps.document",
    "application/vnd.google-apps.spreadsheet",
    "application/vnd.google-apps.presentation",
    "application/vnd.google-apps.drawing"
];

# Statuses worth another try: Drive is up but could not answer this time.
final readonly & int[] RETRY_STATUS_CODES = [
    http:STATUS_TOO_MANY_REQUESTS,
    http:STATUS_INTERNAL_SERVER_ERROR,
    http:STATUS_BAD_GATEWAY,
    http:STATUS_SERVICE_UNAVAILABLE,
    http:STATUS_GATEWAY_TIMEOUT
];

final http:Client driveClient = check new (isConfigured() ? DRIVE_URL : CLOSED_DRIVE_URL, clientConfig());

# The link to a Drive folder.
#
# + folderId - The folder's ID
# + return - `https://drive.google.com/drive/folders/<id>`
public isolated function folderLink(string folderId) returns string => FOLDER_LINK_PREFIX + folderId;

# The ID in a folder link. Only a link `folderLink` makes is accepted: no other host, no further
# path, no query, and an ID of letters, digits, `_` and `-`.
#
# + link - The folder's link
# + return - The folder's ID, or an error for anything else
public isolated function folderId(string link) returns string|error {
    if !link.startsWith(FOLDER_LINK_PREFIX) {
        return error("Not a Google Drive folder link");
    }
    string id = link.substring(FOLDER_LINK_PREFIX.length());
    check checkId(id);
    return id;
}

# Make a folder.
#
# + parentId - Where it goes: a folder's ID, or a Shared Drive's ID for its top level
# + name - The folder's name
# + return - The new folder's link, or an error
public isolated function createFolder(string parentId, string name) returns string|error {
    check checkConfigured();
    check checkId(parentId);
    http:Request request = new;
    request.setJsonPayload({name, mimeType: FOLDER_TYPE, parents: [parentId]});
    http:Response response = check send("POST", "/drive/v3/files?supportsAllDrives=true&fields=id", request);
    if response.statusCode != http:STATUS_OK {
        return responseError(response);
    }
    return folderLink(check idOf(check response.getJsonPayload()));
}

# List the files directly inside a folder: not those in its subfolders, not those in trash, and no
# folders, shortcuts or Google formats other than Docs, Sheets, Slides and Drawings.
#
# + folderLink - The folder's link
# + return - The files by name, the newest first among those with the same name, or an error
public isolated function listFiles(string folderLink) returns DriveFile[]|error {
    check checkConfigured();
    string id = check folderId(folderLink);
    DriveFile[] files = [];
    string? pageToken = ();
    while true {
        http:Response response = check send("GET", check listPath(id, pageToken));
        if response.statusCode != http:STATUS_OK {
            return responseError(response);
        }
        json page = check response.getJsonPayload();
        files.push(...check filesOf(page));
        pageToken = nextPageTokenOf(page);
        if pageToken is () {
            break;
        }
    }
    return sortedFiles(files);
}

# Read a file's content. A Google format is exported as a PDF.
#
# + file - The file, as listed
# + return - Its bytes, or an error
public isolated function readFile(DriveFile file) returns byte[]|error {
    check checkConfigured();
    check checkId(file.id);
    string path = file.exported
        ? string `/drive/v3/files/${file.id}/export?mimeType=${check url:encode(PDF, "UTF-8")}`
        : string `/drive/v3/files/${file.id}?alt=media&supportsAllDrives=true`;
    http:Response response = check send("GET", path);
    if response.statusCode != http:STATUS_OK {
        return responseError(response);
    }
    return response.getBinaryPayload();
}

# Upload a file into a folder, with Drive's resumable upload: the first request carries the name
# and the folder, so the file never lands anywhere else first, and the second carries the bytes.
# A file with the same name is not replaced; Drive keeps both.
#
# + folderLink - The folder's link
# + name - The file's name
# + content - The file's bytes
# + contentType - The file's content type
# + return - The new file's ID, or an error
public isolated function uploadFile(string folderLink, string name, byte[] content, string contentType)
        returns string|error {
    check checkConfigured();
    string parent = check folderId(folderLink);
    string 'type = contentType == "" ? DEFAULT_CONTENT_TYPE : contentType;
    http:Request opening = new;
    opening.setJsonPayload(uploadMetadata(parent, name, 'type));
    opening.setHeader("X-Upload-Content-Type", 'type);
    opening.setHeader("X-Upload-Content-Length", content.length().toString());
    http:Response started = check send("POST", "/upload/drive/v3/files?uploadType=resumable&supportsAllDrives=true",
            opening);
    if started.statusCode != http:STATUS_OK {
        return responseError(started);
    }
    string session = check uploadSessionPath(check started.getHeader("Location"));
    http:Request body = new;
    body.setBinaryPayload(content, 'type);
    http:Response uploaded = check send("PUT", session, body);
    if uploaded.statusCode != http:STATUS_OK && uploaded.statusCode != http:STATUS_CREATED {
        return responseError(uploaded);
    }
    return idOf(check uploaded.getJsonPayload());
}

# Move a file or a folder to Drive's trash, where a manager of its Shared Drive can restore it for
# 30 days. One that is already gone counts as trashed.
#
# + id - The file's or folder's ID
# + return - An error when it could not be trashed
public isolated function trash(string id) returns error? {
    check checkConfigured();
    check checkId(id);
    http:Request request = new;
    request.setJsonPayload({trashed: true});
    http:Response response = check send("PATCH", string `/drive/v3/files/${id}?supportsAllDrives=true&fields=id`,
            request);
    if response.statusCode != http:STATUS_OK && response.statusCode != http:STATUS_NOT_FOUND {
        return responseError(response);
    }
}

# Every file with this name. Drive allows two files with the same name in a folder.
#
# + files - The files, as listed
# + name - The name, as shown
# + return - The files with that name, the newest first
public isolated function filesNamed(DriveFile[] files, string name) returns DriveFile[] =>
    from DriveFile file in files
    where file.name == name
    order by file.modifiedTime descending
    select file;

# Move to trash every file with this name except the one that replaced them. It carries on past one
# that won't go, and gives back why, rather than failing: the new file is already in.
#
# + files - The folder's files from before the new one went in
# + name - The name, as shown
# + keepId - The file that replaced them
# + trashFile - Moves one file to trash; Drive's trash unless given
# + return - Why each file that stayed couldn't be trashed, or none
public isolated function trashReplaced(DriveFile[] files, string name, string keepId,
        isolated function (string id) returns error? trashFile = trash) returns error[] {
    error[] failures = [];
    foreach DriveFile file in filesNamed(files, name) {
        if file.id != keepId {
            error? trashed = trashFile(file.id);
            if trashed is error {
                failures.push(trashed);
            }
        }
    }
    return failures;
}

isolated function isConfigured() returns boolean =>
    driveConfig.clientId != "" && driveConfig.clientSecret != "" && driveConfig.refreshToken != "";

isolated function checkConfigured() returns error? {
    if !isConfigured() {
        return error(NOT_CONFIGURED);
    }
}

# The client settings: signed in with the refresh token when configured, retrying Drive's
# passing failures, and never chunking a body, so every upload has a Content-Length.
#
# + return - The settings
isolated function clientConfig() returns http:ClientConfiguration {
    http:ClientConfiguration config = {
        httpVersion: http:HTTP_1_1,
        http1Settings: {chunking: http:CHUNKING_NEVER},
        timeout: DRIVE_TIMEOUT_SECONDS,
        retryConfig: {
            count: 3,
            interval: 2.0,
            backOffFactor: 2.0,
            maxWaitInterval: 15.0,
            statusCodes: RETRY_STATUS_CODES
        }
    };
    if isConfigured() {
        http:OAuth2RefreshTokenGrantConfig auth = {
            refreshUrl: TOKEN_URL,
            refreshToken: driveConfig.refreshToken,
            clientId: driveConfig.clientId,
            clientSecret: driveConfig.clientSecret
        };
        config.auth = auth;
    }
    return config;
}

# A Drive ID is letters, digits, `_` and `-`, so it can't change the path or query it goes into.
#
# + id - The ID to check
# + return - An error when it isn't one
isolated function checkId(string id) returns error? {
    if !re `[A-Za-z0-9_-]+`.isFullMatch(id) {
        return error("Not a Google Drive ID");
    }
}

# The request path that lists one page of a folder.
#
# + folderId - The folder's ID
# + pageToken - Where the page starts, or () for the first
# + return - The path, or an error for a bad ID
isolated function listPath(string folderId, string? pageToken) returns string|error {
    check checkId(folderId);
    string query = check url:encode(string `'${folderId}' in parents and trashed = false`, "UTF-8");
    string path = string `/drive/v3/files?q=${query}&fields=${check url:encode(LIST_FIELDS, "UTF-8")}` +
        "&pageSize=1000&supportsAllDrives=true&includeItemsFromAllDrives=true";
    if pageToken is string {
        path += string `&pageToken=${check url:encode(pageToken, "UTF-8")}`;
    }
    return path;
}

# The files on one page of a listing, as shown.
#
# + page - The listing page
# + return - The files, in Drive's order, or an error when the page can't be read
isolated function filesOf(json page) returns DriveFile[]|error {
    FileList list = check page.cloneWithType();
    DriveFile[] files = [];
    foreach ListedFile item in list.files ?: [] {
        string mimeType = item.mimeType ?: "";
        string modifiedTime = item.modifiedTime ?: "";
        if EXPORTED_TYPES.indexOf(mimeType) !is () {
            files.push({id: item.id, name: pdfName(item.name), size: 0, contentType: PDF, modifiedTime, exported: true});
        } else if !mimeType.startsWith(GOOGLE_TYPE_PREFIX) {
            files.push({
                id: item.id,
                name: item.name,
                size: check int:fromString(item.size ?: "0"),
                contentType: mimeType == "" ? DEFAULT_CONTENT_TYPE : mimeType,
                modifiedTime,
                exported: false
            });
        }
    }
    return files;
}

isolated function pdfName(string name) returns string => name.toLowerAscii().endsWith(".pdf") ? name : name + ".pdf";

# Where the next page of a listing starts.
#
# + page - The listing page
# + return - The token, or () on the last page
isolated function nextPageTokenOf(json page) returns string? {
    json|error token = page.nextPageToken;
    return token is string && token != "" ? token : ();
}

# Files by name, the newest first among those with the same name.
#
# + files - The files
# + return - The files, sorted
isolated function sortedFiles(DriveFile[] files) returns DriveFile[] =>
    from DriveFile file in files
    order by file.name ascending, file.modifiedTime descending
    select file;

# What an upload starts with: the file's name, its folder and its type.
#
# + folderId - The folder's ID
# + name - The file's name
# + contentType - The file's content type
# + return - The upload's metadata
isolated function uploadMetadata(string folderId, string name, string contentType) returns json =>
    {name, parents: [folderId], mimeType: contentType};

# The path of a resumable upload's session, from the address Drive gave for it. Only an address on
# Drive's own upload path is accepted, so the file's bytes never go to another host.
#
# + location - The session's address, from the Location header
# + return - Its path and query, or an error
isolated function uploadSessionPath(string location) returns string|error {
    if !location.startsWith(UPLOAD_SESSION_PREFIX) {
        return error("Google Drive gave an upload address on another host");
    }
    return location.substring(DRIVE_URL.length());
}

# The ID in Drive's answer.
#
# + body - The answer
# + return - The ID, or an error when it has none
isolated function idOf(json body) returns string|error {
    json id = check body.id;
    if id is string {
        return id;
    }
    return error("Google Drive's answer has no file ID");
}

# Send a request to Drive.
#
# + method - The HTTP method
# + path - The path and query
# + request - The request
# + return - The response, or an error when Drive could not be reached
isolated function send(string method, string path, http:Request request = new) returns http:Response|error {
    http:Response|error response = driveClient->execute(method, path, request);
    if response is error {
        return error(string `Google Drive could not be reached: ${response.message()}`);
    }
    return response;
}

# The error for a response Drive refused.
#
# + response - The response
# + return - The error, with Drive's own message when it gave one
isolated function responseError(http:Response response) returns error {
    json|error body = response.getJsonPayload();
    return driveError(response.statusCode, body is json ? body : "");
}

# The error for a status Drive refused a request with.
#
# + status - The status code
# + body - Drive's answer: `{"error": {"message": …}}`, or text
# + return - The error
isolated function driveError(int status, json|string body) returns error {
    if body is map<json> {
        json detail = body["error"];
        if detail is map<json> {
            json message = detail["message"];
            if message is string {
                return error(string `Google Drive refused the request (${status}): ${message}`);
            }
        }
    }
    return error(string `Google Drive refused the request (${status})`);
}
