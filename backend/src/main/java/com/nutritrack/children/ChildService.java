package com.nutritrack.children;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.nutritrack.audit.AuditService;
import com.nutritrack.auth.CurrentUser;
import com.nutritrack.locations.LocationScopeService;
import com.nutritrack.screening.FollowUpOutcome;
import com.nutritrack.screening.FollowUpOutcomeRepository;
import com.nutritrack.screening.ScreeningRecord;
import com.nutritrack.screening.ScreeningRecordRepository;
import com.nutritrack.shared.*;
import com.nutritrack.sync.SyncChangeLog;
import com.nutritrack.sync.SyncChangeLogRepository;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.time.LocalDate;
import java.util.*;

@Service
public class ChildService {

    public record RegisterChildRequest(
            String id,
            String permanentChildId,
            String displayName,
            LocalDate dob,
            boolean dobIsEstimated,
            String gender,
            String guardianName,
            String guardianRelation,
            String guardianContact,
            String currentAwcId,
            LocalDate registrationDate,
            String registrationSource,
            String deviceId,
            List<String> acknowledgeDifferentCandidateIds
    ) {}

    public record PatchChildRequest(
            Integer version,
            String displayName,
            LocalDate dob,
            Boolean dobIsEstimated,
            String gender,
            String guardianName,
            String guardianRelation,
            String guardianContact,
            String reason
    ) {}

    public record TransferRequest(String toAwcId, LocalDate effectiveDate, String reason) {}
    public record ArchiveRequest(String reason) {}
    public record AddAliasRequest(String aliasName, String aliasType) {}
    public record MergeRequest(String sourceChildId, String targetChildId, String reason) {}
    public record MergePreview(String sourceChildId, String targetChildId, int screeningsToMove, int followUpsToMove, int aliasesToMove) {}

    private final ChildRepository childRepo;
    private final ChildNameAliasRepository aliasRepo;
    private final ChildLocationHistoryRepository locHistoryRepo;
    private final ChildMergeHistoryRepository mergeRepo;
    private final ScreeningRecordRepository screeningRepo;
    private final FollowUpOutcomeRepository followUpRepo;
    private final IdSequenceRepository seqRepo;
    private final LocationScopeService scopeService;
    private final AuditService auditService;
    private final SyncChangeLogRepository changeLogRepo;
    private final ObjectMapper objectMapper;

    public ChildService(
            ChildRepository childRepo,
            ChildNameAliasRepository aliasRepo,
            ChildLocationHistoryRepository locHistoryRepo,
            ChildMergeHistoryRepository mergeRepo,
            ScreeningRecordRepository screeningRepo,
            FollowUpOutcomeRepository followUpRepo,
            IdSequenceRepository seqRepo,
            LocationScopeService scopeService,
            AuditService auditService,
            SyncChangeLogRepository changeLogRepo,
            ObjectMapper objectMapper
    ) {
        this.childRepo = childRepo;
        this.aliasRepo = aliasRepo;
        this.locHistoryRepo = locHistoryRepo;
        this.mergeRepo = mergeRepo;
        this.screeningRepo = screeningRepo;
        this.followUpRepo = followUpRepo;
        this.seqRepo = seqRepo;
        this.scopeService = scopeService;
        this.auditService = auditService;
        this.changeLogRepo = changeLogRepo;
        this.objectMapper = objectMapper;
    }

