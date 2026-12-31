package com.nutritrack.config;

import com.nutritrack.audit.AuditService;
import com.nutritrack.auth.CurrentUser;
import com.nutritrack.shared.ApiException;
import com.nutritrack.shared.ErrorResponse;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

@RestControllerAdvice
public class GlobalExceptionHandler {

    private static final Logger log = LoggerFactory.getLogger(GlobalExceptionHandler.class);
    private final AuditService auditService;

    public GlobalExceptionHandler(AuditService auditService) {
        this.auditService = auditService;
    }

    @ExceptionHandler(ApiException.class)
    public ResponseEntity<ErrorResponse> handleApi(ApiException ex) {
        String cid = UUID.randomUUID().toString();
        if (ex.getStatus() == HttpStatus.FORBIDDEN) {
            recordDenied(ex.getCode(), cid);
        }
        return ResponseEntity.status(ex.getStatus()).body(new ErrorResponse(
                Instant.now(),
                ex.getStatus().value(),
                ex.getCode(),
                ex.getMessage(),
                cid,
                List.of()
        ));
    }

    @ExceptionHandler(MethodArgumentNotValidException.class)
    public ResponseEntity<ErrorResponse> handleValidation(MethodArgumentNotValidException ex) {
        String cid = UUID.randomUUID().toString();
        List<ErrorResponse.FieldViolation> fields = ex.getBindingResult().getFieldErrors().stream()
                .map(fe -> new ErrorResponse.FieldViolation(fe.getField(), fe.getDefaultMessage()))
                .toList();
        return ResponseEntity.badRequest().body(new ErrorResponse(
                Instant.now(), 400, "VALIDATION_FAILED",
                "One or more fields are invalid.",
                cid, fields
        ));
    }

    @ExceptionHandler(AccessDeniedException.class)
    public ResponseEntity<ErrorResponse> handleAccessDenied(AccessDeniedException ex) {
        String cid = UUID.randomUUID().toString();
        recordDenied("ACCESS_DENIED", cid);
        return ResponseEntity.status(HttpStatus.FORBIDDEN).body(new ErrorResponse(
                Instant.now(), 403, "ACCESS_DENIED",
                "You do not have permission to perform this action.",
                cid, List.of()
        ));
    }

    private void recordDenied(String code, String correlationId) {
        try {
            Authentication auth = SecurityContextHolder.getContext().getAuthentication();
            if (auth != null && auth.getPrincipal() instanceof CurrentUser u) {
                auditService.record(u.userId(), u.roleCode(), "SERVER", "SYNC",
                        "ACCESS_DENIED", "SECURITY", correlationId, null, "{\"code\":\"" + code + "\"}", null);
            }
        } catch (Exception ignored) {
            // Never fail a 403 response if audit persistence fails.
        }
    }

    @ExceptionHandler(Exception.class)
    public ResponseEntity<ErrorResponse> handleUnexpected(Exception ex) {
        String cid = UUID.randomUUID().toString();
        // Zero child PII or raw payload logging — log correlationId and exception class only.
        log.error("Unhandled error correlationId={} type={}", cid, ex.getClass().getSimpleName());
        return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR).body(new ErrorResponse(
                Instant.now(), 500, "INTERNAL_ERROR",
                "An unexpected error occurred. Reference: " + cid,
                cid, List.of()
        ));
    }
}
