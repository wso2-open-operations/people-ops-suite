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

# The new joiner's documents step: where it stands.
public const NOT_OPEN = "NOT_OPEN";
public const NOT_STARTED = "NOT_STARTED";
public const IN_PROGRESS = "IN_PROGRESS";
public const READY = "READY";
public const VERIFIED = "VERIFIED";

# The largest file, and the most files, a new joiner can upload.
public const MAX_FILE_BYTES = 10485760;
# The base64 of the largest file: 4 characters for each 3 bytes, rounded up.
public const MAX_FILE_BASE64_LENGTH = 13981016;
public const MAX_FILES = 30;

public const VERIFIED_MESSAGE = "These documents have been verified and can't be changed";
public const BUSY_MESSAGE = "These documents are being changed. Try again in a moment.";
public const NOT_OPEN_MESSAGE = "The documents step isn't open yet";
public const FILE_TYPE_MESSAGE = "Upload a PDF, JPG, PNG, DOCX or XLSX file";
public const FILE_SIZE_MESSAGE = "Each file can be up to 10 MB";
public const FILE_COUNT_MESSAGE = "You can upload up to 30 files";

# An emergency contact.
#
# + name - Full name
# + relationship - Relationship to the joiner
# + mobile - Mobile number
# + telephone - Telephone number, when there is one
public type EmergencyContact record {|
    string name;
    string relationship;
    string mobile;
    string? telephone = ();
|};

# A new joiner's personal details. A partial save leaves required fields empty.
#
# + title - Title, e.g. `Ms`
# + firstName - First name
# + lastName - Last name
# + fullName - Full name
# + nicOrPassport - NIC or passport number
# + dob - Date of birth, `yyyy-MM-dd`
# + gender - Gender
# + nationality - Nationality
# + personalPhone - Personal phone number
# + residentNumber - Resident phone number
# + addressLine1 - Address line 1
# + addressLine2 - Address line 2
# + city - City
# + stateOrProvince - State or province
# + postalCode - Postal code
# + country - Country
# + emergencyContacts - Emergency contacts, at most four
public type PersonalDetails record {|
    string title = "";
    string firstName = "";
    string lastName = "";
    string fullName = "";
    string nicOrPassport = "";
    string dob = "";
    string gender = "";
    string nationality = "";
    string? personalPhone = ();
    string? residentNumber = ();
    string? addressLine1 = ();
    string? addressLine2 = ();
    string? city = ();
    string? stateOrProvince = ();
    string? postalCode = ();
    string? country = ();
    EmergencyContact[] emergencyContacts = [];
|};

# An uploaded file.
#
# + name - File name
# + size - Size in bytes
# + uploadedOn - Upload time, `YYYY-MM-DD HH:mm:ss` (UTC)
public type DocumentFile record {|
    string name;
    int size;
    string uploadedOn;
|};

# What the candidate sees of the documents step.
#
# + status - One of the status constants
# + personalDetails - The saved details, if any
# + files - The uploaded files
public type CandidateDocuments record {|
    string status;
    PersonalDetails? personalDetails;
    DocumentFile[] files;
|};

# What HR sees of the documents step.
#
# + verifiedBy - Who verified the documents
# + verifiedOn - When they were verified
# + recruiter - The joiner's recruiter
public type NewJoinerDocuments record {|
    *CandidateDocuments;
    string? verifiedBy;
    string? verifiedOn;
    string? recruiter;
|};

# A file that is over `MAX_FILE_BYTES`, told apart from one that is not base64 at all.
public type FileTooLargeError distinct error;

# A request body that is over the limit it was read against, told apart from a stream that failed.
public type BodyTooLargeError distinct error;
