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
import people.ats;
import people.drive;

import ballerina/test;
import ballerina/time;

isolated function content(string subject = "Welcome", string body = "<p>Hi</p>", string[] cc = [],
        string? recruiter = ()) returns OnboardingEmailTemplateContent => {subject, body, cc, recruiter};

isolated function repeat(string s, int n) returns string {
    string result = "";
    foreach int i in 0 ..< n {
        result += s;
    }
    return result;
}

isolated function expectError(OnboardingEmailTemplateContent c, string message) {
    OnboardingEmailTemplateContent|error result = checkTemplate(c);
    test:assertTrue(result is error, "expected an error");
    if result is error {
        test:assertEquals(result.message(), message);
    }
}

isolated function stored(string name, int size) returns drive:DriveFile =>
    {id: name, name, size, contentType: "", modifiedTime: "2026-12-20T08:31:15.000Z", exported: false};

@test:Config {}
isolated function testTemplateRefusesUnknownPlaceholders() {
    expectError(content(body = "<p><!-- [MANAGER] --></p>"), "The email has [MANAGER], which the People App can't fill in.");
}

@test:Config {}
isolated function testTemplateAcceptsTheFourPlaceholdersAnywhere() returns error? {
    OnboardingEmailTemplateContent c = content(subject = "Welcome <!-- [FIRST_NAME] --> <!-- [YEAR] -->",
            body = "<p><!-- [FIRST_NAME] --> <!-- [LAST_NAME] --> <!-- [YEAR] --></p><a href=\"<!-- [DOCUMENTS_LINK] -->\">Go</a>");
    OnboardingEmailTemplateContent checked = check checkTemplate(c);
    test:assertEquals(checked.subject, c.subject);
    test:assertEquals(checked.body, c.body);
}

@test:Config {}
isolated function testTemplateSubjectIsLimitedTo255Characters() returns error? {
    _ = check checkTemplate(content(subject = repeat("a", 255)));
    expectError(content(subject = repeat("a", 256)), "Keep the subject to 255 characters.");
}

@test:Config {}
isolated function testTemplateBodyIsLimitedTo1MBInBytes() returns error? {
    _ = check checkTemplate(content(body = repeat("a", 1048576)));
    expectError(content(body = repeat("é", 524289)), "The email can be up to 1 MB.");
}

@test:Config {}
isolated function testCcDropsDuplicatesInAnyCase() returns error? {
    OnboardingEmailTemplateContent checked =
        check checkTemplate(content(cc = ["a@example.com", "A@Example.com ", "b@example.com"]));
    test:assertEquals(checked.cc, ["a@example.com", "b@example.com"]);
}

@test:Config {}
isolated function testRecruiterBlankMeansNone() returns error? {
    OnboardingEmailTemplateContent checked = check checkTemplate(content(recruiter = "  "));
    test:assertEquals(checked.recruiter, ());
    checked = check checkTemplate(content(recruiter = " recruiter@example.com "));
    test:assertEquals(checked.recruiter, "recruiter@example.com");
}

@test:Config {}
isolated function testRecruiterMustBeAnEmail() {
    expectError(content(recruiter = "jane"), "\"jane\" isn't an email address.");
}

@test:Config {}
isolated function testDraftMessagesAreKept() {
    expectError(content(subject = " "), "The subject can't be empty.");
    expectError(content(body = " "), "The email can't be empty.");
}

@test:Config {}
isolated function testTemplateFieldsJoinCc() {
    test:assertEquals(templateFields(content(cc = ["a@example.com", "b@example.com"], recruiter = "r@example.com")),
            {subject: "Welcome", template: "<p>Hi</p>", cc: "a@example.com, b@example.com", recruiter: "r@example.com"});
    test:assertEquals(templateFields(content()).cc, ());
}

@test:Config {}
isolated function testPreviewFillsSampleValues() returns error? {
    TemplatePreview preview = check previewTemplate({subject: "Hi <!-- [FIRST_NAME] -->",
            body: "<a href=\"<!-- [DOCUMENTS_LINK] -->\">Go</a> <!-- [LAST_NAME] -->"}, 2026, "");
    test:assertEquals(preview.subject, "Hi Jane");
    test:assertTrue(preview.body.includes("https://careers.example.com/applications/0#documents"));
    test:assertTrue(preview.body.includes("Doe"));
}

@test:Config {}
isolated function testPreviewUsesTheConfiguredCareersUrl() returns error? {
    TemplatePreview preview = check previewTemplate({subject: "Hi",
            body: "<a href=\"<!-- [DOCUMENTS_LINK] -->\">Go</a>"}, 2026, "https://careers.test/");
    test:assertTrue(preview.body.includes("https://careers.test/applications/0#documents"));
}

