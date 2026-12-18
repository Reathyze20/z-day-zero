"""Strážce architektury `[zdz-arch]`: hlídá pravidla z docs/architektura.md jako ráčnu (ratchet).

Starý dluh je zapsaný v tools/architecture_baseline.json a test neshodí, ale nesmí růst.
Nový soubor musí pravidla splnit úplně. Výjimka na řádku: komentář `# arch-ok: <důvod>`
(na stejném řádku nebo na samostatném řádku těsně nad ním).

Použití:
  python tools/check_architecture.py                    # kontrola (exit 1 při porušení)
  python tools/check_architecture.py --update-baseline  # utáhne baseline (jen dolů)
"""
from __future__ import annotations

import argparse
import json
import re
import sys
import time
from dataclasses import dataclass, field
from pathlib import Path

DOC = "docs/architektura.md"
FILE_LIMIT = 600  # řádků; náš doplněk k Nystromovi (velké soubory = víc důvodů ke změně)
FILE_GROWTH_SLACK = 20  # o kolik smí soubor nad limitem z baseline narůst (oprava chyby, ne nová funkce)

# pravidlo → (co je špatně, § v docs/architektura.md, jak správně)
RULES: dict[str, tuple[str, str, str]] = {
    "untyped": ("netypovaná deklarace", "§1",
                "Doplň typ: `var x: float`, `var x := 1.0`, `func f(a: int) -> void`, lambda `func(a: int) -> bool:`."),
    "file-size": ("soubor přes limit", "§2",
                  f"Nad {FILE_LIMIT} řádků nepřidávej funkci: vytáhni čistou logiku (static func) nebo komponentu "
                  "do vlastního souboru vedle scény."),
    "parent-path": ("cesta nahoru stromem", "§3",
                    "Call down, signal up: rodič předá referenci (@export / setter), dítě vyšle signál; "
                    "vzdálené systémy přes Events."),
    "signal-not-emitted": ("signál v Events, který nikdo nevysílá", "§4",
                           "Vyšli ho (`Events.<signál>.emit(...)`) nebo deklaraci smaž."),
    "input-outside-layer": ("čtení Input mimo vstupní vrstvu", "§5",
                            "Vstup čti v `*_input.gd` (nebo input_actions.gd) a předej dál jako záměr/signál; "
                            "objekty ve světě reagují na interakci hráče, ne na klávesnici."),
    "group-query": ("hledání hráče/zombií přes skupinu", "§6",
                    "Použij jedno místo, které je zná (registr / reference předaná při spawnu); "
                    "nové rozptýlené dotazy nepřidávej."),
    "dynamic-call": ("volání metody textem (.call/has_method)", "§7",
                     "Volej typovanou metodu (`class_name` + `as`), nebo pošli signál; překlep v textu "
                     "Godot neodhalí a volání tiše selže."),
    "autoload": ("nový autoload", "§8",
                 "Globální singleton jen se zápisem do ADR / docs/decisions/log.md; pak ho ručně přidej "
                 "do `autoloads` v tools/architecture_baseline.json."),
    "arch-ok-reason": ("výjimka `arch-ok` bez důvodu", "§15",
                       "Napiš `# arch-ok: <proč je to tady v pořádku>`."),
}

_ARCH_OK_RE = re.compile(r"arch-ok\b(?:\s*:(.*))?")
_VAR_RE = re.compile(r"^\s*(?:@[\w.]+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+\w+\s*(.?)")


@dataclass
class FileReport:
    path: str
    lines: int
    violations: dict[str, list[tuple[int, str]]] = field(default_factory=dict)
    exemptions: list[tuple[int, str]] = field(default_factory=list)  # (řádek, důvod) uplatněných výjimek
    bad_exemptions: list[int] = field(default_factory=list)  # `arch-ok` bez důvodu
    unused_exemptions: list[int] = field(default_factory=list)  # `arch-ok`, které nic nepokrývá
    exempt_lines: dict[int, str] = field(default_factory=dict)

    def add(self, rule: str, line: int, snippet: str) -> None:
        reason = self.exempt_lines.get(line)
        if reason is not None:
            if all(n != line for n, _ in self.exemptions):
                self.exemptions.append((line, reason))
            return
        self.violations.setdefault(rule, []).append((line, snippet.strip()[:100]))


