"""Čistá logika převodu cizích pohybů (Mixamo / Tripo text-to-motion) na `zdz_rig`.

Bez Blenderu a bez `mathutils`, testuje se v `tools/tests/test_motion.py`. Část s Blenderem
(import glb, vzorkování, rotace kostí, IK nohou) je v `zdz_retarget.py`.

Konvence: kvaternion = (w, x, y, z), vektor = (x, y, z), snímky po 1/60 s (`FPS`).
"""
from __future__ import annotations

import math

FPS = 60

# Kost Mixamo (bez prefixu `mixamorig:`) → kost `zdz_rig`. Rotace se nepřebírá lokálně, ale jako
# světová změna proti klidu (viz `zdz_retarget`), takže kosti, které mapa vynechá, se neztratí:
# Spine se složí do `spine` (Spine1 ve světě obsahuje i Spine), Neck do `head`, Shoulder do
# `upper_arm`. Prsty, ToeBase, Toe_End, HeadTop_End a koncové kosti se zahodí.
MIXAMO_TO_ZDZ = {
    "Hips": "pelvis",
    "Spine1": "spine",
    "Spine2": "chest",
    "Head": "head",
    "RightArm": "upper_arm_r", "RightForeArm": "forearm_r", "RightHand": "hand_r",
    "LeftArm": "upper_arm_l", "LeftForeArm": "forearm_l", "LeftHand": "hand_l",
    "RightUpLeg": "thigh_r", "RightLeg": "shin_r", "RightFoot": "foot_r",
    "LeftUpLeg": "thigh_l", "LeftLeg": "shin_l", "LeftFoot": "foot_l",
}
ZDZ_TO_MIXAMO = {v: k for k, v in MIXAMO_TO_ZDZ.items()}

# Vlastní kostra Tripa (text-to-motion přes MCP, `zombie_*.glb`): 30 uzlů bez skinu, klidová póza
# T s nulovými rotacemi. Stehno se jmenuje `LeftLeg`, holeň `LeftShin`. Spine1 (nejnižší) se
# zahodí (světová rotace Spine2 ji obsahuje), Chest nese celou páteř. Neck1/2 složí `Head`,
# ramena (`*Shoulder`) `*Arm`. Jaw, oči, palec, prostředník (konec ruky) a ToeBase se nepřebírají.
TRIPO_TO_ZDZ = {
    "Hips": "pelvis",
    "Spine2": "spine",
    "Chest": "chest",
    "Head": "head",
    "RightArm": "upper_arm_r", "RightForeArm": "forearm_r", "RightHand": "hand_r",
    "LeftArm": "upper_arm_l", "LeftForeArm": "forearm_l", "LeftHand": "hand_l",
    "RightLeg": "thigh_r", "RightShin": "shin_r", "RightFoot": "foot_r",
    "LeftLeg": "thigh_l", "LeftShin": "shin_l", "LeftFoot": "foot_l",
}
# Kam míří kost v klidu (kost, jejíž hlava je „ocas“). `None` = pokračuje ve směru rodiče
# (hlava nemá potomka, který by šel nahoru: Jaw a oči míří dopředu).
TRIPO_TAIL = {
    "Hips": "Spine1", "Spine2": "Chest", "Chest": "Neck1", "Head": None,
    "RightArm": "RightForeArm", "RightForeArm": "RightHand", "RightHand": "RightHandMiddleEnd",
    "LeftArm": "LeftForeArm", "LeftForeArm": "LeftHand", "LeftHand": "LeftHandMiddleEnd",
    "RightLeg": "RightShin", "RightShin": "RightFoot", "RightFoot": "RightToeBase",
    "LeftLeg": "LeftShin", "LeftShin": "LeftFoot", "LeftFoot": "LeftToeBase",
}
# Mapy podle rodiny kostry; podle jmen zdroje (`skeleton_family`) se pozná, která platí.
SKELETONS = {"mixamo": MIXAMO_TO_ZDZ, "tripo": TRIPO_TO_ZDZ}
# Tripo jméno → jméno v konvenci Mixamo, kterou používá zbytek převodu (CYCLE_JOINTS, kořen
# ze `UpLeg`). Odvozeno z mapy, ať je jediný zdroj pravdy.
TRIPO_TO_MIXAMO = {t: ZDZ_TO_MIXAMO[z] for t, z in TRIPO_TO_ZDZ.items()}
# Výška kotníku Tripa nad zemí při stoji naplocho (m): naměřeno ve všech klipech `zombie_*`
# (nejnižší kotník 0,068–0,079 m). Země klipu se bere z této konstanty, protože klek (`feed`)
# a jednorázové klipy nemají kotník v opoře, podle kterého by se země dala odhadnout.
SOURCE_ANKLE_Z = {"mixamo": None, "tripo": 0.07}

