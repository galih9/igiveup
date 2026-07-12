## CharacterStateMachine.gd
## Finite State Machine (FSM) governing a CombatCharacter's behavioral state.
## Lives as a composition object on CombatCharacter (not a Node — pure GDScript class).
##
## States:
##   NORMAL  — Full player/AI control.
##   STUNNED — Turn is automatically skipped; AP resets.
##   RAGED   — Loses control; auto-attacks a random participant (ally or enemy).
##   FEAR    — Can only use support skills or consumable items.
class_name CharacterStateMachine
extends RefCounted

# ---------------------------------------------------------------------------
# STATE ENUM
# ---------------------------------------------------------------------------

enum State {
	NORMAL,
	STUNNED,
	RAGED,
	FEAR,
}

# ---------------------------------------------------------------------------
# PROPERTIES
# ---------------------------------------------------------------------------

## Current behavioral state.
var current_state: State = State.NORMAL

## Previous state (useful for logging and state-re-entry detection).
var previous_state: State = State.NORMAL

## Reference to the owning CombatCharacter (set after construction).
## Typed as Object to avoid circular dependency during class_name resolution.
var owner_character: Object = null

# ---------------------------------------------------------------------------
# CONSTRUCTOR
# ---------------------------------------------------------------------------

## @param character  The CombatCharacter this FSM belongs to.
func _init(character: Object) -> void:
	owner_character = character
	current_state = State.NORMAL
	previous_state = State.NORMAL

# ---------------------------------------------------------------------------
# TRANSITION
# ---------------------------------------------------------------------------

## Transitions to a new state and emits the EventBus signal.
## Ignores the transition if the target state is already active.
## @param new_state  State  The target state to enter.
func transition_to(new_state: State) -> void:
	if new_state == current_state:
		return

	previous_state = current_state
	current_state = new_state

	# Notify the event bus so Roles and UI can react.
	EventBus.state_changed.emit(owner_character, int(previous_state), int(new_state))

	var state_name: String = State.keys()[new_state]
	EventBus.combat_log.emit(
		"%s → entered %s state" % [_get_owner_name(), state_name]
	)


## Reverts to NORMAL state (e.g., after a Stun expires).
func clear_state() -> void:
	if current_state != State.NORMAL:
		transition_to(State.NORMAL)

# ---------------------------------------------------------------------------
# STATE QUERIES
# ---------------------------------------------------------------------------

## Returns true if the unit is currently able to take a normal controlled turn.
func can_act_normally() -> bool:
	return current_state == State.NORMAL


## Returns true if the turn should be auto-skipped (Stun).
func should_skip_turn() -> bool:
	return current_state == State.STUNNED


## Returns true if the unit will auto-attack a random target (Rage).
func should_auto_attack() -> bool:
	return current_state == State.RAGED


## Returns true if the unit is restricted to support/item actions (Fear).
func is_in_fear() -> bool:
	return current_state == State.FEAR


## Returns a set of action categories this unit is ALLOWED to use given
## its current state. The CombatManager/AI consults this before accepting input.
## Returns an empty array if the turn is outright skipped.
##
## Action category strings (matched by skill/item tags):
##   "attack"   — Direct damage moves.
##   "magic"    — Magical damage/debuff skills.
##   "support"  — Healing, buffing, or protective skills.
##   "item"     — Consumable item usage.
func get_available_action_categories() -> Array[String]:
	match current_state:
		State.NORMAL:
			return ["attack", "magic", "support", "item"]
		State.FEAR:
			# Fear: only support and items allowed.
			return ["support", "item"]
		State.STUNNED, State.RAGED:
			# Stunned/Raged: no player choice. Handled by CombatManager directly.
			return []
	return []


## Returns the current state as a human-readable string.
func get_state_label() -> String:
	return State.keys()[current_state]

# ---------------------------------------------------------------------------
# PRIVATE HELPERS
# ---------------------------------------------------------------------------

func _get_owner_name() -> String:
	if owner_character == null:
		return "Unknown"
	# CombatCharacter exposes .data.character_name
	if owner_character.has_method("get_character_name"):
		return owner_character.get_character_name()
	return str(owner_character)
