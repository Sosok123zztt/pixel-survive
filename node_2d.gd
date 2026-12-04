extends Node2D

const ARENA_SIZE := Vector2(3000, 3000)
const PIXEL_SCALE := 3.0
const SAVE_PATH := "user://pixel_survivors_save.cfg"

var game_time := 0.0
var score := 0
var kills := 0
var is_paused := true
var is_game_over := false
var is_manual_pause := false
var selected_class := "mage"

# Статы игрока
var player_hp := 100.0
var player_max_hp := 100.0
var player_speed := 230.0
var player_xp := 0
var player_level := 1
var xp_to_next := 10
var pickup_radius := 95.0
var armor := 0.0
var regen := 0.5
var crit_chance := 0.05
var lifesteal := 0.0
var cooldown_mult := 1.0
var area_mult := 1.0
var damage_mult := 1.0

# Рывок (Dash)
var dash_cooldown := 0.0
var dash_duration := 0.0
var dash_dir := Vector2.ZERO
const DASH_MAX_CD := 1.6
const DASH_TIME := 0.16
const DASH_SPEED := 740.0

# Сенсорный джойстик (Mobile Touch)
var joy_touch_index := -1
var joy_center := Vector2.ZERO
var joy_current := Vector2.ZERO
var joy_vector := Vector2.ZERO
const JOY_RADIUS := 65.0

# Рекорды и достижения
var best_score := 0
var best_time := 0.0
var total_kills_all_time := 0
var unlocked_achievements: Array[String] = []
var weapons := {}

var tex_player: ImageTexture
var tex_slime: ImageTexture
var tex_bat: ImageTexture
var tex_skeleton: ImageTexture
var tex_warlock: ImageTexture
var tex_ghost: ImageTexture
var tex_boss: ImageTexture
var tex_ally: ImageTexture
var tex_gem_blue: ImageTexture
var tex_gem_gold: ImageTexture
var tex_heart: ImageTexture
var tex_chest: ImageTexture
var tex_vase: ImageTexture
var tex_shrine: ImageTexture
var tex_magnet: ImageTexture
var tex_bomb: ImageTexture
var tex_bolt: ImageTexture
var tex_enemy_bolt: ImageTexture
var tex_orb: ImageTexture
var tex_axe: ImageTexture
var tex_tile: ImageTexture

var world_node: Node2D
var ground_layer: Node2D
var decal_layer: Node2D
var pickup_layer: Node2D
var entity_layer: Node2D
var fx_layer: Node2D

var player: CharacterBody2D
var player_sprite: Sprite2D
var camera: Camera2D
var shake_strength := 0.0
var sfx_player: AudioStreamPlayer

var enemies: Array[Dictionary] = []
var allies: Array[Dictionary] = []
var projectiles: Array[Dictionary] = []
var enemy_projectiles: Array[Dictionary] = []
var boomerangs: Array[Dictionary] = []
var poison_pools: Array[Dictionary] = []
var pickups: Array[Dictionary] = []
var props: Array[Dictionary] = []
var orbs_nodes: Array[Sprite2D] = []
var floating_texts: Array[Dictionary] = []
var lightning_lines: Array[Dictionary] = []
var particles: Array[Dictionary] = []
var decals: Array[Dictionary] = []
var spawn_timer := 0.0
var prop_timer := 8.0
var boss_spawned_minute := 0
var ally_spawn_timer := 0.0

var ui_layer: CanvasLayer
var hp_bar: ColorRect
var hp_bg: ColorRect
var xp_bar: ColorRect
var dash_bar: ColorRect
var stats_label: Label
var weapons_label: Label
var records_label: Label
var chest_arrow: Label
var minimap_control: Control
var touch_ui_control: Control
var mobile_dash_btn: Button
var mobile_pause_btn: Button
var class_panel: PanelContainer
var levelup_panel: PanelContainer
var pause_panel: PanelContainer
var pause_stats_label: Label
var upgrade_buttons: Array[Button] = []
var current_choices: Array[Dictionary] = []
var gameover_panel: PanelContainer
var gameover_label: Label

func _ready() -> void:
	randomize()
	_load_save()
	_setup_audio()
	_generate_all_pixel_textures()
	_build_world()
	_build_player()
	_build_ui()
	_open_class_select()

func _load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best_score = cfg.get_value("records", "best_score", 0)
		best_time = cfg.get_value("records", "best_time", 0.0)
		total_kills_all_time = cfg.get_value("records", "total_kills", 0)
		var saved_ach = cfg.get_value("records", "achievements", [])
		unlocked_achievements.clear()
		for a in saved_ach:
			unlocked_achievements.append(str(a))

func _save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("records", "best_score", best_score)
	cfg.set_value("records", "best_time", best_time)
	cfg.set_value("records", "total_kills", total_kills_all_time)
	cfg.set_value("records", "achievements", unlocked_achievements)
	cfg.save(SAVE_PATH)
func _setup_audio() -> void:
	sfx_player = AudioStreamPlayer.new()
	var gen = AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.25
	sfx_player.stream = gen
	sfx_player.volume_db = -10.0
	add_child(sfx_player)
	sfx_player.play()

func _play_sfx(freq_start: float, freq_end: float, dur: float, wave: String = "square") -> void:
	if not sfx_player.playing:
		sfx_player.play()
	var playback = sfx_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	var rate := 22050.0
	var samples := mini(int(rate * dur), playback.get_frames_available())
	var phase := 0.0
	for i in range(samples):
		var t := float(i) / float(maxi(1, samples))
		var freq := lerpf(freq_start, freq_end, t)
		phase = fmod(phase + freq / rate, 1.0)
		var val := 0.0
		if wave == "square":
			val = 0.32 if phase < 0.5 else -0.32
		elif wave == "noise":
			val = randf_range(-0.38, 0.38)
		else:
			val = sin(phase * TAU) * 0.42
		val *= (1.0 - t)
		playback.push_frame(Vector2(val, val))

func _make_pixel_tex(rows: Array[String], palette: Dictionary, scale: float = PIXEL_SCALE) -> ImageTexture:
	var h := rows.size()
	var w := rows[0].length()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var row := rows[y]
		for x in range(w):
			var ch := row[x]
			img.set_pixel(x, y, palette[ch] if palette.has(ch) else Color(0, 0, 0, 0))
	img.resize(int(w * scale), int(h * scale), Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)
