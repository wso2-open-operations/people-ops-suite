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
import ballerina/sql;
import ballerina/test;

// flatSql is shared by the tests of this module (see recruit_onboarding_email_query_test.bal).

const FOLDER = "https://drive.google.com/drive/folders/1AbC";

@test:Config {}
isolated function testANewTemplateHasNoFolderYet() {
    string text = flatSql(addOnboardingEmailTemplateQuery("LK", "Permanent",
            {subject: "s", template: "t", cc: (), recruiter: ()}, "hr@example.com"));
    test:assertFalse(text.includes("document_link"), text);
}

@test:Config {}
isolated function testSettingATemplateFolderKeepsItsVersion() {
    sql:ParameterizedQuery query = setOnboardingEmailTemplateFolderQuery(7, FOLDER);
    string text = flatSql(query);
    // Assigning updated_on to itself stops MySQL moving it, so the template's version stays
    test:assertTrue(text.includes("updated_on = updated_on"), text);
    test:assertTrue(text.endsWith("WHERE id = ? AND document_link IS NULL"), text);
    test:assertEquals(query.insertions, [FOLDER, 7]);
}

@test:Config {}
isolated function testRecruitDocumentsReadTheirFolder() {
    string text = flatSql(getRecruitDocumentsQuery(42));
    test:assertTrue(text.includes("documents_folder AS documentsFolder"), text);
}

@test:Config {}
isolated function testADocumentsFolderOnlyFillsAnEmptyOne() {
    sql:ParameterizedQuery query = setRecruitDocumentsFolderQuery(42, FOLDER);
    string text = flatSql(query);
    test:assertTrue(text.endsWith("WHERE candidate_vacancy_id = ? AND documents_folder IS NULL"), text);
    test:assertEquals(query.insertions, [FOLDER, 42]);
}
