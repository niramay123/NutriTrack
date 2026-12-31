package com.nutritrack.screening;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;

@Entity
@Table(name = "screening_records")
public class ScreeningRecord {
    @Id
    private String id;

    @Column(name = "child_id", nullable = false)
    private String childId;

    @Column(name = "awc_id", nullable = false)
    private String awcId;

    @Column(name = "cycle_id", nullable = false)
    private String cycleId;

    @Column(name = "screening_year", nullable = false)
    private String screeningYear;

    @Column(name = "visit_type", nullable = false)
    private String visitType;

    @Column(name = "screening_date", nullable = false)
    private LocalDate screeningDate;

    @Column(name = "screening_date_precision", nullable = false)
    private String screeningDatePrecision = "DAY"; // DAY | MONTH (ADR-012)

    @Column(name = "screening_month_label")
    private String screeningMonthLabel;

    @Column(name = "reported_age_raw")
    private String reportedAgeRaw;

    @Column(name = "height_cm")
    private BigDecimal heightCm;

    @Column(name = "weight_kg")
    private BigDecimal weightKg;

    @Column(name = "muac_cm")
    private BigDecimal muacCm;

    @Column(name = "head_circumference_cm")
    private BigDecimal headCircumferenceCm;

    @Column(name = "sd_score_raw")
    private String sdScoreRaw;

    @Column(name = "bilateral_pitting_oedema", nullable = false)
    private String bilateralPittingOedema = "UNKNOWN";

    @Column(nullable = false)
    private String classification;

    @Column(name = "classification_confirmed_by")
    private String classificationConfirmedBy;

    @Column(name = "classification_confirmed_at")
    private Instant classificationConfirmedAt;

    @Column(name = "immunization_status", nullable = false)
    private String immunizationStatus = "UNKNOWN";

    @Column(name = "defects_at_birth_code")
    private String defectsAtBirthCode;

    @Column(name = "deficiencies_code")
    private String deficienciesCode;

    @Column(name = "diseases_code")
    private String diseasesCode;

    @Column(name = "developmental_delays_code")
    private String developmentalDelaysCode;

    @Column(name = "other_observations")
    private String otherObservations;

    private String remarks;

    @Column(name = "source_type", nullable = false)
    private String sourceType;

    @Column(name = "source_import_row_id", unique = true)
    private String sourceImportRowId;

    @Column(name = "supersedes_record_id")
    private String supersedesRecordId;

    @Column(name = "correction_reason")
    private String correctionReason;

    @Column(name = "is_superseded", nullable = false)
    private boolean isSuperseded;

    @Column(name = "client_mutation_id", nullable = false, unique = true)
    private String clientMutationId;

    @Column(name = "created_by")
    private String createdBy;