def _collect_exemptions(report: FileReport, code: list[str], comments: list[str]) -> dict[int, int]:
    """Najde `# arch-ok: důvod`. Platí pro svůj řádek, nebo (na samostatném řádku) pro řádek pod ním.

    Vrací {pokrytý řádek: řádek s komentářem} kvůli hlášení nevyužitých výjimek.
    """
    origin: dict[int, int] = {}
    for idx, comment in enumerate(comments):
        m = _ARCH_OK_RE.search(comment)
        if not m:
            continue
        reason = (m.group(1) or "").strip()
        if not reason:
            report.bad_exemptions.append(idx + 1)
            continue
        target = idx + 1 if code[idx].strip() else idx + 2
        report.exempt_lines[target] = reason
        origin[target] = idx + 1
    return origin


def split_code(text: str) -> tuple[list[str], list[str], list[str]]:
    """Rozdělí GDScript po řádcích na (kód s řetězci, kód s vyprázdněnými řetězci, komentář).

    Komentáře (`#`, `##`) z kódu zmizí, řetězce (i víceřádkové `\"\"\"`) se ve druhé variantě
    nahradí prázdnými, aby slova uvnitř textu nedělala falešné poplachy.
    """
    code: list[str] = []
    blank: list[str] = []
    comments: list[str] = []
    in_str = ""  # aktuální oddělovač řetězce ("", '"', "'", '\"\"\"', "'''")
    for raw in text.splitlines():
        if not in_str and "#" not in raw and '"' not in raw and "'" not in raw:
            code.append(raw)
            blank.append(raw)
            comments.append("")
            continue
        c_out: list[str] = []
        b_out: list[str] = []
        comment = ""
        i = 0
        n = len(raw)
        while i < n:
            ch = raw[i]
            if in_str:
                if ch == "\\" and i + 1 < n:
                    c_out.append(raw[i:i + 2])
                    i += 2
                    continue
                if raw.startswith(in_str, i):
                    c_out.append(in_str)
                    b_out.append(in_str)
                    i += len(in_str)
                    in_str = ""
                    continue
                c_out.append(ch)
                i += 1
                continue
            if ch == "#":
                comment = raw[i:]
                break
            if ch in "\"'":
                delim = ch * 3 if raw.startswith(ch * 3, i) else ch
                in_str = delim
                c_out.append(delim)
                b_out.append(delim)
                i += len(delim)
                continue
            c_out.append(ch)
            b_out.append(ch)
            i += 1
        if in_str and len(in_str) == 1:
            in_str = ""  # jednořádkový řetězec bez konce: nepropagovat dál
        code.append("".join(c_out))
        blank.append("".join(b_out))
        comments.append(comment)
    return code, blank, comments


def analyze_source(path: str, text: str) -> FileReport:
    """Najde porušení pravidel v jednom souboru (cesta relativní k `game/`, s lomítky)."""
    code, blank, comments = split_code(text)
    report = FileReport(path=path, lines=len(code))
    origin = _collect_exemptions(report, code, comments)
    for idx, line in enumerate(blank):
        m = _VAR_RE.match(line)
        if m and m.group(1) != ":":
            report.add("untyped", idx + 1, code[idx])
    for line_no in _untyped_signatures(blank):
        report.add("untyped", line_no, code[line_no - 1])
    if not is_test_path(path):
        for idx in range(len(code)):
            for rule, pattern, strings_blanked in _LINE_RULES:
                line = blank[idx] if strings_blanked else code[idx]
                if pattern.search(line) and _rule_applies(rule, path):
                    report.add(rule, idx + 1, code[idx])
    used = {n for n, _ in report.exemptions}
    report.unused_exemptions = sorted(origin[t] for t in origin if t not in used)
    return report


