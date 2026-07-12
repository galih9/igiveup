## CombatManager.gd
## Heart of the combat system. Manages:
##   1. AP-based Tick Loop (coroutine, not frame-bound).
##   2. Turn order with tie-breaking.
##   3. Turn dispatch respecting FSM states.
##   4. Full Skill execution pipeline (Physical / Magical / Special).
##   5. Player input waiting via EventBus signal.
##   6. Enemy AI skill selection.
##   7. Win / loss condition.
class_name CombatManager
extends Node

# ---------------------------------------------------------------------------
# CONSTANTS
# ---------------------------------------------------------------------------

const AP_THRESHOLD: float  = 100.0
const TICK_DELAY_MS: int   = 50
const MAX_TICKS: int       = 100000

## Evasion per AGI point (0.5% each).
const EVASION_PER_AGI: float      = 0.005
## Flat critical hit chance.
const CRIT_CHANCE: float          = 0.10
## Critical hit damage multiplier.
const CRIT_MULTIPLIER: float      = 1.75
## Physical mitigation coefficient.
## taken = raw / (1 + STR * factor)
const PHYS_MITIGATION_FACTOR: float = 0.02
## Damage multiplier when exploiting a weakness.
const WEAKNESS_MULTIPLIER: float  = 1.5
## Damage multiplier when hitting a resistance.
const RESISTANCE_MULTIPLIER: float = 0.5

## Seconds to pause after each turn so the player can read the log.
const POST_TURN_DELAY: float = 3.0

# ---------------------------------------------------------------------------
# STATE
# ---------------------------------------------------------------------------

var all_participants:   Array[CombatCharacter] = []
var player_characters:  Array[CombatCharacter] = []
var enemy_characters:   Array[CombatCharacter] = []

var tick_count: int          = 0
var is_combat_active: bool   = false
var current_actor: CombatCharacter = null
var awaiting_player_input: bool    = false

# Prevents re-entrant follow-up processing.
var _resolving_follow_up: bool = false

# ---------------------------------------------------------------------------
# SETUP API
# ---------------------------------------------------------------------------

func initialize(players: Array[CombatCharacter], enemies: Array[CombatCharacter]) -> void:
	player_characters = players
	enemy_characters  = enemies
	all_participants.clear()
	all_participants.append_array(players)
	all_participants.append_array(enemies)

	EventBus.attack_incoming.connect(_on_attack_incoming_resolve)

	EventBus.combat_log.emit("═══════════════════════════════════")
	EventBus.combat_log.emit("  COMBAT INITIALIZED")
	EventBus.combat_log.emit("  Players: %d  |  Enemies: %d" % [players.size(), enemies.size()])
	EventBus.combat_log.emit("═══════════════════════════════════")


func start_combat() -> void:
	if is_combat_active:
		return
	is_combat_active = true
	EventBus.combat_started.emit(all_participants)
	EventBus.combat_log.emit("⚔  Combat begins!")
	_run_tick_loop()


func stop_combat() -> void:
	is_combat_active = false

# ---------------------------------------------------------------------------
# TICK LOOP
# ---------------------------------------------------------------------------

func _run_tick_loop() -> void:
	while is_combat_active and tick_count < MAX_TICKS:
		tick_count += 1
		EventBus.tick_advanced.emit(tick_count)

		# Accumulate AP for every living unit.
		for combatant in all_participants:
			if combatant.is_alive():
				combatant.accumulate_ap()

		# Collect and sort everyone who hit the threshold this tick.
		var ready_units: Array[CombatCharacter] = _get_ready_units()

		if ready_units.size() > 0:
			var sorted_actors: Array[CombatCharacter] = _resolve_tie_breaking(ready_units)

			for actor in sorted_actors:
				if _check_combat_end():
					return

				EventBus.turn_order_updated.emit(_calculate_projected_turn_order())
				await _execute_turn(actor)

				# Decrement role cooldowns for every combatant after each turn.
				for combatant in all_participants:
					combatant.decrement_role_cooldown()

				# Pause so the player can read what happened.
				await get_tree().create_timer(POST_TURN_DELAY).timeout

		if _check_combat_end():
			return

		# Yield one frame to keep the scene tree responsive.
		await get_tree().create_timer(float(TICK_DELAY_MS) / 1000.0).timeout

	if tick_count >= MAX_TICKS:
		push_warning("CombatManager: MAX_TICKS reached.")
		is_combat_active = false

# ---------------------------------------------------------------------------
# TURN ORDER
# ---------------------------------------------------------------------------

