package com.nutritrack.sync;

import org.springframework.data.jpa.repository.JpaRepository;

public interface SyncIdempotencyKeyRepository extends JpaRepository<SyncIdempotencyKey, String> {}