# Klouby pro hledání cyklu (polohy vůči Hips) a pro kořen a chodidla.
CYCLE_JOINTS = ("LeftFoot", "RightFoot", "LeftLeg", "RightLeg", "LeftHand", "RightHand", "Head")


def mixamo_name(bone: str) -> str:
    """`mixamorig:LeftArm` / `mixamorig1:LeftArm` / `LeftArm` → `LeftArm`."""
    return bone.split(":", 1)[1] if ":" in bone else bone


def skeleton_family(names) -> str:
    """Rodina kostry zdroje podle jmen kostí: `"mixamo"` (`mixamorig:*`, stehno `*UpLeg`) nebo
    `"tripo"` (vlastní kostra Tripa, holeň `*Shin`). Neznámá kostra = chyba, ať se nepřevede špatně."""
    bare = {mixamo_name(n) for n in names}
    if "LeftUpLeg" in bare or any(":" in n for n in names):
        return "mixamo"
    if {"LeftShin", "RightShin", "Chest", "Hips"} <= bare:
        return "tripo"
    raise ValueError(f"neznámá kostra zdroje (ani Mixamo, ani Tripo): {sorted(bare)[:8]}")


def canonical_name(bone: str, family: str) -> str:
    """Jméno kosti zdroje v konvenci Mixamo (bez prefixu): Tripo `LeftLeg` → `LeftUpLeg`,
    `LeftShin` → `LeftLeg`, `Chest` → `Spine2`. Kosti, které se nepřebírají, zůstanou jak jsou."""
    if family == "tripo":
        return TRIPO_TO_MIXAMO.get(bone, bone)
    return mixamo_name(bone)


# --- vektory a kvaterniony --------------------------------------------------------------------

def v_add(a, b):
    return tuple(x + y for x, y in zip(a, b))


def v_sub(a, b):
    return tuple(x - y for x, y in zip(a, b))


def v_scale(a, s: float):
    return tuple(x * s for x in a)


def v_len(a) -> float:
    return math.sqrt(sum(x * x for x in a))


def q_mul(a, b):
    aw, ax, ay, az = a
    bw, bx, by, bz = b
    return (aw * bw - ax * bx - ay * by - az * bz,
            aw * bx + ax * bw + ay * bz - az * by,
            aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw)


def q_conj(q):
    return (q[0], -q[1], -q[2], -q[3])


def q_norm(q):
    n = math.sqrt(sum(x * x for x in q)) or 1.0
    return tuple(x / n for x in q)


def q_pow(q, t: float):
    """q^t: stejná osa, t-násobek úhlu (nejkratší cestou)."""
    q = q_norm(q)
    if q[0] < 0:
        q = tuple(-x for x in q)
    half = math.acos(max(-1.0, min(1.0, q[0])))
    s = math.sin(half)
    if s < 1e-9:
        return (1.0, 0.0, 0.0, 0.0)
    axis = (q[1] / s, q[2] / s, q[3] / s)
    h = half * t
    return (math.cos(h), *(c * math.sin(h) for c in axis))


