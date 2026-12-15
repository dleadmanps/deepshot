extends RefCounted
## Sprite sheets exported from Aseprite. Sources live in art/*.aseprite (edit them there), then
## tools/art/export.sh writes assets/sprites/<name>.png + .json, which this loads.
## Art direction (references/): chunky outlined pixel art, dark metal, neon accents.

var tex: Texture2D
var frames: Array[Rect2] = []
var durations: Array[float] = []
var tags := {}   # name -> Vector2i(from, to), 0-based inclusive
var size := Vector2.ZERO


static func load_sheet(name: String) -> RefCounted:
	var s = new()
	s.tex = load("res://assets/sprites/%s.png" % name)
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprites/%s.json" % name))
	for f in data.frames:
		var r: Dictionary = f.frame
		s.frames.append(Rect2(r.x, r.y, r.w, r.h))
		s.durations.append(f.duration / 1000.0)
	for tg in data.meta.get("frameTags", []):
		s.tags[tg.name] = Vector2i(tg.from, tg.to)
	s.size = s.frames[0].size
	return s


## The frame of `tag` shown `time` seconds into a looping animation.
func frame_at(tag: String, time: float) -> int:
	var span: Vector2i = tags.get(tag, Vector2i(0, frames.size() - 1))
	var total := 0.0
	for i in range(span.x, span.y + 1):
		total += durations[i]
	var k := fmod(maxf(time, 0.0), total)
	for i in range(span.x, span.y + 1):
		k -= durations[i]
		if k < 0.0:
			return i
	return span.y


## Draws frame `i` with its top-left at `at` (in the canvas item's current transform).
func draw(ci: CanvasItem, i: int, at: Vector2, mod := Color.WHITE) -> void:
	ci.draw_texture_rect_region(tex, Rect2(at, frames[i].size), frames[i], mod)
