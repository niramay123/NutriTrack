package com.nutritrack.audit;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.UUID;

@Service
public class AuditService {

    private final AuditRecordRepository repo;

    public AuditService(AuditRecordRepository repo) {
        this.repo = repo;
    }

    @Transactional
    public void record(
            String actorUserId,
            String actorRole,
            String deviceId,
            String source,
            String action,
            String entityType,
            String entityId,
            String previousValuesJson,
            String newValuesJson,
            String reason
    ) {
        AuditRecord rec = new AuditRecord();
        rec.setId(UUID.randomUUID().toString());
        rec.setActorUserId(actorUserId);
        rec.setActorRole(actorRole);
        rec.setDeviceId(deviceId == null || deviceId.isBlank() ? "SERVER" : deviceId);
        rec.setSource(source);
        rec.setAction(action);
        rec.setEntityType(entityType);
        rec.setEntityId(entityId);
        rec.setPreviousValuesJson(previousValuesJson);
        rec.setNewValuesJson(newValuesJson);
        rec.setReason(reason);
        rec.setOccurredAt(Instant.now());
        repo.save(rec);
    }
}
