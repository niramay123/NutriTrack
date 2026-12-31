package com.nutritrack.config;

import com.nutritrack.users.Role;
import com.nutritrack.users.RoleRepository;
import com.nutritrack.users.User;
import com.nutritrack.users.UserRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.UUID;

/**
 * Env-driven initial admin creation (only when users table is empty and both
 * NUTRITRACK_BOOTSTRAP_ADMIN_STAFF_ID and PASSWORD are explicitly provided).
 */
@Component
public class BootstrapAdminInitializer implements ApplicationRunner {

    private static final Logger log = LoggerFactory.getLogger(BootstrapAdminInitializer.class);

    private final UserRepository userRepo;
    private final RoleRepository roleRepo;
    private final PasswordEncoder encoder;
    private final String staffId;
    private final String password;
    private final String fullName;

    public BootstrapAdminInitializer(
            UserRepository userRepo,
            RoleRepository roleRepo,
            PasswordEncoder encoder,
            @Value("${nutritrack.security.bootstrap-admin-staff-id:}") String staffId,
            @Value("${nutritrack.security.bootstrap-admin-password:}") String password,
            @Value("${nutritrack.security.bootstrap-admin-name:System Administrator}") String fullName
    ) {
        this.userRepo = userRepo;
        this.roleRepo = roleRepo;
        this.encoder = encoder;
        this.staffId = staffId;
        this.password = password;
        this.fullName = fullName;
    }

    @Override
    @Transactional
    public void run(ApplicationArguments args) {
        if (userRepo.count() > 0 || staffId == null || staffId.isBlank()
                || password == null || password.isBlank()) {
            return;
        }
        Role adminRole = roleRepo.findByCode("ADMINISTRATOR")
                .orElseThrow(() -> new IllegalStateException("ADMINISTRATOR role missing"));
        Instant now = Instant.now();
        User u = new User();
        u.setId(UUID.randomUUID().toString());
        u.setStaffId(staffId.trim());
        u.setFullName(fullName.trim());
        u.setPasswordHash(encoder.encode(password));
        u.setRole(adminRole);
        u.setActive(true);
        u.setMustChangePassword(true);
        u.setCreatedAt(now);
        u.setUpdatedAt(now);
        userRepo.save(u);
        log.info("Bootstrapped initial ADMINISTRATOR user staffId={}", u.getStaffId());
    }
}
