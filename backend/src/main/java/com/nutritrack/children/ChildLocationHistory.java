package com.nutritrack.children;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.time.LocalDate;

@Entity
@Table(name = "child_location_history")
public class ChildLocationHistory {
    @Id
    private String id;

    @Column(name = "child_id", nullable = false)
    private String childId;

    @Column(name = "from_awc_id")
    private String fromAwcId;

    @Column(name = "to_awc_id", nullable = false)
    private String toAwcId;

    @Column(name = "effective_date", nullable = false)
    private LocalDate effectiveDate;

    private String reason;

    @Column(name = "recorded_by")
    private String recordedBy;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getChildId() { return childId; }
    public void setChildId(String childId) { this.childId = childId; }
    public String getFromAwcId() { return fromAwcId; }
    public void setFromAwcId(String fromAwcId) { this.fromAwcId = fromAwcId; }
    public String getToAwcId() { return toAwcId; }
    public void setToAwcId(String toAwcId) { this.toAwcId = toAwcId; }
    public LocalDate getEffectiveDate() { return effectiveDate; }
    public void setEffectiveDate(LocalDate effectiveDate) { this.effectiveDate = effectiveDate; }
    public String getReason() { return reason; }
    public void setReason(String reason) { this.reason = reason; }
    public String getRecordedBy() { return recordedBy; }
    public void setRecordedBy(String recordedBy) { this.recordedBy = recordedBy; }
    public Instant getCreatedAt() { return createdAt; }
    public void setCreatedAt(Instant createdAt) { this.createdAt = createdAt; }
}
