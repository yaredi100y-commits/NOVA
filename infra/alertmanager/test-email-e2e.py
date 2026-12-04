#!/usr/bin/env python3
"""Exercise Alertmanager -> SMTP -> Mailpit without external email credentials."""
import json
import time
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone

ALERTMANAGER = "http://127.0.0.1:9093"
MAILPIT = "http://127.0.0.1:8025"
RECIPIENT = "ops@example.invalid"
MARKER = "WINNA_EMAIL_E2E_SMTP_DELIVERY"


def request(url, method="GET", payload=None):
    data = None if payload is None else json.dumps(payload).encode()
    req = urllib.request.Request(
        url,
        data=data,
        method=method,
        headers={"Content-Type": "application/json"} if data else {},
    )
    with urllib.request.urlopen(req, timeout=5) as response:
        body = response.read()
        if not body:
            return response.status, None
        try:
            parsed = json.loads(body)
        except json.JSONDecodeError:
            parsed = body.decode("utf-8", errors="replace")
        return response.status, parsed


def wait_for(url, attempts=30):
    for _ in range(attempts):
        try:
            request(url)
            return
        except (OSError, urllib.error.URLError, ValueError):
            time.sleep(2)
    raise RuntimeError(f"Service did not become ready: {url}")


def main():
    wait_for(f"{ALERTMANAGER}/-/ready")
    wait_for(f"{MAILPIT}/livez")

    now = datetime.now(timezone.utc)
    alert = {
        "labels": {
            "alertname": "WINNAEmailDeliveryE2E",
            "severity": "warning",
            "instance": "github-actions",
        },
        "annotations": {
            "summary": MARKER,
            "description": "Verifies the Alertmanager SMTP receiver reaches Mailpit.",
        },
        "startsAt": now.isoformat(),
        "endsAt": (now + timedelta(minutes=5)).isoformat(),
        "generatorURL": "https://github.com/yaredi100y-commits/WINNA/actions",
    }
    status, _ = request(f"{ALERTMANAGER}/api/v2/alerts", "POST", [alert])
    if status not in (200, 202):
        raise RuntimeError(f"Alertmanager rejected test alert: HTTP {status}")

    deadline = time.monotonic() + 75
    while time.monotonic() < deadline:
        try:
            _, result = request(f"{MAILPIT}/api/v1/messages?limit=50")
            for summary in (result or {}).get("messages", []):
                subject = summary.get("Subject", "")
                if "WINNAEmailDeliveryE2E" not in subject:
                    continue
                _, message = request(
                    f"{MAILPIT}/api/v1/message/{summary['ID']}"
                )
                text = message.get("Text", "")
                html = message.get("HTML", "")
                recipients = [
                    item.get("Address", "")
                    for item in message.get("To", [])
                ]
                if RECIPIENT not in recipients:
                    continue
                if MARKER not in text and MARKER not in html:
                    continue
                print(
                    "PASS: Alertmanager delivered the test alert through SMTP "
                    f"to Mailpit (subject={subject!r}, recipient={RECIPIENT})."
                )
                return
        except (OSError, urllib.error.URLError, KeyError, ValueError):
            pass
        time.sleep(2)

    raise RuntimeError(
        "No matching test email reached Mailpit within 75 seconds. "
        "Check Alertmanager and Mailpit logs."
    )


if __name__ == "__main__":
    main()
