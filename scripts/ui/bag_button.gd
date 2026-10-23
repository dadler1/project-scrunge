extends TextureButton
## The Bag: a clickable bag icon in the top-right corner of every screen of a run. Hovering
## lights it up and opens it; clicking (or I) opens the Bag menu. Screens connect `pressed`.

const RECT := Rect2(612, 4, 24, 24)  # the same corner on every screen
const HOVER_TINT := Color(1.3, 1.25, 1.1)


func _ready() -> void:
	position = RECT.position
	size = RECT.size
	ignore_texture_size = true
	stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	texture_normal = Art.sprite("hud_bag")
	texture_hover = Art.sprite("hud_bag_open")
	texture_pressed = texture_hover
	tooltip_text = "Bag (I)"
	focus_mode = FOCUS_NONE
	mouse_entered.connect(func(): self_modulate = HOVER_TINT)
	mouse_exited.connect(func(): self_modulate = Color.WHITE)
