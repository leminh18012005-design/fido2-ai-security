import os
import re
import sys
from pathlib import Path

os.environ.setdefault("DATABASE_URL", "postgresql+psycopg://postgres:validation-only@localhost:5432/fidofinal_db")
os.environ.setdefault("SESSION_SECRET", "local-validation-secret-not-for-use")
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))

from app.database import Base
import app.models.entities  # noqa: F401 - import registers the declarative mappings


def test_sqlalchemy_models_match_all_ddl_tables_and_columns() -> None:
    sql = (ROOT / "database" / "fidofinal.sql").read_text(encoding="utf-8")
    migration = (ROOT / "database" / "migrations" / "20261028_01_account_auth_profile.sql").read_text(encoding="utf-8")
    trust_migration = (ROOT / "database" / "migrations" / "20261107_01_device_trust.sql").read_text(encoding="utf-8")
    adaptive_migration = (ROOT / "database" / "migrations" / "20261108_01_adaptive_security.sql").read_text(encoding="utf-8")
    v2_migration = (ROOT / "database" / "migrations" / "20261126_01_risk_engine_v2_policy.sql").read_text(encoding="utf-8")
    notifications_migration = (ROOT / "database" / "migrations" / "20261115_01_notifications.sql").read_text(encoding="utf-8")
    email_outbox_migration = (ROOT / "database" / "migrations" / "20261119_01_email_outbox.sql").read_text(encoding="utf-8")
    sql += "\n" + migration + "\n" + trust_migration + "\n" + adaptive_migration + "\n" + v2_migration
    sql += "\n" + notifications_migration + "\n" + email_outbox_migration
    declared: dict[str, set[str]] = {}
    for table, body in re.findall(r"CREATE TABLE\s+(?:IF NOT EXISTS\s+)?(\w+)\s*\((.*?)\n\);", sql, flags=re.I | re.S):
        columns = set()
        for line in body.splitlines():
            match = re.match(r"\s{4}([a-z_][a-z0-9_]*)\s+", line, flags=re.I)
            if match and match.group(1).lower() != "constraint":
                columns.add(match.group(1).lower())
        declared[table.lower()] = columns

    mapped = {
        table_name: set(table.columns.keys())
        for table_name, table in Base.metadata.tables.items()
    }
    retired_tables = {"device_trust_scores", "device_trust_policies", "security_policy_history"}
    retired_columns = {
        "devices": {"is_trusted"},
        "risk_policies": {"allow_threshold", "deny_threshold"},
    }
    declared = {name: columns for name, columns in declared.items() if name not in retired_tables}
    assert mapped.keys() == declared.keys()
    for table_name, ddl_columns in declared.items():
        expected = ddl_columns - retired_columns.get(table_name, set())
        assert mapped[table_name] == expected, f"Column mismatch in {table_name}"
