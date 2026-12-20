extends SceneTree
# Print a generated level as text.
#
#   godot --headless -s tools/level_dump.gd -- "Brine Cells" 3 12345
#
# Arguments: dungeon name, level 1 to 4, and seed. The seed is the one
# Layout.make receives; a campaign passes world_seed + outing * 100003.

const Layout = preload("res://scripts/layout.gd")


func _initialize():
	var args = OS.get_cmdline_user_args()
	var place = args[0] if args.size() > 0 else "Brine Cells"
	var level = int(args[1]) if args.size() > 1 else 1
	var seed = int(args[2]) if args.size() > 2 else 1
	if place not in Layout.Dungeons.ALL or level < 1 or level >= Layout.FLOORS:
		push_error("Usage: -- \"<dungeon>\" <level 1-%d> <seed>" % (Layout.FLOORS - 1))
		quit(1)
		return
	var f = Layout.make(seed, place, level - 1)
	if f.is_empty():
		quit(1)
		return
	print(Layout.dump(f))
	var trouble = Layout.problems(f)
	for line in trouble:
		print("PROBLEM ", line)
	quit(1 if trouble else 0)
