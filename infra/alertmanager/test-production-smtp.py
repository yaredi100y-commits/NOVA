#!/usr/bin/env python3
"""Send one explicitly requested production SMTP verification email.

This script sends a real email. Run it only with an authorized WINNA
operations mailbox and SMTP account configured in the deployment environment.
It never prints credentials.
"""
from __future__ import annotations

import os
import smtplib
import ssl
import sys
from datetime import datetime, timezone
from email.message import EmailMessage


def required(name: str) -> str:
    value = os.environ.get(name, "").strip()
    if not value:
        raise SystemExit(f"Missing required environment variable: {name}")
    return value


def main() -> None:
    host = required("SMTP_HOST")
    port_text = required("SMTP_PORT")
    sender = required("SMTP_FROM")
    recipient = required("ALERT_EMAIL_TO")
    username = os.environ.get("SMTP_USER", "")
    password = os.environ.get("SMTP_PASSWORD", "")
    require_tls = os.environ.get("SMTP_REQUIRE_TLS", "true").lower()

    if not port_text.isdigit() or not 1 <= int(port_text) <= 65535:
        raise SystemExit("SMTP_PORT must be an integer between 1 and 65535")
    if require_tls not in ("true", "false"):
        raise SystemExit("SMTP_REQUIRE_TLS must be true or false")
    if bool(username) != bool(password):
        raise SystemExit("SMTP_USER and SMTP_PASSWORD must both be set, or both be empty")

    stamp = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC")
    marker = f"WINNA_PRODUCTION_SMTP_TEST_{datetime.now(timezone.utc):%Y%m%dT%H%M%SZ}"
    message = EmailMessage()
    message["Subject"] = f"[WINNA SMTP TEST] Delivery verification {stamp}"
    message["From"] = sender
    message["To"] = recipient
    message.set_content(
        "This is a one-time WINNA production SMTP verification message.\n\n"
        f"Verification marker: {marker}\n"
        f"Sent at: {stamp}\n\n"
        "If you received this message, the configured SMTP path can deliver "
        "to this operations mailbox. This test does not validate alert "
        "routing or production availability."
    )

    context = ssl.create_default_context()
    try:
        with smtplib.SMTP(host, int(port_text), timeout=20) as client:
            client.ehlo()
            if require_tls == "true":
                if not client.has_extn("starttls"):
                    raise RuntimeError("SMTP server does not advertise STARTTLS")
                client.starttls(context=context)
                client.ehlo()
            if username:
                client.login(username, password)
            client.send_message(message)
    except (OSError, smtplib.SMTPException, RuntimeError) as exc:
        print(f"FAIL: SMTP verification email was not accepted: {type(exc).__name__}: {exc}", file=sys.stderr)
        raise SystemExit(1) from None

    print("PASS: SMTP server accepted the verification email for delivery.")
    print(f"Recipient: {recipient}")
    print(f"Verification marker: {marker}")
    print("Check the authorized mailbox, including its spam/quarantine folder.")


if __name__ == "__main__":
    main()
