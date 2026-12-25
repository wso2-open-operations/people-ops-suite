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

# The SQL that reads a TIMESTAMP column as UTC, to the second. A TIMESTAMP's Unix time is the
# value MySQL stores, so adding it to the epoch gives UTC whatever time zone the database runs in.
#
# + column - Column name
# + return - The SQL expression
isolated function utcSeconds(string column) returns string =>
    string `DATE_FORMAT(DATE_ADD('1970-01-01', INTERVAL FLOOR(UNIX_TIMESTAMP(${column})) SECOND), '%Y-%m-%d %H:%i:%s')`;

@test:Config {}
isolated function testTheTemplateListReadsWhenEachChangedInUtc() {
    string text = flatSql(getOnboardingEmailTemplatesQuery());
    test:assertTrue(text.includes(utcSeconds("updated_on") + " AS updatedOn"), text);
}

@test:Config {}
isolated function testATemplateReadsWhenItChangedInUtc() {
    string text = flatSql(getOnboardingEmailTemplateByIdQuery(7));
    test:assertTrue(text.includes(utcSeconds("updated_on") + " AS updatedOn"), text);
    // The version goes back to the database to be compared with the row, so it stays in the
    // database's own time.
    test:assertTrue(text.includes("DATE_FORMAT(updated_on, '%Y-%m-%d %H:%i:%s.%f') AS version"), text);
}

@test:Config {}
isolated function testWhenAnOnboardingEmailWasSentIsReadInUtc() {
    string text = flatSql(getRecruitOnboardingEmailQuery(42));
    test:assertTrue(text.includes(utcSeconds("onboarding_email_sent_on") + " AS sentOn"), text);
}

@test:Config {}
isolated function testWhenDocumentsWereVerifiedIsReadInUtc() {
    string text = flatSql(getRecruitDocumentsQuery(42));
    test:assertTrue(text.includes(utcSeconds("documents_verified_on") + " AS verifiedOn"), text);
}
