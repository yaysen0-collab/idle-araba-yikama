extends SceneTree
func _init() -> void:
	var cfg: WashConfig = load("res://config/wash_config.tres")
	var c := IsoCar.new()
	c.setup(cfg, 1, "hatchback", "mavi", "sol_asagi")
	c.water_progress(0.5)
	var band := c.wheel_band()
	print("band=", band, " sweep=", c._sweep)
	var half := band.size.x * 0.5
	print("left=", c.visible_dirt_alpha(Rect2(band.position, Vector2(half, band.size.y))), " right=", c.visible_dirt_alpha(Rect2(band.position + Vector2(half, 0), Vector2(half, band.size.y))), " all=", c.visible_dirt_alpha())
	c.water_progress(-1.0)
	print("before rinse all=", c.visible_dirt_alpha())
	quit()
