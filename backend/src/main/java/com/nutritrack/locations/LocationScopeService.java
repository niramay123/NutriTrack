package com.nutritrack.locations;

import com.nutritrack.shared.ApiException;
import com.nutritrack.users.UserLocationScope;
import com.nutritrack.users.UserLocationScopeRepository;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

import java.util.*;

/**
 * Resolves assigned location scopes downward (BLOCK -> BEET -> PHC -> SUBCENTER -> AWC).
 * ADMINISTRATOR has implicit access to all AWCs; other roles are strictly scoped.
 */
@Service
public class LocationScopeService {

    private final LocationRepository locationRepo;
    private final UserLocationScopeRepository scopeRepo;

    public LocationScopeService(
            LocationRepository locationRepo,
            UserLocationScopeRepository scopeRepo
    ) {
        this.locationRepo = locationRepo;
        this.scopeRepo = scopeRepo;
    }

    public Set<String> permittedAwcIds(String userId, String roleCode) {
        if ("ADMINISTRATOR".equals(roleCode)) {
            Set<String> all = new HashSet<>();
            for (Location loc : locationRepo.findByTypeOrderByNameAsc("AWC")) {
                all.add(loc.getId());
            }
            return all;
        }
        List<UserLocationScope> scopes = scopeRepo.findByUserId(userId);
        if (scopes.isEmpty()) return Set.of();

        List<Location> allLocs = locationRepo.findAll();
        Map<String, List<Location>> childrenByParent = new HashMap<>();
        Map<String, Location> byId = new HashMap<>();
        for (Location loc : allLocs) {
            byId.put(loc.getId(), loc);
            if (loc.getParentId() != null) {
                childrenByParent.computeIfAbsent(loc.getParentId(), k -> new ArrayList<>()).add(loc);
            }
        }

        Set<String> awcIds = new HashSet<>();
        Deque<String> queue = new ArrayDeque<>();
        Set<String> visited = new HashSet<>();
        for (UserLocationScope s : scopes) {
            if (visited.add(s.getLocationId())) queue.add(s.getLocationId());
        }
        while (!queue.isEmpty()) {
            String cur = queue.poll();
            Location loc = byId.get(cur);
            if (loc == null) continue;
            if ("AWC".equals(loc.getType())) {
                awcIds.add(loc.getId());
            }
            for (Location child : childrenByParent.getOrDefault(cur, List.of())) {
                if (visited.add(child.getId())) queue.add(child.getId());
            }
        }
        return awcIds;
    }

    public void assertAwcAccess(String userId, String roleCode, String awcId) {
        if ("ADMINISTRATOR".equals(roleCode)) return;
        if (!permittedAwcIds(userId, roleCode).contains(awcId)) {
            throw new ApiException(
                    HttpStatus.FORBIDDEN,
                    "LOCATION_SCOPE_DENIED",
                    "You do not have permission to access this Anganwadi Centre."
            );
        }
    }
}
