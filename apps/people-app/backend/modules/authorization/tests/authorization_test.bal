// Copyright (c) 2025 WSO2 LLC. (https://www.wso2.com).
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
isolated function testOnlyCareersPathsAreCareersPaths() {
    test:assertTrue(isCareersPath(["careers", "new-joiners", "7", "documents"]));
    test:assertFalse(isCareersPath(["new-joiners"]));
    test:assertFalse(isCareersPath([]));
}

@test:Config {}
isolated function testAnUnsetClientIdLetsNoOneIn() {
    test:assertFalse(isCareersClient("abc", ""));
    test:assertFalse(isCareersClient("", ""));
    test:assertTrue(isCareersClient("abc", "abc"));
    test:assertFalse(isCareersClient("abd", "abc"));
}

@test:Config {}
isolated function testATokenWithAnEmailNamesAUser() {
    ClientCredentialJwtPayload withEmail = {client_id: "careers-client", "email": "jane@example.com"};
    ClientCredentialJwtPayload withoutEmail = {client_id: "careers-client"};
    test:assertTrue(namesAUser(withEmail));
    test:assertFalse(namesAUser(withoutEmail));
}
