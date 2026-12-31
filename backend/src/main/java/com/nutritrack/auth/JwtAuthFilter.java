package com.nutritrack.auth;

import com.nutritrack.users.User;
import com.nutritrack.users.UserLocationScope;
import com.nutritrack.users.UserLocationScopeRepository;
import com.nutritrack.users.UserRepository;
import io.jsonwebtoken.Claims;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.util.List;
import java.util.Optional;
import java.util.Set;
import java.util.stream.Collectors;

@Component
public class JwtAuthFilter extends OncePerRequestFilter {

    private final JwtService jwtService;
    private final UserRepository userRepo;
    private final UserLocationScopeRepository scopeRepo;

    public JwtAuthFilter(
            JwtService jwtService,
            UserRepository userRepo,
            UserLocationScopeRepository scopeRepo
    ) {
        this.jwtService = jwtService;
        this.userRepo = userRepo;
        this.scopeRepo = scopeRepo;
    }

    @Override
    protected void doFilterInternal(
            HttpServletRequest request,
            HttpServletResponse response,
            FilterChain filterChain
    ) throws ServletException, IOException {
        String header = request.getHeader("Authorization");
        if (header != null && header.startsWith("Bearer ")) {
            String token = header.substring(7).trim();
            try {
                Claims claims = jwtService.parseAccessToken(token);
                String userId = claims.getSubject();
                Optional<User> opt = userRepo.findById(userId);
                if (opt.isPresent() && opt.get().isActive()) {
                    User u = opt.get();
                    String roleCode = u.getRole().getCode();
                    Set<String> locs = scopeRepo.findByUserId(u.getId()).stream()
                            .map(UserLocationScope::getLocationId)
                            .collect(Collectors.toSet());
                    CurrentUser principal = new CurrentUser(
                            u.getId(), u.getStaffId(), u.getFullName(), roleCode, locs
                    );
                    UsernamePasswordAuthenticationToken auth = new UsernamePasswordAuthenticationToken(
                            principal,
                            null,
                            List.of(new SimpleGrantedAuthority("ROLE_" + roleCode))
                    );
                    SecurityContextHolder.getContext().setAuthentication(auth);
                }
            } catch (Exception ignored) {
                // Invalid/expired token leaves SecurityContext empty -> 401 on protected routes.
                SecurityContextHolder.clearContext();
            }
        }
        filterChain.doFilter(request, response);
    }
}
