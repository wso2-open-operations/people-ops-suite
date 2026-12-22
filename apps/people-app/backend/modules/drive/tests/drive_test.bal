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
import ballerina/test;
import ballerina/url;

@test:Config {}
isolated function testFolderLinkRoundTrip() returns error? {
    test:assertEquals(folderLink("1AbC_d-9"), "https://drive.google.com/drive/folders/1AbC_d-9");
    test:assertEquals(check folderId(folderLink("1AbC_d-9")), "1AbC_d-9");
}

@test:Config {}
isolated function testFolderIdRefusesAnythingElse() {
    foreach string link in ["", "LK/Permanent/", "https://drive.google.com/drive/folders/",
            "https://example.com/drive/folders/abc", "https://drive.google.com/drive/folders/abc/x",
            "https://drive.google.com/drive/folders/abc?usp=sharing", "https://drive.google.com/drive/folders/a'b"] {
        test:assertTrue(folderId(link) is error, link);
    }
}

@test:Config {}
isolated function testListPathAsksForTheFolderAlone() returns error? {
    string first = check listPath("abc", ());
    test:assertTrue(first.startsWith("/drive/v3/files?"), first);
    test:assertTrue(first.includes("q=" + check url:encode("'abc' in parents and trashed = false", "UTF-8")), first);
    test:assertTrue(first.includes("supportsAllDrives=true") && first.includes("includeItemsFromAllDrives=true"), first);
    test:assertTrue(first.includes("pageSize=1000") && !first.includes("&pageToken="), first);
    string next = check listPath("abc", "t/1");
    test:assertTrue(next.endsWith("&pageToken=" + check url:encode("t/1", "UTF-8")), next);
}

@test:Config {}
isolated function testListPathRefusesABadFolderId() {
    test:assertTrue(listPath("abc' or name contains '", ()) is error);
}

@test:Config {}
isolated function testListingKeepsFilesAndExportsGoogleFormats() returns error? {
    json page = {
        files: [
            {id: "1", name: "b.pdf", mimeType: "application/pdf", size: "10", modifiedTime: "2026-12-20T10:00:00.000Z"},
            {id: "2", name: "Joining guide", mimeType: "application/vnd.google-apps.document", modifiedTime: "2026-12-20T09:00:00.000Z"},
            {id: "3", name: "Rates.PDF", mimeType: "application/vnd.google-apps.spreadsheet", modifiedTime: "2026-12-20T09:00:00.000Z"},
            {id: "4", name: "Sub", mimeType: "application/vnd.google-apps.folder", modifiedTime: "2026-12-20T09:00:00.000Z"},
            {id: "5", name: "Link", mimeType: "application/vnd.google-apps.shortcut", modifiedTime: "2026-12-20T09:00:00.000Z"},
            {id: "6", name: "Survey", mimeType: "application/vnd.google-apps.form", modifiedTime: "2026-12-20T09:00:00.000Z"},
            {id: "7", name: "raw", mimeType: "", size: "3", modifiedTime: "2026-12-20T09:00:00.000Z"}
        ]
    };
    DriveFile[] expected = [
        {id: "1", name: "b.pdf", size: 10, contentType: "application/pdf", modifiedTime: "2026-12-20T10:00:00.000Z", exported: false},
        {id: "2", name: "Joining guide.pdf", size: 0, contentType: "application/pdf", modifiedTime: "2026-12-20T09:00:00.000Z", exported: true},
        {id: "3", name: "Rates.PDF", size: 0, contentType: "application/pdf", modifiedTime: "2026-12-20T09:00:00.000Z", exported: true},
        {id: "7", name: "raw", size: 3, contentType: "application/octet-stream", modifiedTime: "2026-12-20T09:00:00.000Z", exported: false}
    ];
    test:assertEquals(check filesOf(page), expected);
    test:assertEquals(nextPageTokenOf({nextPageToken: "t"}), "t");
    test:assertEquals(nextPageTokenOf(page), ());
}

@test:Config {}
isolated function testSortedFilesGoByNameThenNewest() {
    DriveFile old = listed("1", "a.pdf", "2026-12-01T00:00:00.000Z");
    DriveFile newer = listed("2", "a.pdf", "2026-12-20T00:00:00.000Z");
    DriveFile b = listed("3", "b.pdf", "2026-12-01T00:00:00.000Z");
    test:assertEquals(sortedFiles([b, old, newer]).map(f => f.id), ["2", "1", "3"]);
}

