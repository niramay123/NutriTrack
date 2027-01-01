package com.nutritrack.children;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;
import java.util.Optional;

public interface ChildNameAliasRepository extends JpaRepository<ChildNameAlias, String> {
    List<ChildNameAlias> findByChildId(String childId);
    List<ChildNameAlias> findByChildIdIn(java.util.Collection<String> childIds);
    List<ChildNameAlias> findByNormalisedAliasContaining(String normalisedAlias);
    Optional<ChildNameAlias> findByChildIdAndNormalisedAlias(String childId, String normalisedAlias);
}
