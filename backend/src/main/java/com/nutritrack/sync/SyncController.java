package com.nutritrack.sync;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.nutritrack.auth.CurrentUser;
import com.nutritrack.children.Child;
import com.nutritrack.children.ChildNameAlias;
import com.nutritrack.children.ChildNameAliasRepository;
import com.nutritrack.children.ChildRepository;
import com.nutritrack.children.ChildService;
import com.nutritrack.locations.Location;
import com.nutritrack.locations.LocationRepository;
import com.nutritrack.locations.LocationScopeService;
import com.nutritrack.screening.FollowUpOutcome;
import com.nutritrack.screening.FollowUpOutcomeRepository;
import com.nutritrack.screening.ReferralRecord;
import com.nutritrack.screening.ReferralRecordRepository;
import com.nutritrack.screening.ScreeningRecord;
import com.nutritrack.screening.ScreeningRecordRepository;
import com.nutritrack.screening.ScreeningService;
import com.nutritrack.screening.StatusTransition;
import com.nutritrack.screening.StatusTransitionRepository;
import com.nutritrack.screening.TreatmentRecord;
import com.nutritrack.screening.TreatmentRecordRepository;
import com.nutritrack.shared.ApiException;
import com.nutritrack.shared.TextNormaliser;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.bind.annotation.*;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.*;

@RestController
@RequestMapping("/api/v1/sync")
public class SyncController {

    private static final Logger log = LoggerFactory.getLogger(SyncController.class);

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

    public record SnapshotCounts(int locations, int children, int screenings, int followUpOutcomes) {}

    public record SyncSnapshotResponse(
            String nextCursor,
            SnapshotCounts counts,
            List<Location> locations,
            List<Child> children,
            List<ChildNameAlias> aliases,
            List<ScreeningRecord> screenings,
            List<StatusTransition> transitions,
            List<TreatmentRecord> treatments,
            List<ReferralRecord> referrals,
            List<FollowUpOutcome> followUpOutcomes
    ) {}

    private final SyncIdempotencyKeyRepository idempRepo;
    private final SyncChangeLogRepository changeLogRepo;
    private final LocationRepository locationRepo;
    private final ChildRepository childRepo;
    private final ChildNameAliasRepository aliasRepo;
    private final ScreeningRecordRepository screeningRepo;
    private final StatusTransitionRepository transitionRepo;
    private final TreatmentRecordRepository treatmentRepo;
    private final ReferralRecordRepository referralRepo;
    private final FollowUpOutcomeRepository followUpRepo;
    private final ChildService childService;
    private final ScreeningService screeningService;
    private final LocationScopeService scopeService;
    private final ObjectMapper objectMapper;
    private final TransactionTemplate itemTxTemplate;

    public SyncController(
            SyncIdempotencyKeyRepository idempRepo,
            SyncChangeLogRepository changeLogRepo,
            LocationRepository locationRepo,
            ChildRepository childRepo,
            ChildNameAliasRepository aliasRepo,
            ScreeningRecordRepository screeningRepo,
            StatusTransitionRepository transitionRepo,
            TreatmentRecordRepository treatmentRepo,
            ReferralRecordRepository referralRepo,
            FollowUpOutcomeRepository followUpRepo,
            ChildService childService,
            ScreeningService screeningService,
            LocationScopeService scopeService,
            ObjectMapper objectMapper,
            PlatformTransactionManager txManager
    ) {
        this.idempRepo = idempRepo;
        this.changeLogRepo = changeLogRepo;
        this.locationRepo = locationRepo;
        this.childRepo = childRepo;
        this.aliasRepo = aliasRepo;
        this.screeningRepo = screeningRepo;
        this.transitionRepo = transitionRepo;
        this.treatmentRepo = treatmentRepo;
        this.referralRepo = referralRepo;
        this.followUpRepo = followUpRepo;
        this.childService = childService;
        this.screeningService = screeningService;
        this.scopeService = scopeService;
        this.objectMapper = objectMapper;
        this.itemTxTemplate = new TransactionTemplate(txManager);
        this.itemTxTemplate.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
    }

