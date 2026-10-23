extends Control
## Organized tooltips for items, gear, abilities and cantrips. Attach to any control with
## RichTip.attach(control, text). The text uses a small markup that still reads fine as plain text:
##   first line      "Name<TAB>Type"  -> name on the left, type on the right
##   "~text"         a muted line (subtype, notes)
##   "#Heading"      a section heading (e.g. "#Abilities")
##   "Label: text"   the label is tinted (On Miss / On Success / On Perfect get their result colors)
##   empty line      a small gap

const WIDTH := 210.0
const LABEL_COLORS := {"On Miss": "ff8a80", "On Success": "7ee081", "On Perfect": "f1c40f"}


## Give a control an organized tooltip. Controls with their own script build it themselves
## (see inventory.gd's Slot) by returning RichTip.build(for_text) from _make_custom_tooltip.
static func attach(c: Control, text: String) -> void:
	c.tooltip_text = text
	if c.get_script() == null:
		c.set_script(load("res://scripts/ui/rich_tip.gd"))


## An icon tile: a button with a big icon and a short caption under it, showing `tip` (RichTip
## markup) on hover. Callers connect `pressed` themselves.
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


func _make_custom_tooltip(for_text: String) -> Object:
	return build(for_text)


## inline: shown on a screen rather than as a tooltip, so {mana} / {sta} become baubles; tooltips
## spell them out ("Mana").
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
