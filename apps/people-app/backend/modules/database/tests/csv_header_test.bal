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

// HR renamed "Business Unit" to "Product Group". Spreadsheets look the export column up by
// its header, so the header text is part of what HR relies on.
@test:Config {}
isolated function exportNamesTheProductGroupColumn() {
    test:assertEquals(leadershipAwareHeader("businessUnit"), "Product Group");
    foreach string header in COLUMN_HEADER_MAP {
        test:assertFalse(header.includes("Business Unit"), string `export header still says Business Unit: ${header}`);
    }
}
