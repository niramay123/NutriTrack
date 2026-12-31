package com.nutritrack.screening;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

@Entity
@Table(name = "treatment_records")
public class TreatmentRecord {
    @Id
    private String id;

    @Column(name = "screening_record_id", nullable = false)
    private String screeningRecordId;

    @Column(name = "treatment_given", nullable = false)
    private String treatmentGiven = "UNKNOWN";

    private String description;

    @Column(name = "created_by")
    private String createdBy;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getScreeningRecordId() { return screeningRecordId; }
    public void setScreeningRecordId(String screeningRecordId) { this.screeningRecordId = screeningRecordId; }
    public String getTreatmentGiven() { return treatmentGiven; }
    public void setTreatmentGiven(String treatmentGiven) { this.treatmentGiven = treatmentGiven; }
    public String getDescription() { return description; }
    public void setDescription(String description) { this.description = description; }
    public String getCreatedBy() { return createdBy; }
    public void setCreatedBy(String createdBy) { this.createdBy = createdBy; }
    public Instant getCreatedAt() { return createdAt; }
    public void setCreatedAt(Instant createdAt) { this.createdAt = createdAt; }
}
