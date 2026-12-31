package com.nutritrack.children;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.time.LocalDate;

@Entity
@Table(name = "children")
public class Child {
    @Id
    private String id;

    @Column(name = "permanent_child_id", nullable = false, unique = true)
    private String permanentChildId;

    @Column(name = "display_name", nullable = false)
    private String displayName;

    @Column(name = "normalised_name", nullable = false)
    private String normalisedName;

    private LocalDate dob;

    @Column(name = "dob_is_estimated", nullable = false)
    private boolean dobIsEstimated;

    @Column(nullable = false)
    private String gender = "UNKNOWN";

    @Column(name = "guardian_name")
    private String guardianName;

    @Column(name = "guardian_normalised_name")
    private String guardianNormalisedName;

    @Column(name = "guardian_relation")
    private String guardianRelation;

    @Column(name = "guardian_contact")
    private String guardianContact;

    @Column(name = "current_awc_id", nullable = false)
    private String currentAwcId;

    @Column(name = "registration_date", nullable = false)
    private LocalDate registrationDate;

    @Column(name = "registration_source", nullable = false)
    private String registrationSource;

    @Column(name = "merged_into_child_id")
    private String mergedIntoChildId;

    @Column(name = "is_archived", nullable = false)
    private boolean isArchived;

    @Column(name = "archived_at")
    private Instant archivedAt;

    @Column(name = "archived_by")
    private String archivedBy;

    @Column(name = "archive_reason")
    private String archiveReason;

    @Column(nullable = false)
    private int version = 1;

    @Column(name = "created_by")
    private String createdBy;

    @Column(name = "created_device_id", nullable = false)
    private String createdDeviceId;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getPermanentChildId() { return permanentChildId; }
    public void setPermanentChildId(String permanentChildId) { this.permanentChildId = permanentChildId; }
    public String getDisplayName() { return displayName; }
    public void setDisplayName(String displayName) { this.displayName = displayName; }
    public String getNormalisedName() { return normalisedName; }
    public void setNormalisedName(String normalisedName) { this.normalisedName = normalisedName; }
    public LocalDate getDob() { return dob; }
    public void setDob(LocalDate dob) { this.dob = dob; }
    public boolean isDobIsEstimated() { return dobIsEstimated; }
    public void setDobIsEstimated(boolean dobIsEstimated) { this.dobIsEstimated = dobIsEstimated; }
    public String getGender() { return gender; }
    public void setGender(String gender) { this.gender = gender; }
    public String getGuardianName() { return guardianName; }
    public void setGuardianName(String guardianName) { this.guardianName = guardianName; }
    public String getGuardianNormalisedName() { return guardianNormalisedName; }
    public void setGuardianNormalisedName(String guardianNormalisedName) { this.guardianNormalisedName = guardianNormalisedName; }
    public String getGuardianRelation() { return guardianRelation; }
    public void setGuardianRelation(String guardianRelation) { this.guardianRelation = guardianRelation; }
    public String getGuardianContact() { return guardianContact; }
    public void setGuardianContact(String guardianContact) { this.guardianContact = guardianContact; }
    public String getCurrentAwcId() { return currentAwcId; }
    public void setCurrentAwcId(String currentAwcId) { this.currentAwcId = currentAwcId; }
    public LocalDate getRegistrationDate() { return registrationDate; }
    public void setRegistrationDate(LocalDate registrationDate) { this.registrationDate = registrationDate; }
    public String getRegistrationSource() { return registrationSource; }
    public void setRegistrationSource(String registrationSource) { this.registrationSource = registrationSource; }
    public String getMergedIntoChildId() { return mergedIntoChildId; }
    public void setMergedIntoChildId(String mergedIntoChildId) { this.mergedIntoChildId = mergedIntoChildId; }
    public boolean isArchived() { return isArchived; }
    public void setArchived(boolean archived) { isArchived = archived; }
    public Instant getArchivedAt() { return archivedAt; }
    public void setArchivedAt(Instant archivedAt) { this.archivedAt = archivedAt; }
    public String getArchivedBy() { return archivedBy; }
    public void setArchivedBy(String archivedBy) { this.archivedBy = archivedBy; }
    public String getArchiveReason() { return archiveReason; }
    public void setArchiveReason(String archiveReason) { this.archiveReason = archiveReason; }
    public int getVersion() { return version; }
    public void setVersion(int version) { this.version = version; }
    public String getCreatedBy() { return createdBy; }
    public void setCreatedBy(String createdBy) { this.createdBy = createdBy; }
    public String getCreatedDeviceId() { return createdDeviceId; }
    public void setCreatedDeviceId(String createdDeviceId) { this.createdDeviceId = createdDeviceId; }
    public Instant getCreatedAt() { return createdAt; }
    public void setCreatedAt(Instant createdAt) { this.createdAt = createdAt; }
    public Instant getUpdatedAt() { return updatedAt; }
    public void setUpdatedAt(Instant updatedAt) { this.updatedAt = updatedAt; }
}