func _generate_all_pixel_textures() -> void:
	tex_player = _make_pixel_tex([
		"....BBBB....", "...BBBBBB...", "..BBBBBBBB..", "..SSSSSSSS..",
		"..SKS..SKS..", "..SSSSSSSS..", "...CCCCCC...", "..CCCCCCCC..",
		".WCCCCCCCCW.", ".W.CCCCCC.W.", "...BBBBBB...", "...BB..BB...",
		"..DDD..DDD..", "............"
	], {
		"B": Color("3b82f6"), "S": Color("fcd34d"), "K": Color("111827"),
		"C": Color("1d4ed8"), "W": Color("e5e7eb"), "D": Color("4b5563")
	})

	tex_slime = _make_pixel_tex([
		"....GGGG....", "..GGGGGGGG..", ".GLLGGGGGGG.", "GLLGGGGGGGGG",
		"GGGGGGGGGGGG", "GGKGGGGGGKGG", "GGGGGGGGGGGG", "GGGGGGGGGGGG",
		".GGGGGGGGGG.", "............"
	], {"G": Color("22c55e"), "L": Color("86efac"), "K": Color("052e16")})

	tex_bat = _make_pixel_tex([
		"P............P", "PP...VVVV...PP", "PPP.VVVVVV.PPP",
		"PPPPVRVVRVPPPP", ".PPVVVVVVVVPP.", "..VVVVVVVVVV..",
		"...VV.VV.VV...", "..............", ".............."
	], {"P": Color("7e22ce"), "V": Color("581c87"), "R": Color("ef4444")})

	tex_skeleton = _make_pixel_tex([
		"....WWWW....", "...WWWWWW...", "...WKWKWK...", "....WWWW....",
		"..WWWWWWWW..", ".W.WWWWWW.W.", ".W..WWWW..W.", "....WWWW....",
		"...WW..WW...", "...WW..WW...", "..WWW..WWW..", "............",
		"............", "............"
	], {"W": Color("f3f4f6"), "K": Color("dc2626")})

	tex_ally = _make_pixel_tex([
		"....CCCC....", "...CCCCCC...", "...CKCKCK...", "....CCCC....",
		"..CCCCCCCC..", ".C.CCCCCC.C.", ".C..CCCC..C.", "....CCCC....",
		"...CC..CC...", "...CC..CC...", "..CCC..CCC..", "............"
	], {"C": Color("38bdf8"), "K": Color("fef08a")}, 2.5)

	tex_warlock = _make_pixel_tex([
		".....RR.....", "....RRRR....", "...RRRRRR...", "..RRRRRRRR..",
		"...YYYYYY...", "...YKYKYK...", "..MMMMMMMM..", ".WMMMMMMMMW.",
		".W.MMMMMM.W.", "..MMMMMMMM..", "...MM..MM...", "..DDD..DDD.."
	], {"R": Color("991b1b"), "Y": Color("fde047"), "K": Color("000000"), "M": Color("4c1d95"), "W": Color("e5e7eb"), "D": Color("1f2937")})

	tex_ghost = _make_pixel_tex([
		"...AAAAAA...", "..AAAAAAAA..", ".AAAAAAAAAA.", ".AAKAAAAKAA.",
		".AAAAAAAAAA.", ".AAAAAAAAAA.", ".AAAAAAAAAA.", ".AA.AAAA.AA.",
		"..A..AA..A..", "............"
	], {"A": Color(0.6, 0.9, 1.0, 0.75), "K": Color("1e3a8a")})

	tex_boss = _make_pixel_tex([
		"...RR......RR...", "..RRRR....RRRR..", ".RRRRRRRRRRRRRR.",
		"RRRRYYRRRRYYRRRR", "RRRRYYRRRRYYRRRR", "RRRRRRRRRRRRRRRR",
		".RRRRYYYYYYRRRR.", "RRRRRRRRRRRRRRRR", "RRRRRRRRRRRRRRRR",
		"RRRR.RRRRRR.RRRR", "RRRR.RRRRRR.RRRR", ".....RRRRRR.....",
		"....RRR..RRR....", "...RRRR..RRRR...", "..RRRRR..RRRRR..",
		"................"
	], {"R": Color("991b1b"), "Y": Color("facc15")}, 4.5)
	tex_gem_blue = _make_pixel_tex([
		"...C...", "..CLC..", ".CLLLC.", "CLLLLLC", "CCCCCCC",
		".CCCCC.", "..CCC..", "...C...", "......."
	], {"C": Color("06b6d4"), "L": Color("a5f3fc")}, 2.5)

	tex_gem_gold = _make_pixel_tex([
		"...G...", "..GLG..", ".GLLLG.", "GLLLLLG", "GGGGGGG",
		".GGGGG.", "..GGG..", "...G...", "......."
	], {"G": Color("f59e0b"), "L": Color("fef08a")}, 3.0)

	tex_heart = _make_pixel_tex([
		".RR...RR.", "RRRR.RRRR", "RWRRRRRRR", "RRRRRRRRR",
		".RRRRRRR.", "..RRRRR..", "...RRR...", "....R...."
	], {"R": Color("ef4444"), "W": Color("fecaca")}, 2.5)

	tex_chest = _make_pixel_tex([
		"..YYYYYYYY..", ".YBBBBBBBBY.", "YBBBBYYBBBBY", "YYYYYYYYYYYY",
		"YBBBBYYBBBBY", "YBBBBBBBBBBY", "YBBBBBBBBBBY", ".YYYYYYYYYY."
	], {"Y": Color("facc15"), "B": Color("78350f")}, 3.2)

	tex_vase = _make_pixel_tex([
		"..OOOO..", "...OO...", "..OOOO..", ".OOOOOO.",
		".OOMMOO.", ".OOOOOO.", "..OOOO..", ".OOOOOO."
	], {"O": Color("b45309"), "M": Color("f59e0b")}, 3.0)

	tex_shrine = _make_pixel_tex([
		"...PP...", "..PPPP..", ".PPCCPP.", ".PPCCPP.",
		"..PPPP..", "..PPPP..", ".PPPPPP.", "PPPPPPPP"
	], {"P": Color("6b7280"), "C": Color("a855f7")}, 3.5)

	tex_magnet = _make_pixel_tex([
		"RR....RR", "RR....RR", "RR....RR", "RR....RR",
		"RRRRRRRR", ".RRRRRR.", "..WWWW..", "........"
	], {"R": Color("dc2626"), "W": Color("e5e7eb")}, 2.8)

	tex_bomb = _make_pixel_tex([
		"....YY..", "...Y....", "..KKKK..", ".KKKKKK.",
		"KKWKKKKK", "KKKKKKKK", ".KKKKKK.", "..KKKK.."
	], {"K": Color("1f2937"), "W": Color("9ca3af"), "Y": Color("facc15")}, 2.8)

	tex_bolt = _make_pixel_tex([
		"..CC..", ".CWWC.", "CWWWWC", "CWWWWC", ".CWWC.", "..CC.."
	], {"C": Color("38bdf8"), "W": Color("ffffff")}, 2.5)

	tex_enemy_bolt = _make_pixel_tex([
		"..RR..", ".RYYR.", "RYYYYR", "RYYYYR", ".RYYR.", "..RR.."
	], {"R": Color("ef4444"), "Y": Color("facc15")}, 2.5)

	tex_orb = _make_pixel_tex([
		"..OOOO..", ".OYYYYO.", "OYYWWYYO", "OYWWWWYO",
		"OYWWWWYO", "OYYWWYYO", ".OYYYYO.", "..OOOO.."
	], {"O": Color("ea580c"), "Y": Color("facc15"), "W": Color("ffffff")}, 2.5)

	tex_axe = _make_pixel_tex([
		"..SSSS..", ".SSSSSS.", "SS.BB.SS", "...BB...",
		"...BB...", "...BB...", "...BB...", "........"
	], {"S": Color("cbd5e1"), "B": Color("78350f")}, 3.0)

	tex_tile = _make_pixel_tex([
		"GGGGGGGGGGGGGGGG", "GGGLGGGGGGGGGGGG", "GGGGGGGGGGDGGGGG",
		"GGGGGGGGGGGGGGGG", "GGGGGGDGGGGGGGGG", "GGGGGGGGGGGGGLGG",
		"GGGGGGGGGGGGGGGG", "GGLGGGGGGGGGGGGG", "GGGGGGGGGGGGGGGG",
		"GGGGGGGGGGGLGGGG", "GGGGDGGGGGGGGGGG", "GGGGGGGGGGGGGGGG",
		"GGGGGGGGGGGGGGGG", "GGGGGGGLGGGGGGGG", "GGGGGGGGGGGGDGGG",
		"GGGGGGGGGGGGGGGG"
	], {"G": Color("14241b"), "L": Color("1e3628"), "D": Color("0e1a13")}, 4.0)
func _build_world() -> void:
	world_node = Node2D.new()
	add_child(world_node)
	ground_layer = Node2D.new()
	decal_layer = Node2D.new()
	pickup_layer = Node2D.new()
	entity_layer = Node2D.new()
	fx_layer = Node2D.new()
	world_node.add_child(ground_layer)
	world_node.add_child(decal_layer)
	world_node.add_child(pickup_layer)
	world_node.add_child(entity_layer)
	world_node.add_child(fx_layer)

	var tile_size := 64
	var cols := int(ARENA_SIZE.x / tile_size) + 2
	var rows := int(ARENA_SIZE.y / tile_size) + 2
	var start_x := -ARENA_SIZE.x / 2.0
	var start_y := -ARENA_SIZE.y / 2.0
	for y in range(rows):
		for x in range(cols):
			var sp := Sprite2D.new()
			sp.texture = tex_tile
			sp.position = Vector2(start_x + x * tile_size, start_y + y * tile_size)
			ground_layer.add_child(sp)

	var border_rect := ReferenceRect.new()
	border_rect.position = -ARENA_SIZE / 2.0
	border_rect.size = ARENA_SIZE
	border_rect.border_color = Color("ef4444")
	border_rect.border_width = 6.0
	border_rect.editor_only = false
	ground_layer.add_child(border_rect)

func _build_player() -> void:
	player = CharacterBody2D.new()
	player_sprite = Sprite2D.new()
	player_sprite.texture = tex_player
	player.add_child(player_sprite)
	camera = Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	player.add_child(camera)
	entity_layer.add_child(player)