def is_test_path(path: str) -> bool:
    """Testy a boti (`game/tests/`) smí sahat napříč stromem; hlídá se u nich jen typování a velikost."""
    return path.startswith("tests/")


# Jediné místo, které smí hledat hráče a zombie přes skupinu (§6).
ACTORS_PATH = "scripts/level/actors.gd"


def _rule_applies(rule: str, path: str) -> bool:
    if rule == "input-outside-layer":
        return not (path == "scripts/autoload/input_actions.gd" or path.endswith("_input.gd"))
    if rule == "group-query":
        return path != ACTORS_PATH
    return True


# Pravidla hledaná na jednom řádku kódu (komentáře už jsou pryč).
# Třetí položka: True = hledá se v kódu s vyprázdněnými řetězci (text v uvozovkách nevadí).
_LINE_RULES: list[tuple[str, re.Pattern[str], bool]] = [
    ("parent-path", re.compile(
        r"(?:get_node(?:_or_null)?\s*\(\s*[\^&]?|\$)[\"']\.\./|get_parent\(\)\s*\.\s*get_parent\(\)"), False),
    ("input-outside-layer", re.compile(r"(?<![\w.])Input\s*\."), True),
    ("group-query", re.compile(
        r"(?:get_nodes_in_group|get_first_node_in_group|call_group|call_group_flags)\s*\("
        r"\s*(?:[&^]?[\"'](?:zombie|player)[\"']|Actors\.(?:ZOMBIE|PLAYER)_GROUP\b)"),
     False),
    ("dynamic-call", re.compile(r"\.callv?\s*\(\s*&?[\"']|(?<![\w])has_method\s*\("), False),
]


_FUNC_RE = re.compile(r"(?<![\w.])func\b\s*(\w*)\s*\(")
_NO_RETURN_TYPE_OK = {"_init", "_static_init"}


def _split_top_level(params: str) -> list[str]:
    """Rozdělí parametry podle čárek mimo závorky (výchozí hodnoty mohou obsahovat `Vector2(1, 2)`)."""
    parts: list[str] = []
    depth = 0
    start = 0
    for i, ch in enumerate(params):
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        elif ch == "," and depth == 0:
            parts.append(params[start:i])
            start = i + 1
    parts.append(params[start:])
    return [p.strip() for p in parts if p.strip()]


def _untyped_signatures(blank: list[str]) -> list[int]:
    """Řádky funkcí a lambd s netypovaným parametrem nebo bez `->` (i víceřádkové podpisy)."""
    joined = "\n".join(blank)
    found: list[int] = []
    for m in _FUNC_RE.finditer(joined):
        depth = 1
        i = m.end()
        while i < len(joined) and depth:
            if joined[i] in "([{":
                depth += 1
            elif joined[i] in ")]}":
                depth -= 1
            i += 1
        params = joined[m.end():i - 1]
        rest = joined[i:].lstrip(" \t\\\n")
        has_ret = rest.startswith("->") or m.group(1) in _NO_RETURN_TYPE_OK
        typed_params = all(":" in p for p in _split_top_level(params))
        if not (has_ret and typed_params):
            found.append(joined.count("\n", 0, m.start()) + 1)
    return found


# ---------------------------------------------------------------------------
# Ráčna: souhrn celého projektu, porovnání s baseline, utažení baseline
# ---------------------------------------------------------------------------

@dataclass
class Snapshot:
    """Stav projektu: kolik porušení má který soubor, plus detaily (řádky) pro hlášky."""
    file_lines: dict[str, int]  # jen soubory nad FILE_LIMIT
    violations: dict[str, dict[str, int]]  # pravidlo → soubor → počet
    details: dict[tuple[str, str], list[tuple[int, str]]]
    autoloads: list[str]
    never_emitted: list[str]
    bad_exemptions: list[str]  # "soubor:řádek"
    unused_exemptions: list[str]
    exemption_count: int
    file_count: int = 0

    def to_baseline(self) -> dict:
        return {
            "_info": "Dluh architektury (ráčna). Smí jen klesat: python tools/check_architecture.py "
                     "--update-baseline. Zvýšení jen ručně se zápisem důvodu do docs/decisions/log.md.",
            "autoloads": sorted(self.autoloads),
            "file_lines": dict(sorted(self.file_lines.items())),
            "signals_never_emitted": sorted(self.never_emitted),
            "violations": {rule: dict(sorted(files.items())) for rule, files in sorted(self.violations.items())},
        }


