## Role.gd
## Abstract base class for all Role/Job resources.
## Roles are equipped outside of combat (via CharacterData.active_role).
## On CombatCharacter._ready(), the role is initialized with its owner,
## connects to EventBus signals, and begins listening for trigger conditions.
##
## Subclasses override:
##   _on_equip()   — Connect signals and set up internal state.
##   _on_unequip() — Disconnect signals and clean up.
##   _get_role_name() — Return the display name.
class_name Role
extends Resource

# ---------------------------------------------------------------------------
# COOLDOWN CONSTANTS (set by each subclass)
# ---------------------------------------------------------------------------

## Maximum turns between activations. Subclasses assign this in _init().
var cooldown_max: int = 1

## Current cooldown counter. 0 = ready; > 0 = on cooldown.
var current_cooldown: int = 0

# ---------------------------------------------------------------------------
# OWNER REFERENCE
# ---------------------------------------------------------------------------

## The CombatCharacter that has this role equipped.
## Set by CombatCharacter when it calls equip().
var owner_character: Object = null

# ---------------------------------------------------------------------------
# PUBLIC API
# ---------------------------------------------------------------------------

## Called by CombatCharacter._ready() to bind this role to its owner.
## Do NOT override this — override _on_equip() instead.
func equip(character: Object) -> void:
	owner_character = character
	current_cooldown = 0
	_on_equip()
	EventBus.combat_log.emit(
		"%s equipped role: %s" % [_get_owner_name(), _get_role_name()]
	)


## Called when combat ends or the character is removed.
## Do NOT override this — override _on_unequip() instead.
func unequip() -> void:
	_on_unequip()
	owner_character = null


## Called by CombatManager after each turn (for every unit, not just the role owner).
## Decrements cooldown by 1 if on cooldown.
func decrement_cooldown() -> void:
	if current_cooldown > 0:
		current_cooldown -= 1


## Returns true if the role ability can currently fire.
func is_ready() -> bool:
	return current_cooldown == 0


## Puts the role on cooldown after it activates.
func trigger_cooldown() -> void:
	current_cooldown = cooldown_max

# ---------------------------------------------------------------------------
# VIRTUAL METHODS (override in subclasses)
# ---------------------------------------------------------------------------

## Connect this role's EventBus listeners here.
func _on_equip() -> void:
	pass


## Disconnect all EventBus listeners here to avoid memory leaks.
func _on_unequip() -> void:
	pass


## Return the human-readable name of this role.
func _get_role_name() -> String:
	return "Base Role"

# ---------------------------------------------------------------------------
# PRIVATE HELPERS
# ---------------------------------------------------------------------------

func _get_owner_name() -> String:
	if owner_character == null:
		return "Unknown"
	if owner_character.has_method("get_character_name"):
		return owner_character.get_character_name()
	return str(owner_character)