func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)

	var xp_bg := ColorRect.new()
	xp_bg.set_anchors_preset(Control.PRESET_TOP_WIDE)
	xp_bg.offset_bottom = 14
	xp_bg.color = Color(0.1, 0.1, 0.15, 0.9)
	ui_layer.add_child(xp_bg)

	xp_bar = ColorRect.new()
	xp_bar.size = Vector2(0, 14)
	xp_bar.color = Color("06b6d4")
	ui_layer.add_child(xp_bar)

	stats_label = Label.new()
	stats_label.position = Vector2(20, 22)
	stats_label.add_theme_font_size_override("font_size", 19)
	ui_layer.add_child(stats_label)

	weapons_label = Label.new()
	weapons_label.position = Vector2(20, 92)
	weapons_label.add_theme_font_size_override("font_size", 14)
	weapons_label.modulate = Color("93c5fd")
	ui_layer.add_child(weapons_label)

	records_label = Label.new()
	records_label.position = Vector2(20, 114)
	records_label.add_theme_font_size_override("font_size", 14)
	records_label.modulate = Color("fde047")
	ui_layer.add_child(records_label)

	chest_arrow = Label.new()
	chest_arrow.add_theme_font_size_override("font_size", 20)
	chest_arrow.modulate = Color("facc15")
	chest_arrow.visible = false
	ui_layer.add_child(chest_arrow)

	hp_bg = ColorRect.new()
	hp_bg.position = Vector2(20, 58)
	hp_bg.size = Vector2(220, 14)
	hp_bg.color = Color("450a0a")
	ui_layer.add_child(hp_bg)

	hp_bar = ColorRect.new()
	hp_bar.position = Vector2(20, 58)
	hp_bar.size = Vector2(220, 14)
	hp_bar.color = Color("ef4444")
	ui_layer.add_child(hp_bar)

	dash_bar = ColorRect.new()
	dash_bar.position = Vector2(20, 76)
	dash_bar.size = Vector2(220, 6)
	dash_bar.color = Color("facc15")
	ui_layer.add_child(dash_bar)
	minimap_control = Control.new()
	minimap_control.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	minimap_control.offset_left = -150
	minimap_control.offset_top = 22
	minimap_control.offset_right = -20
	minimap_control.offset_bottom = 152
	minimap_control.draw.connect(_draw_minimap)
	ui_layer.add_child(minimap_control)

	# Отрисовка виртуального джойстика
	touch_ui_control = Control.new()
	touch_ui_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	touch_ui_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	touch_ui_control.draw.connect(_draw_touch_joystick)
	ui_layer.add_child(touch_ui_control)

	# Сенсорная кнопка Рывка (правый нижний угол)
	mobile_dash_btn = Button.new()
	mobile_dash_btn.text = "РЫВОК"
	mobile_dash_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	mobile_dash_btn.offset_left = -150
	mobile_dash_btn.offset_top = -150
	mobile_dash_btn.offset_right = -25
	mobile_dash_btn.offset_bottom = -25
	mobile_dash_btn.add_theme_font_size_override("font_size", 22)
	mobile_dash_btn.pressed.connect(_trigger_dash)
	ui_layer.add_child(mobile_dash_btn)

	# Сенсорная кнопка Паузы
	mobile_pause_btn = Button.new()
	mobile_pause_btn.text = "II"
	mobile_pause_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	mobile_pause_btn.offset_left = -215
	mobile_pause_btn.offset_top = 22
	mobile_pause_btn.offset_right = -165
	mobile_pause_btn.offset_bottom = 68
	mobile_pause_btn.add_theme_font_size_override("font_size", 20)
	mobile_pause_btn.pressed.connect(_toggle_pause)
	ui_layer.add_child(mobile_pause_btn)

	# Центрированное меню выбора класса
	class_panel = PanelContainer.new()
	class_panel.set_anchors_preset(Control.PRESET_CENTER)
	class_panel.offset_left = -330
	class_panel.offset_top = -250
	class_panel.offset_right = 330
	class_panel.offset_bottom = 250
	ui_layer.add_child(class_panel)

	var cvbox := VBoxContainer.new()
	cvbox.add_theme_constant_override("separation", 8)
	class_panel.add_child(cvbox)

	var ctitle := Label.new()
	ctitle.text = "ВЫБЕРИТЕ КЛАСС ГЕРОЯ:"
	ctitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ctitle.add_theme_font_size_override("font_size", 20)
	cvbox.add_child(ctitle)

	var classes_info := [
		["mage", "МАГ БУРИ — Жезл + Цепная молния (-15% КД)"],
		["knight", "ПАЛАДИН — 160 HP, Броня +4 и 2 Огненные сферы"],
		["ranger", "СЛЕДОПЫТ — Скорость +25%, Крит 25% и двойной залп"],
		["necro", "НЕКРОМАНТ — Призыв скелетов-союзников + Кольцо Новы"],
		["berserk", "БЕРСЕРК — Вампиризм 8%, Топор-бумеранг и +25% Урона"],
		["alchemist", "АЛХИМИК — Ядовитые лужи, +60% магнит и реген"]
	]
	for item in classes_info:
		var cbtn := Button.new()
		cbtn.text = item[1]
		cbtn.custom_minimum_size = Vector2(620, 62)
		cbtn.add_theme_font_size_override("font_size", 15)
		cbtn.pressed.connect(_start_with_class.bind(item[0]))
		cvbox.add_child(cbtn)
	levelup_panel = PanelContainer.new()
	levelup_panel.set_anchors_preset(Control.PRESET_CENTER)
	levelup_panel.offset_left = -300
	levelup_panel.offset_top = -190
	levelup_panel.offset_right = 300
	levelup_panel.offset_bottom = 190
	levelup_panel.visible = false
	ui_layer.add_child(levelup_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	levelup_panel.add_child(vbox)

	var title := Label.new()
	title.text = "НОВЫЙ УРОВЕНЬ! ВЫБЕРИТЕ УЛУЧШЕНИЕ:"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	vbox.add_child(title)

	for i in range(3):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(560, 88)
		btn.add_theme_font_size_override("font_size", 16)
		btn.pressed.connect(_on_upgrade_chosen.bind(i))
		vbox.add_child(btn)
		upgrade_buttons.append(btn)

	pause_panel = PanelContainer.new()
	pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	pause_panel.offset_left = -250
	pause_panel.offset_top = -180
	pause_panel.offset_right = 250
	pause_panel.offset_bottom = 180
	pause_panel.visible = false
	ui_layer.add_child(pause_panel)

	var pvbox := VBoxContainer.new()
	pvbox.alignment = BoxContainer.ALIGNMENT_CENTER
	pvbox.add_theme_constant_override("separation", 16)
	pause_panel.add_child(pvbox)

	pause_stats_label = Label.new()
	pause_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_stats_label.add_theme_font_size_override("font_size", 17)
	pvbox.add_child(pause_stats_label)

	var resume_btn := Button.new()
	resume_btn.text = "ПРОДОЛЖИТЬ [ESC]"
	resume_btn.custom_minimum_size = Vector2(260, 52)
	resume_btn.pressed.connect(_toggle_pause)
	pvbox.add_child(resume_btn)

	gameover_panel = PanelContainer.new()
	gameover_panel.set_anchors_preset(Control.PRESET_CENTER)
	gameover_panel.offset_left = -250
	gameover_panel.offset_top = -140
	gameover_panel.offset_right = 250
	gameover_panel.offset_bottom = 140
	gameover_panel.visible = false
	ui_layer.add_child(gameover_panel)

	var go_vbox := VBoxContainer.new()
	go_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	go_vbox.add_theme_constant_override("separation", 18)
	gameover_panel.add_child(go_vbox)

	gameover_label = Label.new()
	gameover_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gameover_label.add_theme_font_size_override("font_size", 19)
	go_vbox.add_child(gameover_label)

	var restart_btn := Button.new()
	restart_btn.text = "ВЫБРАТЬ КЛАСС И ИГРАТЬ [R]"
	restart_btn.custom_minimum_size = Vector2(300, 56)
	restart_btn.pressed.connect(_open_class_select)
	go_vbox.add_child(restart_btn)

func _open_class_select() -> void:
	is_paused = true
	is_manual_pause = false
	is_game_over = false
	joy_touch_index = -1
	joy_vector = Vector2.ZERO
	gameover_panel.visible = false
	levelup_panel.visible = false
	pause_panel.visible = false
	class_panel.visible = true

func _start_with_class(cls: String) -> void:
	selected_class = cls
	class_panel.visible = false
	_reset_game()

func _toggle_pause() -> void:
	if is_game_over or class_panel.visible or levelup_panel.visible:
		return
	is_manual_pause = not is_manual_pause
	is_paused = is_manual_pause
	pause_panel.visible = is_manual_pause
	if is_manual_pause:
		pause_stats_label.text = "ПАУЗА — ХАРАКТЕРИСТИКИ ГЕРОЯ\n\nЗдоровье: %d / %d  |  Реген: %.1f/с\nБроня: %d  |  Вампиризм: %d%%\nУрон: x%.2f  |  Перезарядка: x%.2f\nЗона атак: x%.2f  |  Шанс крита: %d%%\nОткрыто ачивок: %d / 5" % [
			int(player_hp), int(player_max_hp), regen, int(armor), int(lifesteal * 100),
			damage_mult, cooldown_mult, area_mult, int(crit_chance * 100), unlocked_achievements.size()
		]
func _reset_game() -> void:
	for e in enemies: e["node"].queue_free()
	for a in allies: a["node"].queue_free()
	for p in projectiles: p["node"].queue_free()
	for ep in enemy_projectiles: ep["node"].queue_free()
	for bm in boomerangs: bm["node"].queue_free()
	for pp in poison_pools: pp["node"].queue_free()
	for pk in pickups: pk["node"].queue_free()
	for pr in props: pr["node"].queue_free()
	for o in orbs_nodes: o.queue_free()
	for ft in floating_texts: ft["node"].queue_free()
	for pt in particles: pt["node"].queue_free()
	for dc in decals: dc["node"].queue_free()

	enemies.clear()
	allies.clear()
	projectiles.clear()
	enemy_projectiles.clear()
	boomerangs.clear()
	poison_pools.clear()
	pickups.clear()
	props.clear()
	orbs_nodes.clear()
	floating_texts.clear()
	lightning_lines.clear()
	particles.clear()
	decals.clear()

	game_time = 0.0
	score = 0
	kills = 0
	is_paused = false
	is_manual_pause = false
	is_game_over = false
	boss_spawned_minute = 0
	prop_timer = 5.0
	ally_spawn_timer = 2.0
	joy_touch_index = -1
	joy_vector = Vector2.ZERO

	player.position = Vector2.ZERO
	player_xp = 0
	player_level = 1
	xp_to_next = 10
	pickup_radius = 95.0
	armor = 0.0
	regen = 0.5
	crit_chance = 0.05
	lifesteal = 0.0
	cooldown_mult = 1.0
	area_mult = 1.0
	damage_mult = 1.0

	weapons = {
		"wand": {"level": 1, "cd": 0.72, "timer": 0.0, "damage": 18.0, "count": 1, "speed": 540.0, "evolved": false},
		"orb": {"level": 0, "count": 0, "damage": 15.0, "radius": 85.0, "angle": 0.0, "rot_speed": 3.2, "evolved": false},
		"nova": {"level": 0, "cd": 2.6, "timer": 0.0, "damage": 35.0, "radius": 145.0, "evolved": false},
		"lightning": {"level": 0, "cd": 1.6, "timer": 0.0, "damage": 45.0, "chains": 1, "evolved": false},
		"poison": {"level": 0, "cd": 2.4, "timer": 0.0, "damage": 14.0, "radius": 65.0, "evolved": false},
		"axe": {"level": 0, "cd": 1.8, "timer": 0.0, "damage": 32.0, "count": 1, "evolved": false},
		"beam": {"level": 0, "cd": 3.2, "timer": 0.0, "damage": 65.0, "evolved": false}
	}

	match selected_class:
		"knight":
			player_max_hp = 160.0
			player_speed = 215.0
			armor = 4.0
			regen = 1.0
			weapons["orb"]["level"] = 2
			weapons["orb"]["count"] = 2
			player_sprite.modulate = Color("fde047")
		"ranger":
			player_max_hp = 95.0
			player_speed = 285.0
			crit_chance = 0.25
			weapons["wand"]["count"] = 2
			player_sprite.modulate = Color("86efac")
		"necro":
			player_max_hp = 105.0
			player_speed = 225.0
			weapons["nova"]["level"] = 1
			player_sprite.modulate = Color("c084fc")
		"berserk":
			player_max_hp = 130.0
			player_speed = 250.0
			lifesteal = 0.08
			damage_mult = 1.25
			weapons["axe"]["level"] = 1
			player_sprite.modulate = Color("f87171")
		"alchemist":
			player_max_hp = 110.0
			player_speed = 240.0
			regen = 1.4
			pickup_radius = 155.0
			weapons["poison"]["level"] = 1
			player_sprite.modulate = Color("4ade80")
		_:
			player_max_hp = 100.0
			player_speed = 235.0
			cooldown_mult = 0.85
			weapons["lightning"]["level"] = 1
			player_sprite.modulate = Color.WHITE

	player_hp = player_max_hp
	_spawn_initial_props()
	_play_sfx(260.0, 520.0, 0.22, "sine")
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE:
			_toggle_pause()
			return
		if is_game_over and event.keycode == KEY_R:
			_open_class_select()
			return
		if not is_paused and not is_game_over:
			if event.keycode in [KEY_SPACE, KEY_SHIFT]:
				_trigger_dash()

	# Обработка касаний экрана (виртуальный джойстик)
	if event is InputEventScreenTouch:
		if is_paused or is_game_over:
			joy_touch_index = -1
			joy_vector = Vector2.ZERO
			return
		if event.pressed:
			var half_w := get_viewport_rect().size.x * 0.55
			if event.position.x < half_w and joy_touch_index == -1:
				joy_touch_index = event.index
				joy_center = event.position
				joy_current = event.position
				joy_vector = Vector2.ZERO
		else:
			if event.index == joy_touch_index:
				joy_touch_index = -1
				joy_vector = Vector2.ZERO

	elif event is InputEventScreenDrag:
		if event.index == joy_touch_index:
			joy_current = event.position
			var diff := joy_current - joy_center
			if diff.length() > JOY_RADIUS:
				joy_current = joy_center + diff.normalized() * JOY_RADIUS
			joy_vector = (joy_current - joy_center) / JOY_RADIUS

func _trigger_dash() -> void:
	if is_paused or is_game_over or dash_cooldown > 0.0:
		return
	var move_vec := joy_vector
	if move_vec.length() < 0.1:
		move_vec = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if move_vec.length() < 0.1:
		move_vec = Vector2.LEFT if player_sprite.flip_h else Vector2.RIGHT
	dash_dir = move_vec.normalized()
	dash_duration = DASH_TIME
	dash_cooldown = DASH_MAX_CD
	_play_sfx(450.0, 180.0, 0.14, "sine")
	_spawn_floating_text(player.position, "РЫВОК!", Color("facc15"))

func _process(delta: float) -> void:
	touch_ui_control.queue_redraw()
	minimap_control.queue_redraw()
	if is_paused or is_game_over:
		queue_redraw()
		return

	game_time += delta
	player_hp = min(player_max_hp, player_hp + regen * delta)

	_update_player(delta)
	_update_allies(delta)
	_update_spawner(delta)
	_update_props(delta)
	_update_weapons(delta)
	_update_projectiles(delta)
	_update_enemy_projectiles(delta)
	_update_boomerangs(delta)
	_update_poison_pools(delta)
	_update_enemies(delta)
	_update_pickups(delta)
	_update_fx(delta)
	_update_camera(delta)
	_update_ui()
	_check_achievements()
	queue_redraw()

func _update_player(delta: float) -> void:
	if dash_cooldown > 0.0:
		dash_cooldown -= delta

	var input_vec := joy_vector
	if input_vec.length() < 0.1:
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): input_vec.x -= 1
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): input_vec.x += 1
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): input_vec.y -= 1
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): input_vec.y += 1
		input_vec = input_vec.normalized()

	if dash_duration > 0.0:
		dash_duration -= delta
		player.velocity = dash_dir * DASH_SPEED
		player_sprite.modulate.a = 0.55
		if randf() < 0.75:
			_spawn_particle(player.position, Vector2.ZERO, Color("38bdf8"), 8.0, 0.2)
	else:
		player.velocity = input_vec * player_speed
		player_sprite.modulate.a = 1.0

	if input_vec.x != 0:
		player_sprite.flip_h = input_vec.x < 0

	player.move_and_slide()
	var half := ARENA_SIZE / 2.0 - Vector2(24, 24)
	player.position = player.position.clamp(-half, half)