@test:Config {}
isolated function testFilesNamedFindsEveryMatchNewestFirst() {
    // A Google Doc shown as Guide.pdf, and a real Guide.pdf uploaded later
    DriveFile old = {id: "1", name: "Guide.pdf", size: 0, contentType: "application/pdf", modifiedTime: "2026-12-01T00:00:00.000Z", exported: true};
    DriveFile newer = listed("2", "Guide.pdf", "2026-12-20T00:00:00.000Z");
    DriveFile other = listed("3", "Other.pdf", "2026-12-01T00:00:00.000Z");
    test:assertEquals(filesNamed([old, other, newer], "Guide.pdf").map(f => f.id), ["2", "1"]);
    test:assertEquals(filesNamed([other], "Guide.pdf"), []);
}

@test:Config {}
isolated function testTrashReplacedCarriesOnPastAFileThatWontGo() {
    // An upload replaced a Google Doc shown as Guide.pdf and an older Guide.pdf; neither will go to trash
    DriveFile doc = {id: "doc", name: "Guide.pdf", size: 0, contentType: "application/pdf", modifiedTime: "2026-12-02T00:00:00.000Z", exported: true};
    DriveFile older = listed("older", "Guide.pdf", "2026-12-01T00:00:00.000Z");
    DriveFile other = listed("other", "Other.pdf", "2026-12-01T00:00:00.000Z");
    DriveFile[] before = [older, other, doc];
    isolated function (string id) returns error? refuse = isolated function(string id) returns error? => error(id);
    // Each one it tried comes back, so both were tried; the new file and other names were left alone
    test:assertEquals(trashReplaced(before, "Guide.pdf", "new", refuse).map(e => e.message()), ["doc", "older"]);
    isolated function (string id) returns error? accept = isolated function(string id) returns error? => ();
    test:assertEquals(trashReplaced(before, "Guide.pdf", "new", accept).length(), 0);
}

@test:Config {}
isolated function testUploadMetadataPutsTheFileInItsFolder() {
    test:assertEquals(uploadMetadata("abc", "a.pdf", "application/pdf"),
            {name: "a.pdf", parents: ["abc"], mimeType: "application/pdf"});
}

@test:Config {}
isolated function testUploadSessionMustStayOnGoogle() returns error? {
    test:assertEquals(check uploadSessionPath("https://www.googleapis.com/upload/drive/v3/files?uploadType=resumable&upload_id=x"),
            "/upload/drive/v3/files?uploadType=resumable&upload_id=x");
    test:assertTrue(uploadSessionPath("https://example.com/upload/drive/v3/files?upload_id=x") is error);
    test:assertTrue(uploadSessionPath("https://www.googleapis.com.example.com/upload/x") is error);
    test:assertTrue(uploadSessionPath("http://www.googleapis.com/upload/drive/v3/files?upload_id=x") is error);
}

@test:Config {}
isolated function testDriveErrorsKeepGooglesMessage() {
    test:assertEquals(driveError(403, {'error: {code: 403, message: "Insufficient permissions"}}).message(),
            "Google Drive refused the request (403): Insufficient permissions");
    test:assertEquals(driveError(502, "oops").message(), "Google Drive refused the request (502)");
}

@test:Config {}
isolated function testUnconfiguredDriveSaysSo() {
    DriveFile file = {id: "1", name: "a.pdf", size: 1, contentType: "application/pdf", modifiedTime: "", exported: false};
    DriveFile[]|error listed = listFiles(folderLink("abc"));
    byte[]|error read = readFile(file);
    string|error folder = createFolder("abc", "x");
    string|error uploaded = uploadFile(folderLink("abc"), "a.pdf", [1], "application/pdf");
    error? trashed = trash("abc");
    error?[] results = [
        listed is error ? listed : (),
        read is error ? read : (),
        folder is error ? folder : (),
        uploaded is error ? uploaded : (),
        trashed
    ];
    foreach error? result in results {
        test:assertTrue(result is error);
        if result is error {
            test:assertEquals(result.message(), "Google Drive is not configured");
        }
    }
}

isolated function listed(string id, string name, string modifiedTime) returns DriveFile =>
    {id, name, size: 5, contentType: "application/pdf", modifiedTime, exported: false};
