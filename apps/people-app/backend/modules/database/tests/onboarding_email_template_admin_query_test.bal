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

const string TEMPLATE_VERSION = "2026-12-20 10:00:00.123456";

isolated function templateFlat(sql:ParameterizedQuery query) returns string => re `\s+`.replaceAll(sqlText(query), " ");

@test:Config {}
isolated function testTemplateVersionKeepsMicroseconds() {
    string text = templateFlat(getOnboardingEmailTemplateByIdQuery(7));
    test:assertTrue(text.includes("'%Y-%m-%d %H:%i:%s.%f') AS version"), text);
    test:assertTrue(text.includes("'%Y-%m-%d %H:%i:%s') AS updatedOn"), text);
}

@test:Config {}
isolated function testTemplateUpdateAlwaysMovesTheVersion() returns error? {
    // A save with no changes must still change the row, or it would count as a conflict.
    sql:ParameterizedQuery query = updateOnboardingEmailTemplateQuery(7, TEMPLATE_VERSION,
            {subject: "Hi", template: "<p>Hi</p>", cc: (), recruiter: ()}, "admin@example.com");
    string text = templateFlat(query);
    test:assertTrue(text.includes("updated_on = CURRENT_TIMESTAMP(6)"), text);
    test:assertTrue(text.includes("WHERE id = ?"), text);
    test:assertTrue(text.includes("AND updated_on = ?"), text);
    test:assertEquals(check boundValue(query, "updated_on"), TEMPLATE_VERSION);
    test:assertEquals(check boundValue(query, "WHERE id"), 7);
}

@test:Config {}
isolated function testTemplateDeleteChecksTheVersion() returns error? {
    sql:ParameterizedQuery query = deleteOnboardingEmailTemplateQuery(7, TEMPLATE_VERSION);
    string text = templateFlat(query);
    test:assertTrue(text.startsWith("DELETE FROM onboarding_email_templates"), text);
    test:assertTrue(text.includes("WHERE id = ?"), text);
    test:assertEquals(check boundValue(query, "WHERE id"), 7);
    test:assertEquals(check boundValue(query, "updated_on"), TEMPLATE_VERSION);
}

@test:Config {}
isolated function testTemplatesAreListedByCountryThenType() {
    string text = templateFlat(getOnboardingEmailTemplatesQuery());
    test:assertTrue(text.includes("ORDER BY country_code, employment_type"), text);
    test:assertFalse(text.includes("template,"), text);
    test:assertFalse(text.includes(" template "), text);
}

@test:Config {}
isolated function testHiringCountriesAreActiveAndSet() {
    string text = templateFlat(getHiringCountriesQuery());
    test:assertTrue(text.includes("is_active = 1"), text);
    test:assertTrue(text.includes("country_code <> ''"), text);
}

@test:Config {}
isolated function testHiringCountriesComeOncePerCodeWithTheLocationName() {
    // India is a hiring location under two companies: one row, one name.
    string text = templateFlat(getHiringCountriesQuery());
    test:assertTrue(text.includes("country_code AS code"), text);
    test:assertTrue(text.includes("MIN(TRIM(allowed_location)) AS name"), text);
    test:assertTrue(text.includes("GROUP BY country_code"), text);
}

@test:Config {}
isolated function testHiringCountriesAreSortedByName() {
    string text = templateFlat(getHiringCountriesQuery());
    test:assertTrue(text.includes("ORDER BY name, code"), text);
}

@test:Config {}
isolated function testTemplateAddSetsBothAudits() {
    sql:ParameterizedQuery query = addOnboardingEmailTemplateQuery("LK", "Internship", "LK/Internship/",
            {subject: "Hi", template: "<p>Hi</p>", cc: (), recruiter: ()}, "admin@example.com");
    test:assertTrue(templateFlat(query).includes("created_by, updated_by"), templateFlat(query));
    int audits = (from sql:Value value in query.insertions
        where value == "admin@example.com"
        select value).length();
    test:assertEquals(audits, 2);
}

@test:Config {}
isolated function testTemplatesInAFolderAreCounted() {
    sql:ParameterizedQuery query = countOnboardingEmailTemplatesInFolderQuery("LK/Internship/");
    test:assertTrue(templateFlat(query).includes("COUNT(*)"), templateFlat(query));
    test:assertEquals(query.insertions, ["LK/Internship/"]);
}
