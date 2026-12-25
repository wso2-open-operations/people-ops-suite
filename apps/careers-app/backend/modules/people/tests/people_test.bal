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
import ballerina/test;

@test:Config {}
isolated function testFilePathsEncodeTheName() {
    test:assertEquals(filePath("7", "Jane Doe #2.pdf"), "/careers/new-joiners/7/documents/files/Jane%20Doe%20%232.pdf");
}

@test:Config {}
isolated function testFilePathsEncodeSpecialCharacters() {
    test:assertEquals(filePath("7", "50% + a/b.pdf"), "/careers/new-joiners/7/documents/files/50%25%20%2B%20a%2Fb.pdf");
    test:assertEquals(filePath("7", "Jané – NIC.pdf"),
        "/careers/new-joiners/7/documents/files/Jan%C3%A9%20%E2%80%93%20NIC.pdf");
}

@test:Config {}
isolated function testDocumentsPath() {
    test:assertEquals(documentsPath("7"), "/careers/new-joiners/7/documents");
    test:assertEquals(documentsPath("7", "/complete"), "/careers/new-joiners/7/documents/complete");
}

@test:Config {}
isolated function testOnboardingEmailPath() {
    test:assertEquals(onboardingEmailPath("7"), "/careers/new-joiners/7/onboarding-email");
}

@test:Config {}
isolated function testMaxUploadBytes() {
    // The base64 of a 10 MB file (13981016) plus 64 KB.
    test:assertEquals(MAX_UPLOAD_BYTES, 14046552);
}

// A stand-in for the People App: it hands out a token and records the upload it is sent.
type Received record {|
    json body;
    string? email;
    string? contentType;
    string? replace;
|};

isolated Received? received = ();

service / on new http:Listener(9099) {
    resource function post oauth2/token() returns json => {access_token: "test-token", expires_in: 3600};

    resource function post careers/new\-joiners/[string id]/documents/files(http:Request req, string? replace)
            returns http:Ok|error {
        json body = check req.getJsonPayload();
        string|http:HeaderNotFoundError email = req.getHeader("x-candidate-email");
        lock {
            received = {
                body: body.cloneReadOnly(),
                email: email is string ? email : (),
                contentType: req.getContentType(),
                replace
            };
        }
        return {body: {status: "IN_PROGRESS", files: []}};
    }

    resource function get careers/new\-joiners/[string id]/onboarding\-email(@http:Header {name: "x-candidate-email"} string email)
            returns json => {subject: "Welcome", body: "<p>Hi</p>", attachments: [], askedFor: id, askedBy: email};
}

@test:Config {}
function testUploadReachesThePeopleAppAsJson() returns error? {
    byte[] bytes = [0, 1, 127, 128, 200, 255];
    FileUpload upload = {name: "Résumé.pdf", content: bytes.toBase64()};

    http:Response resp = check uploadFile("5", "x@example.com", upload, true, "req-1");

    test:assertEquals(resp.statusCode, 200);
    Received? got;
    lock {
        got = received.cloneReadOnly();
    }
    if got is () {
        test:assertFail("The People App received nothing");
    }
    test:assertEquals(got.body, {name: "Résumé.pdf", content: bytes.toBase64()});
    test:assertEquals(got.email, "x@example.com");
    test:assertEquals(got.replace, "true");
    test:assertEquals(got.contentType, "application/json");
}

@test:Config {}
function testTheOnboardingEmailIsAskedForWithTheCandidatesEmail() returns error? {
    http:Response resp = check getOnboardingEmail("5", "x@example.com", "req-2");

    test:assertEquals(resp.statusCode, 200);
    json body = check resp.getJsonPayload();
    test:assertEquals(body, {subject: "Welcome", body: "<p>Hi</p>", attachments: [], askedFor: "5", askedBy: "x@example.com"});
}