def q_angle(a, b) -> float:
    """Úhel (rad) mezi dvěma orientacemi."""
    d = abs(sum(x * y for x, y in zip(q_norm(a), q_norm(b))))
    return 2 * math.acos(min(1.0, d))


def q_rotate(q, v):
    p = q_mul(q_mul(q, (0.0, *v)), q_conj(q))
    return p[1:]


# --- rozsah s pohybem a hledání cyklu ---------------------------------------------------------

def horizontal_speeds(points: list, smooth: int = 5) -> list[float]:
    """Vodorovná rychlost (jednotky za snímek) bodu `points[f] = (x, y, z)`, vyhlazená
    klouzavým průměrem ±`smooth` snímků. Délka jako vstup."""
    n = len(points)
    raw = [0.0] * n
    for f in range(n):
        a, b = points[max(0, f - 1)], points[min(n - 1, f + 1)]
        span = min(n - 1, f + 1) - max(0, f - 1) or 1
        raw[f] = math.hypot(b[0] - a[0], b[1] - a[1]) / span
    out = []
    for f in range(n):
        win = raw[max(0, f - smooth):f + smooth + 1]
        out.append(sum(win) / len(win))
    return out


def moving_range(points: list, frac: float = 0.75, smooth: int = 30) -> tuple[int, int]:
    """(první, poslední) snímek ustáleného pohybu: nejdelší souvislý úsek, kde vyhlazená
    vodorovná rychlost kořene dosahuje aspoň `frac` × typické (90. percentil) rychlosti.
    Vyřadí rozběh na začátku a zastavení na konci klipu."""
    speeds = horizontal_speeds(points, smooth)
    top = sorted(speeds)[int(0.9 * (len(speeds) - 1))]
    best, start = (0, -1), None
    for f, s in enumerate(speeds + [-1.0]):
        if s >= frac * top and start is None:
            start = f
        elif s < frac * top and start is not None:
            if f - 1 - start > best[1] - best[0]:
                best = (start, f - 1)
            start = None
    if best[1] < 0:
        raise ValueError("v klipu není žádný ustálený pohyb")
    return best


def pose_features(frames: list[dict], root: str = "Hips", joints=CYCLE_JOINTS) -> list[list[float]]:
    """Příznak pózy pro porovnání: polohy kloubů vůči kořeni + výška kořene.
    `frames[f][kloub] = (x, y, z)` ve světě. Natočení postavy se nenormalizuje (pohyb jde
    po přímce, viz `moving_range`)."""
    out = []
    for fr in frames:
        r = fr[root]
        feat = [r[2]]
        for j in joints:
            feat.extend(v_sub(fr[j], r))
        out.append(feat)
    return out


def seam_error(features: list, start: int, period: int, window: int) -> float:
    """Chyba švu smyčky [start, start + period]: průměr čtverců rozdílů příznaků snímků
    start + k a start + period + k pro k v ±`window` (shoda pózy i rychlosti)."""
    total, count = 0.0, 0
    for k in range(-window, window + 1):
        a, b = features[start + k], features[start + period + k]
        total += sum((x - y) ** 2 for x, y in zip(a, b))
        count += 1
    return total / count


def find_cycle(features: list, lo: int, hi: int, min_period: int, max_period: int | None = None,
               window: int = 4) -> tuple[int, int, float]:
    """Nejčistší smyčka v úseku snímků [lo, hi]: (začátek, délka ve snímcích, chyba švu).
    Délka je aspoň `min_period` (pravidlo 39: dost dlouhý cyklus), smyčka se celá vejde do
    úseku i s oknem porovnání. Při shodné chybě vyhraje delší smyčka (víc variací)."""
    max_period = max_period if max_period is not None else hi - lo - 2 * window
    best = None
    for period in range(min_period, max_period + 1):
        for start in range(lo + window, hi - window - period + 1):
            err = seam_error(features, start, period, window)
            key = (round(err, 9), -period)
            if best is None or key < best[0]:
                best = (key, start, period, err)
    if best is None:
        raise ValueError(f"úsek {lo}–{hi} je kratší než smyčka {min_period} snímků")
    return best[1], best[2], best[3]


