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
import people.drive;

import ballerina/lang.regexp;

# The address onboarding emails are sent from. Left empty, the People App still starts and only
# sending an onboarding email fails.
public configurable string onboardingEmailFrom = "";

# The Careers app's address, for the link to a candidate's Documents step. Left empty, an onboarding
# email can't use `<!-- [DOCUMENTS_LINK] -->`.
public configurable string careersAppUrl = "";

# The ID of the Drive folder that holds each template's folder of attachments. Left empty, the People App
# still starts and only the template file calls fail.
public configurable string templatesDriveId = "";

# The ID of the Drive folder that holds each new joiner's folder of uploaded documents. Left empty, the People
# App still starts and only the document calls fail.
public configurable string documentsDriveId = "";

# A placeholder in a template: an HTML comment holding a name in brackets, such as
# `<!-- [FIRST_NAME] -->`. Being a comment, an unfilled one stays hidden in the body, but not in
# the subject, so every one must be filled.
final regexp:RegExp PLACEHOLDER = re `<!--\s*\[([A-Z_]+)\]\s*-->`;

# One email address: no spaces or separators, and a dot in its domain.
final regexp:RegExp EMAIL_ADDRESS = re `[^\s@,;<>"]+@[^\s@,;<>"]+\.[^\s@,;<>"]+`;

# Build a new joiner's onboarding email from their country and employment type's template.
#
# Names go into the HTML body escaped, as the candidate typed them on their application, and
# into the subject as plain text on one line. A placeholder the People App doesn't fill is an
# error, so a typo never reaches the joiner as raw markup.
#
# + joiner - The new joiner the email is for
# + template - Their country and employment type's template
# + files - The files in the template's folder, attached as they are
# + year - The current year, for the body's footer
# + careersUrl - The Careers app's address, for `<!-- [DOCUMENTS_LINK] -->`
# + return - The filled-in email, or an error naming a placeholder that can't be filled
public isolated function composeEmail(ats:NewJoiner joiner, database:OnboardingEmailTemplate template,
        drive:DriveFile[] files, int year, string careersUrl = careersAppUrl) returns OnboardingEmail|error {
    map<string> values = {
        "FIRST_NAME": joiner.firstName.trim(),
        "LAST_NAME": joiner.lastName.trim(),
        "YEAR": year.toString()
    };
    // With no address, the placeholder stays unfilled and `fill` names it.
    if careersUrl.trim() != "" {
        values["DOCUMENTS_LINK"] = documentsLink(careersUrl, joiner.candidateVacancyId);
    }
    return {
        candidateVacancyId: joiner.candidateVacancyId,
        to: joiner.personalEmail.trim(),
        cc: copiedAddresses(template.cc, template.recruiter),
        subject: check fill(template.subject, values.cloneReadOnly(), false),
        body: check fill(template.template, values.cloneReadOnly(), true),
        attachments: from drive:DriveFile file in files
            select {name: file.name, size: file.size}
    };
}

# The link to a candidate's Documents step in the Careers app.
#
# + careersUrl - The Careers app's address, with or without a trailing slash
# + candidateVacancyId - The candidate's application
# + return - The link
public isolated function documentsLink(string careersUrl, int candidateVacancyId) returns string {
    string base = re `/+$`.replace(careersUrl.trim(), "");
    return string `${base}/applications/${candidateVacancyId}#documents`;
}

# The sent onboarding email as the new joiner sees it in the Careers app: the subject, the body and the names of
# the files attached. To and cc are left out, since cc names People Ops staff.
#
# + sent - The email as it was sent
# + return - What the Careers app shows
public isolated function candidateOnboardingEmail(OnboardingEmail sent) returns CandidateOnboardingEmail => {
    subject: sent.subject,
    body: sent.body,
    attachments: from OnboardingAttachment attachment in sent.attachments
        select attachment.name
};

