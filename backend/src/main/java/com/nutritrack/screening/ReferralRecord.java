package com.nutritrack.screening;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

@Entity
@Table(name = "referral_records")
public class ReferralRecord {
    @Id
    private String id;

    @Column(name = "screening_record_id", nullable = false)
    private String screeningRecordId;

    @Column(name = "is_referred", nullable = false)
    private String isReferred = "UNKNOWN";

    @Column(name = "referred_location_raw")
    private String referredLocationRaw;

    @Column(name = "referred_facility_normalised")
    private String referredFacilityNormalised;

    @Column(name = "feedback_status")
    private String feedbackStatus;

    private String notes;

    @Column(name = "created_by")
    private String createdBy;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getScreeningRecordId() { return screeningRecordId; }
    public void setScreeningRecordId(String screeningRecordId) { this.screeningRecordId = screeningRecordId; }
    public String getIsReferred() { return isReferred; }
    public void setIsReferred(String isReferred) { this.isReferred = isReferred; }
    public String getReferredLocationRaw() { return referredLocationRaw; }
    public void setReferredLocationRaw(String referredLocationRaw) { this.referredLocationRaw = referredLocationRaw; }
    public String getReferredFacilityNormalised() { return referredFacilityNormalised; }
    public void setReferredFacilityNormalised(String referredFacilityNormalised) { this.referredFacilityNormalised = referredFacilityNormalised; }
    public String getFeedbackStatus() { return feedbackStatus; }
    public void setFeedbackStatus(String feedbackStatus) { this.feedbackStatus = feedbackStatus; }
    public String getNotes() { return notes; }
    public void setNotes(String notes) { this.notes = notes; }
    public String getCreatedBy() { return createdBy; }
    public void setCreatedBy(String createdBy) { this.createdBy = createdBy; }
    public Instant getCreatedAt() { return createdAt; }
    public void setCreatedAt(Instant createdAt) { this.createdAt = createdAt; }
}
