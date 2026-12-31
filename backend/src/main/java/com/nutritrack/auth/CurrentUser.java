package com.nutritrack.auth;

import java.util.Set;

public record CurrentUser(
        String userId,
        String staffId,
        String fullName,
        String roleCode,
        Set<String> assignedLocationIds
) {}
