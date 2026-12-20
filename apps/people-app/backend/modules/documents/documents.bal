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
import ballerina/lang.array;
import ballerina/lang.regexp;
import ballerina/time;

const string NIC_PATTERN = "^[A-Za-z0-9\\- ]{5,20}$";
const string PHONE_PATTERN = "^[0-9+\\-()\\s]*[0-9][0-9+\\-()\\s]*$";
const string DATE_PATTERN = "^[0-9]{4}-[0-9]{2}-[0-9]{2}$";

const int MAX_CONTACTS = 4;

final readonly & string[] TITLES = ["Mr", "Mrs", "Miss", "Ms", "Dr", "Prof"];
final readonly & string[] GENDERS = ["Male", "Female", "Not Specified"];

const string PDF_TYPE = "application/pdf";
const string JPEG_TYPE = "image/jpeg";
const string PNG_TYPE = "image/png";
const string DOCX_TYPE = "application/vnd.openxmlformats-officedocument.wordprocessingml.document";
const string XLSX_TYPE = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";

# Where the documents step stands, from the onboarding email's and the documents' statuses.
#
# + onboardingEmailStatus - The onboarding email's status; the step opens once it is `SENT`
# + documentsStatus - The stored documents status, if any
# + return - One of the status constants
public isolated function statusOf(string? onboardingEmailStatus, string? documentsStatus) returns string {
    if onboardingEmailStatus != "SENT" {
        return NOT_OPEN;
    }
    if documentsStatus == IN_PROGRESS || documentsStatus == READY || documentsStatus == VERIFIED {
        return <string>documentsStatus;
    }
    return NOT_STARTED;
}

# Whether two email addresses are the same, ignoring case and surrounding spaces.
#
# + atsEmail - The address on the application
# + candidateEmail - The address the candidate signed in with
# + return - True when they match; an empty address never matches
public isolated function emailMatches(string atsEmail, string candidateEmail) returns boolean {
    string a = atsEmail.trim().toLowerAscii();
    return a != "" && a == candidateEmail.trim().toLowerAscii();
}

# Checks the format of what was saved. Empty required fields are allowed (a partial save).
#
# + details - The personal details
# + return - The first problem, or `()`
public isolated function savedDetailsProblem(PersonalDetails details) returns string? {
    [string, string, string, int?][] required = [
        ["Title", "title", details.title, ()],
        ["First name", "firstName", details.firstName, 100],
        ["Last name", "lastName", details.lastName, 100],
        ["Full name", "fullName", details.fullName, 255],
        ["Nationality", "nationality", details.nationality, 100]
    ];
    foreach [string, string, string, int?] [label, _, value, max] in required {
        string? problem = lengthProblem(label, value.trim(), max);
        if problem is string {
            return problem;
        }
    }
    string title = details.title.trim();
    if title != "" && TITLES.indexOf(title) is () {
        return "Invalid title selected";
    }
    string nic = details.nicOrPassport.trim();
    if nic != "" && !regexp:isFullMatch(re `${NIC_PATTERN}`, nic) {
        return "NIC/Passport must contain only letters, numbers, hyphens, or spaces (5-20 characters)";
    }
    string dob = details.dob.trim();
    if dob != "" && !isDate(dob) {
        return "Date of birth must be a valid date (yyyy-MM-dd)";
    }
    string gender = details.gender.trim();
    if gender != "" && GENDERS.indexOf(gender) is () {
        return "Invalid gender selected";
    }
    [string, string?][] phones = [
        ["personal phone number", details.personalPhone],
        ["resident number", details.residentNumber]
    ];
    foreach [string, string?] [label, number] in phones {
        string value = (number ?: "").trim();
        if value.length() > 100 {
            return string `${label.substring(0, 1).toUpperAscii()}${label.substring(1)} must be at most 100 characters`;
        }
        if value != "" && !regexp:isFullMatch(re `${PHONE_PATTERN}`, value) {
            return string `Invalid ${label} format`;
        }
    }
    [string, string?, int][] optional = [
        ["Address line 1", details.addressLine1, 255],
        ["Address line 2", details.addressLine2, 255],
        ["City", details.city, 100],
        ["State/Province", details.stateOrProvince, 100],
        ["Postal code", details.postalCode, 20],
        ["Country", details.country, 100]
    ];
    foreach [string, string?, int] [label, value, max] in optional {
        string? problem = lengthProblem(label, (value ?: "").trim(), max);
        if problem is string {
            return problem;
        }
    }
    return contactsProblem(details.emergencyContacts);
}

# Checks the details are complete and at least one file is uploaded, before the step is marked complete.
#
# + details - The saved details, if any
# + fileCount - How many files are uploaded
# + return - What is missing, or `()` when it can be marked complete
public isolated function missingForComplete(PersonalDetails? details, int fileCount) returns string? {
    if details is () {
        return "Fill in your personal details before marking it complete";
    }
    [string, string][] required = [
        ["Title", details.title],
        ["First name", details.firstName],
        ["Last name", details.lastName],
        ["NIC/Passport", details.nicOrPassport],
        ["Full name", details.fullName],
        ["Date of birth", details.dob],
        ["Gender", details.gender],
        ["Nationality", details.nationality]
    ];
    string[] missing = from [string, string] [label, value] in required
        where value.trim() == ""
        select label;
    if missing.length() > 0 {
        return string `Fill in ${", ".'join(...missing)} before marking it complete`;
    }
    if fileCount < 1 {
        return "Upload at least one file before marking it complete";
    }
    return ();
}

