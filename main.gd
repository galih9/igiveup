## main.gd
## 4v4 combat test harness.
## Every character has a skills array. Index 0 = basic attack (0 MP).
## Skills demonstrate all three SkillTypes and all three TargetTypes.
extends Node2D

# ---------------------------------------------------------------------------
# ENTRY POINT
# ---------------------------------------------------------------------------

func _ready() -> void:
	var players: Array[CombatCharacter] = [
		_make_combatant(_make_knight()),
		_make_combatant(_make_mage()),
		_make_combatant(_make_archer()),
		_make_combatant(_make_cleric()),
	]
	var enemies: Array[CombatCharacter] = [
		_make_combatant(_make_goblin()),
		_make_combatant(_make_troll()),
		_make_combatant(_make_hexblade()),
		_make_combatant(_make_iron_guard()),
	]

	# UI must be added before CombatManager so signals connect first.
	const COMBAT_UI_SCENE = preload("res://ui/CombatUI.tscn")
	var ui = COMBAT_UI_SCENE.instantiate()
	add_child(ui)

	var cm: CombatManager = CombatManager.new()
	add_child(cm)
	cm.initialize(players, enemies)
	cm.start_combat()

# ---------------------------------------------------------------------------
# SKILL FACTORY  (shared across all characters)
# ---------------------------------------------------------------------------

## Builds a Skill resource from plain arguments.
## damage_type_int matches CharacterData.DamageType enum values.
func _skill(
		s_name: String,
		s_type: Skill.SkillType,
		t_type: Skill.TargetType,
		dmg_type_int: int,
		power: int,
		mp: int,
		desc: String = "") -> Skill:

	var sk: Skill    = Skill.new()
	sk.skill_name    = s_name
	sk.skill_type    = s_type
	sk.target_type   = t_type
	sk.damage_type   = dmg_type_int
	sk.base_power    = power
	sk.mp_cost       = mp
	sk.description   = desc
	return sk


# Shorthand enum aliases so the factory calls below stay readable.
const PHYS    := Skill.SkillType.PHYSICAL
const MAGIC   := Skill.SkillType.MAGICAL
const SPECIAL := Skill.SkillType.SPECIAL
const SINGLE  := Skill.TargetType.SINGLE_ENEMY
const ALL_E   := Skill.TargetType.ALL_ENEMIES
const RAND_E  := Skill.TargetType.RANDOM_ENEMY

# DamageType int values (matches CharacterData.DamageType enum order)
const SLASH   := 0
const BLUNT   := 1
const PIERCE  := 2
const FIRE    := 3
const ELECTRO := 4
const WIND    := 5

# ---------------------------------------------------------------------------
# PLAYER CHARACTER FACTORIES
# ---------------------------------------------------------------------------

## Sir Roland — Heavy Knight, Protector role, STR tank.
## Skills: wide physical coverage + one electric weakness bait for enemies.
func _make_knight() -> CharacterData:
	var d := CharacterData.new()
	d.character_name = "Sir Roland"
	d.team        = CharacterData.TeamAffinity.PLAYER
	d.max_hp      = 300
	d.max_mp      = 40
	d.str_stat    = 28
	d.agi_stat    = 11
	d.int_stat    = 8
	d.resistances = [SLASH, BLUNT]
	d.weaknesses  = [ELECTRO]
	d.active_role = RoleProtector.new()
	d.skills      = [
		# 0: Basic — always available.
		_skill("Shield Strike",  PHYS, SINGLE, SLASH,   18, 0,  "Standard melee swing."),
		# 1: Multi-hit physical vs one target.
		_skill("Armor Crush",    PHYS, SINGLE, BLUNT,   30, 10, "Heavy blow that tears through armor."),
		# 2: Hits all enemies (AOE Blunt — no target pick needed).
		_skill("War Cry",        PHYS, ALL_E,  BLUNT,   14, 15, "Sweeping strike that hits every foe."),
	]
	return d