# Each hiring country's name by its code, from the active hiring locations. A country with a blank name is left out.
#
# + countries - The hiring countries
# + return - The names, keyed by upper-case code
public isolated function countryNames(database:HiringCountry[] countries) returns map<string> {
    map<string> names = {};
    foreach database:HiringCountry country in countries {
        string name = country.name.trim();
        if name != "" {
            names[country.code.trim().toUpperAscii()] = name;
        }
    }
    return names;
}

# The name of a new joiner's offer country, for showing it as "Sri Lanka (LK)".
#
# + joiner - The new joiner
# + names - Hiring country names by code, from `countryNames`
# + return - The name, or () when the offer has no country or no active hiring location has its code
public isolated function offerCountryName(ats:NewJoiner joiner, map<string> names) returns string? {
    string? code = joiner.offerCountry;
    return code is () ? () : names[code.trim().toUpperAscii()];
}

# Why a new joiner has no onboarding email, for the People Ops screen.
#
# + countryCode - The offer's country, or () when it has none
# + employmentType - The job requisition's employment type, or "" when it has none
# + return - The reason, in a sentence
public isolated function missingTemplateMessage(string? countryCode, string employmentType) returns string {
    if countryCode is () || countryCode.trim() == "" {
        return "The offer has no country, so no onboarding email can be chosen.";
    }
    if employmentType.trim() == "" {
        return "The job requisition has no employment type, so no onboarding email can be chosen.";
    }
    return string `There's no onboarding email for ${countryCode} ${employmentType} offers yet.`;
}

# Fill every placeholder in a template's text.
#
# + text - Subject or body, with placeholders
# + values - Value for each placeholder name
# + html - Whether the text is HTML, so values are escaped, rather than a one-line subject
# + return - The filled-in text, or an error naming the first placeholder with no value
isolated function fill(string text, map<string> & readonly values, boolean html) returns string|error {
    foreach regexp:Groups groups in PLACEHOLDER.findAllGroups(text) {
        string name = placeholderName(groups);
        if !values.hasKey(name) {
            return error(string `The onboarding email template has [${name}], which the People App can't fill in`);
        }
    }
    return PLACEHOLDER.replaceAll(text, isolated function(regexp:Groups groups) returns string {
        string value = values[placeholderName(groups)] ?: "";
        return html ? escapeHtml(value) : oneLine(value);
    });
}

# The name inside a matched placeholder.
#
# + groups - A placeholder match
# + return - The name between the brackets
isolated function placeholderName(regexp:Groups groups) returns string {
    regexp:Span? name = groups[1];
    return name is regexp:Span ? name.substring() : "";
}

# Text made safe to place in HTML.
#
# + value - Plain text
# + return - The text with HTML's special characters escaped
isolated function escapeHtml(string value) returns string {
    string escaped = re `&`.replaceAll(value, "&amp;");
    escaped = re `<`.replaceAll(escaped, "&lt;");
    escaped = re `>`.replaceAll(escaped, "&gt;");
    escaped = re `"`.replaceAll(escaped, "&quot;");
    return re `'`.replaceAll(escaped, "&#39;");
}

# Text kept on one line, for a subject.
#
# + value - Plain text
# + return - The text with each line break replaced by a space
isolated function oneLine(string value) returns string => re `[\r\n]`.replaceAll(value, " ");

# The addresses in a template's cc.
#
# + cc - Addresses separated by commas or semicolons, or ()
# + return - Each address, trimmed, without empty entries
isolated function addresses(string? cc) returns string[] {
    if cc is () {
        return [];
    }
    return from string part in re `[,;]`.split(cc)
        let string address = part.trim()
        where address != ""
        select address;
}