    public PageResponse<Child> search(
            CurrentUser user, String q, String awcId, String gender, boolean includeArchived, int page, int size
    ) {
        Set<String> allowedAwcs = scopeService.permittedAwcIds(user.userId(), user.roleCode());
        if (awcId != null) {
            scopeService.assertAwcAccess(user.userId(), user.roleCode(), awcId);
        }
        String normQ = q == null ? "" : TextNormaliser.normaliseName(q);
        String rawQ = q == null ? "" : q.trim().toLowerCase(Locale.ROOT);

        List<Child> candidates = allowedAwcs.isEmpty() && !"ADMINISTRATOR".equals(user.roleCode())
                ? List.of()
                : ("ADMINISTRATOR".equals(user.roleCode())
                        ? childRepo.findAll().stream().filter(c -> c.getMergedIntoChildId() == null).toList()
                        : childRepo.findByCurrentAwcIdInAndMergedIntoChildIdIsNull(allowedAwcs));

        Set<String> aliasMatchIds = new HashSet<>();
        if (!normQ.isEmpty()) {
            for (ChildNameAlias a : aliasRepo.findByNormalisedAliasContaining(normQ)) {
                aliasMatchIds.add(a.getChildId());
            }
        }

        List<Child> filtered = candidates.stream()
                .filter(c -> awcId == null || awcId.equals(c.getCurrentAwcId()))
                .filter(c -> includeArchived || !c.isArchived())
                .filter(c -> gender == null || gender.equalsIgnoreCase(c.getGender()))
                .filter(c -> normQ.isEmpty()
                        || c.getNormalisedName().contains(normQ)
                        || c.getPermanentChildId().toLowerCase(Locale.ROOT).contains(rawQ)
                        || aliasMatchIds.contains(c.getId())
                        || (c.getGuardianNormalisedName() != null && c.getGuardianNormalisedName().contains(normQ)))
                .sorted(Comparator.comparing(Child::getDisplayName, String.CASE_INSENSITIVE_ORDER))
                .toList();

        int safeSize = Math.min(Math.max(size, 1), 100);
        int safePage = Math.max(page, 0);
        int from = Math.min(safePage * safeSize, filtered.size());
        int to = Math.min(from + safeSize, filtered.size());
        int totalPages = (int) Math.ceil((double) filtered.size() / safeSize);
        return new PageResponse<>(filtered.subList(from, to), safePage, safeSize, filtered.size(), totalPages);
    }

