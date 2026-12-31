-- NutriTrack Backend Initial Schema (mirrors mobile Drift v3 + server auth/sync tables)
-- Compatible with PostgreSQL 16 and H2 MODE=PostgreSQL (for automated tests).

CREATE TABLE id_sequences (
    scope_key   VARCHAR(100) PRIMARY KEY,
    last_value  BIGINT NOT NULL DEFAULT 0,
    updated_at  TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE TABLE roles (
    id           VARCHAR(64) PRIMARY KEY,
    code         VARCHAR(50) NOT NULL UNIQUE,
    display_name VARCHAR(100) NOT NULL
);

CREATE TABLE users (
    id                   VARCHAR(64) PRIMARY KEY,
    staff_id             VARCHAR(80) NOT NULL UNIQUE,
    full_name            VARCHAR(150) NOT NULL,
    password_hash        VARCHAR(255) NOT NULL,
    role_id              VARCHAR(64) NOT NULL REFERENCES roles(id),
    is_active            BOOLEAN NOT NULL DEFAULT TRUE,
    must_change_password BOOLEAN NOT NULL DEFAULT FALSE,
    last_login_at        TIMESTAMP WITH TIME ZONE,
    created_at           TIMESTAMP WITH TIME ZONE NOT NULL,
    updated_at           TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE TABLE locations (
    id              VARCHAR(64) PRIMARY KEY,
    code            VARCHAR(64),
    type            VARCHAR(32) NOT NULL,
    name            VARCHAR(200) NOT NULL,
    normalised_name VARCHAR(200) NOT NULL,
    parent_id       VARCHAR(64) REFERENCES locations(id),
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMP WITH TIME ZONE NOT NULL,
    updated_at      TIMESTAMP WITH TIME ZONE NOT NULL
);
CREATE INDEX idx_locations_type_norm ON locations(type, normalised_name);
CREATE INDEX idx_locations_parent ON locations(parent_id);

CREATE TABLE user_location_scopes (
    id          VARCHAR(64) PRIMARY KEY,
    user_id     VARCHAR(64) NOT NULL REFERENCES users(id),
    location_id VARCHAR(64) NOT NULL REFERENCES locations(id),
    created_at  TIMESTAMP WITH TIME ZONE NOT NULL,
    UNIQUE (user_id, location_id)
);

CREATE TABLE refresh_tokens (
    id          VARCHAR(64) PRIMARY KEY,
    user_id     VARCHAR(64) NOT NULL REFERENCES users(id),
    token_hash  VARCHAR(64) NOT NULL UNIQUE,
    device_id   VARCHAR(100),
    expires_at  TIMESTAMP WITH TIME ZONE NOT NULL,
    revoked_at  TIMESTAMP WITH TIME ZONE,
    created_at  TIMESTAMP WITH TIME ZONE NOT NULL
);
CREATE INDEX idx_refresh_tokens_user ON refresh_tokens(user_id);

CREATE TABLE location_aliases (
    id                     VARCHAR(64) PRIMARY KEY,
    location_id            VARCHAR(64) NOT NULL REFERENCES locations(id),
    alias_name             VARCHAR(200) NOT NULL,
    normalised_alias       VARCHAR(200) NOT NULL,
    source_import_batch_id VARCHAR(64),
    confirmed_by           VARCHAR(64) REFERENCES users(id),
    confirmed_at           TIMESTAMP WITH TIME ZONE NOT NULL,
    UNIQUE (location_id, normalised_alias)
);
CREATE INDEX idx_location_aliases_norm ON location_aliases(normalised_alias);

CREATE TABLE children (
    id                       VARCHAR(64) PRIMARY KEY,
    permanent_child_id       VARCHAR(64) NOT NULL UNIQUE,
    display_name             VARCHAR(200) NOT NULL,
    normalised_name          VARCHAR(200) NOT NULL,
    dob                      DATE,
    dob_is_estimated         BOOLEAN NOT NULL DEFAULT FALSE,
    gender                   VARCHAR(24) NOT NULL DEFAULT 'UNKNOWN',
    guardian_name            VARCHAR(200),
    guardian_normalised_name VARCHAR(200),
    guardian_relation        VARCHAR(80),
    guardian_contact         VARCHAR(40),
    current_awc_id           VARCHAR(64) NOT NULL REFERENCES locations(id),
    registration_date        DATE NOT NULL,
    registration_source      VARCHAR(32) NOT NULL,
    merged_into_child_id     VARCHAR(64) REFERENCES children(id),
    is_archived              BOOLEAN NOT NULL DEFAULT FALSE,
    archived_at              TIMESTAMP WITH TIME ZONE,
    archived_by              VARCHAR(64) REFERENCES users(id),
    archive_reason           TEXT,
    version                  INTEGER NOT NULL DEFAULT 1,
    created_by               VARCHAR(64) REFERENCES users(id),
    created_device_id        VARCHAR(100) NOT NULL,
    created_at               TIMESTAMP WITH TIME ZONE NOT NULL,
    updated_at               TIMESTAMP WITH TIME ZONE NOT NULL
);
CREATE INDEX idx_children_awc_archived ON children(current_awc_id, is_archived);
CREATE INDEX idx_children_norm_name ON children(normalised_name);
CREATE INDEX idx_children_dob ON children(dob);
CREATE INDEX idx_children_guardian_contact ON children(guardian_contact);

CREATE TABLE import_batches (
    id                   VARCHAR(64) PRIMARY KEY,
    file_name            VARCHAR(255) NOT NULL,
    file_sha256          VARCHAR(64) NOT NULL,
    file_size_bytes      BIGINT NOT NULL,
    screening_year       VARCHAR(20) NOT NULL,
    column_mappings_json TEXT NOT NULL,
    status               VARCHAR(32) NOT NULL,
    total_rows           INTEGER NOT NULL DEFAULT 0,
    new_records          INTEGER NOT NULL DEFAULT 0,
    existing_detected    INTEGER NOT NULL DEFAULT 0,
    potential_duplicates INTEGER NOT NULL DEFAULT 0,
    confirmed_matches    INTEGER NOT NULL DEFAULT 0,
    invalid_rows         INTEGER NOT NULL DEFAULT 0,
    unresolved_rows      INTEGER NOT NULL DEFAULT 0,
    imported_by          VARCHAR(64) REFERENCES users(id),
    started_at           TIMESTAMP WITH TIME ZONE NOT NULL,
    completed_at         TIMESTAMP WITH TIME ZONE
);
CREATE INDEX idx_import_batches_sha256 ON import_batches(file_sha256);

CREATE TABLE import_rows (
    id                     VARCHAR(64) PRIMARY KEY,
    batch_id               VARCHAR(64) NOT NULL REFERENCES import_batches(id),
    sheet_name             VARCHAR(100) NOT NULL,
    row_number             INTEGER NOT NULL,
    row_fingerprint        VARCHAR(64) NOT NULL,
    raw_payload_json       TEXT NOT NULL,
    row_status             VARCHAR(40) NOT NULL,
    validation_errors_json TEXT,
    linked_child_id        VARCHAR(64) REFERENCES children(id),
    linked_screening_id    VARCHAR(64),
    created_at             TIMESTAMP WITH TIME ZONE NOT NULL,
    UNIQUE (batch_id, sheet_name, row_number)
);
CREATE INDEX idx_import_rows_fingerprint ON import_rows(sheet_name, row_fingerprint);

CREATE TABLE child_name_aliases (
    id                   VARCHAR(64) PRIMARY KEY,
    child_id             VARCHAR(64) NOT NULL REFERENCES children(id),
    alias_name           VARCHAR(200) NOT NULL,
    normalised_alias     VARCHAR(200) NOT NULL,
    alias_type           VARCHAR(32) NOT NULL,
    source_import_row_id VARCHAR(64) REFERENCES import_rows(id),
    created_by           VARCHAR(64) REFERENCES users(id),
    created_at           TIMESTAMP WITH TIME ZONE NOT NULL,
    UNIQUE (child_id, normalised_alias)
);
CREATE INDEX idx_child_aliases_norm ON child_name_aliases(normalised_alias);

CREATE TABLE child_location_history (
    id             VARCHAR(64) PRIMARY KEY,
    child_id       VARCHAR(64) NOT NULL REFERENCES children(id),
    from_awc_id    VARCHAR(64) REFERENCES locations(id),
    to_awc_id      VARCHAR(64) NOT NULL REFERENCES locations(id),
    effective_date DATE NOT NULL,
    reason         TEXT,
    recorded_by    VARCHAR(64) REFERENCES users(id),
    created_at     TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE TABLE screening_cycles (
    id             VARCHAR(64) PRIMARY KEY,
    screening_year VARCHAR(20) NOT NULL,
    cycle_type     VARCHAR(24) NOT NULL,
    label          VARCHAR(120) NOT NULL,
    start_date     DATE NOT NULL,
    end_date       DATE NOT NULL,
    is_active      BOOLEAN NOT NULL DEFAULT FALSE,
    UNIQUE (screening_year, cycle_type)
);

-- Append-only screening records (ADR-005) + ADR-012 month-only date precision.
CREATE TABLE screening_records (
    id                          VARCHAR(64) PRIMARY KEY,
    child_id                    VARCHAR(64) NOT NULL REFERENCES children(id),
    awc_id                      VARCHAR(64) NOT NULL REFERENCES locations(id),
    cycle_id                    VARCHAR(64) NOT NULL REFERENCES screening_cycles(id),
    screening_year              VARCHAR(20) NOT NULL,
    visit_type                  VARCHAR(24) NOT NULL,
    screening_date              DATE NOT NULL,
    screening_date_precision    VARCHAR(10) NOT NULL DEFAULT 'DAY',
    screening_month_label       VARCHAR(24),
    reported_age_raw            VARCHAR(64),
    height_cm                   NUMERIC(8,2),
    weight_kg                   NUMERIC(8,2),
    muac_cm                     NUMERIC(6,2),
    head_circumference_cm       NUMERIC(6,2),
    sd_score_raw                VARCHAR(32),
    bilateral_pitting_oedema    VARCHAR(16) NOT NULL DEFAULT 'UNKNOWN',
    classification              VARCHAR(24) NOT NULL,
    classification_confirmed_by VARCHAR(64) REFERENCES users(id),
    classification_confirmed_at TIMESTAMP WITH TIME ZONE,
    immunization_status         VARCHAR(16) NOT NULL DEFAULT 'UNKNOWN',
    defects_at_birth_code       VARCHAR(64),
    deficiencies_code           VARCHAR(64),
    diseases_code               VARCHAR(64),
    developmental_delays_code   VARCHAR(64),
    other_observations          TEXT,
    remarks                     TEXT,
    source_type                 VARCHAR(32) NOT NULL,
    source_import_row_id        VARCHAR(64) UNIQUE REFERENCES import_rows(id),
    supersedes_record_id        VARCHAR(64) REFERENCES screening_records(id),
    correction_reason           TEXT,
    is_superseded               BOOLEAN NOT NULL DEFAULT FALSE,
    client_mutation_id          VARCHAR(64) NOT NULL UNIQUE,
    created_by                  VARCHAR(64) REFERENCES users(id),
    created_device_id           VARCHAR(100) NOT NULL,
    created_at                  TIMESTAMP WITH TIME ZONE NOT NULL
);
CREATE INDEX idx_screening_child_date ON screening_records(child_id, screening_date, is_superseded);
CREATE INDEX idx_screening_cycle_awc_class ON screening_records(cycle_id, awc_id, classification, is_superseded);
CREATE INDEX idx_screening_year_visit ON screening_records(screening_year, visit_type, is_superseded);

CREATE TABLE status_transitions (
    id                      VARCHAR(64) PRIMARY KEY,
    child_id                VARCHAR(64) NOT NULL REFERENCES children(id),
    previous_screening_id   VARCHAR(64) REFERENCES screening_records(id),
    current_screening_id    VARCHAR(64) NOT NULL UNIQUE REFERENCES screening_records(id),
    previous_classification VARCHAR(24),
    current_classification  VARCHAR(24) NOT NULL,
    transition_code         VARCHAR(40) NOT NULL,
    transition_category     VARCHAR(24) NOT NULL,
    computed_at             TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE TABLE follow_up_outcomes (
    id                  VARCHAR(64) PRIMARY KEY,
    child_id            VARCHAR(64) NOT NULL REFERENCES children(id),
    awc_id              VARCHAR(64) NOT NULL REFERENCES locations(id),
    cycle_id            VARCHAR(64) NOT NULL REFERENCES screening_cycles(id),
    outcome             VARCHAR(32) NOT NULL,
    screening_record_id VARCHAR(64) REFERENCES screening_records(id),
    outcome_date        DATE NOT NULL,
    notes               TEXT,
    recorded_by         VARCHAR(64) REFERENCES users(id),
    updated_at          TIMESTAMP WITH TIME ZONE NOT NULL,
    UNIQUE (child_id, cycle_id)
);

CREATE TABLE treatment_records (
    id                  VARCHAR(64) PRIMARY KEY,
    screening_record_id VARCHAR(64) NOT NULL REFERENCES screening_records(id),
    treatment_given     VARCHAR(16) NOT NULL DEFAULT 'UNKNOWN',
    description         TEXT,
    created_by          VARCHAR(64) REFERENCES users(id),
    created_at          TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE TABLE referral_records (
    id                          VARCHAR(64) PRIMARY KEY,
    screening_record_id         VARCHAR(64) NOT NULL REFERENCES screening_records(id),
    is_referred                 VARCHAR(16) NOT NULL DEFAULT 'UNKNOWN',
    referred_location_raw       VARCHAR(150),
    referred_facility_normalised VARCHAR(150),
    feedback_status             VARCHAR(100),
    notes                       TEXT,
    created_by                  VARCHAR(64) REFERENCES users(id),
    created_at                  TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE TABLE duplicate_match_candidates (
    id                    VARCHAR(64) PRIMARY KEY,
    source_type           VARCHAR(40) NOT NULL,
    import_row_id         VARCHAR(64) REFERENCES import_rows(id),
    source_child_id       VARCHAR(64) REFERENCES children(id),
    candidate_child_id    VARCHAR(64) NOT NULL REFERENCES children(id),
    confidence_tier       VARCHAR(16) NOT NULL,
    composite_score       NUMERIC(5,4) NOT NULL,
    signal_scores_json    TEXT NOT NULL,
    matching_reasons_json TEXT NOT NULL,
    status                VARCHAR(32) NOT NULL,
    created_at            TIMESTAMP WITH TIME ZONE NOT NULL
);
CREATE INDEX idx_dup_candidates_status_tier ON duplicate_match_candidates(status, confidence_tier);

CREATE TABLE duplicate_review_decisions (
    id                     VARCHAR(64) PRIMARY KEY,
    candidate_id           VARCHAR(64) NOT NULL UNIQUE REFERENCES duplicate_match_candidates(id),
    decision               VARCHAR(32) NOT NULL,
    evidence_snapshot_json TEXT NOT NULL,
    notes                  TEXT,
    decided_by             VARCHAR(64) REFERENCES users(id),
    decided_at             TIMESTAMP WITH TIME ZONE NOT NULL
);

CREATE TABLE child_merge_history (
    id                     VARCHAR(64) PRIMARY KEY,
    source_child_id        VARCHAR(64) NOT NULL REFERENCES children(id),
    target_child_id        VARCHAR(64) NOT NULL REFERENCES children(id),
    old_permanent_child_id VARCHAR(64) NOT NULL,
    moved_screening_ids_json TEXT NOT NULL,
    moved_followup_ids_json  TEXT NOT NULL,
    moved_alias_ids_json     TEXT NOT NULL,
    reason                 TEXT NOT NULL,
    merged_by              VARCHAR(64) REFERENCES users(id),
    merged_at              TIMESTAMP WITH TIME ZONE NOT NULL,
    is_reversed            BOOLEAN NOT NULL DEFAULT FALSE,
    reversed_at            TIMESTAMP WITH TIME ZONE,
    reversed_by            VARCHAR(64) REFERENCES users(id)
);

CREATE TABLE sync_idempotency_keys (
    idempotency_key   VARCHAR(100) PRIMARY KEY,
    device_id         VARCHAR(100) NOT NULL,
    user_id           VARCHAR(64) REFERENCES users(id),
    endpoint          VARCHAR(120) NOT NULL,
    response_status   INTEGER NOT NULL,
    response_body_ref TEXT,
    created_at        TIMESTAMP WITH TIME ZONE NOT NULL,
    expires_at        TIMESTAMP WITH TIME ZONE
);

CREATE TABLE sync_change_log (
    cursor_seq     BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    entity_type    VARCHAR(40) NOT NULL,
    entity_id      VARCHAR(64) NOT NULL,
    awc_id         VARCHAR(64),
    operation_type VARCHAR(32) NOT NULL,
    changed_at     TIMESTAMP WITH TIME ZONE NOT NULL
);
CREATE INDEX idx_sync_change_awc ON sync_change_log(awc_id, cursor_seq);

-- Append-only immutable audit trail (no child PII inside summaries/logs).
CREATE TABLE audit_records (
    id                   VARCHAR(64) PRIMARY KEY,
    actor_user_id        VARCHAR(64) REFERENCES users(id),
    actor_role           VARCHAR(50),
    device_id            VARCHAR(100) NOT NULL,
    source               VARCHAR(32) NOT NULL,
    action               VARCHAR(64) NOT NULL,
    entity_type          VARCHAR(40) NOT NULL,
    entity_id            VARCHAR(64) NOT NULL,
    previous_values_json TEXT,
    new_values_json      TEXT,
    reason               TEXT,
    occurred_at          TIMESTAMP WITH TIME ZONE NOT NULL
);
CREATE INDEX idx_audit_entity ON audit_records(entity_type, entity_id, occurred_at);
