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

# A request body that is over the limit it was read against, told apart from a stream that failed.
public type BodyTooLargeError distinct error;

# Read a request body, stopping as soon as it passes the limit, so an oversized body is never held whole. A declared
# length can be missing, and the listener's `maxEntityBodySize` does not apply to HTTP/2.
#
# + chunks - The body as it arrives
# + maxBytes - Largest body allowed, in bytes
# + return - The body; `BodyTooLargeError` once it passes `maxBytes`; any other error if it could not be read
public isolated function readUpTo(stream<byte[], io:Error?> chunks, int maxBytes) returns byte[]|error {
    byte[] body = [];
    while true {
        record {|byte[] value;|}|io:Error? next = chunks.next();
        if next !is record {|byte[] value;|} {
            return next ?: body;
        }
        if body.length() + next.value.length() > maxBytes {
            return error BodyTooLargeError(string `The body is over ${maxBytes} bytes.`);
        }
        body.push(...next.value);
    }
}
