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

isolated function chunksOf(byte[][] chunks) returns stream<byte[], io:Error?> => chunks.toStream();

@test:Config {}
isolated function aBodyUnderTheLimitIsReadWhole() returns error? {
    test:assertEquals(check readUpTo(chunksOf([[1, 2], [3], [4, 5]]), 10), <byte[]>[1, 2, 3, 4, 5]);
    test:assertEquals(check readUpTo(chunksOf([]), 10), <byte[]>[]);
}

@test:Config {}
isolated function aBodyExactlyAtTheLimitIsRead() returns error? {
    test:assertEquals(check readUpTo(chunksOf([[1, 2], [3], [4, 5]]), 5), <byte[]>[1, 2, 3, 4, 5]);
}

@test:Config {}
isolated function aBodyOverTheLimitIsRefusedOnceItPasses() {
    test:assertTrue(readUpTo(chunksOf([[1, 2], [3], [4, 5, 6]]), 5) is BodyTooLargeError);
    test:assertTrue(readUpTo(chunksOf([[1, 2, 3, 4, 5, 6]]), 5) is BodyTooLargeError);
}
