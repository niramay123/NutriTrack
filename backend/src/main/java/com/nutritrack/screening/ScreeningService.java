package com.nutritrack.screening;

import com.nutritrack.audit.AuditService;
import com.nutritrack.auth.CurrentUser;
import com.nutritrack.children.Child;
import com.nutritrack.children.ChildRepository;
import com.nutritrack.children.ChildService;
import com.nutritrack.locations.LocationScopeService;
import com.nutritrack.shared.ApiException;
import com.nutritrack.shared.CycleDateUtils;
import com.nutritrack.shared.TransitionEngine;
import com.nutritrack.sync.SyncChangeLog;
import com.nutritrack.sync.SyncChangeLogRepository;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.*;

@Service
public class ScreeningService {

    public record CreateScreeningRequest(
            String id,
            String awcId,
            String cycleId,
            String screeningYear,
            String visitType,
            LocalDate screeningDate,
            String screeningDatePrecision,
            String screeningMonthLabel,
            BigDecimal heightCm,
            BigDecimal weightKg,
            BigDecimal muacCm,
            BigDecimal headCircumferenceCm,
            String sdScoreRaw,
            String bilateralPittingOedema,
            String classification,
            String immunizationStatus,
            String treatmentGiven,
            String treatmentDescription,
            String isReferred,
            String referredLocationRaw,
            String remarks,
            String clientMutationId,
            String deviceId
    ) {}

    public record SyncScreeningRequest(
            String id,
            String awcId,
            String cycleId,
            String screeningYear,
            String visitType,
            LocalDate screeningDate,
            String screeningDatePrecision,
            String screeningMonthLabel,
            String reportedAgeRaw,
            BigDecimal heightCm,
            BigDecimal weightKg,
            BigDecimal muacCm,
            BigDecimal headCircumferenceCm,
            String sdScoreRaw,
            String bilateralPittingOedema,
            String classification,
            String immunizationStatus,
            String defectsAtBirthCode,
            String deficienciesCode,
            String diseasesCode,
            String developmentalDelaysCode,
            String otherObservations,
            String treatmentGiven,
            String treatmentDescription,
            String isReferred,
            String referredLocationRaw,
            String feedbackStatus,
            String remarks,
            String sourceType,
            boolean isSuperseded,
            String supersedesRecordId,
            String correctionReason,
            String clientMutationId,
            String deviceId
    ) {}

    public record CorrectScreeningRequest(
            BigDecimal heightCm,
            BigDecimal weightKg,
            BigDecimal muacCm,
            BigDecimal headCircumferenceCm,
            String sdScoreRaw,
            String classification,
            String remarks,
            String reason
    ) {}

    public record FollowUpOutcomeRequest(String awcId, String outcome, String notes) {}

    public record FollowUpQueueItem(
            String childId,
            String permanentChildId,
            String displayName,
            String awcId,
            String latestClassification,
            String outcome
    ) {}

    public record TransitionMatrixResponse(
            String metricUnit,
            Map<String, Integer> countsByCode,
            int improved,
            int deteriorated,
            int unchanged,
            int nonComparable,
            int comparableTotal
    ) {}

    private final ScreeningRecordRepository screeningRepo;
    private final StatusTransitionRepository transitionRepo;
    private final FollowUpOutcomeRepository followUpRepo;
    private final TreatmentRecordRepository treatmentRepo;
    private final ReferralRecordRepository referralRepo;
    private final ChildRepository childRepo;
    private final ChildService childService;
    private final LocationScopeService scopeService;
    private final AuditService auditService;
    private final SyncChangeLogRepository changeLogRepo;

    public ScreeningService(
            ScreeningRecordRepository screeningRepo,
            StatusTransitionRepository transitionRepo,
            FollowUpOutcomeRepository followUpRepo,
            TreatmentRecordRepository treatmentRepo,
            ReferralRecordRepository referralRepo,
            ChildRepository childRepo,
            ChildService childService,
            LocationScopeService scopeService,
            AuditService auditService,
            SyncChangeLogRepository changeLogRepo
    ) {
        this.screeningRepo = screeningRepo;
        this.transitionRepo = transitionRepo;
        this.followUpRepo = followUpRepo;
        this.treatmentRepo = treatmentRepo;
        this.referralRepo = referralRepo;
        this.childRepo = childRepo;
        this.childService = childService;
        this.scopeService = scopeService;
        this.auditService = auditService;
        this.changeLogRepo = changeLogRepo;
    }

