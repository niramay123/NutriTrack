package com.nutritrack.audit;

import com.nutritrack.shared.PageResponse;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1/audit")
@PreAuthorize("hasAnyRole('ADMINISTRATOR', 'SUPERVISOR')")
public class AuditController {

    private final AuditRecordRepository repo;

    public AuditController(AuditRecordRepository repo) {
        this.repo = repo;
    }

    @GetMapping
    public PageResponse<AuditRecord> list(
            @RequestParam(required = false) String entityType,
            @RequestParam(required = false) String entityId,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "25") int size
    ) {
        int safeSize = Math.min(Math.max(size, 1), 100);
        PageRequest pr = PageRequest.of(Math.max(page, 0), safeSize);
        Page<AuditRecord> res = (entityType != null && entityId != null)
                ? repo.findByEntityTypeAndEntityIdOrderByOccurredAtDesc(entityType, entityId, pr)
                : repo.findAllByOrderByOccurredAtDesc(pr);
        return new PageResponse<>(res.getContent(), res.getNumber(), res.getSize(), res.getTotalElements(), res.getTotalPages());
    }
}
