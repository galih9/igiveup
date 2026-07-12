class_name CombatUI
extends CanvasLayer

@export var turn_order_bar: Container
@export var player_panel: Container
@export var enemy_panel: Container
@export var log_label: RichTextLabel
@export var tick_label: Label

@export var action_panel: Control
@export var action_turn_label: Label
@export var skill_buttons_row: Container
@export var target_section: Control
@export var target_label: Label
@export var target_buttons_row: Container

var _pending_skill: Skill = null
var _character_labels: Dictionary = {}
var _turn_order_labels: Array[Label] = []
const LOG_MAX_LINES: int = 3
var _log_lines: Array[String] = []

func _ready() -> void:
	for i in range(8):
		var lbl: Label = Label.new()
		lbl.text = "-"
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 8)
		lbl.add_theme_color_override("font_color", Color(0.55, 0.55, 0.55))
		turn_order_bar.add_child(lbl)
		_turn_order_labels.append(lbl)
	
	_connect_signals()
	action_panel.visible = false
	target_section.visible = false

func _exit_tree() -> void:
	_disconnect_signals()

func _on_combat_started(participants: Array) -> void:
	for participant in participants:
		var c := participant as CombatCharacter
		if not c: continue
		var is_player: bool = (c.data.team == CharacterData.TeamAffinity.PLAYER)
		var parent: Container = player_panel if is_player else enemy_panel
		
		var stats_lbl: Label = Label.new()
		stats_lbl.add_theme_font_size_override("font_size", 8)
		stats_lbl.add_theme_color_override("font_color", Color(0.88, 0.88, 0.88))
		parent.add_child(stats_lbl)
		
		_character_labels[c] = stats_lbl
		_refresh_card(c)

func _on_tick_advanced(tick_number: int) -> void:
	tick_label.text = "T:%d " % tick_number
	for c in _character_labels.keys():
		_refresh_card(c as CombatCharacter)

func _on_turn_order_updated(turn_order: Array) -> void:
	for i in range(8):
		if i < turn_order.size():
			var c := turn_order[i] as CombatCharacter
			if not c:
				_turn_order_labels[i].text = "-"
				continue
			var is_player: bool = (c.data.team == CharacterData.TeamAffinity.PLAYER)
			_turn_order_labels[i].text = c.get_character_name().substr(0, 3)
			_turn_order_labels[i].add_theme_color_override("font_color", Color(0.45, 0.85, 1.0) if is_player else Color(1.0, 0.45, 0.45))
		else:
			_turn_order_labels[i].text = "-"
			_turn_order_labels[i].add_theme_color_override("font_color", Color(0.4, 0.4, 0.4))

func _on_character_hp_changed(character: Object, _new_hp: int) -> void:
	var c := character as CombatCharacter
	if c and _character_labels.has(c): _refresh_card(c)

func _on_character_defeated(character: Object) -> void:
	var c := character as CombatCharacter
	if c and _character_labels.has(c):
		_character_labels[c].add_theme_color_override("font_color", Color(0.4, 0.4, 0.4))
		_refresh_card(c)

func _on_state_changed(character: Object, _old: int, _new: int) -> void:
	var c := character as CombatCharacter
	if c and _character_labels.has(c): _refresh_card(c)

func _on_combat_log(message: String) -> void:
	var stripped_message = message.replace("[INIT] ", "")
	_log_lines.append(stripped_message)
	if _log_lines.size() > LOG_MAX_LINES:
		_log_lines.pop_front()
	
	var bb: String = ""
	for line in _log_lines:
		bb += line + "\n"
	
	log_label.text = bb
	await get_tree().process_frame
	log_label.scroll_to_line(log_label.get_line_count() - 1)

func _on_combat_ended(victorious_team: String) -> void:
	_hide_action_panel()
	var overlay: ColorRect = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.72)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	var is_win: bool = (victorious_team == "player")
	var result: Label = Label.new()
	result.text = "WIN!" if is_win else "LOSE"
	result.add_theme_font_size_override("font_size", 16)
	result.add_theme_color_override("font_color", Color(0.3, 1.0, 0.45) if is_win else Color(1.0, 0.3, 0.3))
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	result.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(result)