func _get_ready_units() -> Array[CombatCharacter]:
	var ready: Array[CombatCharacter] = []
	for c in all_participants:
		if c.is_alive() and c.current_ap >= AP_THRESHOLD:
			ready.append(c)
	return ready


## Sorts ready units by: 1) highest AGI, 2) player team first, 3) coin flip.
func _resolve_tie_breaking(units: Array[CombatCharacter]) -> Array[CombatCharacter]:
	var sorted: Array[CombatCharacter] = units.duplicate()
	sorted.sort_custom(func(a: CombatCharacter, b: CombatCharacter) -> bool:
		var agi_a: int = a.get_effective_agi()
		var agi_b: int = b.get_effective_agi()
		if agi_a != agi_b:
			return agi_a > agi_b
		var pa: bool = (a.data.team == CharacterData.TeamAffinity.PLAYER)
		var pb: bool = (b.data.team == CharacterData.TeamAffinity.PLAYER)
		if pa != pb:
			return pa
		return (randi() % 2) == 0
	)
	return sorted


## Projects the next PROJ_COUNT actors for the UI turn-order bar.
func _calculate_projected_turn_order() -> Array[CombatCharacter]:
	var sim_ap: Dictionary = {}
	for c in all_participants:
		if c.is_alive():
			sim_ap[c] = c.current_ap

	const PROJ_COUNT: int = 8
	const SIM_LIMIT:  int = 10000
	var projected: Array[CombatCharacter] = []
	var sim_ticks: int = 0

	while projected.size() < PROJ_COUNT and sim_ticks < SIM_LIMIT:
		sim_ticks += 1
		for c in all_participants:
			if c.is_alive() and c not in projected:
				sim_ap[c] = sim_ap.get(c, 0.0) + float(c.get_effective_agi())

		var sim_ready: Array[CombatCharacter] = []
		for c in all_participants:
			if c.is_alive() and sim_ap.get(c, 0.0) >= AP_THRESHOLD:
				sim_ready.append(c)

		if sim_ready.size() > 0:
			for actor in _resolve_tie_breaking(sim_ready):
				if actor not in projected:
					projected.append(actor)
				sim_ap[actor] = 0.0

	return projected

# ---------------------------------------------------------------------------
# TURN EXECUTION
# ---------------------------------------------------------------------------

func _execute_turn(actor: CombatCharacter) -> void:
	if not actor.is_alive():
		actor.reset_ap()
		return

	current_actor = actor
	EventBus.character_turn_ready.emit(actor)
	EventBus.combat_log.emit(
		"─── %s's Turn  [HP:%d/%d | MP:%d/%d | AP:%.0f | %s]" % [
			actor.get_character_name(),
			actor.current_hp, actor.data.max_hp,
			actor.current_mp, actor.data.max_mp,
			actor.current_ap,
			actor.state_machine.get_state_label()
		]
	)

	# ── STUNNED: skip ────────────────────────────────────────────────────────
	if actor.state_machine.should_skip_turn():
		EventBus.combat_log.emit("💤 %s is Stunned — turn skipped!" % actor.get_character_name())
		EventBus.turn_skipped.emit(actor)
		actor.process_end_of_turn_effects()
		actor.reset_ap()
		current_actor = null
		return

	# ── RAGED: auto-attack random participant (ally or foe) ──────────────────
	if actor.state_machine.should_auto_attack():
		EventBus.combat_log.emit("😡 %s is Enraged — attacking randomly!" % actor.get_character_name())
		var rage_skill: Skill = _get_basic_attack_skill(actor)
		var rage_target: CombatCharacter = _get_random_living_target(actor, true)
		if rage_skill and rage_target:
			await _perform_skill(actor, rage_skill, rage_target)
		actor.process_end_of_turn_effects()
		actor.reset_ap()
		EventBus.action_completed.emit(actor)
		current_actor = null
		return

	# ── NORMAL / FEAR: player or enemy ──────────────────────────────────────
	var is_player: bool = (actor.data.team == CharacterData.TeamAffinity.PLAYER)

	if is_player:
		await _await_player_input(actor)
	else:
		await _run_enemy_ai(actor)

	actor.process_end_of_turn_effects()
	actor.reset_ap()
	EventBus.action_completed.emit(actor)
	current_actor = null

# ---------------------------------------------------------------------------
# PLAYER INPUT
# ---------------------------------------------------------------------------

