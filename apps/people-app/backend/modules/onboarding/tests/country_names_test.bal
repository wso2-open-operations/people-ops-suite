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

import people.database;

import ballerina/test;

final database:HiringCountry[] & readonly COUNTRIES = [
    {code: "LK", name: " Sri Lanka "},
    {code: "US", name: "United States"},
    {code: "UAE", name: ""}
];

@test:Config {}
isolated function testCountryNamesAreKeyedByCodeAndTrimmed() {
    map<string> names = countryNames(COUNTRIES);
    test:assertEquals(names["LK"], "Sri Lanka");
    test:assertEquals(names["US"], "United States");
}

@test:Config {}
isolated function testACountryWithABlankNameHasNoName() {
    test:assertFalse(countryNames(COUNTRIES).hasKey("UAE"));
}

@test:Config {}
isolated function testAJoinersOfferCountryIsNamed() {
    test:assertEquals(offerCountryName(joiner(offerCountry = "LK"), countryNames(COUNTRIES)), "Sri Lanka");
}

@test:Config {}
isolated function testTheOfferCountryIsMatchedWhateverItsCaseAndSpaces() {
    test:assertEquals(offerCountryName(joiner(offerCountry = " lk "), countryNames(COUNTRIES)), "Sri Lanka");
}

@test:Config {}
isolated function testAnOfferCountryWithNoActiveHiringLocationHasNoName() {
    test:assertEquals(offerCountryName(joiner(offerCountry = "AR"), countryNames(COUNTRIES)), ());
}

@test:Config {}
isolated function testAJoinerWithNoOfferCountryHasNoName() {
    test:assertEquals(offerCountryName(joiner(offerCountry = ()), countryNames(COUNTRIES)), ());
}