@dataclass
class Result:
    errors: list[str] = field(default_factory=list)
    improvements: list[str] = field(default_factory=list)
    notes: list[str] = field(default_factory=list)


def build_snapshot(reports: list[FileReport], autoloads: list[str], never_emitted: list[str]) -> Snapshot:
    file_lines: dict[str, int] = {}
    violations: dict[str, dict[str, int]] = {}
    details: dict[tuple[str, str], list[tuple[int, str]]] = {}
    bad: list[str] = []
    unused: list[str] = []
    exemption_count = 0
    for r in reports:
        if r.lines > FILE_LIMIT:
            file_lines[r.path] = r.lines
        for rule, hits in r.violations.items():
            if hits:
                violations.setdefault(rule, {})[r.path] = len(hits)
                details[(rule, r.path)] = hits
        bad += [f"{r.path}:{n}" for n in r.bad_exemptions]
        unused += [f"{r.path}:{n}" for n in r.unused_exemptions]
        exemption_count += len(r.exemptions)
    return Snapshot(file_lines, violations, details, list(autoloads), list(never_emitted), bad, unused,
                    exemption_count, len(reports))


def _how(rule: str) -> str:
    what, section, how = RULES[rule]
    return f"  Pravidlo {section} v {DOC} ({what}). Jak správně: {how}"


_MAX_LISTED = 8


def compare(snap: Snapshot, baseline: dict) -> Result:
    res = Result()
    base_viol: dict[str, dict[str, int]] = baseline.get("violations", {})
    for rule in sorted(set(snap.violations) | set(base_viol)):
        cur_files = snap.violations.get(rule, {})
        base_files = base_viol.get(rule, {})
        for path in sorted(set(cur_files) | set(base_files)):
            cur = cur_files.get(path, 0)
            base = base_files.get(path, 0)
            if cur > base:
                hits = snap.details.get((rule, path), [])
                listed = "\n".join(f"    {path}:{n}  {s}" for n, s in hits[:_MAX_LISTED])
                more = f"\n    … a dalších {len(hits) - _MAX_LISTED}" if len(hits) > _MAX_LISTED else ""
                origin = "nový dluh (soubor dluh neměl)" if base == 0 else "dluh vzrostl"
                res.errors.append(
                    f"{rule}: {path} {base} → {cur}, {origin}. Výskyty (který je nový, ukáže diff):\n"
                    f"{listed}{more}\n{_how(rule)}")
            elif cur < base:
                res.improvements.append(f"{rule}: {path} {base} → {cur}")
    base_lines: dict[str, int] = baseline.get("file_lines", {})
    for path, lines in sorted(snap.file_lines.items()):
        allowed = base_lines.get(path)
        if allowed is None:
            res.errors.append(f"file-size: {path} má {lines} řádků (limit {FILE_LIMIT}).\n{_how('file-size')}")
        elif lines > allowed + FILE_GROWTH_SLACK:
            res.errors.append(
                f"file-size: {path} {allowed} → {lines} řádků (rezerva na opravy je +{FILE_GROWTH_SLACK}).\n"
                f"{_how('file-size')}")
        elif lines < allowed:
            res.improvements.append(f"file-size: {path} {allowed} → {lines} řádků")
    for path, allowed in sorted(base_lines.items()):
        if path not in snap.file_lines:
            res.improvements.append(f"file-size: {path} už není nad limitem ({allowed} → pod {FILE_LIMIT + 1})")
    base_signals = set(baseline.get("signals_never_emitted", []))
    for name in sorted(set(snap.never_emitted) - base_signals):
        res.errors.append(f"signal-not-emitted: Events.{name} nikdo nevysílá "
                          f"(scripts/autoload/events.gd).\n{_how('signal-not-emitted')}")
    for name in sorted(base_signals - set(snap.never_emitted)):
        res.improvements.append(f"signal-not-emitted: Events.{name} už se vysílá (nebo je smazaný)")
    base_autoloads = set(baseline.get("autoloads", []))
    for name in sorted(set(snap.autoloads) - base_autoloads):
        res.errors.append(f"autoload: {name} je nový autoload v project.godot.\n{_how('autoload')}")
    for name in sorted(base_autoloads - set(snap.autoloads)):
        res.improvements.append(f"autoload: {name} už v project.godot není")
    for where in snap.bad_exemptions:
        res.errors.append(f"arch-ok-reason: {where} má `arch-ok` bez důvodu.\n{_how('arch-ok-reason')}")
    for where in snap.unused_exemptions:
        res.notes.append(f"{where}: `arch-ok` nic nepokrývá, můžeš ho smazat")
    return res