## Pauses the tick coroutine until the UI emits player_action_chosen.
func _await_player_input(actor: CombatCharacter) -> void:
	awaiting_player_input = true

	var available: Array[String] = actor.state_machine.get_available_action_categories()
	EventBus.player_turn_started.emit(actor, available)

	if actor.state_machine.is_in_fear():
		EventBus.combat_log.emit("😨 %s is Fearful — support / items only!" % actor.get_character_name())

	# Await — resumes when UI emits player_action_chosen(skill, target).
	# Two-param signal returns an Array[skill, target] when awaited.
	var result = await EventBus.player_action_chosen
	awaiting_player_input = false

	var chosen_skill: Skill          = result[0] as Skill
	var chosen_target: CombatCharacter = result[1] as CombatCharacter

	if chosen_skill == null:
		EventBus.combat_log.emit("%s passes their turn." % actor.get_character_name())
	else:
		await _perform_skill(actor, chosen_skill, chosen_target)

# ---------------------------------------------------------------------------
# ENEMY AI
# ---------------------------------------------------------------------------

## Simple enemy AI: picks the most impactful affordable skill, targets
## the lowest-HP player.
func _run_enemy_ai(actor: CombatCharacter) -> void:
	var skill: Skill = _select_enemy_skill(actor)
	if skill == null:
		EventBus.combat_log.emit("%s has no usable skills!" % actor.get_character_name())
		return

	var single_target: CombatCharacter = _get_lowest_hp_player()
	await _perform_skill(actor, skill, single_target)


## Picks a random affordable skill for the enemy, weighted toward specials.
## Falls back to skills[0] (basic attack) if nothing else is usable.
func _select_enemy_skill(actor: CombatCharacter) -> Skill:
	if actor.data.skills.is_empty():
		return null

	# Collect skills the enemy can afford.
	var usable: Array[Skill] = []
	for sk in actor.data.skills:
		if actor.current_mp >= sk.mp_cost:
			usable.append(sk)

	if usable.is_empty():
		return actor.data.skills[0]  # Always use basic (0 MP) as fallback.

	# 40% chance to use a non-basic skill if available.
	var specials: Array[Skill] = usable.filter(func(s: Skill) -> bool: return s.mp_cost > 0)
	if not specials.is_empty() and randf() < 0.4:
		return specials[randi() % specials.size()]

	return usable[0]  # Default: basic attack.

# ---------------------------------------------------------------------------
# SKILL EXECUTION PIPELINE
# ---------------------------------------------------------------------------

## Entry point for all skill executions (player and enemy).
## Resolves targets, deducts MP, then applies damage to each target.
func _perform_skill(actor: CombatCharacter, skill: Skill, single_target: CombatCharacter) -> void:
	if not actor.is_alive():
		return

	# MP check.
	if skill.mp_cost > 0 and not actor.spend_mp(skill.mp_cost):
		EventBus.combat_log.emit(
			"⚠ %s doesn't have enough MP for [%s]!" % [actor.get_character_name(), skill.skill_name]
		)
		return

	# Resolve target list based on the skill's TargetType.
	var targets: Array[CombatCharacter] = _resolve_skill_targets(actor, skill, single_target)

	if targets.is_empty():
		EventBus.combat_log.emit("%s has no valid targets!" % actor.get_character_name())
		return

	# Combat log header for the skill use.
	var target_desc: String
	match skill.target_type:
		Skill.TargetType.ALL_ENEMIES:   target_desc = "all enemies"
		Skill.TargetType.RANDOM_ENEMY:  target_desc = "a random enemy"
		_:                              target_desc = targets[0].get_character_name() if targets.size() == 1 else "targets"

	EventBus.combat_log.emit(
		"%s %s uses [%s] on %s!" % [
			skill.get_type_icon(),
			actor.get_character_name(),
			skill.skill_name,
			target_desc
		]
	)

	# Apply the skill to each resolved target.
	for target in targets:
		if target.is_alive():
			await _apply_skill_to_target(actor, skill, target)


## Builds the list of targets based on TargetType.
func _resolve_skill_targets(
		actor: CombatCharacter,
		skill: Skill,
		single_target: CombatCharacter) -> Array[CombatCharacter]:

	var result: Array[CombatCharacter] = []

	match skill.target_type:

		Skill.TargetType.SINGLE_ENEMY:
			if single_target and single_target.is_alive():
				result.append(single_target)

		Skill.TargetType.ALL_ENEMIES:
			for c in all_participants:
				if c.is_alive() and c.data.team != actor.data.team:
					result.append(c)

		Skill.TargetType.RANDOM_ENEMY:
			var pool: Array[CombatCharacter] = []
			for c in all_participants:
				if c.is_alive() and c.data.team != actor.data.team:
					pool.append(c)
			if not pool.is_empty():
				result.append(pool[randi() % pool.size()])

	return result


