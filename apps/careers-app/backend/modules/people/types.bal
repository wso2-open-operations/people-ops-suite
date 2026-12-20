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

# The People App's address and the client credentials this service uses to call it.
public type PeopleAppConfig record {|
    string baseUrl;
    string tokenUrl;
    string clientId;
    string clientSecret;
|};

# A file to upload: its name and its bytes.
#
# + name - The file's name
# + content - The file's bytes in standard base64
public type FileUpload record {|
    string name;
    string content;
|};

type TokenResponse record {
    string access_token;
    int expires_in;
};