def tighten(snap: Snapshot, baseline: dict) -> dict:
    """Nová baseline: každá položka = min(baseline, teď). Nikdy nic nepřidá ani nezvýší."""
    new = snap.to_baseline()
    base_viol: dict[str, dict[str, int]] = baseline.get("violations", {})
    new["violations"] = {}
    for rule, files in sorted(base_viol.items()):
        kept = {p: min(n, snap.violations.get(rule, {}).get(p, 0)) for p, n in sorted(files.items())}
        kept = {p: n for p, n in kept.items() if n > 0}
        if kept:
            new["violations"][rule] = kept
    new["file_lines"] = {p: min(n, snap.file_lines[p]) for p, n in sorted(baseline.get("file_lines", {}).items())
                         if p in snap.file_lines}
    new["signals_never_emitted"] = sorted(set(baseline.get("signals_never_emitted", [])) & set(snap.never_emitted))
    new["autoloads"] = sorted(set(baseline.get("autoloads", [])) & set(snap.autoloads))
    return new


# ---------------------------------------------------------------------------
# Projekt: signály v Events, autoloady, procházení souborů
# ---------------------------------------------------------------------------

_SIGNAL_DECL_RE = re.compile(r"^\s*signal\s+(\w+)")
_EMIT_RE = re.compile(r"(?<![\w])(\w+)\.emit\s*\(|emit_signal\s*\(\s*&?[\"'](\w+)[\"']")


def find_never_emitted(events_text: str, sources: dict[str, str]) -> list[str]:
    """Signály deklarované v events.gd, které žádný produkční skript nevysílá (testy se nepočítají)."""
    declared = [m.group(1) for line in split_code(events_text)[0] if (m := _SIGNAL_DECL_RE.match(line))]
    emitted: set[str] = set()
    for path, text in sources.items():
        if is_test_path(path):
            continue
        for line in split_code(text)[0]:
            for m in _EMIT_RE.finditer(line):
                emitted.add(m.group(1) or m.group(2))
    return sorted(name for name in declared if name not in emitted)


def parse_autoloads(project_text: str) -> list[str]:
    names: list[str] = []
    in_section = False
    for line in project_text.splitlines():
        stripped = line.strip()
        if stripped.startswith("["):
            in_section = stripped == "[autoload]"
        elif in_section and "=" in stripped and not stripped.startswith(";"):
            names.append(stripped.split("=", 1)[0].strip())
    return sorted(names)


_SKIP_DIRS = {"addons", ".godot"}
_EVENTS = "scripts/autoload/events.gd"


def collect_sources(game: Path) -> dict[str, str]:
    """Všechny .gd v game/ kromě addonů (cizí kód) a cache; klíč = cesta relativní k game/."""
    sources: dict[str, str] = {}
    for file in sorted(game.rglob("*.gd")):
        rel = file.relative_to(game)
        if rel.parts[0] in _SKIP_DIRS:
            continue
        sources[rel.as_posix()] = file.read_text(encoding="utf-8-sig")
    return sources


