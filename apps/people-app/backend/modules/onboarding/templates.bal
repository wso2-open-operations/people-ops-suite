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
import people.ats;
import people.database;
import people.documents;
import people.drive;

import ballerina/lang.regexp;
import ballerina/time;

# The longest subject a template may have.
const MAX_SUBJECT_LENGTH = 255;

# The largest body a template may have, in UTF-8 bytes.
const MAX_TEMPLATE_BODY_BYTES = 1048576;

# The most a template's files may add up to, in bytes.
const MAX_TEMPLATE_FILES_BYTES = 20971520;

# The Careers app's address in a preview when none is configured.
const SAMPLE_CAREERS_URL = "https://careers.example.com";

# How many days back a new joiner's start date counts when looking for missing templates.
const MISSING_WINDOW_DAYS = 30;

# Check HR's template and tidy it for saving.
#
# + content - The template as HR sent it
# + return - The tidied template, or an error saying what to fix
public isolated function checkTemplate(OnboardingEmailTemplateContent content)
        returns OnboardingEmailTemplateContent|error {
    OnboardingEmailDraft draft = check checkDraft({subject: content.subject, body: content.body, cc: content.cc});
    if draft.subject.length() > MAX_SUBJECT_LENGTH {
        return error(string `Keep the subject to ${MAX_SUBJECT_LENGTH} characters.`);
    }
    if draft.body.toBytes().length() > MAX_TEMPLATE_BODY_BYTES {
        return error("The email can be up to 1 MB.");
    }
    foreach string text in [draft.subject, draft.body] {
        foreach regexp:Groups groups in PLACEHOLDER.findAllGroups(text) {
            string name = placeholderName(groups);
            if KNOWN_PLACEHOLDERS.indexOf(name) is () {
                return error(string `The email has [${name}], which the People App can't fill in.`);
            }
        }
    }
    string[] seen = [];
    string[] cc = [];
    foreach string address in draft.cc {
        string key = address.toLowerAscii();
        if seen.indexOf(key) is () {
            seen.push(key);
            cc.push(address);
        }
    }
    string? recruiter = content.recruiter;
    if recruiter is string {
        recruiter = recruiter.trim();
        if recruiter == "" {
            recruiter = ();
        } else if !EMAIL_ADDRESS.isFullMatch(<string>recruiter) {
            return error(string `"${<string>recruiter}" isn't an email address.`);
        }
    }
    return {subject: draft.subject, body: draft.body, cc, recruiter};
}

# The placeholders the People App fills in.
final readonly & string[] KNOWN_PLACEHOLDERS = ["FIRST_NAME", "LAST_NAME", "YEAR", "DOCUMENTS_LINK"];

# A template's content as the database stores it.
#
# + content - The checked template
# + return - The fields to save
public isolated function templateFields(OnboardingEmailTemplateContent content)
        returns database:OnboardingEmailTemplateFields => {
    subject: content.subject,
    template: content.body,
    cc: content.cc.length() == 0 ? () : string:'join(", ", ...content.cc),
    recruiter: content.recruiter
};

# A template filled in with a sample joiner, as HR sees it before saving.
#
# + request - The subject and body to fill in
# + year - The current year
# + careersUrl - The Careers app's address; blank uses a sample address
# + return - The filled-in subject and body, or an error naming a placeholder that can't be filled
public isolated function previewTemplate(TemplatePreviewRequest request, int year,
        string careersUrl = careersAppUrl) returns TemplatePreview|error {
    ats:NewJoiner sample = {
        offerId: 0,
        candidateVacancyId: 0,
        firstName: "Jane",
        lastName: "Doe",
        personalEmail: "jane@example.com",
        position: "",
        offerType: "",
        employmentType: "",
        offerCountry: (),
        offerLocation: (),
        startDate: (),
        acceptedOn: ""
    };
    database:OnboardingEmailTemplate template = {
        id: 0,
        countryCode: "",
        employmentType: "",
        subject: request.subject,
        template: request.body,
        documentLink: "",
        cc: (),
        recruiter: ()
    };
    OnboardingEmail email = check composeEmail(sample, template, [], year,
            careersUrl.trim() == "" ? SAMPLE_CAREERS_URL : careersUrl);
    return {subject: email.subject, body: email.body};
}

