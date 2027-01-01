package com.nutritrack.screening;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;
import java.util.Optional;

public interface ScreeningRecordRepository extends JpaRepository<ScreeningRecord, String> {
    List<ScreeningRecord> findByChildIdAndIsSupersededFalseOrderByScreeningDateDescCreatedAtDesc(String childId);
    List<ScreeningRecord> findByChildIdOrderByScreeningDateDescCreatedAtDesc(String childId);
    List<ScreeningRecord> findByAwcIdInAndIsSupersededFalse(java.util.Collection<String> awcIds);
    Optional<ScreeningRecord> findByClientMutationId(String clientMutationId);
    List<ScreeningRecord> findByChildId(String childId);
    List<ScreeningRecord> findByChildIdIn(java.util.Collection<String> childIds);
}
