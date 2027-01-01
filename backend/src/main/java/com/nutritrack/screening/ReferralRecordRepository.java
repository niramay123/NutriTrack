package com.nutritrack.screening;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.Collection;
import java.util.List;

public interface ReferralRecordRepository extends JpaRepository<ReferralRecord, String> {
    List<ReferralRecord> findByScreeningRecordIdIn(Collection<String> screeningRecordIds);
}
