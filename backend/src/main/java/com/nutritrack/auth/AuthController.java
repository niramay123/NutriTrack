package com.nutritrack.auth;

import com.nutritrack.audit.AuditService;
import com.nutritrack.shared.ApiException;
import com.nutritrack.users.User;
import com.nutritrack.users.UserLocationScope;
import com.nutritrack.users.UserLocationScopeRepository;
import com.nutritrack.users.UserRepository;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

@RestController
@RequestMapping("/api/v1/auth")
public class AuthController {

    public record LoginRequest(@NotBlank String staffId, @NotBlank String password, String deviceId) {}
    public record RefreshRequest(@NotBlank String refreshToken, String deviceId) {}
    public record AuthUserDto(String id, String staffId, String fullName, String role, List<String> assignedLocationIds) {}
    public record TokenResponse(String accessToken, String refreshToken, long expiresInSeconds, AuthUserDto user) {}

    private final UserRepository userRepo;
    private final UserLocationScopeRepository scopeRepo;
    private final RefreshTokenRepository refreshRepo;
    private final PasswordEncoder passwordEncoder;
    private final JwtService jwtService;
    private final AuditService auditService;

    public AuthController(
            UserRepository userRepo,
            UserLocationScopeRepository scopeRepo,
            RefreshTokenRepository refreshRepo,
            PasswordEncoder passwordEncoder,
            JwtService jwtService,
            AuditService auditService
    ) {
        this.userRepo = userRepo;
        this.scopeRepo = scopeRepo;
        this.refreshRepo = refreshRepo;
        this.passwordEncoder = passwordEncoder;
        this.jwtService = jwtService;
        this.auditService = auditService;
    }

    @PostMapping("/login")
    @Transactional
    public TokenResponse login(@Valid @RequestBody LoginRequest req) {
        User u = userRepo.findByStaffIdIgnoreCase(req.staffId().trim())
                .orElseThrow(() -> new ApiException(HttpStatus.UNAUTHORIZED, "INVALID_CREDENTIALS", "Invalid staff ID or password."));
        if (!u.isActive() || !passwordEncoder.matches(req.password(), u.getPasswordHash())) {
            auditService.record(u.getId(), u.getRole().getCode(), req.deviceId(), "MOBILE_APP",
                    "LOGIN_FAILED", "USER", u.getId(), null, null, null);
            throw new ApiException(HttpStatus.UNAUTHORIZED, "INVALID_CREDENTIALS", "Invalid staff ID or password.");
        }
        u.setLastLoginAt(Instant.now());
        u.setUpdatedAt(Instant.now());
        userRepo.save(u);
        auditService.record(u.getId(), u.getRole().getCode(), req.deviceId(), "MOBILE_APP",
                "LOGIN_SUCCESS", "USER", u.getId(), null, null, null);
        return issueTokens(u, req.deviceId());
    }

    @PostMapping("/refresh")
    @Transactional
    public TokenResponse refresh(@Valid @RequestBody RefreshRequest req) {
        String hash = jwtService.sha256Hex(req.refreshToken());
        RefreshToken rt = refreshRepo.findByTokenHash(hash)
                .orElseThrow(() -> new ApiException(HttpStatus.UNAUTHORIZED, "INVALID_REFRESH_TOKEN", "Session expired. Please sign in again."));
        if (rt.getRevokedAt() != null || rt.getExpiresAt().isBefore(Instant.now())) {
            throw new ApiException(HttpStatus.UNAUTHORIZED, "REFRESH_EXPIRED", "Session expired. Please sign in again.");
        }
        User u = userRepo.findById(rt.getUserId())
                .filter(User::isActive)
                .orElseThrow(() -> new ApiException(HttpStatus.UNAUTHORIZED, "ACCOUNT_INACTIVE", "Account is inactive."));
        rt.setRevokedAt(Instant.now());
        refreshRepo.save(rt);
        return issueTokens(u, req.deviceId() != null ? req.deviceId() : rt.getDeviceId());
    }

    @PostMapping("/logout")
    @Transactional
    public void logout(@RequestBody(required = false) RefreshRequest req, @AuthenticationPrincipal CurrentUser user) {
        if (req != null && req.refreshToken() != null && !req.refreshToken().isBlank()) {
            refreshRepo.findByTokenHash(jwtService.sha256Hex(req.refreshToken())).ifPresent(rt -> {
                rt.setRevokedAt(Instant.now());
                refreshRepo.save(rt);
            });
        }
        if (user != null) {
            auditService.record(user.userId(), user.roleCode(), null, "MOBILE_APP",
                    "LOGOUT", "USER", user.userId(), null, null, null);
        }
    }

    @GetMapping("/me")
    public AuthUserDto me(@AuthenticationPrincipal CurrentUser user) {
        return new AuthUserDto(
                user.userId(), user.staffId(), user.fullName(), user.roleCode(),
                user.assignedLocationIds().stream().sorted().toList()
        );
    }

    private TokenResponse issueTokens(User u, String deviceId) {
        String access = jwtService.createAccessToken(u.getId(), u.getStaffId(), u.getRole().getCode());
        String rawRefresh = jwtService.generateOpaqueRefreshToken();
        RefreshToken rt = new RefreshToken();
        rt.setId(UUID.randomUUID().toString());
        rt.setUserId(u.getId());
        rt.setTokenHash(jwtService.sha256Hex(rawRefresh));
        rt.setDeviceId(deviceId);
        rt.setExpiresAt(jwtService.refreshExpiry());
        rt.setCreatedAt(Instant.now());
        refreshRepo.save(rt);

        List<String> locs = scopeRepo.findByUserId(u.getId()).stream()
                .map(UserLocationScope::getLocationId)
                .sorted()
                .toList();
        return new TokenResponse(
                access, rawRefresh, jwtService.getAccessTokenSeconds(),
                new AuthUserDto(u.getId(), u.getStaffId(), u.getFullName(), u.getRole().getCode(), locs)
        );
    }
}