    public List<ScreeningRecord> history(CurrentUser user, String childId, boolean includeSuperseded) {
        Child c = childService.getByIdFollowingMerge(user, childId);
        return includeSuperseded
                ? screeningRepo.findByChildIdOrderByScreeningDateDescCreatedAtDesc(c.getId())
                : screeningRepo.findByChildIdAndIsSupersededFalseOrderByScreeningDateDescCreatedAtDesc(c.getId());
    }

    @Transactional
    public ScreeningRecord create(CurrentUser user, String childId, CreateScreeningRequest req) {
        Child c = childService.getByIdFollowingMerge(user, childId);
        String mutId = (req.clientMutationId() == null || req.clientMutationId().isBlank())
                ? UUID.randomUUID().toString()
                : req.clientMutationId();
        Optional<ScreeningRecord> existing = screeningRepo.findByClientMutationId(mutId);
        if (existing.isPresent()) {
            return existing.get();
        }
        String awcId = req.awcId() == null ? c.getCurrentAwcId() : req.awcId();
        scopeService.assertAwcAccess(user.userId(), user.roleCode(), awcId);

        if (req.classification() == null || req.classification().isBlank()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "CLASSIFICATION_REQUIRED",
                    "Human-confirmed nutritional classification is required.");
        }

        LocalDate scrDate = req.screeningDate() == null ? LocalDate.now() : req.screeningDate();
        String precision = "MONTH".equalsIgnoreCase(req.screeningDatePrecision()) ? "MONTH" : "DAY";
        String monthLabel = "MONTH".equals(precision)
                ? (req.screeningMonthLabel() != null && !req.screeningMonthLabel().isBlank()
                        ? req.screeningMonthLabel()
                        : CycleDateUtils.monthLabel(scrDate))
                : null;
        String year = req.screeningYear() == null || req.screeningYear().isBlank() ? "2026-27" : req.screeningYear();
        String visitType = req.visitType() == null || req.visitType().isBlank()
                ? CycleDateUtils.visitTypeForDate(scrDate)
                : req.visitType();
        String cycleId = req.cycleId() == null || req.cycleId().isBlank()
                ? CycleDateUtils.cycleIdForYearAndDate(year, scrDate)
                : req.cycleId();

        List<ScreeningRecord> priorActive =
                screeningRepo.findByChildIdAndIsSupersededFalseOrderByScreeningDateDescCreatedAtDesc(c.getId());
        ScreeningRecord previous = priorActive.isEmpty() ? null : priorActive.get(0);

        Instant now = Instant.now();
        ScreeningRecord rec = new ScreeningRecord();
        rec.setId(req.id() != null && !req.id().isBlank() ? req.id() : UUID.randomUUID().toString());
        rec.setChildId(c.getId());
        rec.setAwcId(awcId);
        rec.setCycleId(cycleId);
        rec.setScreeningYear(year);
        rec.setVisitType(visitType);
        rec.setScreeningDate(scrDate);
        rec.setScreeningDatePrecision(precision);
        rec.setScreeningMonthLabel(monthLabel);
        rec.setHeightCm(req.heightCm());
        rec.setWeightKg(req.weightKg());
        rec.setMuacCm(req.muacCm());
        rec.setHeadCircumferenceCm(req.headCircumferenceCm());
        rec.setSdScoreRaw(req.sdScoreRaw());
        rec.setBilateralPittingOedema(req.bilateralPittingOedema() == null ? "UNKNOWN" : req.bilateralPittingOedema());
        rec.setClassification(req.classification());
        rec.setClassificationConfirmedBy(user.userId());
        rec.setClassificationConfirmedAt(now);
        rec.setImmunizationStatus(req.immunizationStatus() == null ? "UNKNOWN" : req.immunizationStatus());
        rec.setRemarks(req.remarks());
        rec.setSourceType("FIELD_APP");
        rec.setClientMutationId(mutId);
        rec.setCreatedBy(user.userId());
        rec.setCreatedDeviceId(req.deviceId() == null || req.deviceId().isBlank() ? "SERVER" : req.deviceId());
        rec.setCreatedAt(now);
        screeningRepo.save(rec);

