package com.nutritrack.reports;

import com.nutritrack.audit.AuditService;
import com.nutritrack.auth.CurrentUser;
import com.nutritrack.children.Child;
import com.nutritrack.children.ChildRepository;
import com.nutritrack.locations.LocationScopeService;
import com.nutritrack.screening.FollowUpOutcome;
import com.nutritrack.screening.FollowUpOutcomeRepository;
import com.nutritrack.screening.ScreeningRecord;
import com.nutritrack.screening.ScreeningRecordRepository;
import com.nutritrack.screening.ScreeningService;
import org.apache.poi.ss.usermodel.Row;
import org.apache.poi.ss.usermodel.Sheet;
import org.apache.poi.xssf.usermodel.XSSFWorkbook;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.io.ByteArrayOutputStream;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;

@RestController
@RequestMapping("/api/v1/reports")
public class ReportController {

    public record DashboardSummaryDto(
            String metricUnit,
            int totalChildren,
            int samCount,
            int mamCount,
            int normalCount,
            int notAssessedCount,
            int completedFollowUps,
            int pendingFollowUps
    ) {}

    public record ExportRequest(String awcId, String screeningYear, String visitType, String cycleId) {}

    private final ChildRepository childRepo;
    private final ScreeningRecordRepository screeningRepo;
    private final FollowUpOutcomeRepository followUpRepo;
    private final LocationScopeService scopeService;
    private final ScreeningService screeningService;
    private final AuditService auditService;

    public ReportController(
            ChildRepository childRepo,
            ScreeningRecordRepository screeningRepo,
            FollowUpOutcomeRepository followUpRepo,
            LocationScopeService scopeService,
            ScreeningService screeningService,
            AuditService auditService
    ) {
        this.childRepo = childRepo;
        this.screeningRepo = screeningRepo;
        this.followUpRepo = followUpRepo;
        this.scopeService = scopeService;
        this.screeningService = screeningService;
        this.auditService = auditService;
    }

    @GetMapping("/dashboard")
    public DashboardSummaryDto dashboard(
            @AuthenticationPrincipal CurrentUser user,
            @RequestParam(required = false) String awcId,
            @RequestParam(defaultValue = "cyc-2026-27-v2") String cycleId
    ) {
        Set<String> allowed = scopeService.permittedAwcIds(user.userId(), user.roleCode());
        if (awcId != null) {
            scopeService.assertAwcAccess(user.userId(), user.roleCode(), awcId);
            allowed = Set.of(awcId);
        }
        List<Child> active = ("ADMINISTRATOR".equals(user.roleCode()) && awcId == null)
                ? childRepo.findAll().stream().filter(c -> c.getMergedIntoChildId() == null && !c.isArchived()).toList()
                : (allowed.isEmpty() ? List.of() : childRepo.findByCurrentAwcIdInAndMergedIntoChildIdIsNull(allowed).stream().filter(c -> !c.isArchived()).toList());

        int sam = 0, mam = 0, normal = 0, notAssessed = 0;
        for (Child c : active) {
            List<ScreeningRecord> hist = screeningRepo.findByChildIdAndIsSupersededFalseOrderByScreeningDateDescCreatedAtDesc(c.getId());
            String cls = hist.isEmpty() ? "NOT_ASSESSED" : hist.get(0).getClassification();
            switch (cls) {
                case "SAM" -> sam++;
                case "MAM" -> mam++;
                case "NORMAL" -> normal++;
                default -> notAssessed++;
            }
        }
        Set<String> activeIds = active.stream().map(Child::getId).collect(Collectors.toSet());
        int completed = (int) followUpRepo.findAll().stream()
                .filter(f -> cycleId.equals(f.getCycleId()) && "COMPLETED".equals(f.getOutcome()) && activeIds.contains(f.getChildId()))
                .map(FollowUpOutcome::getChildId)
                .distinct()
                .count();
        return new DashboardSummaryDto(
                "UNIQUE_CHILDREN", active.size(), sam, mam, normal, notAssessed,
                completed, Math.max(0, active.size() - completed)
        );
    }

    @GetMapping("/summary")
    public Map<String, Object> summary(
            @AuthenticationPrincipal CurrentUser user,
            @RequestParam(required = false) String awcId,
            @RequestParam(defaultValue = "cyc-2026-27-v2") String cycleId
    ) {
        DashboardSummaryDto d = dashboard(user, awcId, cycleId);
        return Map.of(
                "metricUnit", "UNIQUE_CHILDREN",
                "cycleId", cycleId,
                "distribution", Map.of(
                        "SAM", d.samCount(),
                        "MAM", d.mamCount(),
                        "NORMAL", d.normalCount(),
                        "NOT_ASSESSED", d.notAssessedCount()
                ),
                "totalChildren", d.totalChildren(),
                "completedFollowUps", d.completedFollowUps(),
                "pendingFollowUps", d.pendingFollowUps()
        );
    }

