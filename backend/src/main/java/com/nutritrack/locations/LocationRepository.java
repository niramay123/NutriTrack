package com.nutritrack.locations;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;
import java.util.Optional;

public interface LocationRepository extends JpaRepository<Location, String> {
    List<Location> findByTypeOrderByNameAsc(String type);
    List<Location> findByParentIdOrderByNameAsc(String parentId);
    Optional<Location> findByTypeAndNormalisedNameAndParentId(String type, String normalisedName, String parentId);
    Optional<Location> findByTypeAndNormalisedNameAndParentIdIsNull(String type, String normalisedName);
}
