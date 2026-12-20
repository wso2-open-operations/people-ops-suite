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

# Where the onboarding files are. Empty by default, so a deployment without these settings
# still starts; only the calls that need storage fail.
configurable readonly & OnboardingStorageConfig onboardingStorageConfig = {baseUrl: "", container: "", sasToken: ""};

# The Careers app's container, where candidates' onboarding documents are kept under
# onboarding/<candidateVacancyId>/. Its SAS token must allow read, write, list and delete. Empty by
# default, so a deployment without these settings still starts; only the document calls fail.
configurable readonly & OnboardingStorageConfig documentsStorageConfig = {baseUrl: "", container: "", sasToken: ""};

const STORAGE_API_VERSION = "2023-11-03";
const decimal STORAGE_TIMEOUT_SECONDS = 60;
const NOT_CONFIGURED = "Onboarding storage is not configured";
const DOCUMENTS_NOT_CONFIGURED = "Documents storage is not configured";
const DOCUMENT_NAME_MAX_LENGTH = 200;
const DEFAULT_CONTENT_TYPE = "application/octet-stream";

# The address the client is given while there are no storage settings. It is never called,
# because every call checks the settings first.
const CLOSED_STORAGE_URL = "http://storage.invalid";

// Never chunked: Azure's Put Blob needs a Content-Length, and the client otherwise chunks any body of 8 KB or more.
final http:Client storageClient = check new (
    onboardingStorageConfig.baseUrl == "" ? CLOSED_STORAGE_URL : onboardingStorageConfig.baseUrl,
    {httpVersion: http:HTTP_1_1, http1Settings: {chunking: http:CHUNKING_NEVER}, timeout: STORAGE_TIMEOUT_SECONDS}
);

// Never chunked: Azure's Put Blob needs a Content-Length, and the client otherwise chunks any body of 8 KB or more.
final http:Client documentsClient = check new (
    documentsStorageConfig.baseUrl == "" ? CLOSED_STORAGE_URL : documentsStorageConfig.baseUrl,
    {httpVersion: http:HTTP_1_1, http1Settings: {chunking: http:CHUNKING_NEVER}, timeout: STORAGE_TIMEOUT_SECONDS}
);

# List the files directly inside a folder, by name. Files in its subfolders are left out, and
# so is the empty placeholder some upload tools leave for the folder itself.
#
# + folder - Folder in the container, ending in "/", e.g. "LK/Permanent/"
# + return - The files, or an error
public isolated function listFiles(string folder) returns StoredFile[]|error {
    if !isConfigured() {
        return error(NOT_CONFIGURED);
    }
    check checkFolder(folder);
    StoredFile[] files = [];
    string? marker = ();
    while true {
        http:Response response = check get(check listPath(onboardingStorageConfig.container, folder, sasQuery(),
                marker));
        if response.statusCode != http:STATUS_OK {
            return storageError(response);
        }
        xml listing = check parseListing(check response.getTextPayload());
        files.push(...check filesIn(listing, folder));
        marker = nextMarkerOf(listing);
        if marker is () {
            break;
        }
    }
    return from StoredFile file in files
        order by file.name
        select file;
}

# Read a file's content.
#
# + path - Full name of the file in the container, e.g. "LK/Permanent/HR profiles template.docx"
# + return - The file's bytes, or an error, including when there is no such file
public isolated function readFile(string path) returns byte[]|error {
    if !isConfigured() {
        return error(NOT_CONFIGURED);
    }
    check checkFile(path);
    http:Response response = check get(check filePath(onboardingStorageConfig.container, path, sasQuery()));
    if response.statusCode == http:STATUS_NOT_FOUND {
        return error(string `No file "${path}" in onboarding storage`);
    }
    if response.statusCode != http:STATUS_OK {
        return storageError(response);
    }
    return response.getBinaryPayload();
}

# List a candidate's uploaded documents.
#
# + candidateVacancyId - The candidate's application
# + return - The documents, by name, or an error
public isolated function listDocuments(int candidateVacancyId) returns StoredFile[]|error {
    if !isDocumentsConfigured() {
        return error(DOCUMENTS_NOT_CONFIGURED);
    }
    string folder = documentFolder(candidateVacancyId);
    StoredFile[] files = [];
    string? marker = ();
    while true {
        http:Response response = check sendBlobRequest(documentsClient, documentsSas(),
                check listPath(documentsStorageConfig.container, folder, documentsSas(), marker), "GET");
        if response.statusCode != http:STATUS_OK {
            return storageError(response);
        }
        xml listing = check parseListing(check response.getTextPayload());
        files.push(...check filesIn(listing, folder));
        marker = nextMarkerOf(listing);
        if marker is () {
            break;
        }
    }
    return from StoredFile file in files
        order by file.name
        select file;
}