    @PostMapping("/push")
    @PreAuthorize("hasAnyRole('ADMINISTRATOR', 'SUPERVISOR', 'FIELD_WORKER')")
    public PushBatchResponse push(
            @AuthenticationPrincipal CurrentUser user,
            @RequestBody PushBatchRequest req
    ) {
        List<PushItemResult> results = new ArrayList<>();
        if (req.items() == null) return new PushBatchResponse(results);

        for (PushMutationItem item : req.items()) {
            try {
                PushItemResult res = itemTxTemplate.execute(status -> processItem(user, item));
                results.add(res != null ? res : new PushItemResult(
                        item.idempotencyKey(), "REJECTED", "EMPTY_TX", "Empty sync transaction result."));
            } catch (ApiException ex) {
                String outcome = ex.getStatus().value() == 409 ? "CONFLICT" : "REJECTED";
                results.add(new PushItemResult(item.idempotencyKey(), outcome, ex.getCode(), ex.getMessage()));
            } catch (Exception ex) {
                Throwable root = ex;
                while (root.getCause() != null && root.getCause() != root) {
                    root = root.getCause();
                }
                String safeType = root.getClass().getSimpleName();
                log.warn("Sync push failed entityType={} op={} type={} root={}",
                        item.entityType(), item.operationType(),
                        ex.getClass().getSimpleName(), safeType);
                results.add(new PushItemResult(
                        item.idempotencyKey(), "REJECTED",
                        "ERR_" + safeType,
                        "Unable to apply " + item.entityType() + " (" + safeType + ")."
                ));
            }
        }
        return new PushBatchResponse(results);
    }

    private PushItemResult processItem(CurrentUser user, PushMutationItem item) {
        if (idempRepo.existsById(item.idempotencyKey())) {
            return new PushItemResult(item.idempotencyKey(), "DUPLICATE_IGNORED", null, null);
        }
        try {
            applyMutation(user, item);
        } catch (ApiException ex) {
            throw ex;
        } catch (Exception ex) {
            throw new IllegalArgumentException(ex.getMessage(), ex);
        }
        SyncIdempotencyKey key = new SyncIdempotencyKey();
        key.setIdempotencyKey(item.idempotencyKey());
        key.setDeviceId(item.deviceId() == null ? "UNKNOWN" : item.deviceId());
        key.setUserId(user.userId());
        key.setEndpoint("/api/v1/sync/push");
        key.setResponseStatus(200);
        key.setResponseBodyRef(item.entityId());
        key.setCreatedAt(Instant.now());
        idempRepo.save(key);
        return new PushItemResult(item.idempotencyKey(), "SYNCED", null, null);
    }

    @GetMapping("/pull")
    public PullResponse pull(
            @AuthenticationPrincipal CurrentUser user,
            @RequestParam(required = false) String sinceCursor
    ) {
        long cursor = parseCursor(sinceCursor);
        List<SyncChangeLog> changes = fetchChanges(user, cursor);
        long next = changes.isEmpty() ? cursor : changes.get(changes.size() - 1).getCursorSeq();
        return new PullResponse(String.valueOf(next), changes.size(), changes);
    }

