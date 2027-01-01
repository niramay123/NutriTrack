package com.nutritrack.screening;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.Collection;
import java.util.List;

public interface TreatmentRecordRepository extends JpaRepository<TreatmentRecord, String> {
    List<TreatmentRecord> findByScreeningRecordIdIn(Collection<String> screeningRecordIds);
}
