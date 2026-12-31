package com.nutritrack.children;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;
import java.util.Optional;

public interface ChildRepository extends JpaRepository<Child, String> {
    Optional<Child> findByPermanentChildId(String permanentChildId);
    List<Child> findByNormalisedNameAndMergedIntoChildIdIsNull(String normalisedName);
    List<Child> findByCurrentAwcIdInAndMergedIntoChildIdIsNull(java.util.Collection<String> awcIds);
}