func _update_allies(delta: float) -> void:
	if selected_class == "necro":
		ally_spawn_timer -= delta
		if ally_spawn_timer <= 0.0 and allies.size() < 6:
			ally_spawn_timer = 5.5
			_spawn_ally(player.position + Vector2.RIGHT.rotated(randf() * TAU) * 40.0)

	for i in range(allies.size() - 1, -1, -1):
		var a := allies[i]
		a["life"] -= delta
		var node: Sprite2D = a["node"]
		var target = _get_nearest_enemy(node.position)
		if target != null:
			var dir: Vector2 = (target["node"].position - node.position).normalized()
			node.position += dir * 210.0 * delta
			node.flip_h = dir.x < 0
			if node.position.distance_to(target["node"].position) < target["radius"] + 16.0:
				_damage_enemy(target, 16.0 * damage_mult * delta * 4.0, dir * 50.0, false)
		else:
			node.position = node.position.move_toward(player.position, 160.0 * delta)

		if a["life"] <= 0.0:
			_burst_particles(node.position, Color("38bdf8"), 6)
			node.queue_free()
			allies.remove_at(i)

func _spawn_ally(pos: Vector2) -> void:
	var sp := Sprite2D.new()
	sp.texture = tex_ally
	sp.position = pos
	entity_layer.add_child(sp)
	allies.append({"node": sp, "life": 18.0})
	_burst_particles(pos, Color("c084fc"), 8)

func _update_spawner(delta: float) -> void:
	var difficulty := 1.0 + game_time / 42.0
	var interval := maxf(0.16, 1.1 / difficulty)
	spawn_timer += delta
	if spawn_timer >= interval:
		spawn_timer = 0.0
		var batch := 1 + int(game_time / 35.0)
		for i in range(batch):
			_spawn_enemy(false)

	var current_min := int(game_time / 60.0)
	if current_min > boss_spawned_minute:
		boss_spawned_minute = current_min
		_spawn_enemy(true)
		_play_sfx(120.0, 60.0, 0.35, "square")
		_spawn_floating_text(player.position + Vector2(0, -60), "ПОЯВИЛСЯ БОСС!", Color("ef4444"))
		shake_strength = 10.0