def loop_drift(points: list, start: int, period: int):
    """Posun kořene za jednu smyčku (x, y, z) mezi snímky start a start + period."""
    return v_sub(points[start + period], points[start])


def heading_angle(drift) -> float:
    """Úhel θ kolem Z, který otočí vodorovný směr `drift` do +Y (Rz(θ) · drift ∥ +Y)."""
    return math.atan2(drift[0], drift[1])


def in_place(points: list, start: int, period: int) -> list:
    """Body smyčky (period + 1 snímků) bez lineárního posunu kořene: bod − (začátek + drift · t).
    Vrací posuny vůči začátku smyčky; první a poslední snímek mají stejný posun."""
    d = loop_drift(points, start, period)
    p0 = points[start]
    return [v_sub(v_sub(points[start + f], p0), v_scale(d, f / period)) for f in range(period + 1)]


def net_speed(points: list) -> float:
    """Čistá vodorovná rychlost kořene (jednotky za sekundu) mezi prvním a posledním snímkem.
    Klip na místě (stání, rozhlížení) má skoro 0, slídění nebo chůze ne."""
    if len(points) < 2:
        return 0.0
    d = v_sub(points[-1], points[0])
    return math.hypot(d[0], d[1]) / ((len(points) - 1) / FPS)


def to_model_frame(v, heading: float = 0.0):
    """Vektor ve světě zdroje (hledí do −Y, levá strana +X) → osy modelu (hledí do +Y, levá −X),
    navíc otočený o `heading` kolem Z (směr chůze do +Y, viz `heading_angle`)."""
    x, y, z = -v[0], -v[1], v[2]            # otočení o 180° kolem Z
    c, s = math.cos(heading), math.sin(heading)
    return (c * x - s * y, s * x + c * y, z)


def root_delta(points: list, start: int, end: int):
    """Posun kořene mezi snímky `start` a `end` (x, y, z) ve světě zdroje."""
    return v_sub(points[end], points[start])


def trim_oneshot(features: list, eps: float = 1e-3, pad: int = 6) -> tuple[int, int]:
    """Ořez jednorázového klipu: (první, poslední) snímek bez nehybného začátku a konce.
    Pohyb = změna příznaků pózy mezi sousedními snímky větší než `eps` (euklidovsky);
    ponechá se `pad` snímků před a po pohybu (náběh a doznění). Klip beze změny zůstane celý."""
    n = len(features)
    moving = [i for i in range(n - 1)
              if math.sqrt(sum((a - b) ** 2 for a, b in zip(features[i], features[i + 1]))) > eps]
    if not moving:
        return 0, n - 1
    return max(0, moving[0] - pad), min(n - 1, moving[-1] + 1 + pad)


def blend_seam_vectors(values: list) -> list:
    """Smyčka z `len(values) - 1` snímků (values[0..N], N-tý by měl být = 0.): rozdíl
    values[0] − values[N] se rozloží lineárně, výsledek má N snímků a navazuje bez skoku."""
    n = len(values) - 1
    err = v_sub(values[0], values[n])
    return [v_add(values[f], v_scale(err, f / n)) for f in range(n)]


def blend_seam_scalars(values: list[float], weights: list[float] | None = None) -> list[float]:
    """Jako `blend_seam_vectors` pro jedno číslo, ale rozdíl švu se rozloží podle vah snímků
    (`weights[f]` = podíl kroku f → f+1, N vah). Bez vah lineárně."""
    n = len(values) - 1
    weights = weights if weights is not None else [1.0] * n
    total = sum(weights)
    if total <= 0.0:
        weights, total = [1.0] * n, float(n)
    err = values[0] - values[n]
    out, acc = [], 0.0
    for f in range(n):
        out.append(values[f] + err * acc / total)
        acc += weights[f]
    return out