    @Column(name = "created_device_id", nullable = false)
    private String createdDeviceId;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getChildId() { return childId; }
    public void setChildId(String childId) { this.childId = childId; }
    public String getAwcId() { return awcId; }
    public void setAwcId(String awcId) { this.awcId = awcId; }
    public String getCycleId() { return cycleId; }
    public void setCycleId(String cycleId) { this.cycleId = cycleId; }
    public String getScreeningYear() { return screeningYear; }
    public void setScreeningYear(String screeningYear) { this.screeningYear = screeningYear; }
    public String getVisitType() { return visitType; }
    public void setVisitType(String visitType) { this.visitType = visitType; }
    public LocalDate getScreeningDate() { return screeningDate; }
    public void setScreeningDate(LocalDate screeningDate) { this.screeningDate = screeningDate; }
    public String getScreeningDatePrecision() { return screeningDatePrecision; }
    public void setScreeningDatePrecision(String screeningDatePrecision) { this.screeningDatePrecision = screeningDatePrecision; }
    public String getScreeningMonthLabel() { return screeningMonthLabel; }
    public void setScreeningMonthLabel(String screeningMonthLabel) { this.screeningMonthLabel = screeningMonthLabel; }
    public String getReportedAgeRaw() { return reportedAgeRaw; }
    public void setReportedAgeRaw(String reportedAgeRaw) { this.reportedAgeRaw = reportedAgeRaw; }
    public BigDecimal getHeightCm() { return heightCm; }
    public void setHeightCm(BigDecimal heightCm) { this.heightCm = heightCm; }
    public BigDecimal getWeightKg() { return weightKg; }
    public void setWeightKg(BigDecimal weightKg) { this.weightKg = weightKg; }
    public BigDecimal getMuacCm() { return muacCm; }
    public void setMuacCm(BigDecimal muacCm) { this.muacCm = muacCm; }
    public BigDecimal getHeadCircumferenceCm() { return headCircumferenceCm; }
    public void setHeadCircumferenceCm(BigDecimal headCircumferenceCm) { this.headCircumferenceCm = headCircumferenceCm; }
    public String getSdScoreRaw() { return sdScoreRaw; }
    public void setSdScoreRaw(String sdScoreRaw) { this.sdScoreRaw = sdScoreRaw; }
    public String getBilateralPittingOedema() { return bilateralPittingOedema; }
    public void setBilateralPittingOedema(String bilateralPittingOedema) { this.bilateralPittingOedema = bilateralPittingOedema; }
    public String getClassification() { return classification; }
    public void setClassification(String classification) { this.classification = classification; }
    public String getClassificationConfirmedBy() { return classificationConfirmedBy; }
    public void setClassificationConfirmedBy(String classificationConfirmedBy) { this.classificationConfirmedBy = classificationConfirmedBy; }
    public Instant getClassificationConfirmedAt() { return classificationConfirmedAt; }
    public void setClassificationConfirmedAt(Instant classificationConfirmedAt) { this.classificationConfirmedAt = classificationConfirmedAt; }
    public String getImmunizationStatus() { return immunizationStatus; }
    public void setImmunizationStatus(String immunizationStatus) { this.immunizationStatus = immunizationStatus; }
    public String getDefectsAtBirthCode() { return defectsAtBirthCode; }
    public void setDefectsAtBirthCode(String defectsAtBirthCode) { this.defectsAtBirthCode = defectsAtBirthCode; }
    public String getDeficienciesCode() { return deficienciesCode; }
    public void setDeficienciesCode(String deficienciesCode) { this.deficienciesCode = deficienciesCode; }
    public String getDiseasesCode() { return diseasesCode; }
    public void setDiseasesCode(String diseasesCode) { this.diseasesCode = diseasesCode; }
    public String getDevelopmentalDelaysCode() { return developmentalDelaysCode; }
    public void setDevelopmentalDelaysCode(String developmentalDelaysCode) { this.developmentalDelaysCode = developmentalDelaysCode; }
    public String getOtherObservations() { return otherObservations; }
    public void setOtherObservations(String otherObservations) { this.otherObservations = otherObservations; }
    public String getRemarks() { return remarks; }
    public void setRemarks(String remarks) { this.remarks = remarks; }
    public String getSourceType() { return sourceType; }
    public void setSourceType(String sourceType) { this.sourceType = sourceType; }
    public String getSourceImportRowId() { return sourceImportRowId; }
    public void setSourceImportRowId(String sourceImportRowId) { this.sourceImportRowId = sourceImportRowId; }
    public String getSupersedesRecordId() { return supersedesRecordId; }
    public void setSupersedesRecordId(String supersedesRecordId) { this.supersedesRecordId = supersedesRecordId; }
    public String getCorrectionReason() { return correctionReason; }
    public void setCorrectionReason(String correctionReason) { this.correctionReason = correctionReason; }
    public boolean isSuperseded() { return isSuperseded; }
    public void setSuperseded(boolean superseded) { isSuperseded = superseded; }
    public String getClientMutationId() { return clientMutationId; }
    public void setClientMutationId(String clientMutationId) { this.clientMutationId = clientMutationId; }
    public String getCreatedBy() { return createdBy; }
    public void setCreatedBy(String createdBy) { this.createdBy = createdBy; }
    public String getCreatedDeviceId() { return createdDeviceId; }
    public void setCreatedDeviceId(String createdDeviceId) { this.createdDeviceId = createdDeviceId; }
    public Instant getCreatedAt() { return createdAt; }
    public void setCreatedAt(Instant createdAt) { this.createdAt = createdAt; }
}
