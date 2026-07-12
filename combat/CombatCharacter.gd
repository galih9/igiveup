## CombatCharacter.gd
## The in-combat runtime wrapper around a CharacterData resource.
## One node per combatant. Holds all MUTABLE state:
##   - Current HP / MP / AP
##   - Active status effects
##   - FSM (CharacterStateMachine)
##   - Equipped Role instance
##
## CharacterData (the Resource) is never mutated — it stays as a template.
class_name CombatCharacter
extends Node

# ---------------------------------------------------------------------------
# DATA REFERENCE
# ---------------------------------------------------------------------------

## The base stat template for this combatant. Set before adding to the scene.
var data: CharacterData = null

# ---------------------------------------------------------------------------
# MUTABLE COMBAT STATE
# ---------------------------------------------------------------------------

## Current hit points. Clamped to [0, data.max_hp].
var current_hp: int = 0

## Current magic points. Clamped to [0, data.max_mp].
var current_mp: int = 0

## Action Point gauge. Range: [0, ∞). A unit acts when AP >= AP_THRESHOLD.
## After acting, AP resets to 0.
var current_ap: float = 0.0

## Tracks whether this unit has been defeated (HP == 0).
var is_defeated: bool = false

## The list of active StatusEffect instances on this character.
var active_effects: Array[StatusEffect] = []

# ---------------------------------------------------------------------------
# SYSTEMS
# ---------------------------------------------------------------------------

## The Finite State Machine governing behavioral state (Normal/Stun/Rage/Fear).
var state_machine: CharacterStateMachine = null

## The Role resource instance (may be null if no role is equipped).
var role: Role = null

# ---------------------------------------------------------------------------
# GODOT LIFECYCLE
# ---------------------------------------------------------------------------

func _ready() -> void:
	if data == null:
		push_error("CombatCharacter '%s' has no CharacterData assigned!" % name)
		return

	# ── Initialize mutable stats from base data ──────────────────────────────
	current_hp = data.max_hp
	current_mp = data.max_mp
	current_ap = float(data.get_starting_ap())

	# ── Construct FSM ────────────────────────────────────────────────────────
	state_machine = CharacterStateMachine.new(self)

	# ── Equip Role ───────────────────────────────────────────────────────────
	if data.active_role != null:
		role = data.active_role.duplicate() as Role  # Duplicate so each character gets own instance.
		if role:
			role.equip(self)

	EventBus.combat_log.emit(
		"[INIT] %s ready | HP:%d MP:%d AP:%.0f | Role:%s | State:%s" % [
			data.character_name,
			current_hp,
			current_mp,
			current_ap,
			role._get_role_name() if role else "None",
			state_machine.get_state_label()
		]
	)


func _exit_tree() -> void:
	# Clean up role signal connections.
	if role:
		role.unequip()

# ---------------------------------------------------------------------------
# STAT ACCESSORS (used by Roles and CombatManager)
# ---------------------------------------------------------------------------

func get_character_name() -> String:
	return data.character_name if data else "Unknown"


func get_str() -> int:
	return data.str_stat if data else 0


func get_agi() -> int:
	return data.agi_stat if data else 0


func get_int() -> int:
	return data.int_stat if data else 0


func is_alive() -> bool:
	return not is_defeated and current_hp > 0

# ---------------------------------------------------------------------------
# AP MANAGEMENT
# ---------------------------------------------------------------------------

## Advances the AP gauge by one tick.
## Called by CombatManager every tick for every living unit.
func accumulate_ap() -> void:
	if is_defeated:
		return
	current_ap += float(data.agi_stat)


## Resets AP to 0 after this unit takes its turn.
func reset_ap() -> void:
	current_ap = 0.0

# ---------------------------------------------------------------------------
# HP / MP MODIFICATION
# ---------------------------------------------------------------------------

## Applies damage to this character after all mitigation.
## Clamps HP to [0, max_hp] and handles defeat detection.
## @param amount  int  Raw damage to apply (should already be mitigated by caller).
func take_damage(amount: int) -> void:
	if is_defeated:
		return

	var actual_damage: int = maxi(amount, 0)
	current_hp = maxi(current_hp - actual_damage, 0)

	EventBus.character_hp_changed.emit(self, current_hp)

	if current_hp <= 0:
		_on_defeated()


## Restores HP. Clamped to max_hp.
## @param amount  int  HP to restore.
func heal(amount: int) -> void:
	if is_defeated:
		return
	current_hp = mini(current_hp + amount, data.max_hp)
	EventBus.character_hp_changed.emit(self, current_hp)


## Restores MP. Clamped to max_mp.
## @param amount  int  MP to restore.
func restore_mp(amount: int) -> void:
	current_mp = mini(current_mp + amount, data.max_mp)


## Consumes MP. Returns false if not enough MP.
## @param amount  int  MP cost of the skill.
func spend_mp(amount: int) -> bool:
	if current_mp < amount:
		return false
	current_mp -= amount
	return true

# ---------------------------------------------------------------------------
# STATUS EFFECT MANAGEMENT
# ---------------------------------------------------------------------------

## Adds a StatusEffect to this character and applies its state if relevant.
## @param effect  StatusEffect  The effect to apply.
func apply_status_effect(effect: StatusEffect) -> void:
	active_effects.append(effect)
	EventBus.status_effect_applied.emit(self, effect)
	EventBus.combat_log.emit(
		"%s afflicted with: %s" % [get_character_name(), effect.effect_name]
	)

	# Trigger FSM transition for state-altering effects.
	_apply_fsm_from_effect(effect)


