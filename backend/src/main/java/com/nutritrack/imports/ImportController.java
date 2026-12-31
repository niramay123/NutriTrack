package com.nutritrack.imports;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.nutritrack.audit.AuditService;
import com.nutritrack.auth.CurrentUser;
import com.nutritrack.shared.ApiException;
import org.apache.poi.ss.usermodel.*;
import org.apache.poi.xssf.usermodel.XSSFWorkbook;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.io.ByteArrayInputStream;
import java.security.MessageDigest;
import java.time.Instant;
import java.util.*;

@RestController
@RequestMapping("/api/v1/imports")
@PreAuthorize("hasAnyRole('ADMINISTRATOR', 'SUPERVISOR')")
public class ImportController {

    public record SheetPreview(String sheetName, int headerRow, Map<String, String> detectedColumns, int rowCount) {}
    public record UploadPreviewResponse(String batchId, String fileSha256, boolean duplicateBatchDetected, List<SheetPreview> sheets) {}

    private final ImportBatchRepository batchRepo;
    private final AuditService auditService;
    private final ObjectMapper objectMapper;

    public ImportController(
            ImportBatchRepository batchRepo,
            AuditService auditService,
            ObjectMapper objectMapper
    ) {
        this.batchRepo = batchRepo;
        this.auditService = auditService;
        this.objectMapper = objectMapper;
    }

    @PostMapping("/upload")
    @Transactional
    public UploadPreviewResponse upload(
            @AuthenticationPrincipal CurrentUser user,
            @RequestParam("file") MultipartFile file,
            @RequestParam(defaultValue = "2026-27") String screeningYear
    ) throws Exception {
        if (file.isEmpty()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "EMPTY_FILE", "Uploaded Excel file is empty.");
        }
        byte[] bytes = file.getBytes();
        String sha = sha256(bytes);
        boolean duplicate = batchRepo.findFirstByFileSha256OrderByStartedAtDesc(sha).isPresent();

        List<SheetPreview> previews = new ArrayList<>();
        DataFormatter fmt = new DataFormatter();
        int totalRows = 0;

        try (Workbook wb = new XSSFWorkbook(new ByteArrayInputStream(bytes))) {
            for (int i = 0; i < wb.getNumberOfSheets(); i++) {
                Sheet sheet = wb.getSheetAt(i);
                // Detect each sheet's header independently (handles SAM 30 cols vs MAM 29 cols!).
                int headerRowIdx = findHeaderRow(sheet, fmt);
                Map<String, String> cols = new LinkedHashMap<>();
                if (headerRowIdx >= 0) {
                    Row hr = sheet.getRow(headerRowIdx);
                    for (int c = 0; c < hr.getLastCellNum(); c++) {
                        Cell cell = hr.getCell(c);
                        String val = cell == null ? "" : fmt.formatCellValue(cell).trim();
                        if (!val.isEmpty()) {
                            cols.put(colLetter(c), val);
                        }
                    }
                }
                int nonEmptyDataRows = Math.max(0, sheet.getLastRowNum() - Math.max(headerRowIdx, 0));
                totalRows += nonEmptyDataRows;
                previews.add(new SheetPreview(sheet.getSheetName(), headerRowIdx + 1, cols, nonEmptyDataRows));
            }
        }

        ImportBatch batch = new ImportBatch();
        batch.setId(UUID.randomUUID().toString());
        batch.setFileName(file.getOriginalFilename() == null ? "upload.xlsx" : file.getOriginalFilename());
        batch.setFileSha256(sha);
        batch.setFileSizeBytes(bytes.length);
        batch.setScreeningYear(screeningYear);
        batch.setColumnMappingsJson(objectMapper.writeValueAsString(previews));
        batch.setStatus(duplicate ? "REVIEW_REQUIRED" : "PREVIEW");
        batch.setTotalRows(totalRows);
        batch.setImportedBy(user.userId());
        batch.setStartedAt(Instant.now());
        batchRepo.save(batch);

        auditService.record(user.userId(), user.roleCode(), "SERVER", "EXCEL_IMPORT",
                "IMPORT_BATCH_UPLOADED", "IMPORT_BATCH", batch.getId(), null, "{\"sha256\":\"" + sha + "\"}", null);
        return new UploadPreviewResponse(batch.getId(), sha, duplicate, previews);
    }

    @GetMapping("/{batchId}/report")
    public ImportBatch report(@PathVariable String batchId) {
        return batchRepo.findById(batchId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "BATCH_NOT_FOUND", "Import batch not found."));
    }

    private int findHeaderRow(Sheet sheet, DataFormatter fmt) {
        int maxScan = Math.min(sheet.getLastRowNum(), 15);
        for (int r = 0; r <= maxScan; r++) {
            Row row = sheet.getRow(r);
            if (row == null) continue;
            for (int c = 0; c < Math.min(row.getLastCellNum(), 15); c++) {
                String txt = fmt.formatCellValue(row.getCell(c)).toLowerCase(Locale.ROOT);
                if (txt.contains("name of child") || txt.contains("name of awc")) {
                    return r;
                }
            }
        }
        return -1;
    }

    private String colLetter(int idx) {
        StringBuilder sb = new StringBuilder();
        int n = idx;
        while (n >= 0) {
            sb.insert(0, (char) ('A' + (n % 26)));
            n = (n / 26) - 1;
        }
        return sb.toString();
    }

    private String sha256(byte[] bytes) throws Exception {
        MessageDigest md = MessageDigest.getInstance("SHA-256");
        return HexFormat.of().formatHex(md.digest(bytes));
    }
}
