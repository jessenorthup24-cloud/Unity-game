class_name ExitInfo
## Asks Android (11+) why the app's previous run ended: Java crash, native crash, out of memory,
## not responding... For native crashes it also reads the system tombstone (a protobuf) and pulls
## out the signal, the crashing thread's backtrace and the last log lines, so the crash report
## screen can show what actually went wrong. Everything is guarded: on other platforms, or if any
## Java call fails, it returns "".

const REASONS := {
	0: "unknown", 1: "app exited itself", 2: "killed by a signal", 3: "out of memory (low memory killer)",
	4: "CRASH (Java exception)", 5: "CRASH (native code)", 6: "ANR: app not responding",
	7: "initialization failure", 8: "permission change", 9: "excessive resource use",
	10: "user requested", 11: "user stopped", 12: "dependency died", 13: "other",
	14: "freezer", 15: "package state change", 16: "package updated",
}


static func previous_exit() -> String:
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return ""
	var rt: Object = Engine.get_singleton("AndroidRuntime")
	var act = rt.call("getActivity")
	if act == null:
		return ""
	var am = act.call("getSystemService", "activity")
	var pkg = act.call("getPackageName")
	if am == null or pkg == null:
		return ""
	var list = am.call("getHistoricalProcessExitReasons", pkg, 0, 1)
	if list == null or int(list.call("size")) == 0:
		return ""
	var info = list.call("get", 0)
	if info == null:
		return ""
	var reason := int(info.call("getReason"))
	var out := "System says: %s" % REASONS.get(reason, str(reason))
	var desc = info.call("getDescription")
	if desc != null and str(desc) != "":
		out += " (%s)" % str(desc)
	out += "\nstatus %d, memory pss %d MB, rss %d MB" % [int(info.call("getStatus")),
		int(info.call("getPss")) / 1024, int(info.call("getRss")) / 1024]
	if reason == 5 or reason == 6:
		var stream = info.call("getTraceInputStream")
		if stream != null:
			var bytes = stream.call("readAllBytes")
			stream.call("close")
			if bytes is PackedByteArray and bytes.size() > 0:
				out += "\n" + (_tombstone(bytes) if reason == 5 else _anr(bytes))
	return out


# ------------------------------------------------------------------ ANR traces (plain text)
static func _anr(b: PackedByteArray) -> String:
	var t := b.get_string_from_utf8()
	var i := t.find("\"main\"")
	if i < 0:
		return t.substr(0, 1200)
	return t.substr(i, 1200)


# ------------------------------------------------------------------ tombstone (protobuf)
static func _tombstone(b: PackedByteArray) -> String:
	var top := _fields(b, 0, b.size())
	var crash_tid := 0
	var sig := ""
	var abort := ""
	var uptime := 0
	var cause := ""
	var threads := {}
	var logs: Array[String] = []
	for f in top:
		match f[0]:
			6:
				crash_tid = f[2]
			20:
				uptime = f[2]
			14:
				abort = _str(b, f)
			10:
				var name := ""
				var code := ""
				var addr := -1
				for g in _fields(b, f[2], f[3]):
					if g[0] == 2:
						name = _str(b, g)
					elif g[0] == 4:
						code = _str(b, g)
					elif g[0] == 9:
						addr = g[2]
				sig = "%s %s%s" % [name, code, (" fault addr 0x%x" % addr) if addr >= 0 else ""]
			15:
				for g in _fields(b, f[2], f[3]):
					if g[0] == 1 and cause == "":
						cause = _str(b, g)
			16:
				var tid := 0
				var th := {}
				for g in _fields(b, f[2], f[3]):
					if g[0] == 1:
						tid = g[2]
					elif g[0] == 2:
						th = _thread(b, g[2], g[3])
				threads[tid] = th
			18:
				for g in _fields(b, f[2], f[3]):
					if g[0] != 2:
						continue
					var pri := 0
					var tag := ""
					var msg := ""
					for h in _fields(b, g[2], g[3]):
						if h[0] == 4:
							pri = h[2]
						elif h[0] == 5:
							tag = _str(b, h)
						elif h[0] == 6:
							msg = _str(b, h)
					if pri >= 5 or tag.to_lower().contains("godot"):
						logs.append("%s %s: %s" % ["??VDIWEF"[clampi(pri, 0, 7)], tag, msg.strip_edges().substr(0, 160)])
	var out := "%s after %ds%s" % [sig, uptime, ("\nabort: " + abort) if abort != "" else ""]
	if cause != "":
		out += "\ncause: " + cause
	var th: Dictionary = threads.get(crash_tid, {})
	out += "\nthread \"%s\":" % th.get("name", "?")
	var frames: Array = th.get("frames", [])
	for k in mini(frames.size(), 14):
		out += "\n  #%02d %s" % [k, frames[k]]
	if not logs.is_empty():
		out += "\nlast log lines:"
		for k in range(maxi(0, logs.size() - 10), logs.size()):
			out += "\n  " + logs[k]
	return out


static func _thread(b: PackedByteArray, from: int, to: int) -> Dictionary:
	var th := {"name": "", "frames": []}
	for f in _fields(b, from, to):
		if f[0] == 2:
			th.name = _str(b, f)
		elif f[0] == 4:
			var rel := 0
			var fn := ""
			var off := 0
			var file := ""
			for g in _fields(b, f[2], f[3]):
				match g[0]:
					1:
						rel = g[2]
					4:
						fn = _str(b, g)
					5:
						off = g[2]
					6:
						file = _str(b, g).get_file()
			th.frames.append("%s +0x%x%s" % [file, rel, (" (%s+%d)" % [fn, off]) if fn != "" else ""])
	return th


## Decodes one message level: [field, wire type, value or start, end] per field.
static func _fields(b: PackedByteArray, from: int, to: int) -> Array:
	var out := []
	var p := [from]
	while p[0] < to:
		var key := _varint(b, p, to)
		if key < 0:
			break
		var field := key >> 3
		var wire := key & 7
		match wire:
			0:
				out.append([field, 0, _varint(b, p, to)])
			1:
				var v := 0
				for k in 8:
					if p[0] + k < to:
						v |= int(b[p[0] + k]) << (8 * k)
				p[0] += 8
				out.append([field, 1, v])
			2:
				var n := _varint(b, p, to)
				if n < 0 or p[0] + n > to:
					break
				out.append([field, 2, p[0], p[0] + n])
				p[0] += n
			5:
				var v := 0
				for k in 4:
					if p[0] + k < to:
						v |= int(b[p[0] + k]) << (8 * k)
				p[0] += 4
				out.append([field, 5, v])
			_:
				break
	return out


static func _varint(b: PackedByteArray, p: Array, to: int) -> int:
	var v := 0
	var shift := 0
	while p[0] < to and shift < 64:
		var c := int(b[p[0]])
		p[0] += 1
		v |= (c & 0x7f) << shift
		if c < 0x80:
			return v
		shift += 7
	return -1


static func _str(b: PackedByteArray, f: Array) -> String:
	if f[1] != 2:
		return ""
	return b.slice(f[2], f[3]).get_string_from_utf8()