# Read one of a candidate's documents.
#
# + candidateVacancyId - The candidate's application
# + name - The document's name
# + return - The document's bytes, or an error, including when there is no such document
public isolated function readDocument(int candidateVacancyId, string name) returns byte[]|error {
    if !isDocumentsConfigured() {
        return error(DOCUMENTS_NOT_CONFIGURED);
    }
    check checkDocumentName(name);
    http:Response response = check sendBlobRequest(documentsClient, documentsSas(), check documentPath(documentsStorageConfig.container,
            candidateVacancyId, name, documentsSas()), "GET");
    if response.statusCode == http:STATUS_NOT_FOUND {
        return error(string `No document "${name}" for application ${candidateVacancyId}`);
    }
    if response.statusCode != http:STATUS_OK {
        return storageError(response);
    }
    return response.getBinaryPayload();
}

# Save a candidate's document, replacing one with the same name.
#
# + candidateVacancyId - The candidate's application
# + name - The document's name
# + content - The document's bytes
# + contentType - The document's content type
# + return - An error when it could not be saved
public isolated function writeDocument(int candidateVacancyId, string name, byte[] content, string contentType)
        returns error? {
    if !isDocumentsConfigured() {
        return error(DOCUMENTS_NOT_CONFIGURED);
    }
    check checkDocumentName(name);
    http:Response response = check sendBlobRequest(documentsClient, documentsSas(), check documentPath(documentsStorageConfig.container,
            candidateVacancyId, name, documentsSas()), "PUT", content, contentType);
    if response.statusCode != http:STATUS_CREATED {
        return storageError(response);
    }
}

# Delete a candidate's document. A document that is already gone counts as deleted.
#
# + candidateVacancyId - The candidate's application
# + name - The document's name
# + return - An error when it could not be deleted
public isolated function deleteDocument(int candidateVacancyId, string name) returns error? {
    if !isDocumentsConfigured() {
        return error(DOCUMENTS_NOT_CONFIGURED);
    }
    check checkDocumentName(name);
    http:Response response = check sendBlobRequest(documentsClient, documentsSas(), check documentPath(documentsStorageConfig.container,
            candidateVacancyId, name, documentsSas()), "DELETE");
    if response.statusCode != http:STATUS_ACCEPTED && response.statusCode != http:STATUS_NOT_FOUND {
        return storageError(response);
    }
}

isolated function isDocumentsConfigured() returns boolean =>
    documentsStorageConfig.baseUrl != "" && documentsStorageConfig.container != ""
        && documentsStorageConfig.sasToken != "";

isolated function documentsSas() returns string {
    string token = documentsStorageConfig.sasToken;
    return token.startsWith("?") ? token.substring(1) : token;
}

isolated function documentFolder(int candidateVacancyId) returns string =>
    string `onboarding/${candidateVacancyId}/`;

# Send a request to a storage container. A failure's message has the SAS token taken out,
# since the request path carries it.
#
# + storage - The client for the container's account
# + sas - The container's SAS token, without a leading "?"
# + path - Request path, with the SAS token as its query
# + method - GET, PUT or DELETE
# + content - Body for a PUT
# + contentType - Content type for a PUT
# + return - The response, or an error without the token
isolated function sendBlobRequest(http:Client storage, string sas, string path, "GET"|"PUT"|"DELETE" method,
        byte[] content = [], string contentType = DEFAULT_CONTENT_TYPE) returns http:Response|error {
    http:Request request = new;
    request.setHeader("x-ms-version", STORAGE_API_VERSION);
    if method == "PUT" {
        request.setHeader("x-ms-blob-type", "BlockBlob");
        request.setBinaryPayload(content, contentType == "" ? DEFAULT_CONTENT_TYPE : contentType);
    }
    http:Response|error response = storage->execute(method, path, request);
    if response is error {
        return error(withoutSas(string `Storage could not be reached: ${response.message()}`, sas));
    }
    return response;
}

# Why a document name is not allowed, or () when it is. A name stays inside its candidate's
# folder: no slash or backslash, no control characters, not "." or "..", and at most 200
# characters.
#
# + name - The name to check
# + return - The reason, or ()
public isolated function documentNameProblem(string name) returns string? {
    if name.trim() == "" {
        return "The file name is empty";
    }
    if name == "." || name == ".." {
        return "The file name is not allowed";
    }
    if name.length() > DOCUMENT_NAME_MAX_LENGTH {
        return string `The file name is longer than ${DOCUMENT_NAME_MAX_LENGTH} characters`;
    }
    if name.includes("/") || name.includes("\\") {
        return "The file name cannot contain a slash";
    }
    foreach int codePoint in name.toCodePointInts() {
        if codePoint < 32 || (codePoint >= 127 && codePoint < 160) {
            return "The file name cannot contain control characters";
        }
    }
    return ();
}

