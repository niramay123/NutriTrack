package com.nutritrack.children;

import com.nutritrack.auth.CurrentUser;
import com.nutritrack.shared.PageResponse;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/v1/children")
public class ChildController {

    private final ChildService childService;

    public ChildController(ChildService childService) {
        this.childService = childService;
    }

    @GetMapping
    public PageResponse<Child> list(
            @AuthenticationPrincipal CurrentUser user,
            @RequestParam(required = false) String q,
            @RequestParam(required = false) String awcId,
            @RequestParam(required = false) String gender,
            @RequestParam(defaultValue = "false") boolean includeArchived,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "25") int size
    ) {
        return childService.search(user, q, awcId, gender, includeArchived, page, size);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasAnyRole('ADMINISTRATOR', 'SUPERVISOR', 'FIELD_WORKER')")
    public Child register(@AuthenticationPrincipal CurrentUser user, @RequestBody ChildService.RegisterChildRequest req) {
        return childService.register(user, req, false);
    }

    @GetMapping("/{childId}")
    public Child get(@AuthenticationPrincipal CurrentUser user, @PathVariable String childId) {
        return childService.getByIdFollowingMerge(user, childId);
    }

    @PatchMapping("/{childId}")
    @PreAuthorize("hasAnyRole('ADMINISTRATOR', 'SUPERVISOR', 'FIELD_WORKER')")
    public Child patch(
            @AuthenticationPrincipal CurrentUser user,
            @PathVariable String childId,
            @RequestBody ChildService.PatchChildRequest req
    ) {
        return childService.patch(user, childId, req);
    }

    @PostMapping("/{childId}/transfer")
    @PreAuthorize("hasAnyRole('ADMINISTRATOR', 'SUPERVISOR', 'FIELD_WORKER')")
    public Child transfer(
            @AuthenticationPrincipal CurrentUser user,
            @PathVariable String childId,
            @RequestBody ChildService.TransferRequest req
    ) {
        return childService.transfer(user, childId, req);
    }

    @PostMapping("/{childId}/archive")
    @PreAuthorize("hasAnyRole('ADMINISTRATOR', 'SUPERVISOR')")
    public Child archive(
            @AuthenticationPrincipal CurrentUser user,
            @PathVariable String childId,
            @RequestBody ChildService.ArchiveRequest req
    ) {
        return childService.setArchived(user, childId, true, req.reason());
    }

    @PostMapping("/{childId}/restore")
    @PreAuthorize("hasAnyRole('ADMINISTRATOR', 'SUPERVISOR')")
    public Child restore(@AuthenticationPrincipal CurrentUser user, @PathVariable String childId) {
        return childService.setArchived(user, childId, false, null);
    }

    @GetMapping("/{childId}/aliases")
    public List<ChildNameAlias> aliases(@AuthenticationPrincipal CurrentUser user, @PathVariable String childId) {
        return childService.listAliases(user, childId);
    }

    @PostMapping("/{childId}/aliases")
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasAnyRole('ADMINISTRATOR', 'SUPERVISOR', 'FIELD_WORKER')")
    public ChildNameAlias addAlias(
            @AuthenticationPrincipal CurrentUser user,
            @PathVariable String childId,
            @RequestBody ChildService.AddAliasRequest req
    ) {
        return childService.addAlias(user, childId, req);
    }

    @PostMapping("/merge/preview")
    @PreAuthorize("hasAnyRole('ADMINISTRATOR', 'SUPERVISOR')")
    public ChildService.MergePreview previewMerge(
            @AuthenticationPrincipal CurrentUser user,
            @RequestBody ChildService.MergeRequest req
    ) {
        return childService.previewMerge(user, req.sourceChildId(), req.targetChildId());
    }

    @PostMapping("/merge")
    @PreAuthorize("hasAnyRole('ADMINISTRATOR', 'SUPERVISOR')")
    public ChildMergeHistory merge(
            @AuthenticationPrincipal CurrentUser user,
            @RequestBody ChildService.MergeRequest req
    ) {
        return childService.merge(user, req);
    }
}
