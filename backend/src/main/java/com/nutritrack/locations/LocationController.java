package com.nutritrack.locations;

import com.nutritrack.auth.CurrentUser;
import com.nutritrack.shared.ApiException;
import com.nutritrack.shared.TextNormaliser;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Set;
import java.util.UUID;

@RestController
@RequestMapping("/api/v1")
public class LocationController {

    public record CreateLocationRequest(@NotBlank String type, @NotBlank String name, String code, String parentId) {}
    public record CreateCycleRequest(@NotBlank String screeningYear, @NotBlank String cycleType, @NotBlank String label, LocalDate startDate, LocalDate endDate, boolean active) {}

    private final LocationRepository locationRepo;
    private final ScreeningCycleRepository cycleRepo;
    private final LocationScopeService scopeService;

    public LocationController(
            LocationRepository locationRepo,
            ScreeningCycleRepository cycleRepo,
            LocationScopeService scopeService
    ) {
        this.locationRepo = locationRepo;
        this.cycleRepo = cycleRepo;
        this.scopeService = scopeService;
    }

    @GetMapping("/locations")
    public List<Location> listLocations(
            @RequestParam(required = false) String type,
            @RequestParam(required = false) String parentId,
            @RequestParam(required = false) String q,
            @AuthenticationPrincipal CurrentUser user
    ) {
        List<Location> base = type != null
                ? locationRepo.findByTypeOrderByNameAsc(type)
                : (parentId != null ? locationRepo.findByParentIdOrderByNameAsc(parentId) : locationRepo.findAll());
        Set<String> allowedAwcs = scopeService.permittedAwcIds(user.userId(), user.roleCode());
        String normQ = q == null ? "" : TextNormaliser.normaliseAwc(q);
        return base.stream()
                .filter(l -> "ADMINISTRATOR".equals(user.roleCode())
                        || !"AWC".equals(l.getType())
                        || allowedAwcs.contains(l.getId()))
                .filter(l -> normQ.isEmpty() || l.getNormalisedName().contains(normQ))
                .toList();
    }

    @PostMapping("/locations")
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasRole('ADMINISTRATOR')")
    @Transactional
    public Location createLocation(@Valid @RequestBody CreateLocationRequest req) {
        String norm = "AWC".equals(req.type())
                ? TextNormaliser.normaliseAwc(req.name())
                : TextNormaliser.normaliseName(req.name());
        Instant now = Instant.now();
        Location loc = new Location();
        loc.setId(UUID.randomUUID().toString());
        loc.setType(req.type());
        loc.setName(req.name().trim());
        loc.setNormalisedName(norm);
        loc.setCode(req.code());
        loc.setParentId(req.parentId());
        loc.setActive(true);
        loc.setCreatedAt(now);
        loc.setUpdatedAt(now);
        return locationRepo.save(loc);
    }

    @GetMapping("/cycles")
    public List<ScreeningCycle> listCycles() {
        return cycleRepo.findAllByOrderByStartDateDesc();
    }

    @PostMapping("/cycles")
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasRole('ADMINISTRATOR')")
    @Transactional
    public ScreeningCycle createCycle(@Valid @RequestBody CreateCycleRequest req) {
        if (cycleRepo.findByScreeningYearAndCycleType(req.screeningYear(), req.cycleType()).isPresent()) {
            throw new ApiException(HttpStatus.CONFLICT, "CYCLE_EXISTS", "Cycle already exists for this year and type.");
        }
        ScreeningCycle c = new ScreeningCycle();
        c.setId("cyc-" + req.screeningYear() + "-" + req.cycleType().toLowerCase());
        c.setScreeningYear(req.screeningYear());
        c.setCycleType(req.cycleType());
        c.setLabel(req.label());
        c.setStartDate(req.startDate());
        c.setEndDate(req.endDate());
        c.setActive(req.active());
        return cycleRepo.save(c);
    }
}
