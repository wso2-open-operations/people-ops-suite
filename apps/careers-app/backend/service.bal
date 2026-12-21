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

import wso2/careers_app.jwt;
import wso2/careers_app.people;
import wso2/careers_app.types;
import wso2/careers_app.vacancy;

import ballerina/http;
import ballerina/io;
import ballerina/log;

# Whether the request declares a body larger than the limit. The listener's own limit still applies to a request
# that does not declare its length.
isolated function exceeds(http:Request req, int maxBytes) returns boolean {
    string|http:HeaderNotFoundError declared = req.getHeader(http:CONTENT_LENGTH);
    if declared is string {
        int|error length = int:fromString(declared);
        return length is int && length > maxBytes;
    }
    return false;
}

service http:InterceptableService / on new http:Listener(9090, requestLimits = {maxEntityBodySize: people:MAX_UPLOAD_BYTES}) {

    function init() {
        log:printInfo("Careers App backend started...");
    }

    public function createInterceptors() returns http:Interceptor[] =>
        [new types:RequestIdInterceptor(), new jwt:JwtInterceptor(), new jwt:NoStoreInterceptor()];

    # The signed-in candidate's details, taken from their most recent application.
    resource function get candidates/me(http:RequestContext ctx)
            returns json|http:Unauthorized|http:Forbidden|http:BadRequest|http:NotFound|http:InternalServerError {
        string requestId = types:requestIdOf(ctx);
        jwt:CallerDetails|http:Unauthorized|http:Forbidden|http:InternalServerError caller =
            callerOf(ctx, requestId);
        if caller !is jwt:CallerDetails {
            return caller;
        }
        http:Response|error resp = vacancy:getProfile(caller.email, requestId);
        if resp is http:Response && resp.statusCode == http:STATUS_NOT_FOUND {
            return profileFrom(caller);
        }
        return profileReply(resp, "Failed to fetch the candidate profile", requestId);
    }

    # Saves changes to the signed-in candidate's details and returns their profile.
    resource function patch candidates/me(http:RequestContext ctx, vacancy:ProfileChanges changes)
            returns json|http:Unauthorized|http:BadRequest|http:Forbidden|http:NotFound|http:InternalServerError {
        string requestId = types:requestIdOf(ctx);
        jwt:CallerDetails|http:Unauthorized|http:Forbidden|http:InternalServerError caller =
            callerOf(ctx, requestId);
        if caller !is jwt:CallerDetails {
            return caller;
        }
        return profileReply(vacancy:updateProfile(caller.email, changes, requestId), "Failed to save the candidate profile",
            requestId);
    }

    # The signed-in candidate's applications, newest first.
    resource function get applications(http:RequestContext ctx)
            returns vacancy:ApplicationSummary[]|http:Unauthorized|http:Forbidden|http:InternalServerError {
        string requestId = types:requestIdOf(ctx);
        jwt:CallerDetails|http:Unauthorized|http:Forbidden|http:InternalServerError caller =
            callerOf(ctx, requestId);
        if caller !is jwt:CallerDetails {
            return caller;
        }
        vacancy:ApplicationSummary[]|error applications = vacancy:listApplications(caller.email, requestId);
        if applications is error {
            return candidateFailure(applications, "Failed to fetch the candidate's applications", requestId);
        }
        return applications;
    }

    # The interviews of one of the signed-in candidate's own applications, in the order they take place.
    resource function get applications/[string applicationId]/interviews(http:RequestContext ctx)
            returns json|http:Unauthorized|http:Forbidden|http:BadRequest|http:NotFound|http:InternalServerError {
        string requestId = types:requestIdOf(ctx);
        if !types:isValidNumericId(applicationId) {
            return <http:NotFound>{body: {message: "Application not found"}};
        }
        jwt:CallerDetails|http:Unauthorized|http:Forbidden|http:InternalServerError caller =
            callerOf(ctx, requestId);
        if caller !is jwt:CallerDetails {
            return caller;
        }
        return profileReply(vacancy:getInterviews(caller.email, applicationId, requestId),
            "Failed to fetch the interviews", requestId);
    }

    # The signed-in candidate accepts or declines the offer of one of their own applications. The ATS records the answer
    # and tells the offers team and HR.
    resource function post applications/[string applicationId]/offer/decision(http:RequestContext ctx,
            vacancy:OfferDecision answer)
            returns json|http:Unauthorized|http:Forbidden|http:BadRequest|http:NotFound|http:Conflict|http:Gone
                |http:InternalServerError {
        string requestId = types:requestIdOf(ctx);
        if !types:isValidNumericId(applicationId) {
            return <http:NotFound>{body: {message: "Application not found"}};
        }
        jwt:CallerDetails|http:Unauthorized|http:Forbidden|http:InternalServerError caller =
            callerOf(ctx, requestId);
        if caller !is jwt:CallerDetails {
            return caller;
        }
        http:Response|error resp = vacancy:answerOffer(caller.email, applicationId, answer, [], requestId);
        if resp is error {
            return candidateFailure(resp, "Failed to record your answer", requestId);
        }
        // The ATS answers a recorded decision with 201, so any 2xx reply means it was recorded.
        if resp.statusCode >= http:STATUS_OK && resp.statusCode < http:STATUS_MULTIPLE_CHOICES {
            log:printInfo("Offer answered", outcome = answer.decision, applicationId = applicationId,
                requestId = requestId);
            return {status: answer.decision};
        }
        log:printWarn("The offer answer was not recorded", status = resp.statusCode, applicationId = applicationId,
            requestId = requestId);
        match resp.statusCode {
            http:STATUS_BAD_REQUEST => {
                // The answer is checked here before it is sent, and that reply is plain text saying what is wrong. A
                // refusal from the ATS is JSON and has no message for the candidate.
                string|error problem = resp.getTextPayload();
                boolean builtHere = resp.getContentType().startsWith("text/plain");
                return <http:BadRequest>{
                    body: {
                        message: problem is string && builtHere ? problem
                            : "The answer was not accepted. Please check it and try again."
                    }
                };
            }
            http:STATUS_NOT_FOUND => {
                return <http:NotFound>{body: {message: "There is no offer to answer for this application."}};
            }
            http:STATUS_CONFLICT => {
                return <http:Conflict>{body: {message: "This offer was already answered."}};
            }
            http:STATUS_GONE => {
                return <http:Gone>{body: {message: "This offer has expired. Please contact HR."}};
            }
        }
        return <http:InternalServerError>{body: {message: "Failed to record your answer"}};
    }

    # The letter of the offer of one of the signed-in candidate's own applications, read from the ATS.
    resource function get applications/[string applicationId]/offer/letter(http:RequestContext ctx)
            returns json|http:Unauthorized|http:Forbidden|http:NotFound|http:InternalServerError {
        string requestId = types:requestIdOf(ctx);
        if !types:isValidNumericId(applicationId) {
            return <http:NotFound>{body: {message: "Application not found"}};
        }
        jwt:CallerDetails|http:Unauthorized|http:Forbidden|http:InternalServerError caller =
            callerOf(ctx, requestId);
        if caller !is jwt:CallerDetails {
            return caller;
        }
        http:Response|error resp = vacancy:getOfferLetter(caller.email, applicationId, requestId);
        if resp is error {
            return candidateFailure(resp, "Failed to load your offer", requestId);
        }
        if resp.statusCode == http:STATUS_OK {
            json|error letter = resp.getJsonPayload();
            if letter is json {
                return letter;
            }
        }
        if resp.statusCode == http:STATUS_NOT_FOUND {
            return <http:NotFound>{body: {message: "There is no offer letter to show for this application."}};
        }
        log:printWarn("The offer letter was not loaded", status = resp.statusCode, applicationId = applicationId,
            requestId = requestId);
        return <http:InternalServerError>{body: {message: "Failed to load your offer"}};
    }

    # The signed-in candidate's onboarding documents step for one of their own accepted offers: their saved details,
    # uploaded files and status, read from the People App.
    resource function get applications/[string applicationId]/documents(http:RequestContext ctx)
            returns json|http:Unauthorized|http:Forbidden|http:BadRequest|http:NotFound|http:Conflict
                |http:PayloadTooLarge|http:InternalServerError {
        string requestId = types:requestIdOf(ctx);
        jwt:CallerDetails|http:Unauthorized|http:Forbidden|http:NotFound|http:InternalServerError caller =
            acceptedCaller(ctx, applicationId, requestId);
        if caller !is jwt:CallerDetails {
            return caller;
        }
        return peopleReply(people:getDocuments(applicationId, caller.email, requestId),
            "Failed to load your documents", requestId);
    }

    # The onboarding email the signed-in candidate was sent for one of their own accepted offers, read from the
    # People App: its subject, body and the names of the files attached. 404 until it is sent.
    resource function get applications/[string applicationId]/onboarding\-email(http:RequestContext ctx)
            returns json|http:Unauthorized|http:Forbidden|http:BadRequest|http:NotFound|http:Conflict
                |http:PayloadTooLarge|http:InternalServerError {
        string requestId = types:requestIdOf(ctx);
        jwt:CallerDetails|http:Unauthorized|http:Forbidden|http:NotFound|http:InternalServerError caller =
            acceptedCaller(ctx, applicationId, requestId);
        if caller !is jwt:CallerDetails {
            return caller;
        }
        return peopleReply(people:getOnboardingEmail(applicationId, caller.email, requestId),
            "Failed to load your onboarding email", requestId);
    }

    # Saves the signed-in candidate's personal details.
    resource function put applications/[string applicationId]/documents/personal\-details(http:RequestContext ctx,
            @http:Payload json details)
            returns json|http:Unauthorized|http:Forbidden|http:BadRequest|http:NotFound|http:Conflict
                |http:PayloadTooLarge|http:InternalServerError {
        string requestId = types:requestIdOf(ctx);
        jwt:CallerDetails|http:Unauthorized|http:Forbidden|http:NotFound|http:InternalServerError caller =
            acceptedCaller(ctx, applicationId, requestId);
        if caller !is jwt:CallerDetails {
            return caller;
        }
        return peopleReply(people:savePersonalDetails(applicationId, caller.email, details, requestId),
            "Failed to save your details", requestId);
    }

    # Uploads one file for the signed-in candidate, sent as JSON with its name and its content in base64. The People App
    # decodes and checks the file; this service only passes it on.
    resource function post applications/[string applicationId]/documents/files(http:Request req,
            http:RequestContext ctx, boolean replace = false)
            returns json|http:Unauthorized|http:Forbidden|http:BadRequest|http:NotFound|http:Conflict
                |http:PayloadTooLarge|http:InternalServerError {
        string requestId = types:requestIdOf(ctx);
        jwt:CallerDetails|http:Unauthorized|http:Forbidden|http:NotFound|http:InternalServerError caller =
            acceptedCaller(ctx, applicationId, requestId);
        if caller !is jwt:CallerDetails {
            return caller;
        }
        if exceeds(req, people:MAX_UPLOAD_BYTES) {
            return <http:PayloadTooLarge>{body: {message: TOO_LARGE_MESSAGE}};
        }
        stream<byte[], io:Error?>|error chunks = req.getByteStream();
        if chunks is error {
            return <http:BadRequest>{body: {message: UNREADABLE_FILE_MESSAGE}};
        }
        byte[]|error body = types:readUpTo(chunks, people:MAX_UPLOAD_BYTES);
        if body is types:BodyTooLargeError {
            return <http:PayloadTooLarge>{body: {message: TOO_LARGE_MESSAGE}};
        }
        string|error text = body is byte[] ? string:fromBytes(body) : body;
        if text is error {
            return <http:BadRequest>{body: {message: UNREADABLE_FILE_MESSAGE}};
        }
        people:FileUpload|error upload = text.fromJsonStringWithType();
        if upload is error {
            return <http:BadRequest>{body: {message: UNREADABLE_FILE_MESSAGE}};
        }
        return peopleReply(people:uploadFile(applicationId, caller.email, upload, replace, requestId),
            "Failed to upload the file", requestId);
    }

    # Deletes one of the signed-in candidate's uploaded files. The name is the one path segment after files/. It is a
    # rest parameter because Ballerina decodes a single path parameter twice, which breaks names holding a percent sign.
    resource function delete applications/[string applicationId]/documents/files/[string... path](
            http:RequestContext ctx)
            returns json|http:Unauthorized|http:Forbidden|http:BadRequest|http:NotFound|http:Conflict
                |http:PayloadTooLarge|http:InternalServerError {
        string requestId = types:requestIdOf(ctx);
        jwt:CallerDetails|http:Unauthorized|http:Forbidden|http:NotFound|http:InternalServerError caller =
            acceptedCaller(ctx, applicationId, requestId);
        if caller !is jwt:CallerDetails {
            return caller;
        }
        if path.length() != 1 || path[0] == "" {
            return <http:NotFound>{body: {message: "File not found"}};
        }
        return peopleReply(people:deleteFile(applicationId, caller.email, path[0], requestId),
            "Failed to delete the file", requestId);
    }

    # Marks the signed-in candidate's documents step as complete.
    resource function post applications/[string applicationId]/documents/complete(http:RequestContext ctx)
            returns json|http:Unauthorized|http:Forbidden|http:BadRequest|http:NotFound|http:Conflict
                |http:PayloadTooLarge|http:InternalServerError {
        string requestId = types:requestIdOf(ctx);
        jwt:CallerDetails|http:Unauthorized|http:Forbidden|http:NotFound|http:InternalServerError caller =
            acceptedCaller(ctx, applicationId, requestId);
        if caller !is jwt:CallerDetails {
            return caller;
        }
        return peopleReply(people:completeDocuments(applicationId, caller.email, requestId),
            "Failed to complete your documents", requestId);
    }
}

