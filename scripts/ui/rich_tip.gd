extends Control
## [b]rich_tip.gd[/b]: Organized tooltips for items, gear, abilities and cantrips. Attach to any
## control with RichTip.attach(control, text). The text uses a small markup that still reads fine as
## plain text: first line "Name<TAB>Type" -> name on the left, type on the right "~text" a muted
## line (subtype, notes) "#Heading" a section heading (e.g. "#Abilities") "Label: text" the label is
## tinted (On Miss / On Success / On Perfect get their result colors) empty line a small gap.
##
## [b]Relationships:[/b] extends Control; attached to controls across the UI (combat_ui.gd,
## inventory.gd, shop_event.gd, lobby.gd, hero_strip.gd, draft_event.gd...); builds its tooltips
## from Art.rich text.[br]
## [b]Functions:[/b] attach, tile, _make_custom_tooltip, build, _line.

const WIDTH := 210.0
const LABEL_COLORS := {"On Miss": "ff8a80", "On Success": "7ee081", "On Perfect": "f1c40f"}


## [b]attach[/b](c: Control, text: String) -> void[br]
## Give a control an organized tooltip. Controls with their own script build it themselves (see
## inventory.gd's Slot) by returning RichTip.build(for_text) from _make_custom_tooltip.[br]
## [b]Inputs:[/b][br]
## - [param c] (Control): the control to give the tooltip[br]
## - [param text] (String): the tooltip (this script's markup)[br]
## [b]Outputs:[/b] none.
static func attach(c: Control, text: String) -> void:
	c.tooltip_text = text
	if c.get_script() == null:
		c.set_script(load("res://scripts/ui/rich_tip.gd"))


## [b]tile[/b](tex: Texture2D, caption: String, tip: String, min_size: Vector2) -> Button[br]
## An icon tile: a button with a big icon and a short caption under it, showing `tip` (RichTip
## markup) on hover. Callers connect `pressed` themselves.[br]
## [b]Inputs:[/b][br]
## - [param tex] (Texture2D): the icon[br]
## - [param caption] (String): the short text under it[br]
## - [param tip] (String): its tooltip (markup)[br]
## - [param min_size] (Vector2) (optional, default Vector2(64, 50)): the tile's size[br]
## [b]Outputs:[/b] Button: the tile button
static func tile(tex: Texture2D, caption: String, tip: String, min_size := Vector2(64, 50)) -> Button:
	var b := Button.new()
	b.icon = tex
	b.text = caption
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.custom_minimum_size = min_size  # never trimmed: groups of tiles are sized with Art.fit_buttons
	b.add_theme_font_size_override("font_size", 7)
	b.add_theme_constant_override("icon_max_width", 24)
	if tip != "":
		attach(b, tip)
	return b


## [b]_make_custom_tooltip[/b](for_text: String) -> Object[br]
## Godot's hook for this control's tooltip: builds the organized tooltip.[br]
## [b]Inputs:[/b][br]
## - [param for_text] (String): the tooltip text (this script's markup)[br]
## [b]Outputs:[/b] Object: the tooltip's content
func _make_custom_tooltip(for_text: String) -> Object:
	return build(for_text)


## [b]build[/b](text: String, width: Variant, inline: bool) -> Control[br]
## Lays out tooltip markup as a panel of labels. inline: shown on a screen rather than as a tooltip,
## so {mana} / {sta} become baubles; tooltips spell them out.[br]
## [b]Inputs:[/b][br]
## - [param text] (String): the markup[br]
## - [param width] (Variant) (optional, default WIDTH): how wide the lines wrap[br]
## - [param inline] (bool) (optional, default false): true when shown on screen rather than as a
##   tooltip[br]
## [b]Outputs:[/b] Control: the laid-out panel
static func build(text: String, width := WIDTH, inline := false) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	var lines := text.split("\n")
	for i in lines.size():
		var line: String = lines[i]
		if i == 0:
			var head := HBoxContainer.new()
			head.custom_minimum_size.x = width
			var parts := line.split("\t")
			var name_l := Art.label(parts[0], 9, Color("f1c40f"))
			name_l.size_flags_horizontal = SIZE_EXPAND_FILL
			head.add_child(name_l)
			if parts.size() > 1:
				head.add_child(Art.label(parts[1], 8, Color("b0a8e0")))
			box.add_child(head)
		elif line == "":
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(0, 3)
			box.add_child(gap)
		elif line.begins_with("#"):
			box.add_child(Art.label(line.substr(1), 8, Color("d08cff")))
		else:
			box.add_child(_line(line, width, inline))
	return box


## [b]_line[/b](line: String, width: float, inline: bool) -> RichTextLabel[br]
## One line of the markup as a label: muted for "~", its "Label:" part tinted, keyword colours
## applied.[br]
## [b]Inputs:[/b][br]
## - [param line] (String): the markup line[br]
## - [param width] (float): how wide it wraps[br]
## - [param inline] (bool) (optional, default false): true to show icons, false to spell them
##   out[br]
## [b]Outputs:[/b] RichTextLabel: the label
static func _line(line: String, width: float, inline := false) -> RichTextLabel:
	var muted := line.begins_with("~")
	if muted:
		line = line.substr(1)
	line = line.replace("[", "[lb]")
	var colon := line.find(": ")
	if not muted and colon > 0 and colon < 14:
		var label := line.left(colon)
		line = "[color=#%s]%s:[/color]%s" % [LABEL_COLORS.get(label, "b0a8e0"), label, line.substr(colon + 1)]
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.custom_minimum_size.x = width
	l.add_theme_font_size_override("normal_font_size", 7 if muted else 8)
	l.add_theme_color_override("default_color", Color("8a80c0") if muted else Color("eeeaff"))
	l.mouse_filter = MOUSE_FILTER_IGNORE
	l.text = Art.rich(line) if inline else Art.keywords(Art.words(line))
	return l
