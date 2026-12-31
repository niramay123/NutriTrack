package com.nutritrack.screening;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;

@Entity
@Table(name = "status_transitions")
public class StatusTransition {
    @Id
    private String id;

    @Column(name = "child_id", nullable = false)
    private String childId;

    @Column(name = "previous_screening_id")
    private String previousScreeningId;

    @Column(name = "current_screening_id", nullable = false, unique = true)
    private String currentScreeningId;

    @Column(name = "previous_classification")
    private String previousClassification;

    @Column(name = "current_classification", nullable = false)
    private String currentClassification;

    @Column(name = "transition_code", nullable = false)
    private String transitionCode;

    @Column(name = "transition_category", nullable = false)
    private String transitionCategory;

    @Column(name = "computed_at", nullable = false)
    private Instant computedAt;

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }
    public String getChildId() { return childId; }
    public void setChildId(String childId) { this.childId = childId; }
    public String getPreviousScreeningId() { return previousScreeningId; }
    public void setPreviousScreeningId(String previousScreeningId) { this.previousScreeningId = previousScreeningId; }
    public String getCurrentScreeningId() { return currentScreeningId; }
    public void setCurrentScreeningId(String currentScreeningId) { this.currentScreeningId = currentScreeningId; }
    public String getPreviousClassification() { return previousClassification; }
    public void setPreviousClassification(String previousClassification) { this.previousClassification = previousClassification; }
    public String getCurrentClassification() { return currentClassification; }
    public void setCurrentClassification(String currentClassification) { this.currentClassification = currentClassification; }
    public String getTransitionCode() { return transitionCode; }
    public void setTransitionCode(String transitionCode) { this.transitionCode = transitionCode; }
    public String getTransitionCategory() { return transitionCategory; }
    public void setTransitionCategory(String transitionCategory) { this.transitionCategory = transitionCategory; }
    public Instant getComputedAt() { return computedAt; }
    public void setComputedAt(Instant computedAt) { this.computedAt = computedAt; }
}