## Full damage pipeline for a single (actor → target) skill application.
## Emits attack_incoming so Roles can intercept before damage lands.
func _apply_skill_to_target(
		actor: CombatCharacter,
		skill: Skill,
		target: CombatCharacter) -> void:

	# ── 1. Stat-scaled base damage ────────────────────────────────────────────
	var base_damage: float
	match skill.skill_type:
		Skill.SkillType.PHYSICAL:
			# STR drives physical power.
			base_damage = float(skill.base_power) + float(actor.get_effective_str()) * 0.5
		Skill.SkillType.MAGICAL:
			# INT amplifies magic output.
			base_damage = float(skill.base_power) * (1.0 + float(actor.get_effective_int()) * 0.03)
		Skill.SkillType.SPECIAL:
			# Flat value (heals, buffs, etc.) — may scale with INT in full game.
			base_damage = float(skill.base_power) * (1.0 + float(actor.get_effective_int()) * 0.025)

	# ── 2. Critical hit roll ──────────────────────────────────────────────────
	var is_critical: bool = randf() < CRIT_CHANCE

	# ── 3. Build attack_data Dictionary (passed by ref via signal) ────────────
	var damage_type: int = skill.damage_type
	var attack_data: Dictionary = {
		"damage_type":       damage_type,
		"base_damage":       int(base_damage),
		"is_critical":       is_critical,
		"exploits_weakness": target.data.has_weakness(damage_type as CharacterData.DamageType),
		"skill_type":        skill.skill_type,
		"redirected_to":     null,
	}

	# ── 4. Emit attack_incoming — Protector may mutate redirected_to ──────────
	EventBus.attack_incoming.emit(actor, target, attack_data)

	# ── 5. Resolve actual target after possible interception ──────────────────
	var actual_target: CombatCharacter = target
	if attack_data.get("redirected_to") != null:
		actual_target = attack_data["redirected_to"] as CombatCharacter

	# ── 6. Evasion check ─────────────────────────────────────────────────────
	var evasion: float = float(actual_target.get_effective_agi()) * EVASION_PER_AGI
	if randf() < evasion:
		EventBus.combat_log.emit("💨 %s evades [%s]!" % [actual_target.get_character_name(), skill.skill_name])
		return

	# ── 7. Immunity check ─────────────────────────────────────────────────────
	if actual_target.data.has_immunity(damage_type as CharacterData.DamageType):
		EventBus.combat_log.emit(
			"🛡 %s is immune to this attack!" % actual_target.get_character_name()
		)
		return

	# ── 8. Weakness / resistance multipliers ─────────────────────────────────
	var final_damage: float = float(attack_data["base_damage"])
	var affix: String = ""

	if actual_target.data.has_weakness(damage_type as CharacterData.DamageType):
		final_damage *= WEAKNESS_MULTIPLIER
		EventBus.weakness_exploited.emit(actor, actual_target)
		affix = " 🔥[WEAK]"
	elif actual_target.data.has_resistance(damage_type as CharacterData.DamageType):
		final_damage *= RESISTANCE_MULTIPLIER
		affix = " 💧[RESIST]"

	# ── 9. Critical multiplier ────────────────────────────────────────────────
	var crit_tag: String = ""
	if is_critical:
		final_damage *= CRIT_MULTIPLIER
		crit_tag = " 💥(CRIT)"

	# ── 10. Physical mitigation (PHYSICAL skills only) ────────────────────────
	if skill.skill_type == Skill.SkillType.PHYSICAL:
		var mit: float = 1.0 + float(actual_target.get_effective_str()) * PHYS_MITIGATION_FACTOR
		final_damage /= mit

	# ── 11. Apply ─────────────────────────────────────────────────────────────
	var dmg: int = maxi(int(final_damage), 1)
	actual_target.take_damage(dmg)

	EventBus.attack_executed.emit(actor, actual_target, dmg, is_critical)

	var intercept_tag: String = ""
	if actual_target != target:
		intercept_tag = " [🛡 INTERCEPTED by %s]" % actual_target.get_character_name()

	EventBus.combat_log.emit(
		"  → %s takes %d %s dmg%s%s%s" % [
			actual_target.get_character_name(),
			dmg,
			Skill.SkillType.keys()[skill.skill_type],
			crit_tag,
			affix,
			intercept_tag
		]
	)