isolated function waiting(int id, string? country, string employmentType) returns ats:NewJoiner => {
    offerId: id,
    candidateVacancyId: id,
    firstName: "Jane",
    lastName: "Doe",
    personalEmail: "jane@example.com",
    position: "Engineer",
    offerType: "General",
    employmentType,
    offerCountry: country,
    offerLocation: (),
    startDate: (),
    acceptedOn: "2026-12-10"
};

@test:Config {}
isolated function testMissingTemplatesCountWaitingJoiners() {
    ats:NewJoiner[] joiners = [
        waiting(1, "BR", "Internship"),
        waiting(2, "BR", "Internship"),
        waiting(3, "BR", "Internship"),
        waiting(4, "LK", "Permanent"),
        waiting(5, "PL", "Permanent"),
        waiting(6, (), "Permanent"),
        waiting(7, "LK", "")
    ];
    map<string> statuses = {"1": "DRAFT", "3": "SENT"};
    [MissingTemplate[], int] result = missingTemplates(joiners, statuses, ["LK|Permanent"], ["BR", "LK"]);
    test:assertEquals(result, [[
        {countryCode: "BR", employmentType: "Internship", waiting: 2, hasLocation: true},
        {countryCode: "PL", employmentType: "Permanent", waiting: 1, hasLocation: false}
    ], 2]);
}

@test:Config {}
isolated function testTemplateFilesFallBackToNoDateWhenTheDateIsUnreadable() {
    drive:DriveFile odd = {id: "a", name: "a.pdf", size: 10, contentType: "", modifiedTime: "yesterday", exported: false};
    test:assertEquals(templateFiles([odd]), [{name: "a.pdf", size: 10, uploadedOn: ""}]);
}

@test:Config {}
isolated function testMissingTemplatesIgnoreSpacesAroundCountryAndType() {
    ats:NewJoiner[] joiners = [
        waiting(1, " LK ", " Permanent "),
        waiting(2, " BR", "Internship "),
        waiting(3, "BR ", " Internship")
    ];
    [MissingTemplate[], int] result = missingTemplates(joiners, {}, ["LK|Permanent"], ["BR", "LK"]);
    test:assertEquals(result, [[
        {countryCode: "BR", employmentType: "Internship", waiting: 2, hasLocation: true}
    ], 0]);
}

@test:Config {}
isolated function testMissingWindowStartsThirtyDaysBack() returns error? {
    test:assertEquals(missingWindowStart(check time:utcFromString("2026-12-20T03:00:00Z")), "2026-11-20");
}

@test:Config {}
isolated function testUploadRefusesAnExistingNameUnlessReplacing() {
    drive:DriveFile[] existing = [stored("a.pdf", 10)];
    test:assertEquals(uploadProblem(existing, "a.pdf", 10, false),
            {kind: "EXISTS", message: "\"a.pdf\" is already attached. Replace it?"});
    test:assertEquals(uploadProblem(existing, "a.pdf", 10, true), ());
    test:assertEquals(uploadProblem(existing, "A.pdf", 10, false), ());
}

@test:Config {}
isolated function testUploadKeepsTheTemplateUnder20MB() {
    int mb = 1048576;
    drive:DriveFile[] existing = [stored("a", 15 * mb), stored("b", 4 * mb)];
    test:assertEquals(uploadProblem(existing, "c", 2 * mb, false),
            {kind: "TOO_LARGE", message: "A template's files can add up to 20 MB."});
    test:assertEquals(uploadProblem(existing, "b", 5 * mb, true), ());
}

@test:Config {}
isolated function testViewsShapeTheRows() {
    test:assertEquals(templateFiles([stored("a.pdf", 10)]), [{name: "a.pdf", size: 10, uploadedOn: "2026-12-20 08:31:15"}]);
    OnboardingEmailTemplateListItem item = templateListItem({id: 3, countryCode: "LK", employmentType: "Permanent",
            subject: "S", documentLink: "LK/Permanent/", cc: "a@example.com; b@example.com", recruiter: (),
            updatedBy: "x@example.com", updatedOn: "2026-12-01 10:00:00"}, 2);
    test:assertEquals(item.cc, ["a@example.com", "b@example.com"]);
    test:assertEquals(item.fileCount, 2);
}

@test:Config {}
isolated function testTemplateFolderNameIsCountryAndType() {
    test:assertEquals(templateFolderName(" LK ", "Permanent "), "LK - Permanent");
}

@test:Config {}
isolated function testReplacingCountsEverySameNamedFileAsReplaced() {
    // Drive allows two files with the same name; replacing one replaces both
    drive:DriveFile[] existing = [stored("a.pdf", 15000000), stored("a.pdf", 15000000), stored("b.pdf", 4000000)];
    test:assertEquals(uploadProblem(existing, "a.pdf", 10000000, true), ());
    test:assertEquals(uploadProblem(existing, "a.pdf", 10000000, false)?.kind, "EXISTS");
}
