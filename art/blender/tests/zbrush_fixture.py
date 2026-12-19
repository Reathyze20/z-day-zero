"""Testovací dvojice „exportů ze ZBrushe“ odvozená ze vstupu pilotu (bez ZBrushe).

    python -I art/blender/tests/zbrush_fixture.py <složka>   # zapíše test_clovek.obj, test_zombie.obj

Člověk = `stavbar_vstup.obj` se sousedními trojúhelníky stejné skupiny sloučenými do čtyřúhelníků
(jako po ZRemesheru) a se skupinou `eyes`. Zombie = tatáž síť: hlava předsunutá a níž, drobný
posun všech vrcholů, část bundy v nové skupině `torn`, plochy v jiném pořadí a začínající jiným
vrcholem (ZBrush je smí přeřadit). Používá `check_zbrush_postava.py`.
"""
from __future__ import annotations

import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "lib"))

import zdz_zbrush as zb  # noqa: E402

VSTUP = Path(__file__).resolve().parents[2] / "source" / "zbrush" / "stavbar_vstup.obj"


def to_quads(mesh: zb.ObjMesh) -> zb.ObjMesh:
    """Sousední trojúhelníky stejné skupiny → čtyřúhelník (hladově, se zachovanou orientací)."""
    edge_owner: dict[tuple[int, int], int] = {}
    for fi, f in enumerate(mesh.faces):
        for k in range(3):
            edge_owner[(f[k], f[(k + 1) % 3])] = fi
    used = [False] * len(mesh.faces)
    faces, groups = [], []
    for fi, f in enumerate(mesh.faces):
        if used[fi]:
            continue
        used[fi] = True
        quad = None
        for k in range(3):
            a, b, c = f[k], f[(k + 1) % 3], f[(k + 2) % 3]
            other = edge_owner.get((c, b))          # soused přes hranu b–c (opačná orientace)
            if other is None or used[other] or mesh.groups[other] != mesh.groups[fi]:
                continue
            d = next(i for i in mesh.faces[other] if i not in (b, c))
            quad = (a, b, d, c)
            used[other] = True
            break
        faces.append(quad or f)
        groups.append(mesh.groups[fi])
    return zb.ObjMesh(list(mesh.verts), faces, groups)


def mark_eyes(mesh: zb.ObjMesh) -> None:
    """Na každé straně obličeje dvě nejpřednější plochy hlavy ve výšce očí → skupina `eyes`."""
    game = [zb.obj_to_game(v) for v in mesh.verts]
    for side in (1, -1):
        cand = []
        for fi, f in enumerate(mesh.faces):
            x, y, z = (sum(game[i][k] for i in f) / len(f) for k in range(3))
            if 1.60 <= z <= 1.70 and 0.015 <= side * x <= 0.07:
                cand.append((y, fi))
        for _y, fi in sorted(cand, reverse=True)[:2]:
            mesh.groups[fi] = "eyes"


def zombify(human: zb.ObjMesh, seed: int = 7) -> zb.ObjMesh:
    rnd = random.Random(seed)
    verts = []
    for v in human.verts:
        x, y, z = zb.obj_to_game(v)
        if z > 1.45:                                   # hlava dopředu a dolů
            t = min(1.0, (z - 1.45) / 0.2)
            y += 0.05 * t
            z -= 0.04 * t
        x += rnd.uniform(-0.008, 0.008)
        y += rnd.uniform(-0.008, 0.008)
        verts.append(zb.game_to_obj((x, y, z)))
    game = [zb.obj_to_game(v) for v in verts]
    groups = []
    for f, g in zip(human.faces, human.groups):
        x = sum(game[i][0] for i in f) / len(f)
        z = sum(game[i][2] for i in f) / len(f)
        groups.append("torn" if g == "jacket" and x < -0.2 and z < 1.2 else g)
    order = list(range(len(human.faces)))
    rnd.shuffle(order)
    faces = []
    for fi in order:
        f = human.faces[fi]
        k = rnd.randrange(len(f))
        faces.append(tuple(f[k:]) + tuple(f[:k]))
    return zb.ObjMesh(verts, faces, [groups[fi] for fi in order])


def make_pair(out_dir: Path, name: str = "test") -> tuple[Path, Path]:
    vstup = zb.parse_obj(VSTUP.read_text(encoding="utf-8"))
    human = to_quads(vstup)
    mark_eyes(human)
    zombie = zombify(human)
    out_dir.mkdir(parents=True, exist_ok=True)
    paths = out_dir / f"{name}_clovek.obj", out_dir / f"{name}_zombie.obj"
    for path, mesh in zip(paths, (human, zombie)):
        path.write_text(zb.format_obj(mesh, ["testovaci data (zbrush_fixture.py)"]), encoding="utf-8")
    return paths


if __name__ == "__main__":
    for p in make_pair(Path(sys.argv[1])):
        m = zb.parse_obj(p.read_text(encoding="utf-8"))
        quads = sum(len(f) == 4 for f in m.faces)
        print(f"{p}: {len(m.verts)} vrcholů, {len(m.faces)} ploch ({quads} čtyřúhelníků), "
              f"skupiny {sorted(set(m.groups))}")
