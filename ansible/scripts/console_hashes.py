"""Read 1Password fields on the controller. Only password hashes go to Ansible."""

import hashlib
import json
import re
import subprocess
import sys


def console_hashes(vault, host, machine_id, include_root):
    if not vault or any(c in vault for c in "/?#\r\n"):
        raise ValueError("Invalid vault name")
    if not re.fullmatch(r"[a-z][a-z0-9-]*-[0-9]{2}", host) or not machine_id:
        raise ValueError("Missing or invalid host identity")

    passwords = {}
    accounts = ("ansible", "root") if include_root else ("ansible",)
    for account in accounts:
        reference = f"op://{vault}/{account}/password"
        value = subprocess.check_output(
            ["op", "read", "--no-newline", reference], stderr=subprocess.DEVNULL
        )
        if not value or len(value) > 256 or any(c in value for c in (b"\n", b"\r", b"\0")):
            raise ValueError("Missing or invalid console password")
        if value in passwords.values():
            raise ValueError("Use separate console passwords")
        passwords[account] = value

    result = {}
    for account, value in passwords.items():
        # A stable salt per machine and account keeps repeat runs idempotent.
        identity = f"{machine_id}:{host}:{account}".encode()
        salt = hashlib.sha256(identity).hexdigest()[:16]
        result[account] = subprocess.check_output(
            ["openssl", "passwd", "-6", "-salt", salt, "-stdin"],
            input=value + b"\n", stderr=subprocess.DEVNULL,
        ).decode().strip()
        if not re.fullmatch(r"[$]6[$][a-f0-9]{16}[$][./0-9A-Za-z]{86}", result[account]):
            raise ValueError("Invalid OpenSSL output")
    return result


if __name__ == "__main__":
    try:
        vault, host, machine_id, root = sys.argv[1:]
        if root not in ("0", "1"):
            raise ValueError("Invalid account selection")
        print(json.dumps(console_hashes(vault, host, machine_id, root == "1")))
    except (OSError, ValueError, subprocess.CalledProcessError):
        sys.exit("Check 1Password access, item names, distinct passwords and OpenSSL.")