def scan(game: Path) -> Snapshot:
    sources = collect_sources(game)
    reports = [analyze_source(path, text) for path, text in sources.items()]
    never = find_never_emitted(sources.get(_EVENTS, ""), sources)
    project = game / "project.godot"
    autoloads = parse_autoloads(project.read_text(encoding="utf-8-sig")) if project.exists() else []
    return build_snapshot(reports, autoloads, never)


def _write_baseline(path: Path, data: dict) -> None:
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")


def _debt_total(data: dict) -> tuple[int, int]:
    files: set[str] = set(data.get("file_lines", {}))
    total = len(files)
    for per_file in data.get("violations", {}).values():
        total += sum(per_file.values())
        files |= set(per_file)
    return total, len(files)


def main(argv: list[str] | None = None) -> int:
    default_baseline = Path(__file__).resolve().parent / "architecture_baseline.json"
    parser = argparse.ArgumentParser(description="Strážce architektury [zdz-arch] (ráčna).")
    parser.add_argument("--update-baseline", action="store_true", help="utáhne baseline po úklidu (jen dolů)")
    parser.add_argument("--init-baseline", action="store_true", help="první vytvoření baseline (jen když chybí)")
    parser.add_argument("--game", type=Path, default=None, help="složka Godot projektu (výchozí game/)")
    parser.add_argument("--baseline", type=Path, default=default_baseline)
    args = parser.parse_args(argv)
    if args.game is None:
        from zdz_paths import GAME
        args.game = GAME
    started = time.perf_counter()
    snap = scan(args.game)
    tag = "[zdz-arch]"

    if args.init_baseline:
        if args.baseline.exists():
            print(f"{tag} CHYBA: {args.baseline.name} už existuje. Dluh se zvyšuje jen ručně "
                  f"(se zápisem důvodu do docs/decisions/log.md), snižuje přes --update-baseline.")
            return 1
        _write_baseline(args.baseline, snap.to_baseline())
        total, files = _debt_total(snap.to_baseline())
        print(f"{tag} baseline vytvořena: {total} položek dluhu v {files} souborech → {args.baseline.name}")
        return 0
    if not args.baseline.exists():
        print(f"{tag} CHYBA: chybí {args.baseline}. Poprvé ji vytvoř: "
              f"python tools/check_architecture.py --init-baseline")
        return 1

    baseline = json.loads(args.baseline.read_text(encoding="utf-8"))
    if args.update_baseline:
        tightened = tighten(snap, baseline)
        if tightened != baseline:
            _write_baseline(args.baseline, tightened)
            print(f"{tag} baseline utažena (dluh jen klesá) → {args.baseline.name}")
        baseline = tightened

    res = compare(snap, baseline)
    for err in res.errors:
        print(f"{tag} CHYBA {err}")
    for note in res.notes:
        print(f"{tag} pozn.: {note}")
    if res.improvements:
        print(f"{tag} zlepšení ({len(res.improvements)}), díky! Utáhni ráčnu: "
              f"python tools/check_architecture.py --update-baseline")
        for imp in res.improvements:
            print(f"{tag}   {imp}")
    elapsed = time.perf_counter() - started
    total, files = _debt_total(baseline)
    summary = (f"{snap.file_count} souborů, výjimky arch-ok: {snap.exemption_count}, dluh v baseline: {total} položek v {files} souborech, "
               f"{elapsed:.2f} s")
    if res.errors:
        print(f"{tag} CHYBA: {len(res.errors)} porušení architektury ({summary}). Oprav kód podle {DOC}; "
              f"opravdovou výjimku označ `# arch-ok: <důvod>`. Baseline nezvyšuj, jen ručně se zápisem "
              f"důvodu do docs/decisions/log.md.")
        return 1
    print(f"{tag} ok: {summary}")
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.exit(main())