isolated function checkDocumentName(string name) returns error? {
    string? problem = documentNameProblem(name);
    if problem is string {
        return error(problem);
    }
}

# The request path of a candidate's document, with its name encoded.
#
# + container - Container name
# + candidateVacancyId - The candidate's application
# + name - The document's name
# + sas - SAS token, without a leading "?"
# + return - The request path, or an error
isolated function documentPath(string container, int candidateVacancyId, string name, string sas)
        returns string|error =>
    string `/${container}/${documentFolder(candidateVacancyId)}${check encode(name)}?${sas}`;

# The folder of an onboarding email template: "<country>/<type>/". Each part is trimmed, and any
# character other than a letter, digit, space or hyphen becomes "-", so the folder stays inside
# its own path and passes checkFolder. An empty part becomes "-".
#
# + countryCode - The template's country code
# + employmentType - The template's employment type
# + return - The folder, ending in "/"
public isolated function templateFolder(string countryCode, string employmentType) returns string =>
    string `${folderPart(countryCode)}/${folderPart(employmentType)}/`;

isolated function folderPart(string text) returns string {
    string part = re `[^A-Za-z0-9 \-]`.replaceAll(text.trim(), "-");
    return part == "" ? "-" : part;
}

# Save a file in a template's folder, replacing one with the same name.
#
# + folder - The template's folder, from templateFolder
# + name - The file's name
# + content - The file's bytes
# + contentType - The file's content type
# + return - An error when it could not be saved
public isolated function writeTemplateFile(string folder, string name, byte[] content, string contentType)
        returns error? {
    if !isConfigured() {
        return error(NOT_CONFIGURED);
    }
    http:Response response = check sendBlobRequest(storageClient, sasQuery(),
            check templateFilePath(onboardingStorageConfig.container, folder, name, sasQuery()), "PUT", content,
            contentType);
    if response.statusCode != http:STATUS_CREATED {
        return storageError(response);
    }
}

# Delete a file from a template's folder. A file that is already gone counts as deleted.
#
# + folder - The template's folder, from templateFolder
# + name - The file's name
# + return - An error when it could not be deleted
public isolated function deleteTemplateFile(string folder, string name) returns error? {
    if !isConfigured() {
        return error(NOT_CONFIGURED);
    }
    http:Response response = check sendBlobRequest(storageClient, sasQuery(),
            check templateFilePath(onboardingStorageConfig.container, folder, name, sasQuery()), "DELETE");
    if response.statusCode != http:STATUS_ACCEPTED && response.statusCode != http:STATUS_NOT_FOUND {
        return storageError(response);
    }
}

# The request path of a file in a template's folder, with its name encoded.
#
# + container - Container name
# + folder - The template's folder
# + name - The file's name
# + sas - SAS token, without a leading "?"
# + return - The request path, or an error
isolated function templateFilePath(string container, string folder, string name, string sas)
        returns string|error {
    check checkFolder(folder);
    check checkDocumentName(name);
    return filePath(container, folder + name, sas);
}

isolated function isConfigured() returns boolean =>
    onboardingStorageConfig.baseUrl != "" && onboardingStorageConfig.container != ""
        && onboardingStorageConfig.sasToken != "";

isolated function sasQuery() returns string {
    string token = onboardingStorageConfig.sasToken;
    return token.startsWith("?") ? token.substring(1) : token;
}

# Send a GET to the storage service. A failure's message has the SAS token taken out, since
# the request path carries it.
#
# + path - Request path, with the SAS token as its query
# + return - The response, or an error without the token
isolated function get(string path) returns http:Response|error {
    http:Response|error response = storageClient->get(path, {"x-ms-version": STORAGE_API_VERSION});
    if response is error {
        return error(withoutSas(string `Onboarding storage could not be reached: ${response.message()}`,
                sasQuery()));
    }
    return response;
}

# The storage service's refusal as an error: its status and Azure's error code, never the URL.
#
# + response - The storage service's response
# + return - The error
isolated function storageError(http:Response response) returns error {
    string|http:HeaderNotFoundError code = response.getHeader("x-ms-error-code");
    return error(string `Onboarding storage refused the request: ${response.statusCode} ${
        code is string ? code : "no error code"}`);
}

# A folder must be relative, end in "/", and have no empty, "." or ".." part, so a bad template
# row cannot reach files elsewhere in the container.
#
# + folder - Folder to check
# + return - An error when it is not a plain folder
isolated function checkFolder(string folder) returns error? {
    if !folder.endsWith("/") || folder.startsWith("/") || folder.includes("//") || folder.includes("\\") {
        return error(string `Not a storage folder: "${folder}"`);
    }
    foreach string part in re `/`.split(folder.substring(0, folder.length() - 1)) {
        if part == "" || part == "." || part == ".." {
            return error(string `Not a storage folder: "${folder}"`);
        }
    }
}

