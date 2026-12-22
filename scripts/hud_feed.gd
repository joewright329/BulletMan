extends Control
## The kill feed, top left: newest at the bottom, each line on a soft dark band
## that fades out to the right. Names are in team colours (yours in gold), and a
## line about you gets an ember edge. hud.gd decides which lines show.

const Style := preload("res://scripts/hud_style.gd")
const ROW := 25.0
const SIZE := 15

var _rows: Array = []      # [[text, colour], ...] per line, plus whether it's about you
var _in := 0.0             # the newest line slides in


func _ready() -> void:
	position = Vector2(22, 18)
	size = Vector2(520, 160)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_lines(lines: Array[String], fresh: bool) -> void:
	_rows.clear()
	for line in lines:
		_rows.append([_parts(line), Net.local_name != "" and line.contains(Net.local_name)])
	if fresh:
		_in = 1.0
	queue_redraw()


func _process(delta: float) -> void:
	if _in > 0.0:
		_in = maxf(_in - delta * 6.0, 0.0)
		queue_redraw()


## Splits a line into names and the words between them.
func _parts(line: String) -> Array:
	var names := {}
	for id in Net.player_names:
		var c := Style.TEXT
		if Net.team_of(id) >= 0:
			c = Net.team_color(id).lerp(Color.WHITE, 0.35)
		elif str(Net.player_names[id]) == Net.local_name:
			c = Style.GOLD.lightened(0.2)
		names[str(Net.player_names[id])] = c
	var out: Array = []
	var rest := line
	while rest != "":
		var at := -1
		var who := ""
		for n in names:
			var i := rest.find(n) if n != "" else -1
			if i >= 0 and (at < 0 or i < at or (i == at and n.length() > who.length())):
				at = i
				who = n
		if at < 0:
			out.append([rest.strip_edges(), Color(Style.TEXT, 0.7 if not out.is_empty() else 1.0)])
			break
		if at > 0:
			out.append([rest.left(at).strip_edges(), Color(Style.TEXT, 0.7)])
		out.append([who, names[who]])
		rest = rest.substr(at + who.length()).strip_edges()
	return out


func _draw() -> void:
	var font := Style.num_font()
	for i in _rows.size():
		var last := i == _rows.size() - 1
		var x := -26.0 * _in * _in if last else 0.0
		var y := i * (ROW + 3.0)
		var w := 24.0
		for p in _rows[i][0]:
			w += font.get_string_size(str(p[0]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x + 7.0
		Style.strip(self, Rect2(x, y, w + 34.0, ROW), Color(0.05, 0.04, 0.035, 0.62), 0.0, 0.42)
		Style.bar(self, Vector2(x + 1.5, y), Vector2(x + 1.5, y + ROW), 3.0, Style.EMBER if _rows[i][1] else Color(Style.EDGE, 0.6))
		var tx := x + 13.0
		for p in _rows[i][0]:
			var c: Color = p[1]
			tx += Style.text(self, Vector2(tx, y + 18.5), str(p[0]).to_upper(), SIZE, Color(c, c.a * (1.0 - _in * 0.6 if last else 1.0))) + 7.0