def blend_seam_heights(values: list) -> list:
    """Šev smyčky polohy (pánev, kotník): vodorovně lineárně, výška podle rychlosti svislého
    pohybu. Rozdíl švu ve výšce vzniká fázovým posunem v rychlém pohybu (noha ve švihu), takže
    se vrátí tam, kde se výška rychle mění; chodidlo v opoře (výška stojí) zůstane na zemi."""
    n = len(values) - 1
    flat = blend_seam_vectors(values)
    zs = [v[2] for v in values]
    speed = [abs(zs[f + 1] - zs[f]) for f in range(n)]
    floor = 1e-3 * max(speed) if max(speed) > 0.0 else 1.0
    zs = blend_seam_scalars(zs, [s + floor for s in speed])
    return [(flat[f][0], flat[f][1], zs[f]) for f in range(n)]


def blend_seam_quats(values: list) -> list:
    """Jako `blend_seam_vectors` pro orientace: q'(t) = q(t) · (q(N)⁻¹ · q(0))^(t/N)."""
    n = len(values) - 1
    corr = q_mul(q_conj(q_norm(values[n])), q_norm(values[0]))
    return [q_norm(q_mul(values[f], q_pow(corr, f / n))) for f in range(n)]


def rotate_loop(values: list, shift: int) -> list:
    """Smyčka začne snímkem `shift` (bez švu: smyčka je cyklická)."""
    shift %= len(values)
    return values[shift:] + values[:shift]


def _smooth(t: float) -> float:
    t = min(1.0, max(0.0, t))
    return t * t * (3.0 - 2.0 * t)