# The content type of an uploaded file, when its bytes and its extension agree.
#
# + content - The file's bytes
# + name - The file's name
# + return - The content type, or `()` when the file is not an accepted type
public isolated function fileTypeOf(byte[] content, string name) returns string? {
    int? dot = name.lastIndexOf(".");
    if dot is () {
        return ();
    }
    string extension = name.substring(dot + 1).toLowerAscii();
    match extension {
        "pdf" => {
            return startsWith(content, [0x25, 0x50, 0x44, 0x46, 0x2D]) ? PDF_TYPE : ();
        }
        "jpg"|"jpeg" => {
            return startsWith(content, [0xFF, 0xD8, 0xFF]) ? JPEG_TYPE : ();
        }
        "png" => {
            return startsWith(content, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) ? PNG_TYPE : ();
        }
        "docx"|"xlsx" => {
            if !startsWith(content, [0x50, 0x4B, 0x03, 0x04]) {
                return ();
            }
            return extension == "docx" ? DOCX_TYPE : XLSX_TYPE;
        }
    }
    return ();
}

# Turns the blob listing's RFC 1123 time into `YYYY-MM-DD HH:mm:ss` (UTC).
#
# + lastModified - e.g. `Sat, 20 Dec 2026 10:00:00 GMT`
# + return - The time in UTC, or an error when it can't be read
public isolated function uploadedOn(string lastModified) returns string|error {
    // civilFromEmailString reads a numeric offset but not the "GMT" Azure writes.
    string text = lastModified.trim();
    if text.endsWith(" GMT") {
        text = text.substring(0, text.length() - 4) + " +0000";
    }
    time:Civil civil = check time:civilFromEmailString(text);
    time:Civil utc = time:utcToCivil(check time:utcFromCivil(civil));
    return string `${pad(utc.year, 4)}-${pad(utc.month, 2)}-${pad(utc.day, 2)} ` +
        string `${pad(utc.hour, 2)}:${pad(utc.minute, 2)}:${pad(<int>utc.second, 2)}`;
}

isolated function pad(int value, int width) returns string {
    string text = value.toString();
    while text.length() < width {
        text = "0" + text;
    }
    return text;
}

isolated function startsWith(byte[] content, byte[] prefix) returns boolean {
    if content.length() < prefix.length() {
        return false;
    }
    foreach int i in 0 ..< prefix.length() {
        if content[i] != prefix[i] {
            return false;
        }
    }
    return true;
}

isolated function lengthProblem(string label, string value, int? max) returns string? {
    if max is int && value.length() > max {
        return string `${label} must be at most ${max} characters`;
    }
    return ();
}

isolated function isDate(string value) returns boolean {
    if !regexp:isFullMatch(re `${DATE_PATTERN}`, value) {
        return false;
    }
    int|error year = int:fromString(value.substring(0, 4));
    int|error month = int:fromString(value.substring(5, 7));
    int|error day = int:fromString(value.substring(8, 10));
    if year is error || month is error || day is error {
        return false;
    }
    return time:dateValidate({year, month, day}) is ();
}

isolated function contactsProblem(EmergencyContact[] contacts) returns string? {
    if contacts.length() > MAX_CONTACTS {
        return string `Remove contacts until there are ${MAX_CONTACTS} or fewer to save.`;
    }
    foreach EmergencyContact c in contacts {
        if c.name.trim() == "" || c.relationship.trim() == "" || c.mobile.trim() == "" {
            return "Fill in every required field (name, relationship, mobile) to save.";
        }
    }
    foreach EmergencyContact c in contacts {
        if !regexp:isFullMatch(re `${PHONE_PATTERN}`, c.mobile.trim()) {
            return "Invalid mobile number format";
        }
        string telephone = (c.telephone ?: "").trim();
        int telephoneLength = telephone.length();
        if telephone != "" && !regexp:isFullMatch(re `${PHONE_PATTERN}`, telephone) {
            return "Invalid telephone number format";
        }
        if c.name.trim().length() > 150 {
            return "Name must be at most 150 characters";
        }
        if c.relationship.trim().length() > 100 {
            return "Relationship must be at most 100 characters";
        }
        if c.mobile.trim().length() > 20 {
            return "Mobile must be at most 20 characters";
        }
        if telephoneLength > 20 {
            return "Telephone must be at most 20 characters";
        }
    }
    map<true> seen = {};
    foreach EmergencyContact c in contacts {
        string mobile = c.mobile.trim();
        if seen.hasKey(mobile) {
            return "Each emergency contact needs a different mobile number";
        }
        seen[mobile] = true;
    }
    return ();
}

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

# A file's bytes from the base64 text it was sent as.
#
# + text - The file's bytes in standard base64
# + return - The bytes; `FileTooLargeError` when the file is over `MAX_FILE_BYTES` (the text is checked by its
# length first, so an oversized one is never decoded); any other error when the text is not base64
public isolated function decodeFile(string text) returns byte[]|FileTooLargeError|error {
    if text.length() > MAX_FILE_BASE64_LENGTH {
        return error FileTooLargeError(FILE_SIZE_MESSAGE);
    }
    byte[]|error content = array:fromBase64(text);
    if content is error {
        return content;
    }
    if content.length() > MAX_FILE_BYTES {
        return error FileTooLargeError(FILE_SIZE_MESSAGE);
    }
    return content;
}
