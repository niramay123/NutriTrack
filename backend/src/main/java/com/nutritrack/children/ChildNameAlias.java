package com.nutritrack.children;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

@Entity
@Table(name = "child_name_aliases")
public class ChildNameAlias {
    @Id
    private String id;

    @Column(name = "child_id", nullable = false)
    private String childId;

    @Column(name = "alias_name", nullable = false)
    private String aliasName;

    @Column(name = "normalised_alias", nullable = false)
    private String normalisedAlias;

    @Column(name = "alias_type", nullable = false)
    private String aliasType;

    @Column(name = "source_import_row_id")
    private String sourceImportRowId;

    @Column(name = "created_by")
    private String createdBy;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getChildId() { return childId; }
    public void setChildId(String childId) { this.childId = childId; }
    public String getAliasName() { return aliasName; }
    public void setAliasName(String aliasName) { this.aliasName = aliasName; }
    public String getNormalisedAlias() { return normalisedAlias; }
    public void setNormalisedAlias(String normalisedAlias) { this.normalisedAlias = normalisedAlias; }
    public String getAliasType() { return aliasType; }
    public void setAliasType(String aliasType) { this.aliasType = aliasType; }
    public String getSourceImportRowId() { return sourceImportRowId; }
    public void setSourceImportRowId(String sourceImportRowId) { this.sourceImportRowId = sourceImportRowId; }
    public String getCreatedBy() { return createdBy; }
    public void setCreatedBy(String createdBy) { this.createdBy = createdBy; }
    public Instant getCreatedAt() { return createdAt; }
    public void setCreatedAt(Instant createdAt) { this.createdAt = createdAt; }
}