    @GetMapping("/snapshot")
    public SyncSnapshotResponse snapshot(@AuthenticationPrincipal CurrentUser user) {
        boolean isAdmin = "ADMINISTRATOR".equals(user.roleCode());
        Set<String> allowedAwcs = scopeService.permittedAwcIds(user.userId(), user.roleCode());

        List<Location> locations = isAdmin
                ? locationRepo.findByTypeOrderByNameAsc("AWC")
                : locationRepo.findAllById(allowedAwcs);

        List<Child> children = isAdmin
                ? childRepo.findAll()
                : (allowedAwcs.isEmpty()
                        ? List.of()
                        : childRepo.findByCurrentAwcIdInAndMergedIntoChildIdIsNull(allowedAwcs));
        List<String> childIds = children.stream().map(Child::getId).toList();

        List<ChildNameAlias> aliases = childIds.isEmpty() ? List.of() : aliasRepo.findByChildIdIn(childIds);
        List<ScreeningRecord> screenings = childIds.isEmpty() ? List.of() : screeningRepo.findByChildIdIn(childIds);
        List<String> scrIds = screenings.stream().map(ScreeningRecord::getId).toList();
        List<StatusTransition> transitions = childIds.isEmpty() ? List.of() : transitionRepo.findByChildIdIn(childIds);
        List<TreatmentRecord> treatments = scrIds.isEmpty() ? List.of() : treatmentRepo.findByScreeningRecordIdIn(scrIds);
        List<ReferralRecord> referrals = scrIds.isEmpty() ? List.of() : referralRepo.findByScreeningRecordIdIn(scrIds);
        List<FollowUpOutcome> followUps = childIds.isEmpty() ? List.of() : followUpRepo.findByChildIdIn(childIds);

        List<SyncChangeLog> allChanges = fetchChanges(user, 0L);
        long nextCursor = allChanges.isEmpty() ? 0L : allChanges.get(allChanges.size() - 1).getCursorSeq();

        return new SyncSnapshotResponse(
                String.valueOf(nextCursor),
                new SnapshotCounts(locations.size(), children.size(), screenings.size(), followUps.size()),
                locations,
                children,
                aliases,
                screenings,
                transitions,
                treatments,
                referrals,
                followUps
        );
    }

    private void applyMutation(CurrentUser user, PushMutationItem item) throws Exception {
        JsonNode p = objectMapper.readTree(item.payloadJson() == null ? "{}" : item.payloadJson());
        switch (item.entityType()) {
            case "CHILD" -> applyChildMutation(user, item, p);
            case "SCREENING" -> {
                if ("CREATE".equals(item.operationType())) {
                    String awcId = text(p, "awcId");
                    ensureCustomAwcIfAdmin(user, awcId, text(p, "awcName"));
                    screeningService.createFromSync(user, text(p, "childId"), new ScreeningService.SyncScreeningRequest(
                            item.entityId(),
                            awcId,
                            text(p, "cycleId"),
                            text(p, "screeningYear"),
                            text(p, "visitType"),
                            date(p, "screeningDate"),
                            text(p, "screeningDatePrecision"),
                            text(p, "screeningMonthLabel"),
                            text(p, "reportedAgeRaw"),
                            dec(p, "heightCm"),
                            dec(p, "weightKg"),
                            dec(p, "muacCm"),
                            dec(p, "headCircumferenceCm"),
                            text(p, "sdScoreRaw"),
                            text(p, "bilateralPittingOedema"),
                            text(p, "classification"),
                            text(p, "immunizationStatus"),
                            text(p, "defectsAtBirthCode"),
                            text(p, "deficienciesCode"),
                            text(p, "diseasesCode"),
                            text(p, "developmentalDelaysCode"),
                            text(p, "otherObservations"),
                            text(p, "treatmentGiven"),
                            text(p, "treatmentDescription"),
                            text(p, "isReferred"),
                            text(p, "referredLocationRaw"),
                            text(p, "feedbackStatus"),
                            text(p, "remarks"),
                            text(p, "sourceType"),
                            p.path("isSuperseded").asBoolean(false),
                            text(p, "supersedesRecordId"),
                            text(p, "correctionReason"),
                            item.idempotencyKey(),
                            item.deviceId()
                    ));
                }
            }
            case "FOLLOW_UP_OUTCOME" -> {
                String awcId = text(p, "awcId");
                ensureCustomAwcIfAdmin(user, awcId, text(p, "awcName"));
                screeningService.upsertOutcomeFromSync(
                        user,
                        text(p, "childId"),
                        awcId,
                        text(p, "cycleId"),
                        text(p, "outcome"),
                        text(p, "screeningRecordId"),
                        date(p, "outcomeDate"),
                        text(p, "notes")
                );
            }
            default -> {
                // Unsupported mutation types are acknowledged safely.
            }
        }
    }

