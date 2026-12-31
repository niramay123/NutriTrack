package com.nutritrack.sync;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.nutritrack.auth.CurrentUser;
import com.nutritrack.children.ChildService;
import com.nutritrack.locations.LocationScopeService;
import com.nutritrack.screening.ScreeningService;
import com.nutritrack.shared.ApiException;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.*;

@RestController
@RequestMapping("/api/v1/sync")
public class SyncController {

    public record PushMutationItem(
            String idempotencyKey,
            String deviceId,
            String entityType,
            String entityId,
            String operationType,
            String payloadJson
    ) {}

    public record PushBatchRequest(List<PushMutationItem> items) {}

    public record PushItemResult(
            String idempotencyKey,
            String outcome, // SYNCED | DUPLICATE_IGNORED | CONFLICT | REJECTED
            String errorCode,
            String errorSummary
    ) {}

    public record PushBatchResponse(List<PushItemResult> results) {}

    public record PullResponse(String nextCursor, int appliedCount, List<SyncChangeLog> changes) {}

    private final SyncIdempotencyKeyRepository idempRepo;
    private final SyncChangeLogRepository changeLogRepo;
    private final ChildService childService;
    private final ScreeningService screeningService;
    private final LocationScopeService scopeService;
    private final ObjectMapper objectMapper;

    public SyncController(
            SyncIdempotencyKeyRepository idempRepo,
            SyncChangeLogRepository changeLogRepo,
            ChildService childService,
            ScreeningService screeningService,
            LocationScopeService scopeService,
            ObjectMapper objectMapper
    ) {
        this.idempRepo = idempRepo;
        this.changeLogRepo = changeLogRepo;
        this.childService = childService;
        this.screeningService = screeningService;
        this.scopeService = scopeService;
        this.objectMapper = objectMapper;
    }

    @PostMapping("/push")
    @PreAuthorize("hasAnyRole('ADMINISTRATOR', 'SUPERVISOR', 'FIELD_WORKER')")
    @Transactional
    public PushBatchResponse push(
            @AuthenticationPrincipal CurrentUser user,
            @RequestBody PushBatchRequest req
    ) {
        List<PushItemResult> results = new ArrayList<>();
        if (req.items() == null) return new PushBatchResponse(results);

        for (PushMutationItem item : req.items()) {
            if (idempRepo.existsById(item.idempotencyKey())) {
                results.add(new PushItemResult(item.idempotencyKey(), "DUPLICATE_IGNORED", null, null));
                continue;
            }
            try {
                applyMutation(user, item);
                SyncIdempotencyKey key = new SyncIdempotencyKey();
                key.setIdempotencyKey(item.idempotencyKey());
                key.setDeviceId(item.deviceId() == null ? "UNKNOWN" : item.deviceId());
                key.setUserId(user.userId());
                key.setEndpoint("/api/v1/sync/push");
                key.setResponseStatus(200);
                key.setResponseBodyRef(item.entityId());
                key.setCreatedAt(Instant.now());
                idempRepo.save(key);
                results.add(new PushItemResult(item.idempotencyKey(), "SYNCED", null, null));
            } catch (ApiException ex) {
                String outcome = ex.getStatus().value() == 409 ? "CONFLICT" : "REJECTED";
                results.add(new PushItemResult(item.idempotencyKey(), outcome, ex.getCode(), ex.getMessage()));
            } catch (Exception ex) {
                results.add(new PushItemResult(
                        item.idempotencyKey(), "REJECTED", "INVALID_PAYLOAD",
                        "Unable to parse mutation payload safely."
                ));
            }
        }
        return new PushBatchResponse(results);
    }

