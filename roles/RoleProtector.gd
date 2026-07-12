## RoleProtector.gd
## THE PROTECTOR — STR-focused role.
##
## Passive Ability: "Cover"
##   Listens to EventBus.attack_incoming. When an ally (same team) is targeted,
##   has a chance to intercept and absorb the damage instead.
##
##   Intercept Chance:
##     - Base:          30%
##     - Critical Hit:  75%
##     - Weakness Hit:  75%   (either condition is sufficient for the 75% rate)
##
##   Cooldown: 1 turn after activating.
##
##   When intercepting, the Protector:
##     1. Emits EventBus.attack_intercepted (marking the interception).
##     2. Redirects the attack_data so the CombatManager applies damage
##        to the Protector instead of the original target.
##     3. Applies an STR-based damage reduction on top (simulating the
##        shield/armor absorption fantasy).
##
## The "redirection" works by mutating the `attack_data` Dictionary that was
## passed by reference via the signal. CombatManager checks for the special
## key `attack_data["redirected_to"]` after emitting `attack_incoming` and
## re-routes damage accordingly.
class_name RoleProtector
extends Role

# ---------------------------------------------------------------------------
# CONSTANTS
# ---------------------------------------------------------------------------

## Base probability (0–100) of intercepting a normal attack.
const BASE_INTERCEPT_CHANCE: int = 30

## Elevated probability when the hit is a critical or exploits a weakness.
const ELEVATED_INTERCEPT_CHANCE: int = 75

## STR multiplier for the Protector's personal damage reduction when covering.
## Reduction = STR_REDUCTION_FACTOR × owner_character.data.str_stat  (capped at 50%).
const STR_REDUCTION_FACTOR: float = 0.01

# ---------------------------------------------------------------------------
# CONSTRUCTOR
# ---------------------------------------------------------------------------

func _init() -> void:
	cooldown_max = 1   # 1-turn cooldown after activation.


# ---------------------------------------------------------------------------
# ROLE OVERRIDES
# ---------------------------------------------------------------------------

func _get_role_name() -> String:
	return "Protector"


## Connect to the attack_incoming signal when equipped.
func _on_equip() -> void:
	# Use a Callable so we can disconnect cleanly later.
	EventBus.attack_incoming.connect(_on_attack_incoming)


## Disconnect cleanly when unequipped or combat ends.
func _on_unequip() -> void:
	if EventBus.attack_incoming.is_connected(_on_attack_incoming):
		EventBus.attack_incoming.disconnect(_on_attack_incoming)

# ---------------------------------------------------------------------------
# SIGNAL HANDLER
# ---------------------------------------------------------------------------

## Fired BEFORE damage resolution for every attack in the combat.
## @param attacker    CombatCharacter
## @param target      CombatCharacter  The INTENDED target.
## @param attack_data Dictionary { damage_type, base_damage, is_critical, element,
##                                 redirected_to (optional, set by this handler) }
func _on_attack_incoming(attacker: Object, target: Object, attack_data: Dictionary) -> void:
	# ── Guard: only active if ready and owner is alive ──────────────────────
	if not is_ready():
		return
	if owner_character == null:
		return
	if not _is_owner_alive():
		return

	# ── Guard: don't protect the attacker, don't protect enemies ────────────
	if target == owner_character:
		# Already the target — no interception needed.
		return
	if attacker == owner_character:
		# Protector is the one attacking — no self-intercept.
		return
	if not _is_ally(target):
		# Only protect allies on the same team.
		return

	# ── Determine intercept chance ───────────────────────────────────────────
	var is_critical: bool = attack_data.get("is_critical", false)
	var exploits_weakness: bool = attack_data.get("exploits_weakness", false)

	var intercept_chance: int = BASE_INTERCEPT_CHANCE
	if is_critical or exploits_weakness:
		intercept_chance = ELEVATED_INTERCEPT_CHANCE

	# ── Roll the dice ────────────────────────────────────────────────────────
	var roll: int = randi() % 100  # 0–99 inclusive
	if roll >= intercept_chance:
		# Intercept did NOT fire this time.
		return

	# ── Interception confirmed ───────────────────────────────────────────────
	# Mark the attack_data so CombatManager re-routes damage to us.
	attack_data["redirected_to"] = owner_character

	# Apply the Protector's STR-based personal damage reduction to the stored
	# base_damage so CombatManager uses the reduced value.
	var str_val: int = 0
	if owner_character.has_method("get_str"):
		str_val = owner_character.get_str()

	var reduction_pct: float = minf(float(str_val) * STR_REDUCTION_FACTOR, 0.5)
	var original_damage: float = float(attack_data.get("base_damage", 0))
	attack_data["base_damage"] = int(original_damage * (1.0 - reduction_pct))

	# Put the role on cooldown.
	trigger_cooldown()

	# Emit the interception signal so the UI and EventBus log know about it.
	EventBus.attack_intercepted.emit(owner_character, target, attack_data)

	EventBus.combat_log.emit(
		"🛡 %s INTERCEPTS the attack aimed at %s! (chance was %d%%)" % [
			_get_owner_name(),
			_get_character_name(target),
			intercept_chance
		]
	)

# ---------------------------------------------------------------------------
# PRIVATE HELPERS
# ---------------------------------------------------------------------------

## Returns true if the owner character still has HP > 0.
func _is_owner_alive() -> bool:
	if owner_character.has_method("is_alive"):
		return owner_character.is_alive()
	return true


## Returns true if `other` is on the same team as the Protector's owner.
func _is_ally(other: Object) -> bool:
	if owner_character == null or other == null:
		return false
	# Both CombatCharacter nodes expose .data.team
	var owner_team = owner_character.data.team
	var other_team = other.data.team
	return owner_team == other_team


## Safe helper to read another character's display name.
func _get_character_name(character: Object) -> String:
	if character == null:
		return "Unknown"
	if character.has_method("get_character_name"):
		return character.get_character_name()
	return str(character)
