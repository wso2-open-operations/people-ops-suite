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

# Where the onboarding email's attachments are kept: a private Azure Blob container.
public type OnboardingStorageConfig record {|
    # Blob service address, e.g. https://<account>.blob.core.windows.net
    string baseUrl;
    # Container holding the files, e.g. onboarding-templates
    string container;
    # SAS token for that container. The onboarding files need read and list permission only; the
    # candidates' documents also need write and delete
    string sasToken;
|};

# A file in the onboarding storage.
public type StoredFile record {|
    # Full name in the container, e.g. "LK/Permanent/HR profiles template.docx"
    string path;
    # The name after its folder, e.g. "HR profiles template.docx"
    string name;
    # Size in bytes
    int size;
    # Content type Azure keeps for the file, or application/octet-stream when it has none
    string contentType;
    # When it was last changed, as Azure's Last-Modified text (e.g. "Sat, 20 Dec 2026 10:00:00 GMT"),
    # or "" when the listing has none
    string lastModified;
|};
