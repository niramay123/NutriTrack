package com.nutritrack.screening;

import com.nutritrack.auth.CurrentUser;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/v1")
public class ScreeningController {

    private final ScreeningService screeningService;

    public ScreeningController(ScreeningService screeningService) {
        this.screeningService = screeningService;
    }

    @GetMapping("/children/{childId}/screenings")
    public List<ScreeningRecord> history(
            @AuthenticationPrincipal CurrentUser user,
            @PathVariable String childId,
            @RequestParam(defaultValue = "false") boolean includeSuperseded
    ) {
        return screeningService.history(user, childId, includeSuperseded);
    }

    @PostMapping("/children/{childId}/screenings")
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasAnyRole('ADMINISTRATOR', 'SUPERVISOR', 'FIELD_WORKER')")
    public ScreeningRecord create(
            @AuthenticationPrincipal CurrentUser user,
            @PathVariable String childId,
            @RequestBody ScreeningService.CreateScreeningRequest req
    ) {
        return screeningService.create(user, childId, req);
    }

    @PostMapping("/screenings/{screeningId}/correct")
    @PreAuthorize("hasAnyRole('ADMINISTRATOR', 'SUPERVISOR')")
    public ScreeningRecord correct(
            @AuthenticationPrincipal CurrentUser user,
            @PathVariable String screeningId,
            @RequestBody ScreeningService.CorrectScreeningRequest req
    ) {
        return screeningService.correct(user, screeningId, req);
    }

    @GetMapping("/transitions/matrix")
    public ScreeningService.TransitionMatrixResponse matrix(
            @AuthenticationPrincipal CurrentUser user,
            @RequestParam(required = false) String screeningYear,
            @RequestParam(required = false) String visitType,
            @RequestParam(required = false) String awcId
    ) {
        return screeningService.transitionMatrix(user, screeningYear, visitType, awcId);
    }
}