# The addresses an onboarding email is copied to: the template's cc, then its recruiter. An address
# repeated in another spelling of its case is kept once, as first written.
#
# + cc - The template's cc, or ()
# + recruiter - The template's recruiter, or ()
# + return - Each address once
isolated function copiedAddresses(string? cc, string? recruiter) returns string[] {
    string[] all = addresses(cc);
    if recruiter is string && recruiter.trim() != "" {
        all.push(recruiter.trim());
    }
    string[] seen = [];
    string[] result = [];
    foreach string address in all {
        string key = address.toLowerAscii();
        if seen.indexOf(key) is () {
            seen.push(key);
            result.push(address);
        }
    }
    return result;
}

# Check HR's draft of an onboarding email and tidy it for saving: the subject trimmed, and each
# cc address trimmed, with blank entries dropped.
#
# + draft - The draft as HR sent it
# + return - The tidied draft, or an error saying what to fix
public isolated function checkDraft(OnboardingEmailDraft draft) returns OnboardingEmailDraft|error {
    string subject = draft.subject.trim();
    if subject == "" {
        return error("The subject can't be empty.");
    }
    // A line break in a subject could add mail headers, such as a Bcc.
    if re `[\r\n]`.find(subject) is regexp:Span {
        return error("Keep the subject on one line.");
    }
    if draft.body.trim() == "" {
        return error("The email can't be empty.");
    }
    string[] cc = from string entry in draft.cc
        let string address = entry.trim()
        where address != ""
        select address;
    foreach string address in cc {
        if !EMAIL_ADDRESS.isFullMatch(address) {
            return error(string `"${address}" isn't an email address.`);
        }
    }
    return {subject, body: draft.body, cc};
}

# An onboarding email with HR's draft in it. To and the attachments stay as built, from the ATS
# and the template's folder.
#
# + email - The email built from the template
# + draft - HR's checked draft
# + return - The email with the draft's subject, body and cc
public isolated function withDraft(OnboardingEmail email, OnboardingEmailDraft draft) returns OnboardingEmail => {
    candidateVacancyId: email.candidateVacancyId,
    to: email.to,
    cc: draft.cc,
    subject: draft.subject,
    body: draft.body,
    attachments: email.attachments
};

# The key a template's recruiter is looked up by: the template's country and employment type, as
# `database:getOnboardingEmailRecruiters` keys them.
#
# + countryCode - The template's country code, as a new joiner's offer country is
# + employmentType - The template's employment type
# + return - The key, such as `LK|Permanent`
public isolated function templateKey(string? countryCode, string employmentType) returns string =>
    string `${countryCode ?: ""}|${employmentType}`;

# Whether the caller may work on a new joiner: an admin on any, a recruiter on those whose
# template names them.
#
# + isAdmin - Whether the caller is a People Ops admin
# + isRecruiter - Whether the caller is in the recruitment group
# + callerEmail - The caller's email
# + recruiter - The recruiter the joiner's template names, or () when it has none
# + return - True when the caller may work on the new joiner
public isolated function canHandle(boolean isAdmin, boolean isRecruiter, string callerEmail, string? recruiter)
        returns boolean {
    if isAdmin {
        return true;
    }
    return isRecruiter && recruiter is string && sameEmail(callerEmail, recruiter);
}

# The new joiners whose template names the caller as its recruiter.
#
# + joiners - New joiners
# + recruiters - Each template's recruiter, by `templateKey`
# + callerEmail - The caller's email
# + return - The joiners the caller is the recruiter of, in the same order
public isolated function handledBy(ats:NewJoiner[] joiners, map<string> recruiters, string callerEmail)
        returns ats:NewJoiner[] {
    return from ats:NewJoiner joiner in joiners
        let string? countryCode = joiner.offerCountry
        where countryCode is string
        let string? recruiter = recruiters[templateKey(countryCode, joiner.employmentType)]
        where canHandle(false, true, callerEmail, recruiter)
        select joiner;
}

# Whether two email addresses are the same, ignoring case and surrounding spaces.
#
# + a - An email address
# + b - Another email address
# + return - True when they are the same
isolated function sameEmail(string a, string b) returns boolean => a.trim().toLowerAscii() == b.trim().toLowerAscii();
