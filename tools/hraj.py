"""Hratelná verze pro režiséra: vypíše „Co zkusit“ a spustí hru; producent jím hlásí připravenou verzi.

Použití:
    python tools/hraj.py                      # vypíše docs/playtests/co_zkusit.md a spustí hru
    python tools/hraj.py --ready "0.0.3e část 1"   # notifikace ve Windows: verze je připravená ke hraní
    python tools/hraj.py --ready "..." --no-notify # jen vypíše (bez notifikace, např. mimo Windows)

Ve hře je stejný seznam na F8 (panel `checklist_panel.gd`, jen debug build).
"""
from __future__ import annotations

import argparse
import base64
import subprocess
import sys
from xml.sax.saxutils import escape

from zdz_paths import GAME, ROOT, godot

CHECKLIST = ROOT / "docs" / "playtests" / "co_zkusit.md"
APP_ID = r"{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe"
TITLE = "Z Day Zero"


def toast_script(title: str, message: str) -> str:
    """PowerShell 5.1 skript, který ukáže notifikaci ve Windows. Čistá funkce (testuje se)."""
    xml = (f"<toast><visual><binding template='ToastGeneric'><text>{escape(title)}</text>"
           f"<text>{escape(message)}</text></binding></visual></toast>")
    xml_ps = xml.replace("'", "''")
    return (
        "[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] > $null\n"
        "[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] > $null\n"
        "$x = New-Object Windows.Data.Xml.Dom.XmlDocument\n"
        f"$x.LoadXml('{xml_ps}')\n"
        "$t = New-Object Windows.UI.Notifications.ToastNotification $x\n"
        f"[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('{APP_ID}').Show($t)\n"
    )


def encoded(script: str) -> str:
    """Base64 UTF-16LE pro `powershell -EncodedCommand` (žádné problémy s uvozovkami a diakritikou)."""
    return base64.b64encode(script.encode("utf-16-le")).decode("ascii")


def notify(message: str) -> bool:
    if sys.platform != "win32":
        return False
    cmd = ["powershell", "-NoProfile", "-NonInteractive", "-EncodedCommand", encoded(toast_script(TITLE, message))]
    return subprocess.run(cmd, capture_output=True).returncode == 0


def main() -> None:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    ap = argparse.ArgumentParser()
    ap.add_argument("--ready", metavar="CO", help="ohlásit připravenou verzi (notifikace), hru nespouští")
    ap.add_argument("--no-notify", action="store_true")
    args = ap.parse_args()
    text = CHECKLIST.read_text(encoding="utf-8") if CHECKLIST.exists() else "(docs/playtests/co_zkusit.md zatím není)"
    if args.ready:
        msg = f"Připraveno ke hraní: {args.ready}. Spusť: python tools/hraj.py (ve hře F8 = co zkusit)"
        print(msg)
        if not args.no_notify and not notify(msg):
            print("[zdz-hraj] notifikace se nepodařila (jen výpis)")
        return
    print(text)
    # Po sloučení větví bývá mezipaměť tříd zastaralá a skripty se nenačtou (prázdná scéna): nejdřív import.
    print("[zdz-hraj] import projektu…")
    subprocess.run([godot(), "--headless", "--import", "--path", str(GAME)], capture_output=True)
    sys.exit(subprocess.run([godot(), "--path", str(GAME)]).returncode)


if __name__ == "__main__":
    main()
