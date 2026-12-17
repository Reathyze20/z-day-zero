"""Kouřový test hry: spustí hlavní scénu bez okna, projede všechny scénáře F6 (každý pár
sekund) a selže, když hra spadne, nedoběhne nebo v logu je chyba skriptu či enginu.

Použití: python tools/smoke_test.py
Volá se i z tools/run_tests.py, takže běží před commitem i v CI.
"""
from __future__ import annotations

import re
import subprocess
import sys

from zdz_paths import GAME, godot

TIMEOUT_S = 180
OK_MARKER = "[smoke] ok"
# Řádky, které znamenají chybu (Godot píše chyby jako „ERROR:“ a „SCRIPT ERROR:“).
ERROR_RE = re.compile(r"^(SCRIPT ERROR|ERROR|USER ERROR):", re.MULTILINE)


def find_errors(log: str) -> list[str]:
    """Chybové řádky z logu Godotu (i s řádkem „at:“, který po nich následuje)."""
    lines = log.splitlines()
    found: list[str] = []
    for i, line in enumerate(lines):
        if ERROR_RE.match(line):
            found.append(line)
            if i + 1 < len(lines) and lines[i + 1].strip().startswith("at:"):
                found.append(lines[i + 1])
    return found


def run() -> int:
    exe = godot()
    subprocess.run([exe, "--headless", "--import", "--path", str(GAME)], capture_output=True)
    try:
        proc = subprocess.run([exe, "--headless", "--path", str(GAME), "--", "--smoke"],
                              capture_output=True, text=True, encoding="utf-8", errors="replace",
                              timeout=TIMEOUT_S)
    except subprocess.TimeoutExpired:
        print(f"[zdz-smoke] hra nedoběhla do {TIMEOUT_S} s", file=sys.stderr)
        return 1
    log = proc.stdout + proc.stderr
    errors = find_errors(log)
    for line in errors:
        print(f"[zdz-smoke] {line}", file=sys.stderr)
    if proc.returncode != 0:
        print(f"[zdz-smoke] hra skončila s kódem {proc.returncode}", file=sys.stderr)
        return proc.returncode or 1
    if OK_MARKER not in log:
        print("[zdz-smoke] chybí značka konce, scénáře neproběhly", file=sys.stderr)
        return 1
    if errors:
        return 1
    print(f"[zdz-smoke] ok: hlavní scéna naběhla a scénáře proběhly bez chyby")
    return 0


if __name__ == "__main__":
    sys.exit(run())