## Lyria — Arcanist, Specialist role, INT glass cannon.
func _make_mage() -> CharacterData:
	var d := CharacterData.new()
	d.character_name = "Lyria"
	d.team        = CharacterData.TeamAffinity.PLAYER
	d.max_hp      = 155
	d.max_mp      = 130
	d.str_stat    = 7
	d.agi_stat    = 18
	d.int_stat    = 34
	d.weaknesses  = [SLASH, PIERCE]
	d.resistances = [FIRE]
	d.active_role = RoleSpecialist.new()
	d.skills      = [
		# 0: Basic — free magic bolt.
		_skill("Arcane Bolt",    MAGIC, SINGLE, ELECTRO, 20, 0,  "Weak magic missile."),
		# 1: Single-target nuke.
		_skill("Fireball",       MAGIC, SINGLE, FIRE,    45, 15, "Concentrated fire explosion."),
		# 2: AOE wind — no target selection.
		_skill("Gale Burst",     MAGIC, ALL_E,  WIND,    28, 22, "Cyclone that hits all enemies."),
		# 3: Random enemy zap.
		_skill("Chain Lightning", MAGIC, RAND_E, ELECTRO, 50, 20, "Jumps to a random enemy."),
	]
	return d


## Aldric — Swift Archer, Fighter role, AGI DPS.
func _make_archer() -> CharacterData:
	var d := CharacterData.new()
	d.character_name = "Aldric"
	d.team        = CharacterData.TeamAffinity.PLAYER
	d.max_hp      = 190
	d.max_mp      = 50
	d.str_stat    = 14
	d.agi_stat    = 32
	d.int_stat    = 10
	d.weaknesses  = [FIRE]
	d.resistances = [WIND]
	d.active_role = RoleFighter.new()
	d.skills      = [
		# 0: Basic — single pierce shot.
		_skill("Arrow Shot",    PHYS, SINGLE, PIERCE, 22, 0,  "Precise single arrow."),
		# 1: Penetrating single shot (higher power, pierce).
		_skill("Piercing Shot", PHYS, SINGLE, PIERCE, 40, 12, "High-velocity arrow that ignores some armor."),
		# 2: Rain of arrows — hits all enemies.
		_skill("Arrow Rain",    PHYS, ALL_E,  PIERCE, 18, 18, "Volley hitting every enemy."),
		# 3: Random target gamble shot.
		_skill("Wild Shot",     PHYS, RAND_E, PIERCE, 55, 10, "A reckless, powerful shot at a random foe."),
	]
	return d


## Seraphine — Battle Cleric, no role, balanced STR/INT.
func _make_cleric() -> CharacterData:
	var d := CharacterData.new()
	d.character_name = "Seraphine"
	d.team        = CharacterData.TeamAffinity.PLAYER
	d.max_hp      = 220
	d.max_mp      = 80
	d.str_stat    = 18
	d.agi_stat    = 15
	d.int_stat    = 22
	d.weaknesses  = [BLUNT]
	d.resistances = [WIND]
	d.active_role = null
	d.skills      = [
		# 0: Basic melee.
		_skill("Holy Strike",    PHYS,  SINGLE, SLASH,   20, 0,  "Blessed melee attack."),
		# 1: Single magical lightning.
		_skill("Thunder Bolt",   MAGIC, SINGLE, ELECTRO, 38, 15, "Divine lightning strike."),
		# 2: AOE holy wind.
		_skill("Sacred Gust",    MAGIC, ALL_E,  WIND,    22, 20, "Holy wind damages all enemies."),
	]
	return d

# ---------------------------------------------------------------------------
# ENEMY CHARACTER FACTORIES
# ---------------------------------------------------------------------------

