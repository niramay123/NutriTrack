package com.nutritrack.users;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;

public interface UserLocationScopeRepository extends JpaRepository<UserLocationScope, String> {
    List<UserLocationScope> findByUserId(String userId);
    void deleteByUserId(String userId);
}