def plant_feet(track: list, speed: float, stance_z: float, blend: int = 6) -> list:
    """Zámek chodidla v opoře (foot lock): smyčka polohy kotníku na místě (`track[f]` = (x, y, z),
    postava jde do +y rychlostí `speed`, takže zem jede dozadu). Opora = snímky s výškou pod
    `stance_z`; v každé opoře se kotník vůči zemi drží v průměrné poloze té opory (vodorovně,
    výška zůstane), `blend` snímků před a za oporou se do zámku plynule přechází.
    Zdroj, kterému noha při dopadu a odvalu klouže, tak stojí jako procedurální chůze."""
    n = len(track)
    stance = [p[2] < stance_z for p in track]
    if all(stance) or not any(stance):
        return list(track)
    begin = stance.index(False)
    step = speed / FPS
    # Rozvinutá smyčka od snímku begin: čas t = begin + k, zem v čase t posunutá o step·t.
    order = [(begin + k) % n for k in range(n)]
    ground = [(track[f][0], track[f][1] + step * (begin + k)) for k, f in enumerate(order)]
    segs, cur = [], []
    for k, f in enumerate(order):
        if stance[f]:
            cur.append(k)
        elif cur:
            segs.append(cur)
            cur = []
    if cur:
        segs.append(cur)
    weight = [0.0] * n
    lock = [None] * n
    for seg in segs:
        lx = sum(ground[k][0] for k in seg) / len(seg)
        ly = sum(ground[k][1] for k in seg) / len(seg)
        for k in range(seg[0] - blend, seg[-1] + blend + 1):
            if seg[0] <= k <= seg[-1]:
                w = 1.0
            elif k < seg[0]:
                w = _smooth(1.0 - (seg[0] - k) / (blend + 1))
            else:
                w = _smooth(1.0 - (k - seg[-1]) / (blend + 1))
            kk = k % n
            if w > weight[kk]:
                # zámek v čase k (mimo rozvinutý rozsah posunout o celou smyčku)
                shift = step * n * ((k - kk) // n)
                weight[kk], lock[kk] = w, (lx, ly - shift)
    out = []
    for k, f in enumerate(order):
        x, y, z = track[f]
        if lock[k] is not None:
            gx, gy = ground[k]
            w = weight[k]
            gx += (lock[k][0] - gx) * w
            gy += (lock[k][1] - gy) * w
            x, y = gx, gy - step * (begin + k)
        out.append((f, (x, y, z)))
    out.sort()
    return [p for _, p in out]


def strike_frames(forward: list[float], min_gap: int) -> list[int]:
    """Dopady jedné nohy ve smyčce: snímky, kde je kotník nejvíc vpředu vůči pánvi
    (`forward[f]` = y kotníku − y pánve, cyklicky). Lokální maxima, aspoň `min_gap` od sebe,
    a jen ta, která jsou nad průměrem (ne drobné zakolísání ve švihu)."""
    n = len(forward)
    mean = sum(forward) / n
    half = max(1, min_gap // 2)
    peaks = []
    for f in range(n):
        if forward[f] <= mean:
            continue
        neigh = [forward[(f + k) % n] for k in range(-half, half + 1) if k]
        if all(forward[f] >= v for v in neigh):
            if not peaks or f - peaks[-1] >= min_gap:
                peaks.append(f)
    if len(peaks) > 1 and peaks[0] + n - peaks[-1] < min_gap:
        peaks.pop()
    return peaks


def pass_frames(forward: list[float], strike: int) -> int:
    """Průchozí póza nad nohou (pravidlo 52) po dopadu ve snímku `strike`: za kolik snímků
    kotník přejde pod pánev (forward ≤ 0). Cyklicky; když nikdy, vrátí délku smyčky."""
    n = len(forward)
    for k in range(n):
        if forward[(strike + k) % n] <= 0.0:
            return k
    return n


# --- zesílení otáčení (rozhlížení) ------------------------------------------------------------

def yaw_of(q) -> float:
    """Úhel (rad) rotace kvaternionu kolem svislé osy Z (twist ze swing-twist rozkladu), (-π, π]."""
    q = q_norm(q)
    return 2.0 * math.atan2(q[3], q[0]) if q[0] >= 0 else 2.0 * math.atan2(-q[3], -q[0])


def q_yaw(angle: float):
    """Kvaternion rotace o `angle` (rad) kolem Z."""
    return (math.cos(angle / 2), 0.0, 0.0, math.sin(angle / 2))


def unwrap(angles: list[float]) -> list[float]:
    """Úhly bez skoků o 2π (souvislá křivka)."""
    out = []
    for a in angles:
        if out:
            while a - out[-1] > math.pi:
                a -= 2 * math.pi
            while a - out[-1] < -math.pi:
                a += 2 * math.pi
        out.append(a)
    return out


def yaw_gain_extra(yaws: list[float], gain: float) -> list[float]:
    """O kolik radiánů dotočit každý snímek, aby se výchylka yaw od průměru klipu zesílila
    `gain`-krát: extra[f] = (gain − 1) · (yaw[f] − průměr). Průměr (klid) se nemění, smyčka zůstane
    smyčkou (periodický vstup dá periodický výstup)."""
    u = unwrap(yaws)
    mean = sum(u) / len(u)
    return [(gain - 1.0) * (a - mean) for a in u]


def apply_yaw_gain(quats: list, gain: float, mean_yaw: float | None = None) -> list:
    """Světové orientace kosti po snímcích → stejné, ale s `gain`-krát větším yaw kolem svislé osy
    (relativně k průměru klipu; `mean_yaw` jen pro test). Zbytek rotace (sklon, náklon) zůstane."""
    if gain == 1.0:
        return list(quats)
    extra = yaw_gain_extra([yaw_of(q) for q in quats], gain)
    return [q_norm(q_mul(q_yaw(e), q)) for e, q in zip(extra, quats)]


def apply_yaw_extra(quats: list, extra: list[float]) -> list:
    """Světové orientace + dotočení `extra[f]` (rad) kolem svislé osy v každém snímku."""
    return [q_norm(q_mul(q_yaw(e), q)) for e, q in zip(extra, quats)]


def yaw_peak(yaws: list[float]) -> float:
    """Největší výchylka yaw od průměru klipu (rad, absolutně)."""
    u = unwrap(yaws)
    mean = sum(u) / len(u)
    return max(abs(a - mean) for a in u)


def gain_for_peak(measured: float, target: float, max_gain: float = 4.0) -> float:
    """Zesílení, které z naměřené výchylky udělá cílovou (nikdy menší než 1, strop `max_gain`,
    ať se šum nezesílí do nesmyslu)."""
    if measured <= 1e-6:
        return 1.0
    return min(max_gain, max(1.0, target / measured))


# --- styčné pózy jednorázových klipů (pravidla 46, 49, 52) -------------------------------------

def smoothstep(t: float) -> float:
    return _smooth(t)


def q_slerp(a, b, t: float):
    """Sférická interpolace nejkratší cestou (t = 0 → a, t = 1 → b)."""
    a, b = q_norm(a), q_norm(b)
    d = sum(x * y for x, y in zip(a, b))
    if d < 0.0:
        b, d = tuple(-x for x in b), -d
    if d > 0.9995:
        return q_norm(tuple(x + (y - x) * t for x, y in zip(a, b)))
    theta = math.acos(min(1.0, d))
    s = math.sin(theta)
    wa, wb = math.sin((1.0 - t) * theta) / s, math.sin(t * theta) / s
    return tuple(wa * x + wb * y for x, y in zip(a, b))


def ease_weights(count: int, edge_in: int, edge_out: int) -> list[float]:
    """Váha zdrojového pohybu (0 = styčná póza, 1 = pohyb ze zdroje) pro `count` snímků: první
    snímek 0, během `edge_in` snímků plynule (smoothstep) do 1, uprostřed 1, posledních `edge_out`
    snímků zpět do 0 u posledního. Okraje se nesmí překrýt (krátký klip se zkrátí poměrně)."""
    if count < 2:
        return [0.0] * count
    last = count - 1
    edge_in, edge_out = max(0, edge_in), max(0, edge_out)
    if edge_in + edge_out > last:                      # příliš krátký klip: okraje se rozdělí
        scale = last / (edge_in + edge_out)
        edge_in, edge_out = int(edge_in * scale), int(edge_out * scale)
    out = []
    for f in range(count):
        w = 1.0
        if edge_in and f < edge_in:
            w = min(w, _smooth(f / edge_in))
        elif f == 0:
            w = 0.0
        if edge_out and last - f < edge_out:
            w = min(w, _smooth((last - f) / edge_out))
        elif f == last:
            w = 0.0
        out.append(w)
    return out


def best_frame(gaps: list[float], lo: int, hi: int) -> int:
    """Snímek v [lo, hi] (včetně) s nejmenší vzdáleností od styčné pózy; při shodě ten bližší k `lo`."""
    hi = min(hi, len(gaps) - 1)
    lo = max(0, min(lo, hi))
    return min(range(lo, hi + 1), key=lambda f: (round(gaps[f], 9), f))


def pass_index(pass_phase: float, period: int, cycles: int) -> int:
    """Snímek smyčky (od dopadu levé nohy), ve kterém je průchozí póza nad levou nohou:
    `pass_phase` je ve dvojkrocích, dvojkrok má period / cycles snímků."""
    return int(round(pass_phase * period / max(1, cycles))) % period


def pose_gap(a: dict, b: dict) -> tuple[float, str]:
    """Největší úhel (rad) mezi lokálními rotacemi stejných kostí dvou póz
    (`{kost: kvaternion}`) a jméno té kosti."""
    worst, name = 0.0, ""
    for bone in a.keys() & b.keys():
        ang = q_angle(a[bone], b[bone])
        if ang > worst:
            worst, name = ang, bone
    return worst, name