    /**
     * Generates an aggregate Excel (.xlsx) report (zero child PII) and writes
     * an immutable EXPORT_DOWNLOADED audit entry.
     */
    @PostMapping("/export")
    @PreAuthorize("hasAnyRole('ADMINISTRATOR', 'SUPERVISOR')")
    public ResponseEntity<byte[]> exportExcel(
            @AuthenticationPrincipal CurrentUser user,
            @RequestBody(required = false) ExportRequest req
    ) throws Exception {
        String awcId = req == null ? null : req.awcId();
        String year = (req == null || req.screeningYear() == null) ? "2026-27" : req.screeningYear();
        String visit = req == null ? null : req.visitType();
        String cycleId = (req == null || req.cycleId() == null) ? "cyc-2026-27-v2" : req.cycleId();

        DashboardSummaryDto d = dashboard(user, awcId, cycleId);
        ScreeningService.TransitionMatrixResponse m = screeningService.transitionMatrix(user, year, visit, awcId);

        byte[] bytes;
        try (XSSFWorkbook wb = new XSSFWorkbook(); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            Sheet summarySheet = wb.createSheet("Summary");
            Row h = summarySheet.createRow(0);
            h.createCell(0).setCellValue("Metric");
            h.createCell(1).setCellValue("Metric Unit");
            h.createCell(2).setCellValue("Value");
            writeMetricRow(summarySheet, 1, "Total Unique Children", "UNIQUE_CHILDREN", d.totalChildren());
            writeMetricRow(summarySheet, 2, "SAM", "UNIQUE_CHILDREN", d.samCount());
            writeMetricRow(summarySheet, 3, "MAM", "UNIQUE_CHILDREN", d.mamCount());
            writeMetricRow(summarySheet, 4, "Normal", "UNIQUE_CHILDREN", d.normalCount());
            writeMetricRow(summarySheet, 5, "Not Assessed", "UNIQUE_CHILDREN", d.notAssessedCount());
            writeMetricRow(summarySheet, 6, "Completed Follow-ups", "FOLLOW_UP_OUTCOMES", d.completedFollowUps());
            writeMetricRow(summarySheet, 7, "Pending Follow-ups", "FOLLOW_UP_OUTCOMES", d.pendingFollowUps());

            Sheet transSheet = wb.createSheet("Transitions");
            Row th = transSheet.createRow(0);
            th.createCell(0).setCellValue("Transition");
            th.createCell(1).setCellValue("Metric Unit");
            th.createCell(2).setCellValue("Count");
            int idx = 1;
            writeMetricRow(transSheet, idx++, "Improved", "SCREENING_RECORDS", m.improved());
            writeMetricRow(transSheet, idx++, "Deteriorated", "SCREENING_RECORDS", m.deteriorated());
            writeMetricRow(transSheet, idx++, "Unchanged", "SCREENING_RECORDS", m.unchanged());
            writeMetricRow(transSheet, idx++, "Non-comparable", "SCREENING_RECORDS", m.nonComparable());
            for (Map.Entry<String, Integer> e : m.countsByCode().entrySet()) {
                writeMetricRow(transSheet, idx++, e.getKey(), "SCREENING_RECORDS", e.getValue());
            }

            wb.write(out);
            bytes = out.toByteArray();
        }

        auditService.record(user.userId(), user.roleCode(), "SERVER", "WEB_ADMIN",
                "EXPORT_DOWNLOADED", "REPORT", year + ":" + (awcId == null ? "ALL" : awcId),
                null, "{\"format\":\"XLSX\",\"uniqueChildren\":" + d.totalChildren() + "}", null);

        return ResponseEntity.ok()
                .header(HttpHeaders.CONTENT_DISPOSITION, "attachment; filename=\"nutritrack_report_" + year + ".xlsx\"")
                .contentType(MediaType.parseMediaType("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"))
                .body(bytes);
    }

    private void writeMetricRow(Sheet sheet, int rowIdx, String label, String unit, int value) {
        Row r = sheet.createRow(rowIdx);
        r.createCell(0).setCellValue(label);
        r.createCell(1).setCellValue(unit);
        r.createCell(2).setCellValue(value);
    }
}
