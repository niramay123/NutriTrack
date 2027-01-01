package com.nutritrack.screening;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;
import java.util.Optional;

public interface FollowUpOutcomeRepository extends JpaRepository<FollowUpOutcome, String> {
    Optional<FollowUpOutcome> findByChildIdAndCycleId(String childId, String cycleId);
    List<FollowUpOutcome> findByChildId(String childId);
    List<FollowUpOutcome> findByChildIdIn(java.util.Collection<String> childIds);
    List<FollowUpOutcome> findByAwcIdAndCycleId(String awcId, String cycleId);
}
