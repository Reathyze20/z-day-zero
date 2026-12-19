extends RefCounted
## LOD AI zombií (BUG-37): klidná zombie daleko od všech hráčů (mimo doslech, dohled i obrazovku) přemýšlí
## (smysly, mozek, rozhodnutí bloudění) jen každý `every`-tý fyzikální snímek, mezi tím jde dál stejnou
## rychlostí. Sloty rozkládají zombie do různých snímků. Zombie v dosahu hráče nebo s podnětem běží každý snímek,
## takže chování v doslechu a dohledu se nemění.


## Přemýšlí zombie v tomto fyzikálním snímku?
static func think_now(frame: int, slot: int, every: int, nearest_player_dist: float, radius: float,
		is_calm: bool) -> bool:
	if every <= 1 or not is_calm or nearest_player_dist <= radius:
		return true
	return posmod(frame + slot, every) == 0


## Klidná = bloudí, nečeká na ni slyšený hluk ani zahlédnutí a tělo nic nedělá (zásah, leží, přelézá, bouchá).
static func calm(wandering: bool, pending_stimulus: bool, body_busy: bool) -> bool:
	return wandering and not pending_stimulus and not body_busy
