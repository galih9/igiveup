## RoleFighter.gd
## THE FIGHTER — AGI-focused role.
##
## Passive Ability: "Follow-Up Strike"
##   Listens to EventBus.weakness_exploited. When ANY ally exploits an
##   enemy's weakness, the Fighter has a chance to execute an instant
##   basic attack on that same target.
##
##   This is an OUT-OF-TURN action — it does NOT consume or reduce the
##   Fighter's current AP gauge.
##
##   Activation Chance:
##     Base: 50% + (AGI / 100) bonus, capped at 80%.
##     e.g., AGI 30 → 50 + 30% = 80% (capped).
##          AGI 15 → 50 + 15% = 65%.
##
##   Out-of-Turn Basic Attack Damage:
##     = owner AGI * 1.5  (represents the Fighter's swift strike).
##     No elemental type — pure physical (SLASH by default).
##
##   Cooldown: 1 turn (decrements normally with other roles).
class_name RoleFighter
extends Role

# ---------------------------------------------------------------------------
# CONSTANTS
# ---------------------------------------------------------------------------

## Base activation chance (0–100).
const BASE_ACTIVATION_CHANCE: int = 50

## Maximum activation chance cap.
const MAX_ACTIVATION_CHANCE: int = 80

## Damage scaling factor against the Fighter's AGI stat.
const AGI_DAMAGE_FACTOR: float = 1.5

# ---------------------------------------------------------------------------
# CONSTRUCTOR
# ---------------------------------------------------------------------------

func _init() -> void:
	cooldown_max = 1


# ---------------------------------------------------------------------------
# ROLE OVERRIDES
# ---------------------------------------------------------------------------

func _get_role_name() -> String:
	return "Fighter"


func _on_equip() -> void:
	EventBus.weakness_exploited.connect(_on_weakness_exploited)


func _on_unequip() -> void:
	if EventBus.weakness_exploited.is_connected(_on_weakness_exploited):
		EventBus.weakness_exploited.disconnect(_on_weakness_exploited)

# ---------------------------------------------------------------------------
# SIGNAL HANDLER
# ---------------------------------------------------------------------------

## Triggered when any unit exploits a weakness in combat.
## @param attacker  CombatCharacter  The unit that landed the weakness hit.
## @param target    CombatCharacter  The unit whose weakness was exploited.
func _on_weakness_exploited(attacker: Object, target: Object) -> void:
	# ── Guards ───────────────────────────────────────────────────────────────
	if not is_ready():
		return
	if owner_character == null or not _is_owner_alive():
		return
	# Don't follow up on our own attack (we're the attacker) — no double dip.
	if attacker == owner_character:
		return
	# Only follow up when an ALLY exploited a weakness of an ENEMY.
	if not _is_ally(attacker):
		return
	# Don't attack allies — target must be an enemy relative to the Fighter.
	if _is_ally(target):
		return

	# ── Calculate activation chance ───────────────────────────────────────────
	var agi_val: int = 0
	if owner_character.has_method("get_agi"):
		agi_val = owner_character.get_agi()

	var chance: int = mini(BASE_ACTIVATION_CHANCE + agi_val, MAX_ACTIVATION_CHANCE)
	var roll: int = randi() % 100

	if roll >= chance:
		return  # Didn't activate.

	# ── Build the out-of-turn attack_data ─────────────────────────────────────
	var follow_up_damage: int = int(float(agi_val) * AGI_DAMAGE_FACTOR)

	var attack_data: Dictionary = {
		"damage_type":       CharacterData.DamageType.SLASH,
		"base_damage":       follow_up_damage,
		"is_critical":       false,
		"exploits_weakness": false,
		"is_follow_up":      true,   # Flag so CombatManager knows this is out-of-turn.
	}

	# Put on cooldown BEFORE emitting so other signals can't re-trigger us.
	trigger_cooldown()

	EventBus.combat_log.emit(
		"⚡ %s (Fighter) unleashes a Follow-Up Strike on %s! [%d dmg]" % [
			_get_owner_name(),
			_get_character_name(target),
			follow_up_damage
		]
	)

	# Emit the incoming signal (allows Protector to react to this too).
	EventBus.attack_incoming.emit(owner_character, target, attack_data)

	# After all intercept reactions, execute.
	# CombatManager listens to attack_incoming and resolves damage separately.
	# However for the follow-up, we also emit attack_executed directly with the
	# (potentially modified) data from attack_data after intercept processing.
	# The CombatManager's _on_attack_incoming handler manages the actual HP deduction.

# ---------------------------------------------------------------------------
# PRIVATE HELPERS
# ---------------------------------------------------------------------------

func _is_owner_alive() -> bool:
	if owner_character.has_method("is_alive"):
		return owner_character.is_alive()
	return true


func _is_ally(other: Object) -> bool:
	if owner_character == null or other == null:
		return false
	return owner_character.data.team == other.data.team


func _get_character_name(character: Object) -> String:
	if character == null:
		return "Unknown"
	if character.has_method("get_character_name"):
		return character.get_character_name()
	return str(character)
