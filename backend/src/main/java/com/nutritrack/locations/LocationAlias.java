package com.nutritrack.locations;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

@Entity
@Table(name = "location_aliases")
public class LocationAlias {
    @Id
    private String id;

    @Column(name = "location_id", nullable = false)
    private String locationId;

    @Column(name = "alias_name", nullable = false)
    private String aliasName;

    @Column(name = "normalised_alias", nullable = false)
    private String normalisedAlias;

    @Column(name = "source_import_batch_id")
    private String sourceImportBatchId;

    @Column(name = "confirmed_by")
    private String confirmedBy;

    @Column(name = "confirmed_at", nullable = false)
    private Instant confirmedAt;

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getLocationId() { return locationId; }
    public void setLocationId(String locationId) { this.locationId = locationId; }
    public String getAliasName() { return aliasName; }
    public void setAliasName(String aliasName) { this.aliasName = aliasName; }
    public String getNormalisedAlias() { return normalisedAlias; }
    public void setNormalisedAlias(String normalisedAlias) { this.normalisedAlias = normalisedAlias; }
    public String getSourceImportBatchId() { return sourceImportBatchId; }
    public void setSourceImportBatchId(String sourceImportBatchId) { this.sourceImportBatchId = sourceImportBatchId; }
    public String getConfirmedBy() { return confirmedBy; }
    public void setConfirmedBy(String confirmedBy) { this.confirmedBy = confirmedBy; }
    public Instant getConfirmedAt() { return confirmedAt; }
    public void setConfirmedAt(Instant confirmedAt) { this.confirmedAt = confirmedAt; }
}
