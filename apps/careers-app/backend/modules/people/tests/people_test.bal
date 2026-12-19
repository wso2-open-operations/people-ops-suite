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
isolated function testMaxUploadBytes() {
    test:assertEquals(MAX_UPLOAD_BYTES, 10551296);
}
