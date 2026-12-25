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
import ballerina/io;
import ballerina/test;

isolated function complete() returns PersonalDetails => {
    title: "Ms",
    firstName: "Jane",
    lastName: "Perera",
    fullName: "Jane Perera",
    nicOrPassport: "N1234567",
    dob: "1995-04-30",
    gender: "Female",
    nationality: "Sri Lankan"
};

@test:Config {}
isolated function testNothingOpensBeforeTheEmailIsSent() {
    test:assertEquals(statusOf((), ()), NOT_OPEN);
    test:assertEquals(statusOf("DRAFT", ()), NOT_OPEN);
    test:assertEquals(statusOf("SENT", ()), NOT_STARTED);
    test:assertEquals(statusOf("SENT", "READY"), READY);
    test:assertEquals(statusOf("SENT", "IN_PROGRESS"), IN_PROGRESS);
    test:assertEquals(statusOf("SENT", "VERIFIED"), VERIFIED);
}

@test:Config {}
isolated function testEmailsMatchIgnoringCaseAndSpaces() {
    test:assertTrue(emailMatches(" Jane@Example.com", "jane@example.com "));
    test:assertFalse(emailMatches("", ""));
    test:assertFalse(emailMatches("jane@example.com", "john@example.com"));
}

@test:Config {}
isolated function testHtmlNamedPdfIsRefused() {
    test:assertEquals(fileTypeOf("<html>".toBytes(), "nic.pdf"), ());
    test:assertEquals(fileTypeOf("%PDF-1.7".toBytes(), "nic.pdf"), "application/pdf");
    test:assertEquals(fileTypeOf([0x50, 0x4B, 0x03, 0x04], "form.docx"),
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document");
    test:assertEquals(fileTypeOf([0x50, 0x4B, 0x03, 0x04], "sheet.xlsx"),
        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet");
    test:assertEquals(fileTypeOf([0x50, 0x4B, 0x03, 0x04], "archive.zip"), ());
    test:assertEquals(fileTypeOf([0xFF, 0xD8, 0xFF, 0xE0], "photo.JPEG"), "image/jpeg");
    test:assertEquals(fileTypeOf([0xFF, 0xD8, 0xFF, 0xE0], "photo.jpg"), "image/jpeg");
    test:assertEquals(fileTypeOf([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A], "scan.png"), "image/png");
}

@test:Config {}
isolated function testTheExtensionMustMatchTheBytes() {
    test:assertEquals(fileTypeOf("%PDF-1.7".toBytes(), "nic.png"), ());
    test:assertEquals(fileTypeOf("%PDF-1.7".toBytes(), "NIC.PDF"), "application/pdf");
    test:assertEquals(fileTypeOf("%PDF-1.7".toBytes(), "nic"), ());
    test:assertEquals(fileTypeOf([0x50, 0x4B, 0x03, 0x04], "form.pdf"), ());
    test:assertEquals(fileTypeOf([], "empty.pdf"), ());
}

@test:Config {}
isolated function testCompleteNeedsTheRequiredFieldsAndAFile() {
    test:assertEquals(missingForComplete((), 1), "Fill in your personal details before marking it complete");
    test:assertEquals(missingForComplete(complete(), 0), "Upload at least one file before marking it complete");
    PersonalDetails noNationality = complete();
    noNationality.nationality = "";
    test:assertEquals(missingForComplete(noNationality, 1), "Fill in Nationality before marking it complete");
    PersonalDetails noTitleOrDob = complete();
    noTitleOrDob.title = "";
    noTitleOrDob.dob = " ";
    test:assertEquals(missingForComplete(noTitleOrDob, 1), "Fill in Title, Date of birth before marking it complete");
    test:assertEquals(missingForComplete(complete(), 1), ());
}

@test:Config {}
isolated function testSavedDetailsAreCheckedLikeTheWizard() {
    test:assertEquals(savedDetailsProblem({}), ());
    test:assertEquals(savedDetailsProblem(complete()), ());
    test:assertTrue(savedDetailsProblem({gender: "Other"}) is string);
    test:assertTrue(savedDetailsProblem({title: "Sir"}) is string);
    test:assertTrue(savedDetailsProblem({nicOrPassport: "12"}) is string);
    test:assertTrue(savedDetailsProblem({dob: "30/04/1995"}) is string);
    test:assertTrue(savedDetailsProblem({dob: "1995-02-30"}) is string);
    test:assertTrue(savedDetailsProblem({personalPhone: "abc"}) is string);
    test:assertTrue(savedDetailsProblem({postalCode: "123456789012345678901"}) is string);
}

@test:Config {}
isolated function testPersonalDetailsRefusesEmergencyContacts() {
    json details = {title: "Mr", emergencyContacts: []};
    PersonalDetails|error parsed = details.cloneWithType();
    test:assertTrue(parsed is error);
}

@test:Config {}
isolated function testUploadTimeIsInUtc() {
    test:assertEquals(uploadedOn("2026-12-20T10:00:00.000Z"), "2026-12-20 10:00:00");
    test:assertEquals(uploadedOn("2026-12-20T10:00:00+05:30"), "2026-12-20 04:30:00");
    test:assertTrue(uploadedOn("yesterday") is error);
}

@test:Config {}
isolated function testDocumentNamesStayInTheirFolder() {
    foreach string bad in ["", ".", "..", "a/b.pdf", "a\\b.pdf", "line\nbreak.pdf", longName(201)] {
        test:assertTrue(documentNameProblem(bad) is string, bad);
    }
    test:assertEquals(documentNameProblem("Jane Doe \u{2013} NIC.pdf"), ());
    test:assertEquals(documentNameProblem(longName(200)), ());
}

isolated function longName(int length) returns string {
    string name = "";
    foreach int _ in 0 ..< length {
        name += "a";
    }
    return name;
}

isolated function chunksOf(byte[][] chunks) returns stream<byte[], io:Error?> => chunks.toStream();

@test:Config {}
isolated function testBodyUnderTheLimitIsReadWhole() returns error? {
    test:assertEquals(check readUpTo(chunksOf([[1, 2], [3], [4, 5]]), 10), <byte[]>[1, 2, 3, 4, 5]);
    test:assertEquals(check readUpTo(chunksOf([]), 10), <byte[]>[]);
}

@test:Config {}
isolated function testBodyExactlyAtTheLimitIsRead() returns error? {
    test:assertEquals(check readUpTo(chunksOf([[1, 2], [3], [4, 5]]), 5), <byte[]>[1, 2, 3, 4, 5]);
}

@test:Config {}
isolated function testBodyOverTheLimitIsRefusedOnceItPasses() {
    test:assertTrue(readUpTo(chunksOf([[1, 2], [3], [4, 5, 6]]), 5) is BodyTooLargeError);
    test:assertTrue(readUpTo(chunksOf([[1, 2, 3, 4, 5, 6]]), 5) is BodyTooLargeError);
}

@test:Config {}
isolated function testFileIsDecodedFromBase64() returns error? {
    byte[] bytes = [0, 1, 127, 128, 200, 255];
    test:assertEquals(check decodeFile(bytes.toBase64()), bytes);
}

@test:Config {}
isolated function testTextThatIsNotBase64IsNotAFile() {
    byte[]|FileTooLargeError|error result = decodeFile("not base64 !!");
    test:assertTrue(result is error);
    test:assertFalse(result is FileTooLargeError);
}

@test:Config {}
isolated function testBase64LongerThanTheLimitIsTooLarge() {
    // Refused on length alone, so the text need not be valid base64.
    string text = "".padEnd(MAX_FILE_BASE64_LENGTH + 1, "A");
    test:assertTrue(decodeFile(text) is FileTooLargeError);
}

@test:Config {}
isolated function testFileOverTheLimitIsTooLargeAndAtTheLimitIsKept() returns error? {
    byte[] atLimit = bytesOfLength(MAX_FILE_BYTES);
    test:assertEquals((check decodeFile(atLimit.toBase64())).length(), MAX_FILE_BYTES);
    byte[] over = bytesOfLength(MAX_FILE_BYTES + 1);
    test:assertTrue(over.toBase64().length() <= MAX_FILE_BASE64_LENGTH);
    test:assertTrue(decodeFile(over.toBase64()) is FileTooLargeError);
}

isolated function bytesOfLength(int length) returns byte[] {
    byte[] bytes = [];
    bytes.setLength(length);
    return bytes;
}