func _spawn_enemy(is_boss: bool) -> void:
	var angle := randf() * TAU
	var spawn_pos := player.position + Vector2.RIGHT.rotated(angle) * 700.0
	var half := ARENA_SIZE / 2.0 - Vector2(30, 30)
	spawn_pos = spawn_pos.clamp(-half, half)
	var sp := Sprite2D.new()
	sp.position = spawn_pos
	entity_layer.add_child(sp)
	var mult := 1.0 + game_time / 55.0
	var enemy_data := {}

	if is_boss:
		sp.texture = tex_boss
		enemy_data = {
			"node": sp, "hp": 520.0 * mult, "max_hp": 520.0 * mult, "speed": 98.0,
			"damage": 26.0, "xp": 40, "radius": 32.0, "is_boss": true,
			"flash": 0.0, "blood": Color("991b1b"), "type": "boss", "shoot_cd": 2.2
		}
	else:
		var r := randf()
		if r < 0.42:
			sp.texture = tex_slime
			enemy_data = {"node": sp, "hp": 24.0 * mult, "max_hp": 24.0 * mult, "speed": 95.0 + randf_range(-10, 15), "damage": 8.0 * mult, "xp": 2, "radius": 16.0, "is_boss": false, "flash": 0.0, "blood": Color("22c55e"), "type": "melee", "shoot_cd": 0.0}
		elif r < 0.65:
			sp.texture = tex_bat
			enemy_data = {"node": sp, "hp": 16.0 * mult, "max_hp": 16.0 * mult, "speed": 170.0 + randf_range(-10, 20), "damage": 6.0 * mult, "xp": 3, "radius": 15.0, "is_boss": false, "flash": 0.0, "blood": Color("7e22ce"), "type": "melee", "shoot_cd": 0.0}
		elif r < 0.82:
			sp.texture = tex_skeleton
			enemy_data = {"node": sp, "hp": 54.0 * mult, "max_hp": 54.0 * mult, "speed": 115.0, "damage": 14.0 * mult, "xp": 5, "radius": 18.0, "is_boss": false, "flash": 0.0, "blood": Color("e5e7eb"), "type": "melee", "shoot_cd": 0.0}
		elif r < 0.92:
			sp.texture = tex_ghost
			enemy_data = {"node": sp, "hp": 34.0 * mult, "max_hp": 34.0 * mult, "speed": 140.0, "damage": 11.0 * mult, "xp": 4, "radius": 16.0, "is_boss": false, "flash": 0.0, "blood": Color("38bdf8"), "type": "ghost", "shoot_cd": 0.0}
		else:
			sp.texture = tex_warlock
			enemy_data = {"node": sp, "hp": 42.0 * mult, "max_hp": 42.0 * mult, "speed": 85.0, "damage": 12.0 * mult, "xp": 6, "radius": 18.0, "is_boss": false, "flash": 0.0, "blood": Color("a855f7"), "type": "ranged", "shoot_cd": 2.4}
	enemies.append(enemy_data)
func _spawn_initial_props() -> void:
	for i in range(18):
		_spawn_random_prop()

func _spawn_random_prop() -> void:
	if props.size() >= 28:
		return
	var half := ARENA_SIZE / 2.0 - Vector2(120, 120)
	var pos := Vector2(randf_range(-half.x, half.x), randf_range(-half.y, half.y))
	if pos.distance_to(player.position) < 180.0:
		return

	var sp := Sprite2D.new()
	sp.position = pos
	pickup_layer.add_child(sp)

	var r := randf()
	var ptype := "vase"
	if r < 0.45:
		ptype = "vase"
		sp.texture = tex_vase
	elif r < 0.65:
		ptype = "chest"
		sp.texture = tex_chest
	elif r < 0.80:
		ptype = "shrine"
		sp.texture = tex_shrine
	elif r < 0.90:
		ptype = "magnet"
		sp.texture = tex_magnet
	else:
		ptype = "bomb"
		sp.texture = tex_bomb

	props.append({"node": sp, "type": ptype})

func _update_props(delta: float) -> void:
	prop_timer -= delta
	if prop_timer <= 0.0:
		prop_timer = 11.0
		_spawn_random_prop()

	var nearest_chest_pos := Vector2.ZERO
	var has_chest := false

	for i in range(props.size() - 1, -1, -1):
		var pr := props[i]
		var node: Sprite2D = pr["node"]
		var ptype: String = pr["type"]

		if ptype == "chest" and not has_chest:
			has_chest = true
			nearest_chest_pos = node.position

		if node.position.distance_to(player.position) < 34.0:
			_activate_prop(node.position, ptype)
			node.queue_free()
			props.remove_at(i)

	if has_chest:
		var diff := nearest_chest_pos - player.position
		if diff.length() > 340.0:
			chest_arrow.visible = true
			var center_scr := get_viewport_rect().size * 0.5
			chest_arrow.position = center_scr + diff.normalized() * 210.0
			chest_arrow.text = "СУНДУК [%dм]" % int(diff.length() / 32.0)
		else:
			chest_arrow.visible = false
	else:
		chest_arrow.visible = false

func _activate_prop(pos: Vector2, ptype: String) -> void:
	match ptype:
		"vase":
			_play_sfx(300.0, 140.0, 0.1, "noise")
			_burst_particles(pos, Color("b45309"), 8)
			if randf() < 0.45:
				_spawn_pickup(pos, "heart", 20)
			else:
				_spawn_pickup(pos, "gold", 6)
		"chest":
			_play_sfx(440.0, 880.0, 0.25, "sine")
			_burst_particles(pos, Color("facc15"), 15)
			score += 300
			_level_up(true)
		"shrine":
			_play_sfx(520.0, 780.0, 0.3, "sine")
			_burst_particles(pos, Color("a855f7"), 18)
			damage_mult += 0.12
			cooldown_mult *= 0.94
			_spawn_floating_text(pos, "АЛТАРЬ СИЛЫ: +12% УРОНА!", Color("c084fc"))
		"magnet":
			_play_sfx(600.0, 1100.0, 0.25, "sine")
			_spawn_floating_text(pos, "МАГНИТ ВСЕХ КРИСТАЛЛОВ!", Color("38bdf8"))
			for pk in pickups:
				pk["magnetized"] = true
		"bomb":
			_play_sfx(150.0, 40.0, 0.38, "noise")
			shake_strength = 16.0
			_spawn_floating_text(pos, "МЕГА-ВЗРЫВ!", Color("ef4444"))
			for e in enemies:
				if not e["is_boss"] and e["node"].position.distance_to(pos) < 850.0:
					e["hp"] = 0.0
					_damage_enemy(e, 9999.0, Vector2.ZERO, false)
