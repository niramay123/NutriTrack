package com.nutritrack.sync;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

@Entity
@Table(name = "sync_idempotency_keys")
public class SyncIdempotencyKey {
    @Id
    @Column(name = "idempotency_key")
    private String idempotencyKey;

    @Column(name = "device_id", nullable = false)
    private String deviceId;

    @Column(name = "user_id")
    private String userId;

    @Column(nullable = false)
    private String endpoint;

    @Column(name = "response_status", nullable = false)
    private int responseStatus;

    @Column(name = "response_body_ref")
    private String responseBodyRef;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "expires_at")
    private Instant expiresAt;

    public String getIdempotencyKey() { return idempotencyKey; }
    public void setIdempotencyKey(String idempotencyKey) { this.idempotencyKey = idempotencyKey; }
    public String getDeviceId() { return deviceId; }
    public void setDeviceId(String deviceId) { this.deviceId = deviceId; }
    public String getUserId() { return userId; }
    public void setUserId(String userId) { this.userId = userId; }
    public String getEndpoint() { return endpoint; }
    public void setEndpoint(String endpoint) { this.endpoint = endpoint; }
    public int getResponseStatus() { return responseStatus; }
    public void setResponseStatus(int responseStatus) { this.responseStatus = responseStatus; }
    public String getResponseBodyRef() { return responseBodyRef; }
    public void setResponseBodyRef(String responseBodyRef) { this.responseBodyRef = responseBodyRef; }
    public Instant getCreatedAt() { return createdAt; }
    public void setCreatedAt(Instant createdAt) { this.createdAt = createdAt; }
    public Instant getExpiresAt() { return expiresAt; }
    public void setExpiresAt(Instant expiresAt) { this.expiresAt = expiresAt; }
}