# The country and employment type pairs whose new joiners have no template.
#
# + joiners - New joiners in the window
# + emailStatuses - Each joiner's onboarding email status, by application ID
# + templateKeys - The `templateKey` of every template
# + countryCodes - Country codes of the hiring locations
# + return - Each missing pair with the joiners waiting, and the number of joiners with no country or
# employment type
public isolated function missingTemplates(ats:NewJoiner[] joiners, map<string> emailStatuses,
        string[] templateKeys, string[] countryCodes) returns [MissingTemplate[], int] {
    map<MissingTemplate> pairs = {};
    int unplaced = 0;
    foreach ats:NewJoiner joiner in joiners {
        if emailStatuses[joiner.candidateVacancyId.toString()] == "SENT" {
            continue;
        }
        string country = (joiner.offerCountry ?: "").trim();
        string employmentType = joiner.employmentType.trim();
        if country == "" || employmentType == "" {
            unplaced += 1;
            continue;
        }
        string key = templateKey(country, employmentType);
        if templateKeys.indexOf(key) !is () {
            continue;
        }
        MissingTemplate? existing = pairs[key];
        if existing is MissingTemplate {
            existing.waiting += 1;
        } else {
            pairs[key] = {
                countryCode: country,
                employmentType,
                waiting: 1,
                hasLocation: countryCodes.indexOf(country) !is ()
            };
        }
    }
    MissingTemplate[] missing = from MissingTemplate pair in pairs
        order by pair.countryCode, pair.employmentType
        select pair;
    return [missing, unplaced];
}

# The first date a new joiner's start counts for missing templates.
#
# + now - The current time
# + return - The UTC date `MISSING_WINDOW_DAYS` days earlier, as `YYYY-MM-DD`
public isolated function missingWindowStart(time:Utc now) returns string {
    time:Civil civil = time:utcToCivil(time:utcAddSeconds(now, <time:Seconds>(-MISSING_WINDOW_DAYS * 24 * 60 * 60)));
    return string `${civil.year}-${civil.month < 10 ? "0" : ""}${civil.month}-${civil.day < 10 ? "0" : ""}${civil.day}`;
}

# Whether a file can be added to a template's folder.
#
# + existing - The files already in the folder
# + name - The new file's name
# + size - The new file's size in bytes
# + replace - Whether the user agreed to replace a file of the same name
# + return - What is wrong, or () when it can be added
public isolated function uploadProblem(drive:DriveFile[] existing, string name, int size, boolean replace)
        returns UploadProblem? {
    int total = size;
    boolean exists = false;
    foreach drive:DriveFile file in existing {
        if file.name == name {
            exists = true;
        } else {
            total += file.size;
        }
    }
    if exists && !replace {
        return {kind: "EXISTS", message: string `"${name}" is already attached. Replace it?`};
    }
    if total > MAX_TEMPLATE_FILES_BYTES {
        return {kind: "TOO_LARGE", message: "A template's files can add up to 20 MB."};
    }
    return ();
}

# A template's files as listed.
#
# + files - The files in the template's folder
# + return - Each file's name, size and upload date
public isolated function templateFiles(drive:DriveFile[] files) returns TemplateFile[] =>
    from drive:DriveFile file in files
    select {name: file.name, size: file.size, uploadedOn: uploadedOn(file.modifiedTime)};

# An upload time as shown, from Google Drive's date.
#
# + modifiedTime - Drive's RFC 3339 date
# + return - `YYYY-MM-DD HH:mm:ss` in UTC, or an empty string when it can't be read
isolated function uploadedOn(string modifiedTime) returns string {
    string|error shown = documents:uploadedOn(modifiedTime);
    return shown is string ? shown : "";
}

# A template as opened for editing.
#
# + row - The template from the database
# + files - The files in its folder
# + return - The template with its files
public isolated function templateView(database:OnboardingEmailTemplateRow row, drive:DriveFile[] files)
        returns OnboardingEmailTemplateView => {
    id: row.id,
    countryCode: row.countryCode,
    employmentType: row.employmentType,
    subject: row.subject,
    body: row.template,
    cc: addresses(row.cc),
    recruiter: row.recruiter,
    files: templateFiles(files),
    updatedBy: row.updatedBy,
    updatedOn: row.updatedOn,
    version: row.version
};

# A template as listed.
#
# + row - The template's summary from the database
# + fileCount - How many files its folder holds
# + return - The list entry
public isolated function templateListItem(database:OnboardingEmailTemplateSummary row, int fileCount)
        returns OnboardingEmailTemplateListItem => {
    id: row.id,
    countryCode: row.countryCode,
    employmentType: row.employmentType,
    subject: row.subject,
    cc: addresses(row.cc),
    recruiter: row.recruiter,
    fileCount,
    updatedBy: row.updatedBy,
    updatedOn: row.updatedOn
};

# The name of a template's Google Drive folder, e.g. "LK - Permanent". Drive finds the folder by
# its saved link, so the name is only for people browsing the drive.
#
# + countryCode - The template's country code
# + employmentType - The template's employment type
# + return - The folder's name
public isolated function templateFolderName(string countryCode, string employmentType) returns string =>
    string `${countryCode.trim()} - ${employmentType.trim()}`;
