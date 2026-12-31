package com.nutritrack.imports;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.Optional;

public interface ImportBatchRepository extends JpaRepository<ImportBatch, String> {
    Optional<ImportBatch> findFirstByFileSha256OrderByStartedAtDesc(String fileSha256);
}