func _update_weapons(delta: float) -> void:
	# 1. Магический жезл
	var wand: Dictionary = weapons["wand"]
	wand["timer"] -= delta
	if wand["timer"] <= 0.0 and enemies.size() > 0:
		wand["timer"] = wand["cd"] * cooldown_mult
		var nearest = _get_nearest_enemy(player.position)
		if nearest != null:
			_play_sfx(650.0, 320.0, 0.06, "square")
			var base_dir: Vector2 = (nearest["node"].position - player.position).normalized()
			var count: int = wand["count"]
			for i in range(count):
				var spread := (i - (count - 1) / 2.0) * 0.14
				_spawn_projectile(player.position, base_dir.rotated(spread) * wand["speed"], wand["damage"] * damage_mult, wand["evolved"])

	# 2. Огненные / Плазменные сферы
	var orb: Dictionary = weapons["orb"]
	if orb["level"] > 0:
		while orbs_nodes.size() < orb["count"]:
			var osp := Sprite2D.new()
			osp.texture = tex_orb
			if orb["evolved"]: osp.modulate = Color("38bdf8")
			fx_layer.add_child(osp)
			orbs_nodes.append(osp)
		orb["angle"] += orb["rot_speed"] * delta
		var rad: float = orb["radius"] * area_mult
		for i in range(orbs_nodes.size()):
			var a: float = orb["angle"] + (TAU / orbs_nodes.size()) * i
			var pos = player.position + Vector2.RIGHT.rotated(a) * rad
			orbs_nodes[i].position = pos
			for e in enemies:
				if pos.distance_to(e["node"].position) < e["radius"] + 15.0:
					_damage_enemy(e, orb["damage"] * damage_mult * delta * 5.5, (e["node"].position - player.position).normalized() * 80.0, false)

	# 3. Кольцо Новы
	var nova: Dictionary = weapons["nova"]
	if nova["level"] > 0:
		nova["timer"] -= delta
		if nova["timer"] <= 0.0:
			nova["timer"] = nova["cd"] * cooldown_mult
			var nrad: float = nova["radius"] * area_mult
			_play_sfx(180.0, 70.0, 0.18, "noise")
			lightning_lines.append({"type": "nova", "pos": player.position, "radius": nrad, "time": 0.25, "evo": nova["evolved"]})
			for e in enemies:
				if player.position.distance_to(e["node"].position) <= nrad + e["radius"]:
					_damage_enemy(e, nova["damage"] * damage_mult, (e["node"].position - player.position).normalized() * 260.0, true)

	# 4. Цепная молния
	var light: Dictionary = weapons["lightning"]
	if light["level"] > 0:
		light["timer"] -= delta
		if light["timer"] <= 0.0 and enemies.size() > 0:
			light["timer"] = light["cd"] * cooldown_mult
			_play_sfx(950.0, 220.0, 0.12, "noise")
			var hit_list: Array = []
			var curr_pos := player.position
			for c in range(light["chains"]):
				var target = _get_nearest_enemy_excluding(curr_pos, hit_list, 440.0 * area_mult)
				if target == null: break
				hit_list.append(target)
				lightning_lines.append({"type": "bolt", "from": curr_pos, "to": target["node"].position, "time": 0.18, "evo": light["evolved"]})
				curr_pos = target["node"].position
				_damage_enemy(target, light["damage"] * damage_mult, Vector2.ZERO, true)
	# 5. Ядовитая лужа (Алхимик)
	var pois: Dictionary = weapons["poison"]
	if pois["level"] > 0:
		pois["timer"] -= delta
		if pois["timer"] <= 0.0:
			pois["timer"] = pois["cd"] * cooldown_mult
			var p_pos := player.position
			var target = _get_nearest_enemy(player.position)
			if target != null:
				p_pos = target["node"].position
			_spawn_poison_pool(p_pos, pois["radius"] * area_mult, pois["damage"] * damage_mult, pois["evolved"])

	# 6. Бумеранг-топор (Берсерк)
	var axe: Dictionary = weapons["axe"]
	if axe["level"] > 0:
		axe["timer"] -= delta
		if axe["timer"] <= 0.0 and enemies.size() > 0:
			axe["timer"] = axe["cd"] * cooldown_mult
			var target = _get_nearest_enemy(player.position)
			if target != null:
				var base_dir: Vector2 = (target["node"].position - player.position).normalized()
				for i in range(axe["count"]):
					var ang = (i - (axe["count"] - 1) / 2.0) * 0.35
					_spawn_boomerang(player.position, base_dir.rotated(ang), axe["damage"] * damage_mult, axe["evolved"])

	# 7. Святой луч (орбитальный удар сверху)
	var beam: Dictionary = weapons["beam"]
	if beam["level"] > 0:
		beam["timer"] -= delta
		if beam["timer"] <= 0.0 and enemies.size() > 0:
			beam["timer"] = beam["cd"] * cooldown_mult
			var target = _get_nearest_enemy(player.position)
			if target != null:
				var bpos: Vector2 = target["node"].position
				_play_sfx(800.0, 400.0, 0.2, "sine")
				lightning_lines.append({"type": "beam", "pos": bpos, "time": 0.32, "evo": beam["evolved"]})
				var brad := (75.0 if beam["evolved"] else 48.0) * area_mult
				for e in enemies:
					if e["node"].position.distance_to(bpos) <= brad + e["radius"]:
						_damage_enemy(e, beam["damage"] * damage_mult, Vector2.ZERO, true)
func _spawn_projectile(pos: Vector2, vel: Vector2, dmg: float, evo: bool) -> void:
	var sp := Sprite2D.new()
	sp.texture = tex_bolt
	if evo:
		sp.modulate = Color("f43f5e")
		sp.scale = Vector2(1.5, 1.5)
	sp.position = pos
	fx_layer.add_child(sp)
	projectiles.append({"node": sp, "vel": vel, "damage": dmg, "life": 1.8, "pierce": 2 if evo else 0})

func _update_projectiles(delta: float) -> void:
	for i in range(projectiles.size() - 1, -1, -1):
		var p := projectiles[i]
		p["life"] -= delta
		p["node"].position += p["vel"] * delta
		var hit := false
		for e in enemies:
			if p["node"].position.distance_to(e["node"].position) < e["radius"] + 10.0:
				_damage_enemy(e, p["damage"], p["vel"].normalized() * 130.0, true)
				_burst_particles(p["node"].position, Color("38bdf8"), 4)
				if p["pierce"] > 0:
					p["pierce"] -= 1
				else:
					hit = true
				break
		if hit or p["life"] <= 0.0:
			p["node"].queue_free()
			projectiles.remove_at(i)

func _update_enemy_projectiles(delta: float) -> void:
	for i in range(enemy_projectiles.size() - 1, -1, -1):
		var ep := enemy_projectiles[i]
		ep["life"] -= delta
		ep["node"].position += ep["vel"] * delta
		if ep["node"].position.distance_to(player.position) < 18.0 and dash_duration <= 0.0:
			player_hp -= maxf(1.0, ep["damage"] - armor)
			_burst_particles(player.position, Color("ef4444"), 6)
			if player_hp <= 0.0:
				_trigger_game_over()
				return
			ep["life"] = 0.0
		if ep["life"] <= 0.0:
			ep["node"].queue_free()
			enemy_projectiles.remove_at(i)

func _spawn_boomerang(pos: Vector2, dir: Vector2, dmg: float, evo: bool) -> void:
	var sp := Sprite2D.new()
	sp.texture = tex_axe
	sp.position = pos
	if evo: sp.modulate = Color("facc15")
	fx_layer.add_child(sp)
	boomerangs.append({"node": sp, "dir": dir, "speed": 460.0, "dmg": dmg, "time": 0.0, "hit_cd": 0.0})

func _update_boomerangs(delta: float) -> void:
	for i in range(boomerangs.size() - 1, -1, -1):
		var bm := boomerangs[i]
		bm["time"] += delta
		bm["hit_cd"] -= delta
		var node: Sprite2D = bm["node"]
		node.rotation += 14.0 * delta
		var forward: Vector2 = bm["dir"] * (460.0 - bm["time"] * 420.0)
		var to_pl: Vector2 = (player.position - node.position).normalized() * (bm["time"] * 320.0)
		node.position += (forward + to_pl) * delta
		if bm["hit_cd"] <= 0.0:
			for e in enemies:
				if node.position.distance_to(e["node"].position) < e["radius"] + 18.0:
					_damage_enemy(e, bm["dmg"], bm["dir"] * 120.0, true)
					bm["hit_cd"] = 0.22
					break
		if bm["time"] > 2.2:
			node.queue_free()
			boomerangs.remove_at(i)

func _spawn_poison_pool(pos: Vector2, rad: float, dmg: float, evo: bool) -> void:
	var r := ColorRect.new()
	r.size = Vector2(rad * 2.0, rad * 2.0)
	r.position = pos - Vector2(rad, rad)
	r.color = Color(0.55, 0.1, 0.95, 0.35) if evo else Color(0.15, 0.85, 0.3, 0.35)
	decal_layer.add_child(r)
	poison_pools.append({"node": r, "pos": pos, "rad": rad, "dmg": dmg, "life": 4.2, "tick": 0.0})

func _update_poison_pools(delta: float) -> void:
	for i in range(poison_pools.size() - 1, -1, -1):
		var pp := poison_pools[i]
		pp["life"] -= delta
		pp["tick"] -= delta
		if pp["tick"] <= 0.0:
			pp["tick"] = 0.45
			for e in enemies:
				if e["node"].position.distance_to(pp["pos"]) <= pp["rad"] + e["radius"]:
					_damage_enemy(e, pp["dmg"], Vector2.ZERO, true)
		if pp["life"] <= 0.0:
			pp["node"].queue_free()
			poison_pools.remove_at(i)
func _update_enemies(delta: float) -> void:
	for i in range(enemies.size() - 1, -1, -1):
		var e := enemies[i]
		var node: Sprite2D = e["node"]
		if e["flash"] > 0.0:
			e["flash"] -= delta
			node.modulate = Color(3.0, 0.5, 0.5) if e["flash"] > 0.0 else Color.WHITE

		var to_player := player.position - node.position
		var dist := to_player.length()
		var etype: String = e["type"]

		if dist > 1.0:
			var dir := to_player / dist
			if etype == "ranged" and dist < 340.0:
				e["shoot_cd"] -= delta
				if e["shoot_cd"] <= 0.0:
					e["shoot_cd"] = 2.6
					_spawn_enemy_projectile(node.position, dir * 260.0, e["damage"])
			else:
				var spd: float = e["speed"]
				if etype == "ghost":
					spd *= (1.35 if sin(game_time * 4.0) > 0 else 0.7)
				node.position += dir * spd * delta
			node.flip_h = dir.x < 0

		if dist < e["radius"] + 14.0 and dash_duration <= 0.0:
			player_hp -= maxf(1.0, e["damage"] - armor) * delta * 2.2
			if player_hp <= 0.0:
				_trigger_game_over()
				return

