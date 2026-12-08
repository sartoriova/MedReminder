/// Esquema do banco SQLite.
///
/// Relacionamentos:
/// - groups 1:N members, groups 1:N medications
/// - members 1:N medications (FK composta garante que o membro é do mesmo grupo)
/// - medications 1:1 dose_schedules
/// - medications 1:N dose_logs, medications 1:N stock_movements
///
/// Todas as FKs usam ON DELETE CASCADE para manter a consistência ao excluir
/// um grupo, membro ou medicamento.
const int kSchemaVersion = 1;

const List<String> kCreateStatements = [
  '''
  CREATE TABLE groups (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    login TEXT NOT NULL UNIQUE COLLATE NOCASE,
    password_hash TEXT NOT NULL,
    password_salt TEXT NOT NULL,
    password_iterations INTEGER NOT NULL,
    created_at TEXT NOT NULL
  )''',
  '''
  CREATE TABLE sessions (
    token_hash TEXT PRIMARY KEY,
    group_id INTEGER NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
    created_at TEXT NOT NULL
  )''',
  '''
  CREATE TABLE members (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    group_id INTEGER NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
    name TEXT NOT NULL CHECK (length(trim(name)) > 0),
    relation TEXT,
    birth_date TEXT,
    notes TEXT,
    color_index INTEGER NOT NULL DEFAULT 0,
    is_demo INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    UNIQUE (id, group_id)
  )''',
  'CREATE INDEX idx_members_group ON members(group_id)',
  '''
  CREATE TABLE medications (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    group_id INTEGER NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
    member_id INTEGER NOT NULL,
    name TEXT NOT NULL CHECK (length(trim(name)) > 0),
    dosage TEXT NOT NULL CHECK (length(trim(dosage)) > 0),
    form TEXT NOT NULL,
    form_description TEXT,
    instructions TEXT,
    stock_quantity REAL NOT NULL CHECK (stock_quantity >= 0),
    stock_minimum REAL NOT NULL DEFAULT 0 CHECK (stock_minimum >= 0),
    dose_amount REAL NOT NULL DEFAULT 1 CHECK (dose_amount > 0),
    active INTEGER NOT NULL DEFAULT 1,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    FOREIGN KEY (member_id, group_id) REFERENCES members(id, group_id) ON DELETE CASCADE
  )''',
  'CREATE INDEX idx_medications_group ON medications(group_id)',
  'CREATE INDEX idx_medications_member ON medications(member_id, group_id)',
  '''
  CREATE TABLE dose_schedules (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    medication_id INTEGER NOT NULL UNIQUE REFERENCES medications(id) ON DELETE CASCADE,
    frequency_type TEXT NOT NULL,
    times TEXT NOT NULL,
    interval_hours INTEGER,
    weekdays TEXT NOT NULL DEFAULT '',
    start_date TEXT NOT NULL,
    duration_days INTEGER CHECK (duration_days IS NULL OR duration_days > 0),
    end_date TEXT,
    tracking_from TEXT
  )''',
  '''
  CREATE TABLE dose_logs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    group_id INTEGER NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
    medication_id INTEGER NOT NULL REFERENCES medications(id) ON DELETE CASCADE,
    member_id INTEGER NOT NULL REFERENCES members(id) ON DELETE CASCADE,
    scheduled_at TEXT NOT NULL,
    status TEXT NOT NULL CHECK (status IN ('taken', 'postponed', 'missed')),
    confirmed_at TEXT,
    postponed_until TEXT,
    automatic INTEGER NOT NULL DEFAULT 0,
    stock_deducted REAL NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    UNIQUE (medication_id, scheduled_at)
  )''',
  'CREATE INDEX idx_dose_logs_group_time ON dose_logs(group_id, scheduled_at)',
  'CREATE INDEX idx_dose_logs_member_time ON dose_logs(member_id, scheduled_at)',
  '''
  CREATE TABLE stock_movements (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    medication_id INTEGER NOT NULL REFERENCES medications(id) ON DELETE CASCADE,
    delta REAL NOT NULL,
    quantity_after REAL NOT NULL,
    reason TEXT NOT NULL,
    note TEXT,
    created_at TEXT NOT NULL
  )''',
  'CREATE INDEX idx_stock_movements_med ON stock_movements(medication_id, created_at)',
  '''
  CREATE TABLE app_settings (
    group_id INTEGER NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
    key TEXT NOT NULL,
    value TEXT NOT NULL,
    PRIMARY KEY (group_id, key)
  )''',
];
