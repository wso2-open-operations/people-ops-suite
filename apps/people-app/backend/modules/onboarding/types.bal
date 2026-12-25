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
import people.database;

# A file the onboarding email attaches.
public type OnboardingAttachment record {|
    # File name, as the joiner sees it
    string name;
    # Size in bytes
    int size;
|};

# The onboarding email for one new joiner, filled in as it would be sent.
public type OnboardingEmail record {|
    # ATS application ID of the new joiner
    int candidateVacancyId;
    # The joiner's personal email, or "" when the ATS has none
    string to;
    # Addresses copied on the email
    string[] cc;
    # Subject line, plain text
    string subject;
    # HTML body
    string body;
    # The files attached, from the template's Google Drive folder
    OnboardingAttachment[] attachments;
|};

# What HR can change in a new joiner's onboarding email before sending it.
public type OnboardingEmailDraft record {|
    # Subject line, plain text on one line
    string subject;
    # HTML body
    string body;
    # Addresses copied on the email
    string[] cc;
|};


# Where the onboarding email shown for a new joiner comes from.
public enum OnboardingEmailStatus {
    # Built from the template; nothing is saved
    TEMPLATE,
    # HR's saved draft
    DRAFT,
    # Sent; it can't be changed
    SENT
}

# A new joiner's onboarding email as the People Ops screen shows it.
public type OnboardingEmailView record {|
    *OnboardingEmail;
    # Whether it is built from the template, HR's draft, or what was sent
    OnboardingEmailStatus status;
    # Who sent it, once sent
    string? sentBy;
    # When it was sent, "yyyy-MM-dd HH:mm:ss" in UTC, once sent
    string? sentOn;
    # Debug mode: the addresses every People App email goes to instead; empty when it is off
    string[] debugRecipients;
|};

# The onboarding email a new joiner was sent, as the Careers app shows it to them. The addresses are left out.
public type CandidateOnboardingEmail record {|
    # Subject line, plain text
    string subject;
    # HTML body, as sent
    string body;
    # The names of the files attached
    string[] attachments;
|};

# What HR edits in an onboarding email template.
public type OnboardingEmailTemplateContent record {|
    # Subject line, plain text on one line
    string subject;
    # HTML body, with placeholders
    string body;
    # Addresses copied on the email
    string[] cc;
    # Work email of the recruiter responsible, or () for none
    string? recruiter = ();
|};

# A new onboarding email template.
public type NewOnboardingEmailTemplate record {|
    # Offer country code, for example "LK"
    string countryCode;
    # Employment type from the job requisition
    string employmentType;
    *OnboardingEmailTemplateContent;
|};

# A change to an onboarding email template.
public type OnboardingEmailTemplateChange record {|
    # The version the editor opened, so a change made meanwhile isn't overwritten
    string version;
    *OnboardingEmailTemplateContent;
|};

# A template's subject and body to preview.
public type TemplatePreviewRequest record {|
    # Subject line, with placeholders
    string subject;
    # HTML body, with placeholders
    string body;
|};

# A template filled in with sample values.
public type TemplatePreview record {|
    # Subject line, plain text
    string subject;
    # HTML body
    string body;
|};

# A file attached by a template.
public type TemplateFile record {|
    # File name
    string name;
    # Size in bytes
    int size;
    # When it was uploaded
    string uploadedOn;
|};

# An onboarding email template as listed.
public type OnboardingEmailTemplateListItem record {|
    # Template ID
    int id;
    # Offer country code
    string countryCode;
    # Employment type
    string employmentType;
    # Subject line
    string subject;
    # Addresses copied on the email
    string[] cc;
    # Recruiter's work email, or ()
    string? recruiter;
    # Number of files attached
    int fileCount;
    # Email of the admin who last changed it
    string updatedBy;
    # When it was last changed, to the second, in UTC
    string updatedOn;
|};

# An onboarding email template as opened for editing.
public type OnboardingEmailTemplateView record {|
    # Template ID
    int id;
    # Offer country code
    string countryCode;
    # Employment type
    string employmentType;
    # Subject line
    string subject;
    # HTML body, with placeholders
    string body;
    # Addresses copied on the email
    string[] cc;
    # Recruiter's work email, or ()
    string? recruiter;
    # Files the template attaches
    TemplateFile[] files;
    # Email of the admin who last changed it
    string updatedBy;
    # When it was last changed, to the second, in UTC
    string updatedOn;
    # Opaque version, sent back with a change
    string version;
|};

# A country and employment type whose new joiners have no template.
public type MissingTemplate record {|
    # Offer country code
    string countryCode;
    # Employment type
    string employmentType;
    # New joiners waiting for it
    int waiting;
    # Whether the country is a hiring location in the People App
    boolean hasLocation;
|};

# What a new template can be made for.
public type OnboardingEmailTemplateChoices record {|
    # Countries of the hiring locations, each with its location's name, sorted by name
    database:HiringCountry[] countries;
    # Employment types to choose from
    string[] employmentTypes;
    # Pairs with new joiners waiting and no template
    MissingTemplate[] missing;
    # New joiners with no country or employment type
    int unplaced;
|};

# Why a file can't be uploaded.
public type UploadProblem record {|
    # What is wrong
    "EXISTS"|"TOO_LARGE" kind;
    # Said to the user
    string message;
|};
