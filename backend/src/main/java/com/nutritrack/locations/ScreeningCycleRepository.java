package com.nutritrack.locations;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;
import java.util.Optional;

public interface ScreeningCycleRepository extends JpaRepository<ScreeningCycle, String> {
    List<ScreeningCycle> findAllByOrderByStartDateDesc();
    Optional<ScreeningCycle> findByScreeningYearAndCycleType(String screeningYear, String cycleType);
}
