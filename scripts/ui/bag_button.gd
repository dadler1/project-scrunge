extends TextureButton
## [b]bag_button.gd[/b]: The Bag: a clickable bag icon at the top-right of every screen of a run
## (inside the top bar out of combat). Hovering lights it up and opens it; clicking (or I) opens the
## Bag menu. Screens connect `pressed`.
##
## [b]Relationships:[/b] extends TextureButton; used by top_bar.gd (rooms and the door choice) and
## combat_ui.gd, which connect its pressed signal to open the Bag (inventory.gd).[br]
## [b]Functions:[/b] _ready.

const RECT := Rect2(608, 4, 24, 24)  # the top-right corner in combat, 8 px from the right edge
const HOVER_TINT := Color(1.3, 1.25, 1.1)

var home := RECT  # where it sits (the top bar puts it inside itself)


## [b]_ready[/b]() -> void[br]
## Places the bag (in its corner, or where `home` says), sets its closed and open sprites and the
## hover light.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _ready() -> void:
	position = home.position
	size = home.size
	ignore_texture_size = true
	stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	texture_normal = Art.sprite("hud_bag")
	texture_hover = Art.sprite("hud_bag_open")
	texture_pressed = texture_hover
	tooltip_text = "Bag (I)"
	focus_mode = FOCUS_NONE
	mouse_entered.connect(func(): self_modulate = HOVER_TINT)
	mouse_exited.connect(func(): self_modulate = Color.WHITE)
