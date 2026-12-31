package com.nutritrack.imports;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

@Entity
@Table(name = "import_batches")
public class ImportBatch {
    @Id
    private String id;

    @Column(name = "file_name", nullable = false)
    private String fileName;

    @Column(name = "file_sha256", nullable = false)
    private String fileSha256;

    @Column(name = "file_size_bytes", nullable = false)
    private long fileSizeBytes;

    @Column(name = "screening_year", nullable = false)
    private String screeningYear;

    @Column(name = "column_mappings_json", nullable = false)
    private String columnMappingsJson;

    @Column(nullable = false)
    private String status;

    @Column(name = "total_rows", nullable = false)
    private int totalRows;

    @Column(name = "new_records", nullable = false)
    private int newRecords;

    @Column(name = "existing_detected", nullable = false)
    private int existingDetected;

    @Column(name = "potential_duplicates", nullable = false)
    private int potentialDuplicates;

    @Column(name = "confirmed_matches", nullable = false)
    private int confirmedMatches;

    @Column(name = "invalid_rows", nullable = false)
    private int invalidRows;

    @Column(name = "unresolved_rows", nullable = false)
    private int unresolvedRows;

    @Column(name = "imported_by")
    private String importedBy;

    @Column(name = "started_at", nullable = false)
    private Instant startedAt;

    @Column(name = "completed_at")
    private Instant completedAt;

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getFileName() { return fileName; }
    public void setFileName(String fileName) { this.fileName = fileName; }
    public String getFileSha256() { return fileSha256; }
    public void setFileSha256(String fileSha256) { this.fileSha256 = fileSha256; }
    public long getFileSizeBytes() { return fileSizeBytes; }
    public void setFileSizeBytes(long fileSizeBytes) { this.fileSizeBytes = fileSizeBytes; }
    public String getScreeningYear() { return screeningYear; }
    public void setScreeningYear(String screeningYear) { this.screeningYear = screeningYear; }
    public String getColumnMappingsJson() { return columnMappingsJson; }
    public void setColumnMappingsJson(String columnMappingsJson) { this.columnMappingsJson = columnMappingsJson; }
    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; }
    public int getTotalRows() { return totalRows; }
    public void setTotalRows(int totalRows) { this.totalRows = totalRows; }
    public int getNewRecords() { return newRecords; }
    public void setNewRecords(int newRecords) { this.newRecords = newRecords; }
    public int getExistingDetected() { return existingDetected; }
    public void setExistingDetected(int existingDetected) { this.existingDetected = existingDetected; }
    public int getPotentialDuplicates() { return potentialDuplicates; }
    public void setPotentialDuplicates(int potentialDuplicates) { this.potentialDuplicates = potentialDuplicates; }
    public int getConfirmedMatches() { return confirmedMatches; }
    public void setConfirmedMatches(int confirmedMatches) { this.confirmedMatches = confirmedMatches; }
    public int getInvalidRows() { return invalidRows; }
    public void setInvalidRows(int invalidRows) { this.invalidRows = invalidRows; }
    public int getUnresolvedRows() { return unresolvedRows; }
    public void setUnresolvedRows(int unresolvedRows) { this.unresolvedRows = unresolvedRows; }
    public String getImportedBy() { return importedBy; }
    public void setImportedBy(String importedBy) { this.importedBy = importedBy; }
    public Instant getStartedAt() { return startedAt; }
    public void setStartedAt(Instant startedAt) { this.startedAt = startedAt; }
    public Instant getCompletedAt() { return completedAt; }
    public void setCompletedAt(Instant completedAt) { this.completedAt = completedAt; }
}