func _on_player_turn_started(character: Object, available_categories: Array) -> void:
	var actor := character as CombatCharacter
	if not actor: return
	
	_pending_skill = null
	action_turn_label.text = actor.get_character_name()
	
	_remove_all_children(skill_buttons_row)
	_hide_target_section()
	
	var fear_mode: bool = actor.state_machine.is_in_fear()
	for skill in actor.data.skills:
		var sk := skill as Skill
		if not sk: continue
		if fear_mode and sk.skill_type != Skill.SkillType.SPECIAL: continue
		
		var can_afford: bool = (actor.current_mp >= sk.mp_cost)
		var label_val = sk.get_button_label().substr(0, 8)
		var btn: Button = _action_btn(label_val, can_afford)
		if can_afford:
			var captured_sk: Skill = sk
			btn.pressed.connect(func(): _on_skill_pressed(captured_sk, actor))
		skill_buttons_row.add_child(btn)
	
	var pass_btn: Button = _action_btn("PASS", true)
	pass_btn.pressed.connect(func():
		_hide_action_panel()
		EventBus.player_action_chosen.emit(null, null)
	)
	skill_buttons_row.add_child(pass_btn)
	action_panel.visible = true

func _on_action_completed(_character: Object) -> void:
	_hide_action_panel()

func _on_skill_pressed(skill: Skill, _actor: CombatCharacter) -> void:
	_pending_skill = skill
	if skill.requires_target_selection():
		_show_target_section(_actor)
	else:
		_hide_action_panel()
		EventBus.player_action_chosen.emit(skill, null)

func _show_target_section(actor: CombatCharacter) -> void:
	_remove_all_children(target_buttons_row)
	var count: int = 0
	for c in _character_labels.keys():
		var enemy := c as CombatCharacter
		if not enemy or not enemy.is_alive() or enemy.data.team == CharacterData.TeamAffinity.PLAYER: continue
		
		var captured: CombatCharacter = enemy
		var btn: Button = _action_btn(enemy.get_character_name().substr(0, 5), true)
		btn.pressed.connect(func(): _on_target_pressed(captured))
		target_buttons_row.add_child(btn)
		count += 1
	
	if count > 0:
		target_section.visible = true
	else:
		_hide_action_panel()
		EventBus.player_action_chosen.emit(null, null)

func _on_target_pressed(target: CombatCharacter) -> void:
	var skill: Skill = _pending_skill
	_hide_action_panel()
	EventBus.player_action_chosen.emit(skill, target)

func _hide_action_panel() -> void:
	action_panel.visible = false
	_hide_target_section()
	_pending_skill = null

func _hide_target_section() -> void:
	target_section.visible = false
	_remove_all_children(target_buttons_row)

func _remove_all_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func _refresh_card(c: CombatCharacter) -> void:
	if not _character_labels.has(c): return
	var lbl: Label = _character_labels[c]
	var short_name = c.get_character_name().substr(0, 3)
	if c.is_defeated:
		lbl.text = "X " + short_name
		return
	
	lbl.text = "%s %d/%d" % [short_name, c.current_hp, c.data.max_hp]

func _action_btn(label_text: String, enabled: bool) -> Button:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.add_theme_font_size_override("font_size", 8)
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.2, 0.2, 0.2) if enabled else Color(0.1, 0.1, 0.1)
	style.content_margin_left = 2
	style.content_margin_right = 2
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", style)
	btn.add_theme_stylebox_override("pressed", style)
	btn.add_theme_stylebox_override("focus", style)
	btn.disabled = not enabled
	return btn

func _connect_signals() -> void:
	EventBus.combat_started.connect(_on_combat_started)
	EventBus.tick_advanced.connect(_on_tick_advanced)
	EventBus.turn_order_updated.connect(_on_turn_order_updated)
	EventBus.character_hp_changed.connect(_on_character_hp_changed)
	EventBus.character_defeated.connect(_on_character_defeated)
	EventBus.state_changed.connect(_on_state_changed)
	EventBus.combat_log.connect(_on_combat_log)
	EventBus.combat_ended.connect(_on_combat_ended)
	EventBus.player_turn_started.connect(_on_player_turn_started)
	EventBus.action_completed.connect(_on_action_completed)

func _disconnect_signals() -> void:
	var sigs = [
		[EventBus.combat_started, _on_combat_started],
		[EventBus.tick_advanced, _on_tick_advanced],
		[EventBus.turn_order_updated, _on_turn_order_updated],
		[EventBus.character_hp_changed, _on_character_hp_changed],
		[EventBus.character_defeated, _on_character_defeated],
		[EventBus.state_changed, _on_state_changed],
		[EventBus.combat_log, _on_combat_log],
		[EventBus.combat_ended, _on_combat_ended],
		[EventBus.player_turn_started, _on_player_turn_started],
		[EventBus.action_completed, _on_action_completed],
	]
	for pair in sigs:
		if pair[0].is_connected(pair[1]):
			pair[0].disconnect(pair[1])