## Skar — Goblin Scout, Fighter role, very fast.
func _make_goblin() -> CharacterData:
	var d := CharacterData.new()
	d.character_name = "Skar"
	d.team        = CharacterData.TeamAffinity.ENEMY
	d.max_hp      = 110
	d.max_mp      = 30
	d.str_stat    = 10
	d.agi_stat    = 26
	d.int_stat    = 12
	d.weaknesses  = [FIRE, WIND]
	d.resistances = [PIERCE]
	d.active_role = RoleFighter.new()
	d.skills      = [
		_skill("Slash",          PHYS, SINGLE, SLASH,  18, 0,  "Quick knife slash."),
		_skill("Dirty Trick",    PHYS, RAND_E, PIERCE, 30, 8,  "Sneaky stab at a random target."),
		_skill("Fan of Knives",  PHYS, ALL_E,  PIERCE, 12, 15, "Throws blades at everyone."),
	]
	return d


## Grak — Cave Troll, no role, enormous HP pool, very slow.
func _make_troll() -> CharacterData:
	var d := CharacterData.new()
	d.character_name = "Grak"
	d.team        = CharacterData.TeamAffinity.ENEMY
	d.max_hp      = 380
	d.max_mp      = 0
	d.str_stat    = 32
	d.agi_stat    = 7
	d.int_stat    = 4
	d.weaknesses  = [FIRE, SLASH]
	d.resistances = [BLUNT]
	d.active_role = null
	d.skills      = [
		# Only basic attacks — he's a brute.
		_skill("Boulder Smash",  PHYS, SINGLE, BLUNT,  45, 0,  "Massive ground slam."),
		_skill("Ground Stomp",   PHYS, ALL_E,  BLUNT,  25, 0,  "Shakes the earth, hitting all foes."),
	]
	return d


## Hexblade — Shadow Mage, Specialist role, high INT.
func _make_hexblade() -> CharacterData:
	var d := CharacterData.new()
	d.character_name = "Hexblade"
	d.team        = CharacterData.TeamAffinity.ENEMY
	d.max_hp      = 140
	d.max_mp      = 110
	d.str_stat    = 8
	d.agi_stat    = 16
	d.int_stat    = 30
	d.weaknesses  = [PIERCE, WIND]
	d.resistances = [ELECTRO]
	d.active_role = RoleSpecialist.new()
	d.skills      = [
		_skill("Dark Bolt",      MAGIC, SINGLE, ELECTRO, 32, 0,  "Basic dark magic bolt."),
		_skill("Shadow Flare",   MAGIC, SINGLE, FIRE,    48, 18, "Concentrated dark flame."),
		_skill("Hex Burst",      MAGIC, ALL_E,  FIRE,    28, 24, "Dark explosion hits all heroes."),
		_skill("Void Spark",     MAGIC, RAND_E, ELECTRO, 55, 20, "Unstable energy bolt targeting random foe."),
	]
	return d


## Iron Guard — Orc Sentinel, Protector role, STR tank.
func _make_iron_guard() -> CharacterData:
	var d := CharacterData.new()
	d.character_name = "Iron Guard"
	d.team        = CharacterData.TeamAffinity.ENEMY
	d.max_hp      = 260
	d.max_mp      = 20
	d.str_stat    = 26
	d.agi_stat    = 10
	d.int_stat    = 7
	d.weaknesses  = [ELECTRO, PIERCE]
	d.resistances = [BLUNT, SLASH]
	d.active_role = RoleProtector.new()
	d.skills      = [
		_skill("Iron Bash",      PHYS, SINGLE, BLUNT,  28, 0,  "Heavy shield bash."),
		_skill("Rampage",        PHYS, ALL_E,  BLUNT,  18, 15, "Charges through all enemies."),
	]
	return d

# ---------------------------------------------------------------------------
# NODE FACTORY
# ---------------------------------------------------------------------------

func _make_combatant(data: CharacterData) -> CombatCharacter:
	var c: CombatCharacter = CombatCharacter.new()
	c.name = data.character_name
	c.data = data
	add_child(c)
	return c
