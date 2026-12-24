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

# The Google account the People App reads and writes Drive files as: an OAuth client and the
# account's refresh token.
public type DriveConfig record {|
    # OAuth client ID
    string clientId;
    # OAuth client secret
    string clientSecret;
    # Refresh token of the account. Needs the scope https://www.googleapis.com/auth/drive, so it
    # can reach folders made by hand when an environment is set up.
    string refreshToken;
|};

# A file directly inside a Drive folder, as the People App shows it.
public type DriveFile record {|
    # Drive's ID for the file
    string id;
    # The name as shown. A Google Docs, Sheets, Slides or Drawings file is read as a PDF, so ".pdf"
    # is added unless the name already ends in it.
    string name;
    # Size in bytes; 0 for the Google formats, which Drive gives no size for
    int size;
    # The file's content type, or application/octet-stream when Drive has none; application/pdf for
    # the Google formats
    string contentType;
    # When its content last changed, as Drive's RFC 3339 text, e.g. "2026-12-20T10:00:00.000Z"
    string modifiedTime;
    # Whether it is one of the Google formats, read by exporting it as a PDF
    boolean exported;
|};

# One file as Drive lists it.
type ListedFile record {
    # File ID
    string id;
    # File name
    string name;
    # Drive's MIME type, e.g. application/pdf or application/vnd.google-apps.document
    string mimeType?;
    # Size in bytes, as text; absent for the Google formats and folders
    string size?;
    # Last change, RFC 3339
    string modifiedTime?;
};

# One page of a folder listing.
type FileList record {
    # The files on this page
    ListedFile[] files?;
    # Where the next page starts; absent on the last page
    string nextPageToken?;
};
