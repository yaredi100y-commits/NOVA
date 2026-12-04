#!/usr/bin/env python3
"""Render Alertmanager SMTP settings from environment variables or .env."""
from __future__ import annotations

import json
import os
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TEMPLATE = ROOT / "infra/alertmanager/alertmanager.yml"
OUTPUT = ROOT / "infra/alertmanager/alertmanager.rendered.yml"
ENV_FILE = ROOT / ".env"

DEFAULTS = {
    "SMTP_HOST": "mailpit",
    "SMTP_PORT": "1025",
    "SMTP_FROM": "alerts@winna.local",
    "SMTP_USER": "",
    "SMTP_PASSWORD": "",
    "SMTP_REQUIRE_TLS": "false",
    "ALERT_EMAIL_TO": "ops@example.invalid",
}


def load_dotenv() -> None:
    if not ENV_FILE.exists():
        return
    for raw_line in ENV_FILE.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in ("'", '"'):
            value = value[1:-1]
        os.environ.setdefault(key, value)


def main() -> None:
    load_dotenv()
    values = {key: os.environ.get(key, default) for key, default in DEFAULTS.items()}
    if not values["SMTP_HOST"] or not values["SMTP_PORT"].isdigit():
        raise SystemExit("SMTP_HOST must be set and SMTP_PORT must be numeric")
    if values["SMTP_REQUIRE_TLS"].lower() not in ("true", "false"):
        raise SystemExit("SMTP_REQUIRE_TLS must be true or false")
    for key in ("SMTP_FROM", "ALERT_EMAIL_TO"):
        if not values[key]:
            raise SystemExit(f"{key} must not be empty")

    replacements = {
        "${SMTP_SMARTHOST}": json.dumps(f'{values["SMTP_HOST"]}:{values["SMTP_PORT"]}'),
        "${SMTP_FROM}": json.dumps(values["SMTP_FROM"]),
        "${SMTP_USER}": json.dumps(values["SMTP_USER"]),
        "${SMTP_PASSWORD}": json.dumps(values["SMTP_PASSWORD"]),
        "${SMTP_REQUIRE_TLS}": values["SMTP_REQUIRE_TLS"].lower(),
        "${ALERT_EMAIL_TO}": json.dumps(values["ALERT_EMAIL_TO"]),
    }
    rendered = TEMPLATE.read_text(encoding="utf-8")
    for token, value in replacements.items():
        rendered = rendered.replace(token, value)
    if re.search(r"\$\{[A-Z_]+\}", rendered):
        raise SystemExit("Unresolved environment placeholder remains in Alertmanager config")

    OUTPUT.write_text(rendered, encoding="utf-8")
    OUTPUT.chmod(0o644)
    print(f"Rendered Alertmanager configuration: {OUTPUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