## Removes a specific StatusEffect instance from this character.
## @param effect  StatusEffect  Must be the exact instance to remove.
func remove_status_effect(effect: StatusEffect) -> void:
	if effect in active_effects:
		active_effects.erase(effect)
		EventBus.status_effect_removed.emit(self, effect)
		EventBus.combat_log.emit(
			"%s: %s expired." % [get_character_name(), effect.effect_name]
		)
		# If no more state-altering effects, return to Normal.
		_recheck_fsm_state()


## Called by CombatManager at the END of this unit's turn.
## Ticks all active effects, removes expired ones, and triggers DoT/HoT.
func process_end_of_turn_effects() -> void:
	var expired: Array[StatusEffect] = []

	for effect in active_effects:
		# ── Per-tick / per-turn resolution ────────────────────────────────────
		match effect.effect_type:
			StatusEffect.EffectType.DAMAGE_OVER_TIME:
				var dot_dmg: int = int(effect.potency)
				take_damage(dot_dmg)
				EventBus.combat_log.emit(
					"%s takes %d DoT damage from %s." % [get_character_name(), dot_dmg, effect.effect_name]
				)
			StatusEffect.EffectType.HEAL_OVER_TIME:
				var hot_amount: int = int(effect.potency)
				heal(hot_amount)
				EventBus.combat_log.emit(
					"%s recovers %d HP from %s." % [get_character_name(), hot_amount, effect.effect_name]
				)
			_:
				pass  # Other effect types (stat mods, states) don't tick HP.

		# Decrement duration; mark for removal if expired.
		if effect.tick_duration():
			expired.append(effect)

	# Remove expired effects after iteration.
	for effect in expired:
		remove_status_effect(effect)


## Removes all status effects (e.g. on death or full cleanse).
func clear_all_effects() -> void:
	for effect in active_effects.duplicate():
		remove_status_effect(effect)

# ---------------------------------------------------------------------------
# ROLE COOLDOWN MANAGEMENT
# ---------------------------------------------------------------------------

## Called by CombatManager after EACH unit takes a turn (not just this one).
## Decrements this character's role cooldown by 1.
func decrement_role_cooldown() -> void:
	if role:
		role.decrement_cooldown()

# ---------------------------------------------------------------------------
# PRIVATE HELPERS
# ---------------------------------------------------------------------------

## Applies a FSM state transition based on a status effect type.
func _apply_fsm_from_effect(effect: StatusEffect) -> void:
	match effect.effect_type:
		StatusEffect.EffectType.STUN:
			state_machine.transition_to(CharacterStateMachine.State.STUNNED)
		StatusEffect.EffectType.RAGE:
			state_machine.transition_to(CharacterStateMachine.State.RAGED)
		StatusEffect.EffectType.FEAR:
			state_machine.transition_to(CharacterStateMachine.State.FEAR)
		_:
			pass  # Non-state effects don't change FSM.


## After removing an effect, check if there are still any state-forcing effects.
## If not, return to Normal.
func _recheck_fsm_state() -> void:
	var has_stun: bool = false
	var has_rage: bool = false
	var has_fear: bool = false

	for effect in active_effects:
		match effect.effect_type:
			StatusEffect.EffectType.STUN:
				has_stun = true
			StatusEffect.EffectType.RAGE:
				has_rage = true
			StatusEffect.EffectType.FEAR:
				has_fear = true

	# Priority: Stun > Rage > Fear > Normal
	if has_stun:
		state_machine.transition_to(CharacterStateMachine.State.STUNNED)
	elif has_rage:
		state_machine.transition_to(CharacterStateMachine.State.RAGED)
	elif has_fear:
		state_machine.transition_to(CharacterStateMachine.State.FEAR)
	else:
		state_machine.clear_state()


## Handles defeat: sets is_defeated, emits signal, clears effects.
func _on_defeated() -> void:
	is_defeated = true
	clear_all_effects()
	EventBus.character_defeated.emit(self)
	EventBus.combat_log.emit(
		"💀 %s has been defeated!" % get_character_name()
	)

# ---------------------------------------------------------------------------
# STAT MODIFIER HELPERS (used by damage formula for STAT_DOWN/UP effects)
# ---------------------------------------------------------------------------

## Returns the effective STR stat after applying any active modifiers.
func get_effective_str() -> int:
	return _apply_stat_modifiers(data.str_stat, StatusEffect.AffectedStat.STR)


## Returns the effective AGI stat after applying any active modifiers.
func get_effective_agi() -> int:
	return _apply_stat_modifiers(data.agi_stat, StatusEffect.AffectedStat.AGI)


## Returns the effective INT stat after applying any active modifiers.
func get_effective_int() -> int:
	return _apply_stat_modifiers(data.int_stat, StatusEffect.AffectedStat.INT)


## Calculates a stat value with all STAT_UP and STAT_DOWN effects applied.
## Modifiers are additive percentages (e.g., -20% + 30% = net 10% buff).
func _apply_stat_modifiers(base_value: int, stat: StatusEffect.AffectedStat) -> int:
	var total_modifier: float = 0.0
	for effect in active_effects:
		if effect.affected_stat != stat:
			continue
		match effect.effect_type:
			StatusEffect.EffectType.STAT_UP:
				total_modifier += effect.potency / 100.0
			StatusEffect.EffectType.STAT_DOWN:
				total_modifier -= effect.potency / 100.0

	var modified: float = float(base_value) * (1.0 + total_modifier)
	return maxi(int(modified), 1)  # Stats never fall below 1.
