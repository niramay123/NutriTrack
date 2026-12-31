package com.nutritrack.shared;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

@Entity
@Table(name = "id_sequences")
public class IdSequence {
    @Id
    @Column(name = "scope_key")
    private String scopeKey;

    @Column(name = "last_value", nullable = false)
    private long lastValue;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    public String getScopeKey() { return scopeKey; }
    public void setScopeKey(String scopeKey) { this.scopeKey = scopeKey; }
    public long getLastValue() { return lastValue; }
    public void setLastValue(long lastValue) { this.lastValue = lastValue; }
    public Instant getUpdatedAt() { return updatedAt; }
    public void setUpdatedAt(Instant updatedAt) { this.updatedAt = updatedAt; }
}
