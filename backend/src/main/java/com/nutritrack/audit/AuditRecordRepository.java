package com.nutritrack.audit;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;

public interface AuditRecordRepository extends JpaRepository<AuditRecord, String> {
    Page<AuditRecord> findByEntityTypeAndEntityIdOrderByOccurredAtDesc(String entityType, String entityId, Pageable pageable);
    Page<AuditRecord> findAllByOrderByOccurredAtDesc(Pageable pageable);
}