# A file must sit in a plain folder (see checkFolder) and have a name of its own.
#
# + path - Full name of the file
# + return - An error when it is not a plain file name
isolated function checkFile(string path) returns error? {
    int? lastSlash = path.lastIndexOf("/");
    if lastSlash is () || lastSlash == path.length() - 1 {
        return error(string `Not a storage file: "${path}"`);
    }
    string name = path.substring(lastSlash + 1);
    if name == "." || name == ".." || checkFolder(path.substring(0, lastSlash + 1)) is error {
        return error(string `Not a storage file: "${path}"`);
    }
}

# Percent-encode text for a URL, with a space as %20: in a path "+" is a literal plus.
#
# + text - Text to encode
# + return - The encoded text, or an error
isolated function encode(string text) returns string|error =>
    re `\+`.replaceAll(check url:encode(text, "UTF-8"), "%20");

# The List Blobs request for one folder: its files and subfolders, with "/" as the delimiter.
#
# + container - Container name
# + folder - Folder to list, ending in "/"
# + sas - SAS token, without a leading "?"
# + marker - Where Azure's previous page of the listing stopped, if it did
# + return - The request path, or an error
isolated function listPath(string container, string folder, string sas, string? marker = ())
        returns string|error {
    string path = string `/${container}?restype=container&comp=list&delimiter=%2F&prefix=${check encode(folder)}`;
    if marker is string {
        path += string `&marker=${check encode(marker)}`;
    }
    return string `${path}&${sas}`;
}

# The request path of a file, with each part of its name encoded.
#
# + container - Container name
# + path - Full name of the file
# + sas - SAS token, without a leading "?"
# + return - The request path, or an error
isolated function filePath(string container, string path, string sas) returns string|error {
    string[] parts = [];
    foreach string part in re `/`.split(path) {
        parts.push(check encode(part));
    }
    return string `/${container}/${string:'join("/", ...parts)}?${sas}`;
}

# Parse a List Blobs reply. Azure starts it with a byte order mark and an XML declaration, both
# of which Ballerina's XML parser refuses, so they are dropped first.
#
# + body - The reply's text
# + return - The listing, or an error
isolated function parseListing(string body) returns xml|error {
    string text = body.startsWith("\u{FEFF}") ? body.substring(1) : body;
    if text.startsWith("<?xml") {
        int? end = text.indexOf("?>");
        text = end is int ? text.substring(end + 2) : text;
    }
    return xml:fromString(text.trim());
}

# The files a listing names directly inside the folder, by name.
#
# + listing - A parsed List Blobs reply
# + folder - The folder that was listed
# + return - The files, or an error when a size is not a number
isolated function filesIn(xml listing, string folder) returns StoredFile[]|error {
    StoredFile[] files = [];
    foreach xml blob in listing/<Blobs>/<Blob> {
        string path = childText(blob, "Name");
        string name = path.startsWith(folder) ? path.substring(folder.length()) : "";
        if name == "" || name.includes("/") {
            continue;
        }
        xml properties = blob/<Properties>;
        string contentType = childText(properties, "Content-Type");
        files.push({
            path,
            name,
            size: check int:fromString(childText(properties, "Content-Length")),
            contentType: contentType == "" ? DEFAULT_CONTENT_TYPE : contentType,
            lastModified: childText(properties, "Last-Modified")
        });
    }
    return from StoredFile file in files
        order by file.name
        select file;
}

# Where Azure stopped a listing that has more pages, or () when it is complete.
#
# + listing - A parsed List Blobs reply
# + return - The marker to continue from, or ()
isolated function nextMarkerOf(xml listing) returns string? {
    string marker = (listing/<NextMarker>).data();
    return marker == "" ? () : marker;
}

# The text of an element's first child with the given name, or "" when it has none. Azure's
# property names have hyphens, which an XML step expression cannot name.
#
# + parent - Element to look in
# + name - Child element name
# + return - The child's text
isolated function childText(xml parent, string name) returns string {
    foreach xml child in parent/* {
        if child is xml:Element && child.getName() == name {
            return child.data();
        }
    }
    return "";
}

# The text with every copy of the SAS token replaced by "<sas>".
#
# + message - Text that may carry the token
# + sas - SAS token
# + return - The text without the token
isolated function withoutSas(string message, string sas) returns string {
    if sas == "" {
        return message;
    }
    string result = message;
    int? at = result.indexOf(sas);
    while at is int {
        result = result.substring(0, at) + "<sas>" + result.substring(at + sas.length());
        at = result.indexOf(sas, at + "<sas>".length());
    }
    return result;
}
