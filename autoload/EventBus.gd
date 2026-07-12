## EventBus.gd
## Autoloaded singleton — acts as the central Observer hub for all combat events.
## No game logic lives here; this is purely a signal switchboard.
## All listeners (Roles, UI, status effects) connect to signals on this node.
extends Node

# ---------------------------------------------------------------------------
# COMBAT LIFECYCLE SIGNALS
# ---------------------------------------------------------------------------

## Emitted by CombatManager when a new combat encounter begins.
## @param participants  Array[CombatCharacter]  All units in the battle.
signal combat_started(participants: Array)

## Emitted when the combat encounter has fully ended.
## @param victorious_team  String  "player" or "enemy"
signal combat_ended(victorious_team: String)

## Emitted every time the tick loop advances one step.
## @param tick_number  int  Running total of ticks since combat start.
signal tick_advanced(tick_number: int)

# ---------------------------------------------------------------------------
# TURN SIGNALS
# ---------------------------------------------------------------------------

## Emitted by CombatManager once a unit's AP reaches the threshold and it
## is selected (ties resolved) as the next actor.
## @param character  CombatCharacter  The unit whose turn it is.
signal character_turn_ready(character: Object)

## Emitted when a unit has finished all actions on its turn.
## @param character  CombatCharacter  The unit that just acted.
signal action_completed(character: Object)

## Emitted when a unit's turn is skipped (e.g., Stun state).
## @param character  CombatCharacter  The unit whose turn was skipped.
signal turn_skipped(character: Object)

# ---------------------------------------------------------------------------
# PLAYER INPUT SIGNALS
# ---------------------------------------------------------------------------

## Emitted by CombatManager when it is a player-controlled unit's turn and
## the game is paused waiting for player input.
## @param character            CombatCharacter  The unit whose turn it is.
## @param available_categories Array[String]    Action categories allowed by the FSM state.
signal player_turn_started(character: Object, available_categories: Array)

## Emitted by the UI when the player has confirmed an action and target.
## CombatManager awaits this signal to resume the turn.
## @param chosen_skill   Skill           The skill resource to execute (null = pass turn).
## @param chosen_target  CombatCharacter The chosen target (null for AOE / random / pass).
signal player_action_chosen(chosen_skill: Object, chosen_target: Object)

# ---------------------------------------------------------------------------
# ATTACK & DAMAGE SIGNALS
# ---------------------------------------------------------------------------

## Emitted BEFORE damage is applied — allows Roles (e.g. Protector) to
## intercept the attack before resolution.
## @param attacker   CombatCharacter  Source of the attack.
## @param target     CombatCharacter  Intended recipient.
## @param attack_data Dictionary       Contains: damage_type, base_damage, is_critical, element.
signal attack_incoming(attacker: Object, target: Object, attack_data: Dictionary)

## Emitted AFTER all interception/modification and damage is resolved.
## @param attacker   CombatCharacter
## @param target     CombatCharacter
## @param final_damage int  Damage actually applied to the target's HP.
## @param was_critical bool
signal attack_executed(attacker: Object, target: Object, final_damage: int, was_critical: bool)

## Emitted when an attack exploits the target's elemental/type weakness.
## This triggers the Fighter role's out-of-turn ability.
## @param attacker  CombatCharacter
## @param target    CombatCharacter
signal weakness_exploited(attacker: Object, target: Object)

## Emitted when the Protector role successfully intercepts an attack.
## @param protector  CombatCharacter  The unit absorbing the hit.
## @param original_target  CombatCharacter  The unit that was originally targeted.
## @param attack_data Dictionary  The attack being intercepted.
signal attack_intercepted(protector: Object, original_target: Object, attack_data: Dictionary)

# ---------------------------------------------------------------------------
# HEALING & SUPPORT SIGNALS
# ---------------------------------------------------------------------------

## Emitted when a unit is healed.
## @param healer    CombatCharacter
## @param target    CombatCharacter
## @param amount    int  HP restored.
signal healing_applied(healer: Object, target: Object, amount: int)

## Emitted when a unit's MP is restored (e.g., Specialist role recovery).
## @param character  CombatCharacter
## @param amount     int  MP restored.
signal mp_restored(character: Object, amount: int)

# ---------------------------------------------------------------------------
# STATUS EFFECT SIGNALS
# ---------------------------------------------------------------------------

## Emitted when a status effect is applied to a unit.
## @param target     CombatCharacter
## @param effect     StatusEffect resource
signal status_effect_applied(target: Object, effect: Object)

## Emitted when a status effect expires or is cleansed.
## @param target     CombatCharacter
## @param effect     StatusEffect resource
signal status_effect_removed(target: Object, effect: Object)

# ---------------------------------------------------------------------------
# STATE MACHINE SIGNALS
# ---------------------------------------------------------------------------

## Emitted when a unit's FSM transitions to a new state.
## @param character   CombatCharacter
## @param old_state   int  CharacterStateMachine.State enum value
## @param new_state   int  CharacterStateMachine.State enum value
signal state_changed(character: Object, old_state: int, new_state: int)

# ---------------------------------------------------------------------------
# UNIT LIFECYCLE SIGNALS
# ---------------------------------------------------------------------------

## Emitted when a unit's HP reaches 0.
## @param character  CombatCharacter
signal character_defeated(character: Object)

## Emitted when a unit's HP is reduced (but not to 0).
## @param character  CombatCharacter
## @param new_hp     int
signal character_hp_changed(character: Object, new_hp: int)

## Emitted when the turn order queue changes (for UI refresh).
## @param turn_order  Array[CombatCharacter]  Sorted queue, soonest first.
signal turn_order_updated(turn_order: Array)

# ---------------------------------------------------------------------------
# COMBAT LOG SIGNAL
# ---------------------------------------------------------------------------

## Generic log line for the debug/UI layer to display.
## @param message  String  Human-readable description of what just happened.
signal combat_log(message: String)