func _spawn_enemy_projectile(pos: Vector2, vel: Vector2, dmg: float) -> void:
	var sp := Sprite2D.new()
	sp.texture = tex_enemy_bolt
	sp.position = pos
	fx_layer.add_child(sp)
	enemy_projectiles.append({"node": sp, "vel": vel, "damage": dmg, "life": 3.0})

func _damage_enemy(e: Dictionary, amount: float, knockback: Vector2, show_num: bool) -> void:
	var is_crit := randf() < crit_chance
	var final_dmg := amount * (2.0 if is_crit else 1.0)
	e["hp"] -= final_dmg
	e["flash"] = 0.08
	e["node"].position += knockback * 0.05

	if show_num:
		var txt := ("%d!" % int(final_dmg)) if is_crit else str(int(final_dmg))
		_spawn_floating_text(e["node"].position + Vector2(randf_range(-10, 10), -18), txt, Color("facc15") if is_crit else Color.WHITE)

	if e["hp"] <= 0.0:
		var idx := enemies.find(e)
		if idx != -1:
			var pos: Vector2 = e["node"].position
			var xp_val: int = e["xp"]
			var was_boss: bool = e["is_boss"]
			var b_col: Color = e["blood"]
			e["node"].queue_free()
			enemies.remove_at(idx)
			kills += 1
			total_kills_all_time += 1
			score += xp_val * 10

			if lifesteal > 0.0 and randf() < lifesteal:
				player_hp = min(player_max_hp, player_hp + 4.0)
				_spawn_floating_text(player.position, "+4 HP", Color("4ade80"))

			_burst_particles(pos, b_col, 14 if was_boss else 6)
			_spawn_decal(pos, b_col, 22.0 if was_boss else 10.0)
			if was_boss:
				shake_strength = 12.0
				_play_sfx(140.0, 45.0, 0.3, "noise")
				_spawn_pickup(pos, "heart", 40)
				_spawn_pickup(pos + Vector2(20, 0), "gold", xp_val)
			else:
				if randf() < 0.06: _spawn_pickup(pos, "heart", 20)
				else: _spawn_pickup(pos, "gold" if xp_val >= 5 else "blue", xp_val)
func _spawn_pickup(pos: Vector2, type: String, val: int) -> void:
	var sp := Sprite2D.new()
	sp.position = pos
	sp.texture = tex_gem_blue if type == "blue" else (tex_gem_gold if type == "gold" else tex_heart)
	pickup_layer.add_child(sp)
	pickups.append({"node": sp, "type": type, "val": val, "magnetized": false})

func _update_pickups(delta: float) -> void:
	for i in range(pickups.size() - 1, -1, -1):
		var pk := pickups[i]
		var node: Sprite2D = pk["node"]
		var d := node.position.distance_to(player.position)
		if d < pickup_radius or pk["magnetized"]:
			var spd := 680.0 if pk["magnetized"] else 440.0
			node.position = node.position.move_toward(player.position, spd * delta)
		if d < 22.0:
			if pk["type"] == "heart":
				player_hp = min(player_max_hp, player_hp + pk["val"])
				_play_sfx(520.0, 780.0, 0.12, "sine")
				_spawn_floating_text(player.position, "+%d HP" % pk["val"], Color("4ade80"))
			else:
				player_xp += pk["val"]
				score += pk["val"] * 5
				_play_sfx(700.0 + randf() * 150.0, 950.0, 0.05, "sine")
				if player_xp >= xp_to_next:
					_level_up(false)
			node.queue_free()
			pickups.remove_at(i)

func _level_up(from_chest: bool) -> void:
	if not from_chest:
		player_xp -= xp_to_next
		player_level += 1
		xp_to_next = int(xp_to_next * 1.35) + 4
	_play_sfx(330.0, 660.0, 0.25, "square")
	is_paused = true

	var pool: Array[Dictionary] = [
		{"id": "wand_up", "text": "Магический Жезл (Ур.%d): +Урон/Снаряд (Ур.5 = ПРОБИТИЕ)" % (weapons["wand"]["level"] + 1)},
		{"id": "orb_up", "text": "Огненные Сферы (Ур.%d): +1 Сфера (Ур.5 = ПЛАЗМА)" % (weapons["orb"]["level"] + 1)},
		{"id": "nova_up", "text": "Кольцо Новы (Ур.%d): +Радиус/Урон (Ур.5 = ИНФЕРНО)" % (weapons["nova"]["level"] + 1)},
		{"id": "light_up", "text": "Цепная Молния (Ур.%d): +1 Цель/Урон (Ур.5 = ШТОРМ)" % (weapons["lightning"]["level"] + 1)},
		{"id": "poison_up", "text": "Ядовитая Лужа (Ур.%d): Кислота по площади (Ур.5 = ЧУМА)" % (weapons["poison"]["level"] + 1)},
		{"id": "axe_up", "text": "Бумеранг-Топор (Ур.%d): +1 Топор (Ур.5 = ЗОЛОТОЙ)" % (weapons["axe"]["level"] + 1)},
		{"id": "beam_up", "text": "Святой Луч (Ур.%d): Удар с небес (Ур.5 = СУДНЫЙ ДЕНЬ)" % (weapons["beam"]["level"] + 1)},
		{"id": "max_hp", "text": "Живучесть: +35 Макс. HP и полное лечение"},
		{"id": "speed", "text": "Сапоги Ветра: +15% Скорость, +10% Крит и Магнит"},
		{"id": "tome", "text": "Древний Фолиант: +15% Урона, +15% Зоны и -8% КД"}
	]
	pool.shuffle()
	current_choices = pool.slice(0, 3)
	for i in range(3): upgrade_buttons[i].text = current_choices[i]["text"]
	levelup_panel.visible = true
func _on_upgrade_chosen(index: int) -> void:
	match current_choices[index]["id"]:
		"wand_up":
			weapons["wand"]["level"] += 1
			weapons["wand"]["damage"] *= 1.25
			if weapons["wand"]["level"] % 2 == 1: weapons["wand"]["count"] += 1
			if weapons["wand"]["level"] >= 5 and not weapons["wand"]["evolved"]:
				weapons["wand"]["evolved"] = true
				_spawn_floating_text(player.position, "ЭВОЛЮЦИЯ: АЛЫЕ СТРЕЛЫ!", Color("f43f5e"))
		"orb_up":
			weapons["orb"]["level"] += 1
			weapons["orb"]["count"] += 1
			weapons["orb"]["damage"] += 8.0
			if weapons["orb"]["level"] >= 5 and not weapons["orb"]["evolved"]:
				weapons["orb"]["evolved"] = true
				weapons["orb"]["rot_speed"] = 5.2
				for o in orbs_nodes: o.modulate = Color("38bdf8")
				_spawn_floating_text(player.position, "ЭВОЛЮЦИЯ: ПЛАЗМЕННЫЕ СФЕРЫ!", Color("38bdf8"))
		"nova_up":
			weapons["nova"]["level"] += 1
			weapons["nova"]["damage"] += 24.0
			weapons["nova"]["radius"] += 22.0
			if weapons["nova"]["level"] >= 5 and not weapons["nova"]["evolved"]:
				weapons["nova"]["evolved"] = true
				weapons["nova"]["cd"] = 1.4
				_spawn_floating_text(player.position, "ЭВОЛЮЦИЯ: ИНФЕРНО!", Color("fb923c"))
		"light_up":
			weapons["lightning"]["level"] += 1
			weapons["lightning"]["chains"] += 1
			weapons["lightning"]["damage"] += 22.0
			if weapons["lightning"]["level"] >= 5 and not weapons["lightning"]["evolved"]:
				weapons["lightning"]["evolved"] = true
				weapons["lightning"]["cd"] = 0.85
				_spawn_floating_text(player.position, "ЭВОЛЮЦИЯ: ГНЕВ НЕБЕС!", Color("a855f7"))
		"poison_up":
			weapons["poison"]["level"] += 1
			weapons["poison"]["damage"] += 10.0
			weapons["poison"]["radius"] += 16.0
			if weapons["poison"]["level"] >= 5: weapons["poison"]["evolved"] = true
		"axe_up":
			weapons["axe"]["level"] += 1
			weapons["axe"]["count"] += 1
			weapons["axe"]["damage"] += 14.0
			if weapons["axe"]["level"] >= 5: weapons["axe"]["evolved"] = true
		"beam_up":
			weapons["beam"]["level"] += 1
			weapons["beam"]["damage"] += 35.0
			if weapons["beam"]["level"] >= 5: weapons["beam"]["evolved"] = true
		"max_hp":
			player_max_hp += 35.0
			player_hp = player_max_hp
		"speed":
			player_speed *= 1.15
			crit_chance += 0.10
			pickup_radius += 30.0
		"tome":
			damage_mult += 0.15
			area_mult += 0.15
			cooldown_mult *= 0.92
	levelup_panel.visible = false
	is_paused = false

