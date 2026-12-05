class_name CrashTrace
## Startup breadcrumbs. Each stage is written to disk before it runs; if the game dies, the next
## launch finds the unfinished stage, starts in safe mode and shows the end of the previous log.

const PATH := "user://startup_trace.txt"


## The stage the previous launch died in, or "" if it ended cleanly.
static func previous() -> String:
	if not FileAccess.file_exists(PATH):
		return ""
	var s := FileAccess.get_file_as_string(PATH).strip_edges()
	return "" if s == "ok" or s == "" else s


## Seconds of play recorded in a heartbeat like "playing 42s near ...".
static func seconds_in(stage: String) -> int:
	var parts := stage.split(" ")
	return parts[1].trim_suffix("s").to_int() if parts.size() > 1 else 0


static func mark(stage: String) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(stage)
		f.close()
	if not stage.begins_with("playing "):
		print("[trace] ", stage)


## Last lines of the previous run's log (Godot keeps rotated logs in user://logs).
static func previous_log_tail(lines: int) -> String:
	var d := DirAccess.open("user://logs")
	if d == null:
		return ""
	var files := []
	for f in d.get_files():
		if f.ends_with(".log") and f != "godot.log":
			files.append(f)
	if files.is_empty():
		return ""
	files.sort()
	var text := FileAccess.get_file_as_string("user://logs/" + files[-1])
	var all := text.strip_edges().split("\n")
	var keep := []
	for l in all:
		var t := l.strip_edges()
		if t == "" or t.begins_with("at:") or t.begins_with("GDScript backtrace"):
			continue
		keep.append(t)
	return "\n".join(keep.slice(maxi(0, keep.size() - lines)))