const string TOO_LARGE_MESSAGE = "Each file can be up to 10 MB.";
const string UNREADABLE_FILE_MESSAGE = "The file could not be read.";

# The caller, once the application is known to be an accepted offer of their own.
isolated function acceptedCaller(http:RequestContext ctx, string applicationId, string requestId)
        returns jwt:CallerDetails|http:Unauthorized|http:Forbidden|http:NotFound|http:InternalServerError {
    if !types:isValidNumericId(applicationId) {
        return <http:NotFound>{body: {message: "Application not found"}};
    }
    jwt:CallerDetails|http:Unauthorized|http:Forbidden|http:InternalServerError caller = callerOf(ctx, requestId);
    if caller !is jwt:CallerDetails {
        return caller;
    }
    boolean|error accepted = vacancy:isOfferAccepted(caller.email, applicationId, requestId);
    if accepted is error {
        return candidateFailure(accepted, "Failed to check the application", requestId);
    }
    if !accepted {
        return <http:NotFound>{body: {message: "Application not found"}};
    }
    return caller;
}

# Passes on a People App reply: the JSON of a 200, or the message of a 400, 404, 409 or 413. The People App answers an
# oversized body with 413 and nothing in it, so a reply without a message gets a fixed one.
isolated function peopleReply(http:Response|error resp, string failureMessage, string requestId)
        returns json|http:BadRequest|http:NotFound|http:Conflict|http:PayloadTooLarge|http:InternalServerError {
    if resp is error {
        return candidateFailure(resp, failureMessage, requestId);
    }
    if resp.statusCode == http:STATUS_OK {
        json|error documents = resp.getJsonPayload();
        return documents is json ? documents : candidateFailure(documents, failureMessage, requestId);
    }
    string message = failureMessage;
    json|error body = resp.getJsonPayload();
    if body is map<json> && body["message"] is string {
        message = <string>body["message"];
    } else if resp.statusCode == http:STATUS_PAYLOAD_TOO_LARGE {
        message = TOO_LARGE_MESSAGE;
    }
    match resp.statusCode {
        http:STATUS_BAD_REQUEST => {
            return <http:BadRequest>{body: {message}};
        }
        http:STATUS_NOT_FOUND => {
            return <http:NotFound>{body: {message}};
        }
        http:STATUS_CONFLICT => {
            return <http:Conflict>{body: {message}};
        }
        http:STATUS_PAYLOAD_TOO_LARGE => {
            return <http:PayloadTooLarge>{body: {message}};
        }
    }
    log:printError("The People App refused a documents request", status = resp.statusCode, requestId = requestId);
    return <http:InternalServerError>{body: {message: failureMessage}};
}

