package com.nutritrack.sync;

import jakarta.persistence.*;
import java.time.Instant;

@Entity
@Table(name = "sync_change_log")
public class SyncChangeLog {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    @Column(name = "cursor_seq")
    private Long cursorSeq;

    @Column(name = "entity_type", nullable = false)
    private String entityType;

    @Column(name = "entity_id", nullable = false)
    private String entityId;

    @Column(name = "awc_id")
    private String awcId;

    @Column(name = "operation_type", nullable = false)
    private String operationType;

    @Column(name = "changed_at", nullable = false)
    private Instant changedAt;

    public Long getCursorSeq() { return cursorSeq; }
    public void setCursorSeq(Long cursorSeq) { this.cursorSeq = cursorSeq; }
    public String getEntityType() { return entityType; }
    public void setEntityType(String entityType) { this.entityType = entityType; }
    public String getEntityId() { return entityId; }
    public void setEntityId(String entityId) { this.entityId = entityId; }
    public String getAwcId() { return awcId; }
    public void setAwcId(String awcId) { this.awcId = awcId; }
    public String getOperationType() { return operationType; }
    public void setOperationType(String operationType) { this.operationType = operationType; }
    public Instant getChangedAt() { return changedAt; }
    public void setChangedAt(Instant changedAt) { this.changedAt = changedAt; }
}
