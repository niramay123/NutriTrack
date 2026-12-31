package com.nutritrack.users;

import com.nutritrack.audit.AuditService;
import com.nutritrack.auth.CurrentUser;
import com.nutritrack.shared.ApiException;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

@RestController
@RequestMapping("/api/v1/users")
@PreAuthorize("hasRole('ADMINISTRATOR')")
public class UserController {

    public record UserDto(String id, String staffId, String fullName, String role, boolean active, List<String> locationIds) {}
    public record CreateUserRequest(@NotBlank String staffId, @NotBlank String fullName, @NotBlank String password, @NotBlank String roleCode, List<String> locationIds) {}
    public record PatchUserRequest(String roleCode, Boolean active, List<String> locationIds) {}

    private final UserRepository userRepo;
    private final RoleRepository roleRepo;
    private final UserLocationScopeRepository scopeRepo;
    private final PasswordEncoder encoder;
    private final AuditService auditService;

    public UserController(
            UserRepository userRepo,
            RoleRepository roleRepo,
            UserLocationScopeRepository scopeRepo,
            PasswordEncoder encoder,
            AuditService auditService
    ) {
        this.userRepo = userRepo;
        this.roleRepo = roleRepo;
        this.scopeRepo = scopeRepo;
        this.encoder = encoder;
        this.auditService = auditService;
    }

    @GetMapping
    public List<UserDto> list() {
        return userRepo.findAll().stream().map(this::toDto).toList();
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    @Transactional
    public UserDto create(@Valid @RequestBody CreateUserRequest req, @AuthenticationPrincipal CurrentUser actor) {
        if (userRepo.findByStaffIdIgnoreCase(req.staffId().trim()).isPresent()) {
            throw new ApiException(HttpStatus.CONFLICT, "STAFF_ID_EXISTS", "Staff ID already exists.");
        }
        Role role = roleRepo.findByCode(req.roleCode())
                .orElseThrow(() -> new ApiException(HttpStatus.BAD_REQUEST, "INVALID_ROLE", "Unknown role code."));
        Instant now = Instant.now();
        User u = new User();
        u.setId(UUID.randomUUID().toString());
        u.setStaffId(req.staffId().trim());
        u.setFullName(req.fullName().trim());
        u.setPasswordHash(encoder.encode(req.password()));
        u.setRole(role);
        u.setActive(true);
        u.setCreatedAt(now);
        u.setUpdatedAt(now);
        userRepo.save(u);
        replaceScopes(u.getId(), req.locationIds());
        auditService.record(actor.userId(), actor.roleCode(), null, "WEB_ADMIN",
                "USER_CREATED", "USER", u.getId(), null, "{\"role\":\"" + role.getCode() + "\"}", null);
        return toDto(u);
    }

    @PatchMapping("/{id}")
    @Transactional
    public UserDto patch(@PathVariable String id, @RequestBody PatchUserRequest req, @AuthenticationPrincipal CurrentUser actor) {
        User u = userRepo.findById(id)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "USER_NOT_FOUND", "User not found."));
        if (req.roleCode() != null) {
            Role role = roleRepo.findByCode(req.roleCode())
                    .orElseThrow(() -> new ApiException(HttpStatus.BAD_REQUEST, "INVALID_ROLE", "Unknown role code."));
            u.setRole(role);
        }
        if (req.active() != null) u.setActive(req.active());
        u.setUpdatedAt(Instant.now());
        userRepo.save(u);
        if (req.locationIds() != null) replaceScopes(u.getId(), req.locationIds());
        auditService.record(actor.userId(), actor.roleCode(), null, "WEB_ADMIN",
                "USER_UPDATED", "USER", u.getId(), null, null, null);
        return toDto(u);
    }

    private void replaceScopes(String userId, List<String> locationIds) {
        scopeRepo.deleteByUserId(userId);
        if (locationIds == null) return;
        Instant now = Instant.now();
        for (String locId : locationIds.stream().distinct().toList()) {
            UserLocationScope s = new UserLocationScope();
            s.setId(UUID.randomUUID().toString());
            s.setUserId(userId);
            s.setLocationId(locId);
            s.setCreatedAt(now);
            scopeRepo.save(s);
        }
    }

    private UserDto toDto(User u) {
        List<String> locs = scopeRepo.findByUserId(u.getId()).stream()
                .map(UserLocationScope::getLocationId).toList();
        return new UserDto(u.getId(), u.getStaffId(), u.getFullName(), u.getRole().getCode(), u.isActive(), locs);
    }
}
