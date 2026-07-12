## RoleSpecialist.gd
## THE SPECIALIST — INT-focused role.
##
## Passive Ability: "Arcane Recovery"
##   Listens to EventBus.action_completed (emitted after any action on the
##   Specialist's own turn). Recovers a set amount of MP.
##
##   MP Recovery Formula:
##     recovered_mp = BASE_MP_RECOVERY + floor(INT / 5)
##     e.g., INT 20 → 10 + 4 = 14 MP recovered per turn.
##
##   Cooldown: 1 turn (triggers once per turn).
class_name RoleSpecialist
extends Role

# ---------------------------------------------------------------------------
# CONSTANTS
# ---------------------------------------------------------------------------

## Minimum MP recovered per activation regardless of INT.
const BASE_MP_RECOVERY: int = 10

## INT divisor for the bonus recovery calculation.
const INT_DIVISOR: int = 5

# ---------------------------------------------------------------------------
# CONSTRUCTOR
# ---------------------------------------------------------------------------

func _init() -> void:
	cooldown_max = 1


# ---------------------------------------------------------------------------
# ROLE OVERRIDES
# ---------------------------------------------------------------------------

func _get_role_name() -> String:
	return "Specialist"


func _on_equip() -> void:
	EventBus.action_completed.connect(_on_action_completed)


func _on_unequip() -> void:
	if EventBus.action_completed.is_connected(_on_action_completed):
		EventBus.action_completed.disconnect(_on_action_completed)

# ---------------------------------------------------------------------------
# SIGNAL HANDLER
# ---------------------------------------------------------------------------

## Fired by CombatManager after any unit completes an action.
## @param character  CombatCharacter  The unit that just acted.
func _on_action_completed(character: Object) -> void:
	# Only react to our own action_completed event.
	if character != owner_character:
		return
	if not is_ready():
		return
	if owner_character == null or not _is_owner_alive():
		return

	# ── Calculate MP recovery ──────────────────────────────────────────────────
	var int_val: int = 0
	if owner_character.has_method("get_int"):
		int_val = owner_character.get_int()

	var recovered: int = BASE_MP_RECOVERY + int(float(int_val) / float(INT_DIVISOR))

	# Apply the MP restoration through the CombatCharacter method.
	if owner_character.has_method("restore_mp"):
		owner_character.restore_mp(recovered)

	trigger_cooldown()

	EventBus.mp_restored.emit(owner_character, recovered)
	EventBus.combat_log.emit(
		"✨ %s (Specialist) recovers %d MP via Arcane Recovery." % [
			_get_owner_name(),
			recovered
		]
	)

# ---------------------------------------------------------------------------
# PRIVATE HELPERS
# ---------------------------------------------------------------------------

func _is_owner_alive() -> bool:
	if owner_character.has_method("is_alive"):
		return owner_character.is_alive()
	return true
