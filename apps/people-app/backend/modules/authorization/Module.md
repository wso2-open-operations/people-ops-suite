# Module Overview

This module contains authorization-related functions, types, and constants.  
It provides utilities for handling user permissions, role-based access control (RBAC), and other authorization mechanisms required for secure application logic.

## Careers app

The Careers backend calls the `careers/` endpoints with a client-credentials token (no user). `JwtInterceptor` lets a token through only when its `client_id` equals the `careersAppClientId` setting (blank lets no client in) and the path starts with `careers/`; the request then carries `user-info` of `{email: "client:<client_id>", groups: [CAREERS_APP_GROUP]}`. Any other client gets `403 Unauthorized client!`, and employee sign-ins get `403 Insufficient privileges!` on `careers/` paths.
