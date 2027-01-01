package com.nutritrack.screening;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;
import java.util.Optional;

public interface StatusTransitionRepository extends JpaRepository<StatusTransition, String> {
    Optional<StatusTransition> findByCurrentScreeningId(String currentScreeningId);
    List<StatusTransition> findByChildId(String childId);
    List<StatusTransition> findByChildIdIn(java.util.Collection<String> childIds);
}
