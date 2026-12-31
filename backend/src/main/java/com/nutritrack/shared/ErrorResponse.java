package com.nutritrack.shared;

import java.time.Instant;
import java.util.List;

public record ErrorResponse(
        Instant timestamp,
        int status,
        String code,
        String message,
        String correlationId,
        List<FieldViolation> fieldErrors
) {
    public record FieldViolation(String field, String message) {}
}