# ---------------------------------------------------------------------------
# FIGHTER FOLLOW-UP HANDLER
# ---------------------------------------------------------------------------

## Handles the Fighter role's out-of-turn attack (flagged with "is_follow_up").
## Listens to attack_incoming and applies damage if the flag is present.
func _on_attack_incoming_resolve(attacker: Object, target: Object, attack_data: Dictionary) -> void:
	if not attack_data.get("is_follow_up", false):
		return
	if _resolving_follow_up:
		return

	_resolving_follow_up = true

	var actual_target: CombatCharacter = attack_data.get("redirected_to", null) as CombatCharacter
	if actual_target == null:
		actual_target = target as CombatCharacter

	var damage_type_int: int = attack_data.get("damage_type", 0)
	var damage_type: CharacterData.DamageType = damage_type_int as CharacterData.DamageType

	# Evasion.
	if randf() < float(actual_target.get_effective_agi()) * EVASION_PER_AGI:
		EventBus.combat_log.emit("💨 %s evades the follow-up!" % actual_target.get_character_name())
		_resolving_follow_up = false
		return

	var final_damage: float = float(attack_data.get("base_damage", 0))

	if actual_target.data.has_weakness(damage_type):
		final_damage *= WEAKNESS_MULTIPLIER
		EventBus.weakness_exploited.emit(attacker, actual_target)

	# Physical mitigation.
	if CharacterData.get_damage_category(damage_type) == CharacterData.DamageCategory.PHYSICAL:
		final_damage /= 1.0 + float(actual_target.get_effective_str()) * PHYS_MITIGATION_FACTOR

	var dmg: int = maxi(int(final_damage), 1)
	actual_target.take_damage(dmg)
	EventBus.attack_executed.emit(attacker, actual_target, dmg, false)
	EventBus.combat_log.emit(
		"  ⚡ Follow-up hits %s for %d dmg!" % [actual_target.get_character_name(), dmg]
	)

	_resolving_follow_up = false

# ---------------------------------------------------------------------------
# TARGET HELPERS
# ---------------------------------------------------------------------------

func _get_random_living_target(actor: CombatCharacter, include_allies: bool = false) -> CombatCharacter:
	var pool: Array[CombatCharacter] = []
	for c in all_participants:
		if c.is_alive() and c != actor:
			if include_allies or c.data.team != actor.data.team:
				pool.append(c)
	return pool[randi() % pool.size()] if not pool.is_empty() else null


func _get_lowest_hp_player() -> CombatCharacter:
	var alive: Array[CombatCharacter] = player_characters.filter(func(c: CombatCharacter) -> bool: return c.is_alive())
	if alive.is_empty():
		return null
	alive.sort_custom(func(a: CombatCharacter, b: CombatCharacter) -> bool: return a.current_hp < b.current_hp)
	return alive[0]


## Returns the basic attack skill (skills[0]) for a unit, or null if none defined.
func _get_basic_attack_skill(actor: CombatCharacter) -> Skill:
	if actor.data.skills.is_empty():
		return null
	return actor.data.skills[0]

# ---------------------------------------------------------------------------
# WIN / LOSS
# ---------------------------------------------------------------------------

func _check_combat_end() -> bool:
	var players_alive: bool = player_characters.any(func(c: CombatCharacter) -> bool: return c.is_alive())
	var enemies_alive: bool = enemy_characters.any(func(c: CombatCharacter) -> bool: return c.is_alive())

	if not players_alive:
		_end_combat("enemy")
		return true
	if not enemies_alive:
		_end_combat("player")
		return true
	return false


func _end_combat(winning_team: String) -> void:
	is_combat_active = false
	EventBus.combat_ended.emit(winning_team)

	var label: String = "VICTORY!" if winning_team == "player" else "DEFEAT!"
	EventBus.combat_log.emit("═══════════════════════════════════")
	EventBus.combat_log.emit("  %s — %s team wins!" % [label, winning_team.to_upper()])
	EventBus.combat_log.emit("═══════════════════════════════════")

# ---------------------------------------------------------------------------
# PUBLIC API
# ---------------------------------------------------------------------------

## Legacy entry point kept for external callers.
## Prefer emitting EventBus.player_action_chosen directly from the UI.
func submit_player_action(skill: Skill, target: CombatCharacter) -> void:
	if not awaiting_player_input:
		return
	EventBus.player_action_chosen.emit(skill, target)