    @GetMapping("/pull")
    public PullResponse pull(
            @AuthenticationPrincipal CurrentUser user,
            @RequestParam(required = false) String sinceCursor
    ) {
        long cursor = 0L;
        if (sinceCursor != null && !sinceCursor.isBlank()) {
            try {
                cursor = Long.parseLong(sinceCursor);
            } catch (NumberFormatException ignored) {
                cursor = 0L;
            }
        }
        List<SyncChangeLog> changes;
        if ("ADMINISTRATOR".equals(user.roleCode())) {
            changes = changeLogRepo.findByCursorSeqGreaterThanOrderByCursorSeqAsc(cursor);
        } else {
            Set<String> allowed = scopeService.permittedAwcIds(user.userId(), user.roleCode());
            changes = allowed.isEmpty()
                    ? List.of()
                    : changeLogRepo.findByCursorSeqGreaterThanAndAwcIdInOrderByCursorSeqAsc(cursor, allowed);
        }
        long next = changes.isEmpty() ? cursor : changes.get(changes.size() - 1).getCursorSeq();
        return new PullResponse(String.valueOf(next), changes.size(), changes);
    }

    private void applyMutation(CurrentUser user, PushMutationItem item) throws Exception {
        JsonNode p = objectMapper.readTree(item.payloadJson() == null ? "{}" : item.payloadJson());
        switch (item.entityType()) {
            case "CHILD" -> {
                if ("CREATE".equals(item.operationType())) {
                    childService.register(user, new ChildService.RegisterChildRequest(
                            item.entityId(),
                            text(p, "permanentChildId"),
                            text(p, "displayName"),
                            date(p, "dob"),
                            p.path("dobIsEstimated").asBoolean(false),
                            text(p, "gender"),
                            text(p, "guardianName"),
                            text(p, "guardianRelation"),
                            text(p, "guardianContact"),
                            text(p, "currentAwcId"),
                            date(p, "registrationDate"),
                            "FIELD_APP",
                            item.deviceId(),
                            List.of()
                    ), true); // duplicate confirmation already performed on device offline
                } else if ("UPDATE".equals(item.operationType())) {
                    childService.patch(user, item.entityId(), new ChildService.PatchChildRequest(
                            p.has("version") ? p.get("version").asInt() : null,
                            text(p, "displayName"),
                            date(p, "dob"),
                            p.has("dobIsEstimated") ? p.get("dobIsEstimated").asBoolean() : null,
                            text(p, "gender"),
                            text(p, "guardianName"),
                            text(p, "guardianRelation"),
                            text(p, "guardianContact"),
                            text(p, "reason")
                    ));
                }
            }
            case "SCREENING" -> {
                if ("CREATE".equals(item.operationType())) {
                    screeningService.create(user, text(p, "childId"), new ScreeningService.CreateScreeningRequest(
                            item.entityId(),
                            text(p, "awcId"),
                            text(p, "cycleId"),
                            text(p, "screeningYear"),
                            text(p, "visitType"),
                            date(p, "screeningDate"),
                            text(p, "screeningDatePrecision"),
                            text(p, "screeningMonthLabel"),
                            dec(p, "heightCm"),
                            dec(p, "weightKg"),
                            dec(p, "muacCm"),
                            dec(p, "headCircumferenceCm"),
                            text(p, "sdScoreRaw"),
                            text(p, "bilateralPittingOedema"),
                            text(p, "classification"),
                            text(p, "immunizationStatus"),
                            text(p, "treatmentGiven"),
                            text(p, "treatmentDescription"),
                            text(p, "isReferred"),
                            text(p, "referredLocationRaw"),
                            text(p, "remarks"),
                            item.idempotencyKey(),
                            item.deviceId()
                    ));
                }
            }
            default -> {
                // Other mutation types acknowledged safely in Phase 9 baseline.
            }
        }
    }

    private String text(JsonNode node, String field) {
        JsonNode v = node.get(field);
        return (v == null || v.isNull()) ? null : v.asText();
    }

    private LocalDate date(JsonNode node, String field) {
        String s = text(node, field);
        return (s == null || s.isBlank()) ? null : LocalDate.parse(s.substring(0, Math.min(10, s.length())));
    }

    private BigDecimal dec(JsonNode node, String field) {
        JsonNode v = node.get(field);
        return (v == null || v.isNull()) ? null : v.decimalValue();
    }
}