isolated function profileReply(http:Response|error resp, string failureMessage, string requestId)
        returns json|http:BadRequest|http:NotFound|http:InternalServerError {
    if resp is error {
        return candidateFailure(resp, failureMessage, requestId);
    }
    if resp.statusCode == http:STATUS_OK {
        json|error profile = resp.getJsonPayload();
        return profile is json ? profile : candidateFailure(profile, failureMessage, requestId);
    }
    string|error reason = resp.getTextPayload();
    string message = reason is string ? reason : failureMessage;
    if resp.statusCode == http:STATUS_BAD_REQUEST {
        return <http:BadRequest>{body: {message}};
    }
    if resp.statusCode == http:STATUS_NOT_FOUND {
        return <http:NotFound>{body: {message}};
    }
    log:printError("The ATS refused a profile request", status = resp.statusCode, requestId = requestId);
    return <http:InternalServerError>{body: {message: failureMessage}};
}

# The caller's details from the gateway assertion, or a refusal when the account has no email.
isolated function callerOf(http:RequestContext ctx, string requestId)
        returns jwt:CallerDetails|http:Unauthorized|http:Forbidden|http:InternalServerError {
    jwt:CallerDetails|error details = jwt:getCallerDetails(ctx);
    if details is error {
        return <http:Forbidden>{body: {message: "The caller could not be identified"}};
    }
    if details.email == "" {
        return <http:Forbidden>{body: {message: "The account has no email address"}};
    }
    return details;
}

isolated function genderOf(string gender) returns string {
    match gender.toLowerAscii() {
        "male" => {
            return "Male";
        }
        "female" => {
            return "Female";
        }
    }
    return "";
}

# The profile of a caller who has not applied yet, from what the identity provider knows.
isolated function profileFrom(jwt:CallerDetails caller) returns json => {
    firstName: caller.firstName,
    lastName: caller.lastName,
    gender: genderOf(caller.gender),
    personalEmail: caller.email,
    contactNo: caller.contactNo,
    address: (),
    university: (),
    editable: false
};

isolated function candidateFailure(error err, string failureMessage, string requestId)
        returns http:InternalServerError {
    log:printError(failureMessage, errorMessage = types:withoutPersonalData(err.message()), requestId = requestId);
    if err is http:ClientError {
        return <http:InternalServerError>{body: {message: "Upstream service unreachable"}};
    }
    return <http:InternalServerError>{body: {message: failureMessage}};
}