    public Child getByIdFollowingMerge(CurrentUser user, String childId) {
        Child c = childRepo.findById(childId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "CHILD_NOT_FOUND", "Child not found."));
        while (c.getMergedIntoChildId() != null) {
            c = childRepo.findById(c.getMergedIntoChildId())
                    .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "CHILD_NOT_FOUND", "Merged child target missing."));
        }
        scopeService.assertAwcAccess(user.userId(), user.roleCode(), c.getCurrentAwcId());
        return c;
    }

    @Transactional
    public Child register(CurrentUser user, RegisterChildRequest req, boolean skipDuplicateCheck) {
        if (req.id() != null && !req.id().isBlank()) {
            Optional<Child> byId = childRepo.findById(req.id());
            if (byId.isPresent()) {
                scopeService.assertAwcAccess(user.userId(), user.roleCode(), byId.get().getCurrentAwcId());
                return byId.get();
            }
        }
        if (req.permanentChildId() != null && !req.permanentChildId().isBlank()) {
            Optional<Child> byPerm = childRepo.findByPermanentChildId(req.permanentChildId());
            if (byPerm.isPresent()) {
                scopeService.assertAwcAccess(user.userId(), user.roleCode(), byPerm.get().getCurrentAwcId());
                return byPerm.get();
            }
        }
        scopeService.assertAwcAccess(user.userId(), user.roleCode(), req.currentAwcId());
        if (req.displayName() == null || req.displayName().isBlank()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "NAME_REQUIRED", "Child name is required.");
        }
        String normName = TextNormaliser.normaliseName(req.displayName());
        if (!skipDuplicateCheck) {
            Set<String> ack = req.acknowledgeDifferentCandidateIds() == null
                    ? Set.of() : new HashSet<>(req.acknowledgeDifferentCandidateIds());
            List<Child> potential = childRepo.findByNormalisedNameAndMergedIntoChildIdIsNull(normName).stream()
                    .filter(c -> c.getCurrentAwcId().equals(req.currentAwcId()))
                    .filter(c -> !ack.contains(c.getId()))
                    .toList();
            if (!potential.isEmpty()) {
                throw new ApiException(
                        HttpStatus.CONFLICT,
                        "DUPLICATE_REVIEW_REQUIRED",
                        "Potential duplicate child found in this AWC; confirm review before registering."
                );
            }
        }

        Instant now = Instant.now();
        Child c = new Child();
        c.setId(req.id() != null && !req.id().isBlank() ? req.id() : UUID.randomUUID().toString());
        c.setPermanentChildId(
                req.permanentChildId() != null && !req.permanentChildId().isBlank()
                        ? req.permanentChildId()
                        : nextServerChildId()
        );
        c.setDisplayName(req.displayName().trim());
        c.setNormalisedName(normName);
        c.setDob(req.dob());
        c.setDobIsEstimated(req.dobIsEstimated());
        c.setGender(req.gender() == null || req.gender().isBlank() ? "UNKNOWN" : req.gender());
        c.setGuardianName(req.guardianName());
        c.setGuardianNormalisedName(req.guardianName() == null ? null : TextNormaliser.normaliseName(req.guardianName()));
        c.setGuardianRelation(req.guardianRelation());
        c.setGuardianContact(req.guardianContact());
        c.setCurrentAwcId(req.currentAwcId());
        c.setRegistrationDate(req.registrationDate() == null ? LocalDate.now() : req.registrationDate());
        c.setRegistrationSource(req.registrationSource() == null ? "FIELD_APP" : req.registrationSource());
        c.setVersion(1);
        c.setCreatedBy(user.userId());
        c.setCreatedDeviceId(req.deviceId() == null || req.deviceId().isBlank() ? "SERVER" : req.deviceId());
        c.setCreatedAt(now);
        c.setUpdatedAt(now);
        childRepo.save(c);

        addAliasInternal(c.getId(), c.getDisplayName(), "CANONICAL", user.userId());
        ChildLocationHistory lh = new ChildLocationHistory();
        lh.setId(UUID.randomUUID().toString());
        lh.setChildId(c.getId());
        lh.setToAwcId(c.getCurrentAwcId());
        lh.setEffectiveDate(c.getRegistrationDate());
        lh.setReason("Initial registration");
        lh.setRecordedBy(user.userId());
        lh.setCreatedAt(now);
        locHistoryRepo.save(lh);

        auditService.record(user.userId(), user.roleCode(), c.getCreatedDeviceId(), "MOBILE_APP",
                "CHILD_CREATED", "CHILD", c.getId(), null, "{\"permanentId\":\"" + c.getPermanentChildId() + "\"}", null);
        logChange("CHILD", c.getId(), c.getCurrentAwcId(), "CREATE");
        return c;
    }

    @Transactional
    public Child registerFromSync(
            CurrentUser user,
            RegisterChildRequest req,
            List<String> extraAliases,
            boolean isArchived,
            String archiveReason
    ) {
        Child c = register(user, req, true);
        if (extraAliases != null) {
            for (String raw : extraAliases) {
                if (raw != null && !raw.isBlank()) {
                    addAliasInternal(c.getId(), raw.trim(), "IMPORT_VARIANT", user.userId());
                }
            }
        }
        if (isArchived && !c.isArchived()) {
            c = setArchived(user, c.getId(), true, archiveReason == null ? "Synced archive state" : archiveReason);
        }
        return c;
    }

    @Transactional
    public Child patch(CurrentUser user, String childId, PatchChildRequest req) {
        Child c = getByIdFollowingMerge(user, childId);
        if (req.version() != null && req.version() != c.getVersion()) {
            throw new ApiException(HttpStatus.CONFLICT, "VERSION_CONFLICT",
                    "This child profile was updated on another device. Refresh and review before saving.");
        }
        int prevVersion = c.getVersion();
        if (req.displayName() != null && !req.displayName().isBlank()) {
            c.setDisplayName(req.displayName().trim());
            c.setNormalisedName(TextNormaliser.normaliseName(req.displayName()));
        }
        if (req.dob() != null) c.setDob(req.dob());
        if (req.dobIsEstimated() != null) c.setDobIsEstimated(req.dobIsEstimated());
        if (req.gender() != null) c.setGender(req.gender());
        if (req.guardianName() != null) {
            c.setGuardianName(req.guardianName());
            c.setGuardianNormalisedName(TextNormaliser.normaliseName(req.guardianName()));
        }
        if (req.guardianRelation() != null) c.setGuardianRelation(req.guardianRelation());
        if (req.guardianContact() != null) c.setGuardianContact(req.guardianContact());
        c.setVersion(prevVersion + 1);
        c.setUpdatedAt(Instant.now());
        childRepo.save(c);
        auditService.record(user.userId(), user.roleCode(), "SERVER", "MOBILE_APP",
                "CHILD_UPDATED", "CHILD", c.getId(),
                "{\"version\":" + prevVersion + "}", "{\"version\":" + c.getVersion() + "}", req.reason());
        logChange("CHILD", c.getId(), c.getCurrentAwcId(), "UPDATE");
        return c;
    }

    @Transactional
    public Child transfer(CurrentUser user, String childId, TransferRequest req) {
        Child c = getByIdFollowingMerge(user, childId);
        scopeService.assertAwcAccess(user.userId(), user.roleCode(), req.toAwcId());
        String fromAwc = c.getCurrentAwcId();
        if (fromAwc.equals(req.toAwcId())) return c;
        c.setCurrentAwcId(req.toAwcId());
        c.setVersion(c.getVersion() + 1);
        c.setUpdatedAt(Instant.now());
        childRepo.save(c);

        ChildLocationHistory lh = new ChildLocationHistory();
        lh.setId(UUID.randomUUID().toString());
        lh.setChildId(c.getId());
        lh.setFromAwcId(fromAwc);
        lh.setToAwcId(req.toAwcId());
        lh.setEffectiveDate(req.effectiveDate() == null ? LocalDate.now() : req.effectiveDate());
        lh.setReason(req.reason());
        lh.setRecordedBy(user.userId());
        lh.setCreatedAt(Instant.now());
        locHistoryRepo.save(lh);

        auditService.record(user.userId(), user.roleCode(), "SERVER", "MOBILE_APP",
                "CHILD_TRANSFERRED", "CHILD", c.getId(), null, "{\"toAwcId\":\"" + req.toAwcId() + "\"}", req.reason());
        logChange("CHILD", c.getId(), req.toAwcId(), "TRANSFER");
        return c;
    }

    @Transactional
    public Child setArchived(CurrentUser user, String childId, boolean archived, String reason) {
        Child c = getByIdFollowingMerge(user, childId);
        c.setArchived(archived);
        c.setArchivedAt(archived ? Instant.now() : null);
        c.setArchivedBy(archived ? user.userId() : null);
        c.setArchiveReason(archived ? reason : null);
        c.setVersion(c.getVersion() + 1);
        c.setUpdatedAt(Instant.now());
        childRepo.save(c);
        auditService.record(user.userId(), user.roleCode(), "SERVER", "WEB_ADMIN",
                archived ? "CHILD_ARCHIVED" : "CHILD_RESTORED", "CHILD", c.getId(), null, null, reason);
        logChange("CHILD", c.getId(), c.getCurrentAwcId(), "ARCHIVE");
        return c;
    }

    public List<ChildNameAlias> listAliases(CurrentUser user, String childId) {
        Child c = getByIdFollowingMerge(user, childId);
        return aliasRepo.findByChildId(c.getId());
    }

    @Transactional
    public ChildNameAlias addAlias(CurrentUser user, String childId, AddAliasRequest req) {
        Child c = getByIdFollowingMerge(user, childId);
        return addAliasInternal(c.getId(), req.aliasName(), req.aliasType() == null ? "MANUAL" : req.aliasType(), user.userId());
    }

    public MergePreview previewMerge(CurrentUser user, String sourceChildId, String targetChildId) {
        Child src = getByIdFollowingMerge(user, sourceChildId);
        Child dst = getByIdFollowingMerge(user, targetChildId);
        if (src.getId().equals(dst.getId())) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "SAME_CHILD", "Source and target must differ.");
        }
        return new MergePreview(
                src.getId(), dst.getId(),
                screeningRepo.findByChildId(src.getId()).size(),
                followUpRepo.findByChildId(src.getId()).size(),
                aliasRepo.findByChildId(src.getId()).size()
        );
    }

    @Transactional
    public ChildMergeHistory merge(CurrentUser user, MergeRequest req) {
        if (req.reason() == null || req.reason().isBlank()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "REASON_REQUIRED", "A merge reason is required.");
        }
        Child src = getByIdFollowingMerge(user, req.sourceChildId());
        Child dst = getByIdFollowingMerge(user, req.targetChildId());
        if (src.getId().equals(dst.getId())) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "SAME_CHILD", "Source and target must differ.");
        }

        List<ScreeningRecord> movedScr = screeningRepo.findByChildId(src.getId());
        for (ScreeningRecord s : movedScr) {
            s.setChildId(dst.getId());
            screeningRepo.save(s);
        }
        List<FollowUpOutcome> srcOutcomes = followUpRepo.findByChildId(src.getId());
        List<String> movedFollowIds = new ArrayList<>();
        for (FollowUpOutcome fo : srcOutcomes) {
            if (followUpRepo.findByChildIdAndCycleId(dst.getId(), fo.getCycleId()).isEmpty()) {
                fo.setChildId(dst.getId());
                followUpRepo.save(fo);
                movedFollowIds.add(fo.getId());
            }
        }
        List<ChildNameAlias> srcAliases = aliasRepo.findByChildId(src.getId());
        List<String> movedAliasIds = new ArrayList<>();
        for (ChildNameAlias a : srcAliases) {
            if (aliasRepo.findByChildIdAndNormalisedAlias(dst.getId(), a.getNormalisedAlias()).isEmpty()) {
                a.setChildId(dst.getId());
                aliasRepo.save(a);
                movedAliasIds.add(a.getId());
            }
        }
        addAliasInternal(dst.getId(), src.getPermanentChildId(), "OLD_CHILD_ID", user.userId());

        src.setMergedIntoChildId(dst.getId());
        src.setArchived(true);
        src.setArchivedAt(Instant.now());
        src.setArchivedBy(user.userId());
        src.setArchiveReason("Merged into " + dst.getPermanentChildId() + ": " + req.reason());
        src.setVersion(src.getVersion() + 1);
        src.setUpdatedAt(Instant.now());
        childRepo.save(src);

        ChildMergeHistory mh = new ChildMergeHistory();
        mh.setId(UUID.randomUUID().toString());
        mh.setSourceChildId(src.getId());
        mh.setTargetChildId(dst.getId());
        mh.setOldPermanentChildId(src.getPermanentChildId());
        mh.setMovedScreeningIdsJson(toJson(movedScr.stream().map(ScreeningRecord::getId).toList()));
        mh.setMovedFollowupIdsJson(toJson(movedFollowIds));
        mh.setMovedAliasIdsJson(toJson(movedAliasIds));
        mh.setReason(req.reason());
        mh.setMergedBy(user.userId());
        mh.setMergedAt(Instant.now());
        mergeRepo.save(mh);

        auditService.record(user.userId(), user.roleCode(), "SERVER", "WEB_ADMIN",
                "CHILD_MERGED", "CHILD", dst.getId(), null, "{\"sourceChildId\":\"" + src.getId() + "\"}", req.reason());
        logChange("CHILD", dst.getId(), dst.getCurrentAwcId(), "MERGE");
        return mh;
    }

    private ChildNameAlias addAliasInternal(String childId, String rawAlias, String aliasType, String actorId) {
        String norm = TextNormaliser.normaliseName(rawAlias);
        return aliasRepo.findByChildIdAndNormalisedAlias(childId, norm).orElseGet(() -> {
            ChildNameAlias a = new ChildNameAlias();
            a.setId(UUID.randomUUID().toString());
            a.setChildId(childId);
            a.setAliasName(rawAlias.trim());
            a.setNormalisedAlias(norm);
            a.setAliasType(aliasType);
            a.setCreatedBy(actorId);
            a.setCreatedAt(Instant.now());
            return aliasRepo.save(a);
        });
    }

    private String nextServerChildId() {
        IdSequence seq = seqRepo.findForUpdate("child_id:SRV").orElseGet(() -> {
            IdSequence fresh = new IdSequence();
            fresh.setScopeKey("child_id:SRV");
            fresh.setLastValue(0);
            fresh.setUpdatedAt(Instant.now());
            return fresh;
        });
        long next = seq.getLastValue() + 1;
        seq.setLastValue(next);
        seq.setUpdatedAt(Instant.now());
        seqRepo.save(seq);
        return String.format("NT-SRV-%04d", next);
    }

    private void logChange(String entityType, String entityId, String awcId, String op) {
        SyncChangeLog log = new SyncChangeLog();
        log.setEntityType(entityType);
        log.setEntityId(entityId);
        log.setAwcId(awcId);
        log.setOperationType(op);
        log.setChangedAt(Instant.now());
        changeLogRepo.save(log);
    }

    private String toJson(Object value) {
        try {
            return objectMapper.writeValueAsString(value);
        } catch (Exception e) {
            return "[]";
        }
    }
}
