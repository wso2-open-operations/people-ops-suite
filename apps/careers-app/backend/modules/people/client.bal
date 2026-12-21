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

import wso2/careers_app.types;

import ballerina/http;
import ballerina/url;

configurable PeopleAppConfig peopleAppConfig = ?;

// Identifies this service in the People App's logs.
const USER_AGENT = "careers-app-backend/0.1.0";

// The longest a read, or a token request, waits for the People App to reply.
const decimal UPSTREAM_TIMEOUT_SECONDS = 15;

// The longest an upload waits: a file of up to 10 MB passes through this service on its way.
const decimal UPLOAD_TIMEOUT_SECONDS = 120;

// The most bytes of one upload request: the base64 of a 10 MB file (13981016) plus 64 KB for the name and the JSON.
public const int MAX_UPLOAD_BYTES = 14046552;

const string CANDIDATE_EMAIL_HEADER = "x-candidate-email";

final http:Client peopleHttpClient = check new (peopleAppConfig.baseUrl, {
    timeout: UPSTREAM_TIMEOUT_SECONDS
});

final http:Client peopleUploadHttpClient = check new (peopleAppConfig.baseUrl, {
    timeout: UPLOAD_TIMEOUT_SECONDS
});

final http:Client tokenHttpClient = check new (peopleAppConfig.tokenUrl, {
    auth: {
        username: peopleAppConfig.clientId,
        password: peopleAppConfig.clientSecret
    },
    timeout: UPSTREAM_TIMEOUT_SECONDS
});

final types:TokenCache tokenCache = new;

# The path of a new joiner's documents, with the suffix added.
public isolated function documentsPath(string applicationId, string suffix = "") returns string =>
    string `/careers/new-joiners/${applicationId}/documents${suffix}`;

# The People App path of the onboarding email the candidate was sent.
public isolated function onboardingEmailPath(string applicationId) returns string =>
    string `/careers/new-joiners/${applicationId}/onboarding-email`;

# The path of one uploaded file. The name is one path segment, encoded as JavaScript's encodeURIComponent does.
public isolated function filePath(string applicationId, string name) returns string =>
    documentsPath(applicationId, "/files/" + encodeSegment(name));

// Percent-encodes everything but letters, digits and - _ . ! ~ * ' ( ); a space becomes %20, not +.
isolated function encodeSegment(string value) returns string {
    string|error encoded = url:encode(value, "UTF-8");
    if encoded is error {
        return value;
    }
    string result = "";
    foreach string:Char c in encoded {
        match c {
            "+" => {
                result += "%20";
            }
            "*" => {
                result += "*";
            }
            "~" => {
                result += "~";
            }
            _ => {
                result += c;
            }
        }
    }
    return result;
}

isolated function getPeopleToken() returns string|error {
    string? cached = tokenCache.get();
    if cached is string {
        return cached;
    }

    http:Request req = new;
    req.setTextPayload("grant_type=client_credentials");
    req.setHeader("Content-Type", "application/x-www-form-urlencoded");

    TokenResponse tokenResponse = check tokenHttpClient->post("", req);
    tokenCache.put(tokenResponse.access_token, tokenResponse.expires_in);
    return tokenResponse.access_token;
}

isolated function authHeaders(string token, string email, string requestId) returns map<string> => {
    "Authorization": "Bearer " + token,
    "User-Agent": USER_AGENT,
    [types:REQUEST_ID_HEADER]: requestId,
    [CANDIDATE_EMAIL_HEADER]: email
};

# Sends a request with the People App token, and once more with a fresh token if it rejects the first with a 401.
isolated function withToken(isolated function (string token) returns http:Response|error send)
        returns http:Response|error {
    string token = check getPeopleToken();
    http:Response resp = check send(token);
    if resp.statusCode != http:STATUS_UNAUTHORIZED {
        return resp;
    }
    tokenCache.clear(token);
    string freshToken = check getPeopleToken();
    return send(freshToken);
}

# The candidate's documents step: their saved details, uploaded files and status.
public isolated function getDocuments(string applicationId, string email, string requestId)
        returns http:Response|error =>
    withToken(isolated function(string token) returns http:Response|error {
        return peopleHttpClient->get(documentsPath(applicationId), authHeaders(token, email, requestId));
    });

# The onboarding email the candidate was sent: its subject, body and the names of the files attached.
public isolated function getOnboardingEmail(string applicationId, string email, string requestId)
        returns http:Response|error =>
    withToken(isolated function(string token) returns http:Response|error {
        return peopleHttpClient->get(onboardingEmailPath(applicationId), authHeaders(token, email, requestId));
    });

# Saves the candidate's personal details.
public isolated function savePersonalDetails(string applicationId, string email, json details, string requestId)
        returns http:Response|error {
    final readonly & json body = details.cloneReadOnly();
    return withToken(isolated function(string token) returns http:Response|error {
        return peopleHttpClient->put(documentsPath(applicationId, "/personal-details"), body,
            authHeaders(token, email, requestId));
    });
}

# Uploads one file, as JSON with its name and its content in base64.
public isolated function uploadFile(string applicationId, string email, FileUpload upload, boolean replace,
        string requestId) returns http:Response|error {
    final readonly & FileUpload body = upload.cloneReadOnly();
    final string path = documentsPath(applicationId, "/files" + (replace ? "?replace=true" : ""));
    return withToken(isolated function(string token) returns http:Response|error {
        return peopleUploadHttpClient->post(path, body, authHeaders(token, email, requestId));
    });
}

# Deletes one uploaded file.
public isolated function deleteFile(string applicationId, string email, string name, string requestId)
        returns http:Response|error =>
    withToken(isolated function(string token) returns http:Response|error {
        return peopleHttpClient->delete(filePath(applicationId, name), headers = authHeaders(token, email, requestId));
    });

# Marks the candidate's documents step as complete.
public isolated function completeDocuments(string applicationId, string email, string requestId)
        returns http:Response|error =>
    withToken(isolated function(string token) returns http:Response|error {
        return peopleHttpClient->post(documentsPath(applicationId, "/complete"), (),
            authHeaders(token, email, requestId));
    });
