package com.nutritrack.sync;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.Collection;
import java.util.List;

public interface SyncChangeLogRepository extends JpaRepository<SyncChangeLog, Long> {
    List<SyncChangeLog> findByCursorSeqGreaterThanAndAwcIdInOrderByCursorSeqAsc(
            Long cursorSeq, Collection<String> awcIds
    );
    List<SyncChangeLog> findByCursorSeqGreaterThanOrderByCursorSeqAsc(Long cursorSeq);
}