    private void applyChildMutation(CurrentUser user, PushMutationItem item, JsonNode p) {
        switch (item.operationType()) {
            case "CREATE" -> {
                String awcId = text(p, "currentAwcId");
                ensureCustomAwcIfAdmin(user, awcId, text(p, "awcName"));
                List<String> aliases = new ArrayList<>();
                JsonNode aliasNode = p.get("aliases");
                if (aliasNode != null && aliasNode.isArray()) {
                    for (JsonNode a : aliasNode) {
                        if (a != null && !a.isNull() && !a.asText().isBlank()) {
                            aliases.add(a.asText());
                        }
                    }
                }
                childService.registerFromSync(user, new ChildService.RegisterChildRequest(
                        item.entityId(),
                        text(p, "permanentChildId"),
                        text(p, "displayName"),
                        date(p, "dob"),
                        p.path("dobIsEstimated").asBoolean(false),
                        text(p, "gender"),
                        text(p, "guardianName"),
                        text(p, "guardianRelation"),
                        text(p, "guardianContact"),
                        awcId,
                        date(p, "registrationDate"),
                        text(p, "registrationSource") == null ? "FIELD_APP" : text(p, "registrationSource"),
                        item.deviceId(),
                        List.of()
                ), aliases, p.path("isArchived").asBoolean(false), text(p, "archiveReason"));
            }
            case "UPDATE" -> childService.patch(user, item.entityId(), new ChildService.PatchChildRequest(
                    p.has("expectedVersion") ? p.get("expectedVersion").asInt()
                            : (p.has("version") ? p.get("version").asInt() : null),
                    text(p, "displayName"),
                    date(p, "dob"),
                    p.has("dobIsEstimated") ? p.get("dobIsEstimated").asBoolean() : null,
                    text(p, "gender"),
                    text(p, "guardianName"),
                    text(p, "guardianRelation"),
                    text(p, "guardianContact"),
                    text(p, "reason")
            ));
            case "TRANSFER" -> {
                String toAwcId = text(p, "toAwcId");
                ensureCustomAwcIfAdmin(user, toAwcId, text(p, "toAwcName"));
                childService.transfer(user, item.entityId(), new ChildService.TransferRequest(
                        toAwcId,
                        date(p, "effectiveDate"),
                        text(p, "reason")
                ));
            }
            case "ARCHIVE" -> childService.setArchived(user, item.entityId(), true, text(p, "reason"));
            case "RESTORE" -> childService.setArchived(user, item.entityId(), false, text(p, "reason"));
            default -> {
                // No-op for unknown child ops.
            }
        }
    }

    private void ensureCustomAwcIfAdmin(CurrentUser user, String awcId, String awcName) {
        if (awcId == null || awcId.isBlank() || locationRepo.existsById(awcId)) {
            return;
        }
        if (!"ADMINISTRATOR".equals(user.roleCode())) {
            return; // Non-admins cannot create new AWCs via sync; assertAwcAccess will deny.
        }
        Instant now = Instant.now();
        Location loc = new Location();
        loc.setId(awcId);
        loc.setType("AWC");
        String label = (awcName == null || awcName.isBlank()) ? awcId : awcName.trim();
        loc.setName(label);
        loc.setNormalisedName(TextNormaliser.normaliseAwc(label));
        loc.setActive(true);
        loc.setCreatedAt(now);
        loc.setUpdatedAt(now);
        locationRepo.save(loc);
    }

    private List<SyncChangeLog> fetchChanges(CurrentUser user, long cursor) {
        if ("ADMINISTRATOR".equals(user.roleCode())) {
            return changeLogRepo.findByCursorSeqGreaterThanOrderByCursorSeqAsc(cursor);
        }
        Set<String> allowed = scopeService.permittedAwcIds(user.userId(), user.roleCode());
        return allowed.isEmpty()
                ? List.of()
                : changeLogRepo.findByCursorSeqGreaterThanAndAwcIdInOrderByCursorSeqAsc(cursor, allowed);
    }

    private long parseCursor(String raw) {
        if (raw == null || raw.isBlank()) return 0L;
        try {
            return Long.parseLong(raw);
        } catch (NumberFormatException ignored) {
            return 0L;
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