        recordTransition(c.getId(), previous, rec, now);

        if (req.treatmentGiven() != null) {
            TreatmentRecord tr = new TreatmentRecord();
            tr.setId(UUID.randomUUID().toString());
            tr.setScreeningRecordId(rec.getId());
            tr.setTreatmentGiven(req.treatmentGiven());
            tr.setDescription(req.treatmentDescription());
            tr.setCreatedBy(user.userId());
            tr.setCreatedAt(now);
            treatmentRepo.save(tr);
        }
        if (req.isReferred() != null || req.referredLocationRaw() != null) {
            ReferralRecord rr = new ReferralRecord();
            rr.setId(UUID.randomUUID().toString());
            rr.setScreeningRecordId(rec.getId());
            rr.setIsReferred(req.isReferred() == null ? "UNKNOWN" : req.isReferred());
            rr.setReferredLocationRaw(req.referredLocationRaw());
            rr.setCreatedBy(user.userId());
            rr.setCreatedAt(now);
            referralRepo.save(rr);
        }

        upsertOutcome(c.getId(), awcId, cycleId, "COMPLETED", rec.getId(), scrDate, null, user.userId());
        auditService.record(user.userId(), user.roleCode(), rec.getCreatedDeviceId(), "MOBILE_APP",
                "SCREENING_CREATED", "SCREENING", rec.getId(), null, "{\"classification\":\"" + rec.getClassification() + "\"}", null);
        logChange("SCREENING", rec.getId(), awcId, "CREATE");
        return rec;
    }

    @Transactional
    public ScreeningRecord createFromSync(CurrentUser user, String childId, SyncScreeningRequest req) {
        if (req.id() != null && !req.id().isBlank()) {
            Optional<ScreeningRecord> byId = screeningRepo.findById(req.id());
            if (byId.isPresent()) {
                scopeService.assertAwcAccess(user.userId(), user.roleCode(), byId.get().getAwcId());
                return byId.get();
            }
        }
        String mutId = (req.clientMutationId() == null || req.clientMutationId().isBlank())
                ? UUID.randomUUID().toString()
                : req.clientMutationId();
        Optional<ScreeningRecord> byMut = screeningRepo.findByClientMutationId(mutId);
        if (byMut.isPresent()) {
            scopeService.assertAwcAccess(user.userId(), user.roleCode(), byMut.get().getAwcId());
            return byMut.get();
        }

        Child c = childService.getByIdFollowingMerge(user, childId);
        String awcId = (req.awcId() == null || req.awcId().isBlank()) ? c.getCurrentAwcId() : req.awcId();
        scopeService.assertAwcAccess(user.userId(), user.roleCode(), awcId);

        if (req.classification() == null || req.classification().isBlank()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "CLASSIFICATION_REQUIRED",
                    "Human-confirmed nutritional classification is required.");
        }

        LocalDate scrDate = req.screeningDate() == null ? LocalDate.now() : req.screeningDate();
        String precision = "MONTH".equalsIgnoreCase(req.screeningDatePrecision()) ? "MONTH" : "DAY";
        String monthLabel = "MONTH".equals(precision)
                ? (req.screeningMonthLabel() != null && !req.screeningMonthLabel().isBlank()
                        ? req.screeningMonthLabel()
                        : CycleDateUtils.monthLabel(scrDate))
                : null;
        String year = req.screeningYear() == null || req.screeningYear().isBlank() ? "2026-27" : req.screeningYear();
        String visitType = req.visitType() == null || req.visitType().isBlank()
                ? CycleDateUtils.visitTypeForDate(scrDate)
                : req.visitType();
        String cycleId = req.cycleId() == null || req.cycleId().isBlank()
                ? CycleDateUtils.cycleIdForYearAndDate(year, scrDate)
                : req.cycleId();

        List<ScreeningRecord> priorActive =
                screeningRepo.findByChildIdAndIsSupersededFalseOrderByScreeningDateDescCreatedAtDesc(c.getId());
        ScreeningRecord previous = priorActive.stream()
                .filter(s -> !s.getScreeningDate().isAfter(scrDate))
                .findFirst()
                .orElse(null);

        Instant now = Instant.now();
        ScreeningRecord rec = new ScreeningRecord();
        rec.setId(req.id() != null && !req.id().isBlank() ? req.id() : UUID.randomUUID().toString());
        rec.setChildId(c.getId());
        rec.setAwcId(awcId);
        rec.setCycleId(cycleId);
        rec.setScreeningYear(year);
        rec.setVisitType(visitType);
        rec.setScreeningDate(scrDate);
        rec.setScreeningDatePrecision(precision);
        rec.setScreeningMonthLabel(monthLabel);
        rec.setReportedAgeRaw(req.reportedAgeRaw());
        rec.setHeightCm(req.heightCm());
        rec.setWeightKg(req.weightKg());
        rec.setMuacCm(req.muacCm());
        rec.setHeadCircumferenceCm(req.headCircumferenceCm());
        rec.setSdScoreRaw(req.sdScoreRaw());
        rec.setBilateralPittingOedema(req.bilateralPittingOedema() == null ? "UNKNOWN" : req.bilateralPittingOedema());
        rec.setClassification(req.classification());
        rec.setClassificationConfirmedBy(user.userId());
        rec.setClassificationConfirmedAt(now);
        rec.setImmunizationStatus(req.immunizationStatus() == null ? "UNKNOWN" : req.immunizationStatus());
        rec.setDefectsAtBirthCode(req.defectsAtBirthCode());
        rec.setDeficienciesCode(req.deficienciesCode());
        rec.setDiseasesCode(req.diseasesCode());
        rec.setDevelopmentalDelaysCode(req.developmentalDelaysCode());
        rec.setOtherObservations(req.otherObservations());
        rec.setRemarks(req.remarks());
        rec.setSourceType(req.sourceType() == null || req.sourceType().isBlank() ? "FIELD_APP" : req.sourceType());
        rec.setSuperseded(req.isSuperseded());
        rec.setSupersedesRecordId(req.supersedesRecordId());
        rec.setCorrectionReason(req.correctionReason());
        rec.setClientMutationId(mutId);
        rec.setCreatedBy(user.userId());
        rec.setCreatedDeviceId(req.deviceId() == null || req.deviceId().isBlank() ? "SERVER" : req.deviceId());
        rec.setCreatedAt(now);
        screeningRepo.save(rec);

        if (!rec.isSuperseded()) {
            recordTransition(c.getId(), previous, rec, now);
            upsertOutcome(c.getId(), awcId, cycleId, "COMPLETED", rec.getId(), scrDate, null, user.userId());
        }

        if ((req.treatmentGiven() != null && !"UNKNOWN".equals(req.treatmentGiven()))
                || (req.treatmentDescription() != null && !req.treatmentDescription().isBlank())) {
            TreatmentRecord tr = new TreatmentRecord();
            tr.setId(UUID.randomUUID().toString());
            tr.setScreeningRecordId(rec.getId());
            tr.setTreatmentGiven(req.treatmentGiven() == null ? "YES" : req.treatmentGiven());
            tr.setDescription(req.treatmentDescription());
            tr.setCreatedBy(user.userId());
            tr.setCreatedAt(now);
            treatmentRepo.save(tr);
        }
        if ((req.isReferred() != null && !"UNKNOWN".equals(req.isReferred()))
                || (req.referredLocationRaw() != null && !req.referredLocationRaw().isBlank())
                || (req.feedbackStatus() != null && !req.feedbackStatus().isBlank())) {
            ReferralRecord rr = new ReferralRecord();
            rr.setId(UUID.randomUUID().toString());
            rr.setScreeningRecordId(rec.getId());
            rr.setIsReferred(req.isReferred() == null ? "UNKNOWN" : req.isReferred());
            rr.setReferredLocationRaw(req.referredLocationRaw());
            rr.setFeedbackStatus(req.feedbackStatus());
            rr.setCreatedBy(user.userId());
            rr.setCreatedAt(now);
            referralRepo.save(rr);
        }

        auditService.record(user.userId(), user.roleCode(), rec.getCreatedDeviceId(), "SYNC",
                "SCREENING_CREATED", "SCREENING", rec.getId(), null, "{\"classification\":\"" + rec.getClassification() + "\"}", null);
        logChange("SCREENING", rec.getId(), awcId, "CREATE");
        return rec;
    }

    @Transactional
    public FollowUpOutcome upsertOutcomeFromSync(
            CurrentUser user,
            String childId,
            String awcId,
            String cycleId,
            String outcome,
            String screeningRecordId,
            LocalDate outcomeDate,
            String notes
    ) {
        Child c = childService.getByIdFollowingMerge(user, childId);
        String resolvedAwc = (awcId == null || awcId.isBlank()) ? c.getCurrentAwcId() : awcId;
        scopeService.assertAwcAccess(user.userId(), user.roleCode(), resolvedAwc);
        FollowUpOutcome existing = followUpRepo.findByChildIdAndCycleId(c.getId(), cycleId).orElse(null);
        // Never downgrade a COMPLETED outcome linked to a screening record back to PENDING.
        if (existing != null && "COMPLETED".equals(existing.getOutcome()) && "PENDING".equals(outcome)) {
            return existing;
        }
        String linkedScr = screeningRecordId != null ? screeningRecordId
                : (existing != null ? existing.getScreeningRecordId() : null);
        FollowUpOutcome saved = upsertOutcome(
                c.getId(), resolvedAwc, cycleId,
                outcome == null || outcome.isBlank() ? "PENDING" : outcome,
                linkedScr, outcomeDate == null ? LocalDate.now() : outcomeDate,
                notes, user.userId()
        );
        logChange("FOLLOW_UP_OUTCOME", saved.getId(), resolvedAwc, "UPDATE");
        return saved;
    }

    @Transactional
    public ScreeningRecord correct(CurrentUser user, String screeningId, CorrectScreeningRequest req) {
        if (req.reason() == null || req.reason().isBlank()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "REASON_REQUIRED", "A correction reason is required.");
        }
        ScreeningRecord old = screeningRepo.findById(screeningId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "SCREENING_NOT_FOUND", "Screening record not found."));
        scopeService.assertAwcAccess(user.userId(), user.roleCode(), old.getAwcId());
        if (old.isSuperseded()) {
            throw new ApiException(HttpStatus.CONFLICT, "ALREADY_SUPERSEDED", "This screening record has already been superseded.");
        }

        old.setSuperseded(true);
        screeningRepo.save(old);

        Instant now = Instant.now();
        ScreeningRecord next = new ScreeningRecord();
        next.setId(UUID.randomUUID().toString());
        next.setChildId(old.getChildId());
        next.setAwcId(old.getAwcId());
        next.setCycleId(old.getCycleId());
        next.setScreeningYear(old.getScreeningYear());
        next.setVisitType(old.getVisitType());
        next.setScreeningDate(old.getScreeningDate());
        next.setScreeningDatePrecision(old.getScreeningDatePrecision());
        next.setScreeningMonthLabel(old.getScreeningMonthLabel());
        next.setHeightCm(req.heightCm() != null ? req.heightCm() : old.getHeightCm());
        next.setWeightKg(req.weightKg() != null ? req.weightKg() : old.getWeightKg());
        next.setMuacCm(req.muacCm() != null ? req.muacCm() : old.getMuacCm());
        next.setHeadCircumferenceCm(req.headCircumferenceCm() != null ? req.headCircumferenceCm() : old.getHeadCircumferenceCm());
        next.setSdScoreRaw(req.sdScoreRaw() != null ? req.sdScoreRaw() : old.getSdScoreRaw());
        next.setBilateralPittingOedema(old.getBilateralPittingOedema());
        next.setClassification(req.classification() != null ? req.classification() : old.getClassification());
        next.setClassificationConfirmedBy(user.userId());
        next.setClassificationConfirmedAt(now);
        next.setImmunizationStatus(old.getImmunizationStatus());
        next.setRemarks(req.remarks() != null ? req.remarks() : old.getRemarks());
        next.setSourceType("CORRECTION");
        next.setSupersedesRecordId(old.getId());
        next.setCorrectionReason(req.reason());
        next.setClientMutationId(UUID.randomUUID().toString());
        next.setCreatedBy(user.userId());
        next.setCreatedDeviceId("SERVER");
        next.setCreatedAt(now);
        screeningRepo.save(next);

        ScreeningRecord prevBeforeOld = screeningRepo
                .findByChildIdAndIsSupersededFalseOrderByScreeningDateDescCreatedAtDesc(old.getChildId())
                .stream()
                .filter(s -> !s.getId().equals(next.getId()))
                .filter(s -> !s.getScreeningDate().isAfter(next.getScreeningDate()))
                .findFirst()
                .orElse(null);
        recordTransition(old.getChildId(), prevBeforeOld, next, now);

        auditService.record(user.userId(), user.roleCode(), "SERVER", "WEB_ADMIN",
                "SCREENING_CORRECTED", "SCREENING", next.getId(),
                "{\"supersedes\":\"" + old.getId() + "\"}",
                "{\"classification\":\"" + next.getClassification() + "\"}",
                req.reason());
        logChange("SCREENING", next.getId(), next.getAwcId(), "UPDATE");
        return next;
    }

    public List<FollowUpQueueItem> followUpQueue(CurrentUser user, String awcId, String cycleId, String outcomeFilter) {
        scopeService.assertAwcAccess(user.userId(), user.roleCode(), awcId);
        List<Child> children = childRepo.findByCurrentAwcIdInAndMergedIntoChildIdIsNull(List.of(awcId))
                .stream().filter(c -> !c.isArchived()).toList();
        Map<String, String> outcomes = new HashMap<>();
        for (FollowUpOutcome f : followUpRepo.findByAwcIdAndCycleId(awcId, cycleId)) {
            outcomes.put(f.getChildId(), f.getOutcome());
        }
        List<FollowUpQueueItem> items = new ArrayList<>();
        for (Child c : children) {
            List<ScreeningRecord> hist = screeningRepo
                    .findByChildIdAndIsSupersededFalseOrderByScreeningDateDescCreatedAtDesc(c.getId());
            String cls = hist.isEmpty() ? "NOT_ASSESSED" : hist.get(0).getClassification();
            String outcome = outcomes.getOrDefault(c.getId(), "PENDING");
            if (outcomeFilter != null && !outcomeFilter.equalsIgnoreCase(outcome)) continue;
            items.add(new FollowUpQueueItem(c.getId(), c.getPermanentChildId(), c.getDisplayName(), awcId, cls, outcome));
        }
        items.sort(Comparator.comparingInt(this::queueRank).thenComparing(FollowUpQueueItem::displayName));
        return items;
    }

    @Transactional
    public FollowUpOutcome recordOutcome(CurrentUser user, String childId, String cycleId, FollowUpOutcomeRequest req) {
        Child c = childService.getByIdFollowingMerge(user, childId);
        String awcId = req.awcId() == null ? c.getCurrentAwcId() : req.awcId();
        scopeService.assertAwcAccess(user.userId(), user.roleCode(), awcId);
        if ("COMPLETED".equalsIgnoreCase(req.outcome())) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "USE_SCREENING_FOR_COMPLETED",
                    "Completed follow-ups must be linked to a saved screening record.");
        }
        FollowUpOutcome saved = upsertOutcome(c.getId(), awcId, cycleId, req.outcome(), null, LocalDate.now(), req.notes(), user.userId());
        auditService.record(user.userId(), user.roleCode(), "SERVER", "MOBILE_APP",
                "FOLLOW_UP_OUTCOME_RECORDED", "FOLLOW_UP_OUTCOME", saved.getId(), null, "{\"outcome\":\"" + saved.getOutcome() + "\"}", null);
        logChange("FOLLOW_UP_OUTCOME", saved.getId(), awcId, "UPDATE");
        return saved;
    }

    public TransitionMatrixResponse transitionMatrix(CurrentUser user, String screeningYear, String visitType, String awcId) {
        Set<String> resolved = scopeService.permittedAwcIds(user.userId(), user.roleCode());
        if (awcId != null) {
            scopeService.assertAwcAccess(user.userId(), user.roleCode(), awcId);
            resolved = Set.of(awcId);
        }
        final Set<String> allowed = resolved;
        List<ScreeningRecord> active = allowed.isEmpty() && !"ADMINISTRATOR".equals(user.roleCode())
                ? List.of()
                : screeningRepo.findAll().stream()
                        .filter(s -> !s.isSuperseded())
                        .filter(s -> "ADMINISTRATOR".equals(user.roleCode()) && awcId == null || allowed.contains(s.getAwcId()))
                        .filter(s -> screeningYear == null || screeningYear.equals(s.getScreeningYear()))
                        .filter(s -> visitType == null || visitType.equals(s.getVisitType()))
                        .toList();

        Map<String, Integer> matrix = new LinkedHashMap<>();
        int improved = 0, deteriorated = 0, unchanged = 0, nonComparable = 0;
        for (ScreeningRecord sr : active) {
            Optional<StatusTransition> st = transitionRepo.findByCurrentScreeningId(sr.getId());
            if (st.isEmpty()) continue;
            StatusTransition t = st.get();
            switch (t.getTransitionCategory()) {
                case "IMPROVED" -> {
                    improved++;
                    matrix.merge(t.getTransitionCode(), 1, Integer::sum);
                }
                case "DETERIORATED" -> {
                    deteriorated++;
                    matrix.merge(t.getTransitionCode(), 1, Integer::sum);
                }
                case "UNCHANGED" -> {
                    unchanged++;
                    matrix.merge(t.getTransitionCode(), 1, Integer::sum);
                }
                default -> nonComparable++;
            }
        }
        return new TransitionMatrixResponse(
                "SCREENING_RECORDS", matrix, improved, deteriorated, unchanged, nonComparable,
                improved + deteriorated + unchanged
        );
    }

    private void recordTransition(String childId, ScreeningRecord previous, ScreeningRecord current, Instant now) {
        TransitionEngine.TransitionResult tr = TransitionEngine.compute(
                previous == null ? null : previous.getClassification(),
                current.getClassification()
        );
        StatusTransition st = new StatusTransition();
        st.setId(UUID.randomUUID().toString());
        st.setChildId(childId);
        st.setPreviousScreeningId(previous == null ? null : previous.getId());
        st.setCurrentScreeningId(current.getId());
        st.setPreviousClassification(previous == null ? null : previous.getClassification());
        st.setCurrentClassification(current.getClassification());
        st.setTransitionCode(tr.code());
        st.setTransitionCategory(tr.category());
        st.setComputedAt(now);
        transitionRepo.save(st);
    }

    private FollowUpOutcome upsertOutcome(
            String childId, String awcId, String cycleId, String outcome,
            String screeningId, LocalDate date, String notes, String actorId
    ) {
        FollowUpOutcome fo = followUpRepo.findByChildIdAndCycleId(childId, cycleId).orElseGet(() -> {
            FollowUpOutcome fresh = new FollowUpOutcome();
            fresh.setId(UUID.randomUUID().toString());
            fresh.setChildId(childId);
            fresh.setCycleId(cycleId);
            return fresh;
        });
        fo.setAwcId(awcId);
        fo.setOutcome(outcome);
        fo.setScreeningRecordId(screeningId);
        fo.setOutcomeDate(date);
        fo.setNotes(notes);
        fo.setRecordedBy(actorId);
        fo.setUpdatedAt(Instant.now());
        return followUpRepo.save(fo);
    }

    private int queueRank(FollowUpQueueItem item) {
        if ("COMPLETED".equals(item.outcome())) return 50;
        if (!"PENDING".equals(item.outcome())) return 40;
        return switch (item.latestClassification()) {
            case "SAM" -> 10;
            case "MAM" -> 20;
            case "NOT_ASSESSED" -> 25;
            case "NORMAL" -> 30;
            default -> 35;
        };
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
}
