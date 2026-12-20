// Copyright (c) 2025 WSO2 LLC. (https://www.wso2.com).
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

# Check permissions.
#
# + requiredRoles - Required Role list
# + userRoles - Roles list, The user has
# + return - Allow or not
public isolated function checkPermissions(string[] requiredRoles, string[] userRoles) returns boolean {
    if userRoles.length() == 0 && requiredRoles.length() > 0 {
        return false;
    }

    // An unconfigured role is not a role anyone holds. Without this, a blank entry in
    // Config.toml would be matched by any user whose group list happened to contain an
    // empty string, granting the privilege by accident.
    if requiredRoles.some(role => role.trim() == "") {
        return false;
    }

    final string[] & readonly userRolesReadOnly = userRoles.cloneReadOnly();
    return requiredRoles.every(role => userRolesReadOnly.indexOf(role) !is ());
}

# Whether the request path is under careers/, the only paths the Careers app may call.
#
# + path - Request path segments
# + return - True for a careers path
public isolated function isCareersPath(string[] path) returns boolean {
    return path.length() > 0 && path[0] == CAREERS_PATH_ROOT;
}

# Whether a client-credentials token's client ID is the Careers app's. An unset (blank)
# configured client ID matches no one, including a token with a blank client ID.
#
# + clientId - Client ID in the token
# + configuredClientId - Client ID of the Careers app, from configuration
# + return - True when the token is the Careers app's
public isolated function isCareersClient(string clientId, string configuredClientId) returns boolean {
    return configuredClientId.trim() != "" && clientId == configuredClientId;
}

# Whether a client-credentials payload names a user. A user token that failed the user
# payload conversion (for example, one without groups) can land on the client path, and
# it carries an email claim that a real client-credentials token never has.
#
# + clientInfo - Payload read as a client-credentials token
# + return - True when the payload carries an email claim
public isolated function namesAUser(ClientCredentialJwtPayload clientInfo) returns boolean {
    return clientInfo.hasKey("email");
}
