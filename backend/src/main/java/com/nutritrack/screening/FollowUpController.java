package com.nutritrack.screening;

import com.nutritrack.auth.CurrentUser;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/v1/follow-ups")
public class FollowUpController {

    private final ScreeningService screeningService;

    public FollowUpController(ScreeningService screeningService) {
        this.screeningService = screeningService;
    }

    @GetMapping
    public List<ScreeningService.FollowUpQueueItem> queue(
            @AuthenticationPrincipal CurrentUser user,
            @RequestParam String awcId,
            @RequestParam String cycleId,
            @RequestParam(required = false) String outcome
    ) {
        return screeningService.followUpQueue(user, awcId, cycleId, outcome);
    }

    @PutMapping("/{childId}/cycles/{cycleId}/outcome")
    @PreAuthorize("hasAnyRole('ADMINISTRATOR', 'SUPERVISOR', 'FIELD_WORKER')")
    public FollowUpOutcome recordOutcome(
            @AuthenticationPrincipal CurrentUser user,
            @PathVariable String childId,
            @PathVariable String cycleId,
            @RequestBody ScreeningService.FollowUpOutcomeRequest req
    ) {
        return screeningService.recordOutcome(user, childId, cycleId, req);
    }
}
