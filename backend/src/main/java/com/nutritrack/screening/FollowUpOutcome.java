package com.nutritrack.screening;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.time.LocalDate;

@Entity
@Table(name = "follow_up_outcomes")
public class FollowUpOutcome {
    @Id
    private String id;

    @Column(name = "child_id", nullable = false)
    private String childId;

    @Column(name = "awc_id", nullable = false)
    private String awcId;

    @Column(name = "cycle_id", nullable = false)
    private String cycleId;

    @Column(nullable = false)
    private String outcome;

    @Column(name = "screening_record_id")
    private String screeningRecordId;

    @Column(name = "outcome_date", nullable = false)
    private LocalDate outcomeDate;

    private String notes;

    @Column(name = "recorded_by")
    private String recordedBy;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getChildId() { return childId; }
    public void setChildId(String childId) { this.childId = childId; }
    public String getAwcId() { return awcId; }
    public void setAwcId(String awcId) { this.awcId = awcId; }
    public String getCycleId() { return cycleId; }
    public void setCycleId(String cycleId) { this.cycleId = cycleId; }
    public String getOutcome() { return outcome; }
    public void setOutcome(String outcome) { this.outcome = outcome; }
    public String getScreeningRecordId() { return screeningRecordId; }
    public void setScreeningRecordId(String screeningRecordId) { this.screeningRecordId = screeningRecordId; }
    public LocalDate getOutcomeDate() { return outcomeDate; }
    public void setOutcomeDate(LocalDate outcomeDate) { this.outcomeDate = outcomeDate; }
    public String getNotes() { return notes; }
    public void setNotes(String notes) { this.notes = notes; }
    public String getRecordedBy() { return recordedBy; }
    public void setRecordedBy(String recordedBy) { this.recordedBy = recordedBy; }
    public Instant getUpdatedAt() { return updatedAt; }
    public void setUpdatedAt(Instant updatedAt) { this.updatedAt = updatedAt; }
}
