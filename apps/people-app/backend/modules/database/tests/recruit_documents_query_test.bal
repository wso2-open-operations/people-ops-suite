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

// flatSql is shared by the tests of this module (see recruit_onboarding_email_query_test.bal).

@test:Config {}
isolated function testDocumentsLockDoesNotWait() {
    test:assertTrue(flatSql(lockRecruitDocumentsQuery(7)).endsWith("WHERE candidate_vacancy_id = ? FOR UPDATE NOWAIT"));
}

@test:Config {}
isolated function testSavingDetailsPutsItBackInProgress() {
    string sql = flatSql(savePersonalDetailsQuery(7, {}, "jane@example.com"));
    test:assertTrue(sql.includes("documents_status = 'IN_PROGRESS'"), sql);
}

@test:Config {}
isolated function testVerifyingRecordsWhoAndWhen() {
    string sql = flatSql(markDocumentsVerifiedQuery(7, "recruiter@example.com"));
    test:assertTrue(sql.includes("documents_verified_by = ?") && sql.includes("documents_verified_on = CURRENT_TIMESTAMP(6)"), sql);
}

@test:Config {}
isolated function testUndoClearsTheVerification() {
    string sql = flatSql(undoDocumentsVerificationQuery(7, "recruiter@example.com"));
    test:assertTrue(sql.includes("documents_verified_by = NULL") && sql.includes("documents_status = 'IN_PROGRESS'"), sql);
}

@test:Config {}
isolated function testDocumentsStatusesAreReadForAPage() {
    test:assertEquals(getDocumentsStatusesQuery([1, 2]).insertions, [1, 2]);
}

@test:Config {}
isolated function testAnEmptyPageOfDocumentsStatusesAsksTheDatabaseNothing() returns error? {
    test:assertEquals(check getDocumentsStatuses([]), {});
}
