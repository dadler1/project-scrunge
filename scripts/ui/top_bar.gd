extends Panel
## [b]top_bar.gd[/b]: The bar along the top of every screen of a run outside combat (the door choice,
## every room): the controlled hero's HP, Mana, Stamina and coins on the left, their cantrips and the
## Bag on the right, all inside one panel. Screens connect `bag_pressed` to open the Bag.
##
## [b]Relationships:[/b] extends Panel; used by event_base.gd and path.gd; holds a HeroStrip and a
## BagButton.[br]
## [b]Functions:[/b] _ready, show_hero.

signal bag_pressed

const HeroStrip = preload("res://scripts/ui/hero_strip.gd")
const BagButton = preload("res://scripts/ui/bag_button.gd")
const RECT := Rect2(8, 4, 624, 26)  # 8 px from the screen's edges, like the room panel below it
const PAD := 4.0
const BAG := 22.0  # the Bag's size inside the bar

var _strip: HeroStrip


## [b]_ready[/b]() -> void[br]
## Places the bar and fills it: the hero's stats (cantrips at their right end), then the Bag.[br]
## [b]Inputs:[/b] none.[br]
## [b]Outputs:[/b] none.
func _ready() -> void:
	position = RECT.position
	size = RECT.size
	_strip = HeroStrip.new()
	_strip.position = Vector2(PAD + 2.0, 0)
	_strip.width = RECT.size.x - 2.0 * PAD - 2.0 - BAG - 8.0  # the cantrips end a little left of the Bag
	_strip.custom_minimum_size.y = RECT.size.y
	add_child(_strip)
	var bag := BagButton.new()
	bag.home = Rect2(RECT.size.x - PAD - BAG, (RECT.size.y - BAG) / 2.0, BAG, BAG)
	bag.pressed.connect(func(): bag_pressed.emit())
	add_child(bag)


## [b]show_hero[/b](id: int) -> void[br]
## Which of my heroes the bar follows.[br]
## [b]Inputs:[/b][br]
## - [param id] (int): the hero's id[br]
## [b]Outputs:[/b] none.
func show_hero(id: int) -> void:
	_strip.show_hero(id)
