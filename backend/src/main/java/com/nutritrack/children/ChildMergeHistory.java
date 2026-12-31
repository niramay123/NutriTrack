package com.nutritrack.children;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

@Entity
@Table(name = "child_merge_history")
public class ChildMergeHistory {
    @Id
    private String id;

    @Column(name = "source_child_id", nullable = false)
    private String sourceChildId;

    @Column(name = "target_child_id", nullable = false)
    private String targetChildId;

    @Column(name = "old_permanent_child_id", nullable = false)
    private String oldPermanentChildId;

    @Column(name = "moved_screening_ids_json", nullable = false)
    private String movedScreeningIdsJson;

    @Column(name = "moved_followup_ids_json", nullable = false)
    private String movedFollowupIdsJson;

    @Column(name = "moved_alias_ids_json", nullable = false)
    private String movedAliasIdsJson;

    @Column(nullable = false)
    private String reason;

    @Column(name = "merged_by")
    private String mergedBy;

    @Column(name = "merged_at", nullable = false)
    private Instant mergedAt;

    @Column(name = "is_reversed", nullable = false)
    private boolean isReversed;

    @Column(name = "reversed_at")
    private Instant reversedAt;

    @Column(name = "reversed_by")
    private String reversedBy;

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getSourceChildId() { return sourceChildId; }
    public void setSourceChildId(String sourceChildId) { this.sourceChildId = sourceChildId; }
    public String getTargetChildId() { return targetChildId; }
    public void setTargetChildId(String targetChildId) { this.targetChildId = targetChildId; }
    public String getOldPermanentChildId() { return oldPermanentChildId; }
    public void setOldPermanentChildId(String oldPermanentChildId) { this.oldPermanentChildId = oldPermanentChildId; }
    public String getMovedScreeningIdsJson() { return movedScreeningIdsJson; }
    public void setMovedScreeningIdsJson(String movedScreeningIdsJson) { this.movedScreeningIdsJson = movedScreeningIdsJson; }
    public String getMovedFollowupIdsJson() { return movedFollowupIdsJson; }
    public void setMovedFollowupIdsJson(String movedFollowupIdsJson) { this.movedFollowupIdsJson = movedFollowupIdsJson; }
    public String getMovedAliasIdsJson() { return movedAliasIdsJson; }
    public void setMovedAliasIdsJson(String movedAliasIdsJson) { this.movedAliasIdsJson = movedAliasIdsJson; }
    public String getReason() { return reason; }
    public void setReason(String reason) { this.reason = reason; }
    public String getMergedBy() { return mergedBy; }
    public void setMergedBy(String mergedBy) { this.mergedBy = mergedBy; }
    public Instant getMergedAt() { return mergedAt; }
    public void setMergedAt(Instant mergedAt) { this.mergedAt = mergedAt; }
    public boolean isReversed() { return isReversed; }
    public void setReversed(boolean reversed) { isReversed = reversed; }
    public Instant getReversedAt() { return reversedAt; }
    public void setReversedAt(Instant reversedAt) { this.reversedAt = reversedAt; }
    public String getReversedBy() { return reversedBy; }
    public void setReversedBy(String reversedBy) { this.reversedBy = reversedBy; }
}
