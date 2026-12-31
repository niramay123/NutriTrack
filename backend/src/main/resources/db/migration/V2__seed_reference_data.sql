-- Reference data only (NO default passwords, NO demo children).

INSERT INTO roles (id, code, display_name) VALUES
    ('role-admin',      'ADMINISTRATOR',    'Administrator'),
    ('role-supervisor', 'SUPERVISOR',       'Supervisor'),
    ('role-field',      'FIELD_WORKER',     'Field Worker'),
    ('role-readonly',   'READ_ONLY_VIEWER', 'Read-only Viewer');

-- ADR-012: Apr-Sep 2026 = VISIT_1, Oct 2026-Mar 2027 = VISIT_2.
INSERT INTO screening_cycles (id, screening_year, cycle_type, label, start_date, end_date, is_active) VALUES
    ('cyc-2026-27-v1',  '2026-27', 'VISIT_1',    'Visit 1 (Apr 2026 – Sep 2026)', DATE '2026-04-01', DATE '2026-09-30', FALSE),
    ('cyc-2026-27-v2',  '2026-27', 'VISIT_2',    'Visit 2 (Oct 2026 – Mar 2027)', DATE '2026-10-01', DATE '2027-03-31', TRUE),
    ('cyc-2026-27-add', '2026-27', 'ADDITIONAL', 'Additional Follow-up (2026–27)', DATE '2026-04-01', DATE '2027-03-31', FALSE);