func _spawn_particle(pos: Vector2, vel: Vector2, col: Color, sz: float, life: float) -> void:
	var r := ColorRect.new()
	r.size = Vector2(sz, sz)
	r.position = pos - Vector2(sz, sz) * 0.5
	r.color = col
	fx_layer.add_child(r)
	particles.append({"node": r, "vel": vel, "time": life, "max_time": life})

func _burst_particles(pos: Vector2, col: Color, count: int) -> void:
	for i in range(count):
		var v := Vector2.RIGHT.rotated(randf() * TAU) * randf_range(50.0, 180.0)
		_spawn_particle(pos, v, col, randf_range(4.0, 8.0), randf_range(0.25, 0.45))

func _spawn_decal(pos: Vector2, col: Color, sz: float) -> void:
	if decals.size() > 140:
		var oldest = decals.pop_front()
		oldest["node"].queue_free()
	var r := ColorRect.new()
	r.size = Vector2(sz, sz * 0.7)
	r.position = pos - r.size * 0.5
	r.color = Color(col.r, col.g, col.b, 0.38)
	decal_layer.add_child(r)
	decals.append({"node": r, "time": 18.0})

func _spawn_floating_text(pos: Vector2, txt: String, col: Color) -> void:
	var lbl := Label.new()
	lbl.text = txt
	lbl.position = pos
	lbl.modulate = col
	lbl.add_theme_font_size_override("font_size", 15)
	fx_layer.add_child(lbl)
	floating_texts.append({"node": lbl, "time": 0.85})

func _update_fx(delta: float) -> void:
	for i in range(floating_texts.size() - 1, -1, -1):
		var ft := floating_texts[i]
		ft["time"] -= delta
		ft["node"].position.y -= 35.0 * delta
		ft["node"].modulate.a = clampf(ft["time"] * 2.0, 0.0, 1.0)
		if ft["time"] <= 0.0:
			ft["node"].queue_free()
			floating_texts.remove_at(i)
	for i in range(particles.size() - 1, -1, -1):
		var pt := particles[i]
		pt["time"] -= delta
		pt["node"].position += pt["vel"] * delta
		pt["node"].modulate.a = clampf(pt["time"] / pt["max_time"], 0.0, 1.0)
		if pt["time"] <= 0.0:
			pt["node"].queue_free()
			particles.remove_at(i)
	for i in range(decals.size() - 1, -1, -1):
		decals[i]["time"] -= delta
		if decals[i]["time"] <= 0.0:
			decals[i]["node"].queue_free()
			decals.remove_at(i)
	for i in range(lightning_lines.size() - 1, -1, -1):
		lightning_lines[i]["time"] -= delta
		if lightning_lines[i]["time"] <= 0.0:
			lightning_lines.remove_at(i)

func _draw() -> void:
	for fx in lightning_lines:
		if fx["type"] == "bolt":
			var col := Color("c084fc") if fx["evo"] else Color("7dd3fc")
			draw_line(fx["from"], fx["to"], col, 5.0 if fx["evo"] else 3.5)
			draw_line(fx["from"], fx["to"], Color.WHITE, 1.5)
		elif fx["type"] == "nova":
			var ncol := Color("f43f5e") if fx["evo"] else Color("fb923c")
			draw_arc(fx["pos"], fx["radius"], 0, TAU, 36, ncol, 6.0 if fx["evo"] else 4.0)
		elif fx["type"] == "beam":
			var bcol := Color("facc15") if fx["evo"] else Color(0.95, 0.98, 1.0, 0.85)
			draw_line(fx["pos"] + Vector2(0, -600), fx["pos"], bcol, 24.0 if fx["evo"] else 14.0)
			draw_circle(fx["pos"], 42.0 if fx["evo"] else 26.0, bcol)
func _draw_touch_joystick() -> void:
	if joy_touch_index != -1:
		touch_ui_control.draw_circle(joy_center, JOY_RADIUS, Color(1.0, 1.0, 1.0, 0.16))
		touch_ui_control.draw_arc(joy_center, JOY_RADIUS, 0, TAU, 32, Color(1.0, 1.0, 1.0, 0.45), 2.5)
		touch_ui_control.draw_circle(joy_current, 26.0, Color(0.22, 0.74, 0.97, 0.65))

func _draw_minimap() -> void:
	var sz := minimap_control.size
	minimap_control.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.05, 0.08, 0.1, 0.82), true)
	minimap_control.draw_rect(Rect2(Vector2.ZERO, sz), Color("475569"), false, 2.0)

	var scale_f := sz / ARENA_SIZE
	var center := sz * 0.5

	for pr in props:
		var ppos: Vector2 = center + pr["node"].position * scale_f
		var pcol := Color("facc15") if pr["type"] == "chest" else Color("a855f7")
		minimap_control.draw_circle(ppos, 2.5, pcol)

	for e in enemies:
		var epos: Vector2 = center + e["node"].position * scale_f
		minimap_control.draw_circle(epos, 3.5 if e["is_boss"] else 1.5, Color("ef4444"))

	var pl_pos: Vector2 = center + player.position * scale_f
	minimap_control.draw_circle(pl_pos, 3.5, Color("38bdf8"))

func _check_achievements() -> void:
	var checks := [
		["first_blood", kills >= 1, "АЧИВКА: Первая кровь!"],
		["slayer_100", kills >= 100, "АЧИВКА: Истребитель (100 врагов)!"],
		["survivor_2m", game_time >= 120.0, "АЧИВКА: Выживший (2 минуты)!"],
		["level_10", player_level >= 10, "АЧИВКА: Архимаг (10 Уровень)!"],
		["boss_killer", boss_spawned_minute >= 1 and kills >= 80, "АЧИВКА: Убийца Титанов!"]
	]
	for c in checks:
		if c[1] and not (c[0] in unlocked_achievements):
			unlocked_achievements.append(c[0])
			_play_sfx(550.0, 1100.0, 0.3, "sine")
			_spawn_floating_text(player.position + Vector2(0, -55), c[2], Color("facc15"))
			_save_game()

func _update_camera(delta: float) -> void:
	if shake_strength > 0.0:
		shake_strength = lerpf(shake_strength, 0.0, 10.0 * delta)
		camera.offset = Vector2(randf_range(-shake_strength, shake_strength), randf_range(-shake_strength, shake_strength))
	else:
		camera.offset = Vector2.ZERO

func _update_ui() -> void:
	var mins := int(game_time) / 60
	var secs := int(game_time) % 60
	stats_label.text = "УРОВЕНЬ: %d  |  ВРЕМЯ: %02d:%02d  |  УБИТО: %d  |  ОЧКИ: %d" % [player_level, mins, secs, kills, score]
	weapons_label.text = "Жезл:%d | Сферы:%d | Нова:%d | Молния:%d | Яд:%d | Топор:%d | Луч:%d" % [
		weapons["wand"]["level"], weapons["orb"]["level"], weapons["nova"]["level"],
		weapons["lightning"]["level"], weapons["poison"]["level"], weapons["axe"]["level"], weapons["beam"]["level"]
	]
	var bmins := int(best_time) / 60
	var bsecs := int(best_time) % 60
	records_label.text = "Рекорд: %d (%02d:%02d) | Ачивки: %d/5" % [best_score, bmins, bsecs, unlocked_achievements.size()]

	hp_bar.size.x = 220.0 * clampf(player_hp / player_max_hp, 0.0, 1.0)
	xp_bar.size.x = get_viewport_rect().size.x * clampf(float(player_xp) / float(xp_to_next), 0.0, 1.0)
	dash_bar.size.x = 220.0 * clampf(1.0 - (dash_cooldown / DASH_MAX_CD), 0.0, 1.0)
	mobile_dash_btn.disabled = dash_cooldown > 0.0

func _trigger_game_over() -> void:
	is_game_over = true
	joy_touch_index = -1
	joy_vector = Vector2.ZERO
	_play_sfx(200.0, 50.0, 0.4, "square")
	if score > best_score: best_score = score
	if game_time > best_time: best_time = game_time
	_save_game()

	var mins := int(game_time) / 60
	var secs := int(game_time) % 60
	gameover_label.text = "ВЫ ПАЛИ В БОЮ!\n\nВремя: %02d:%02d  |  Уровень: %d\nУбито врагов: %d  |  Счёт: %d\nЛучший рекорд: %d" % [
		mins, secs, player_level, kills, score, best_score
	]
	gameover_panel.visible = true

func _get_nearest_enemy(from_pos: Vector2):
	var best = null
	var best_d := INF
	for e in enemies:
		var d := from_pos.distance_squared_to(e["node"].position)
		if d < best_d:
			best_d = d
			best = e
	return best

func _get_nearest_enemy_excluding(from_pos: Vector2, excluded: Array, max_dist: float):
	var best = null
	var best_d := max_dist * max_dist
	for e in enemies:
		if e in excluded: continue
		var d := from_pos.distance_squared_to(e["node"].position)
		if d < best_d:
			best_d = d
			best = e
	return best
