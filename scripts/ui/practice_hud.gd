class_name PracticeHud
extends Control
## 单练模式的顶部一行：练的是什么、场上还剩几只、打倒了几只、怎么打开选单

var bench: PracticeBench


func _ready() -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
    queue_redraw()


func _draw() -> void:
    if bench == null:
        return
    var font: Font = ThemeDB.fallback_font
    var text: String = "%s    场上 %d 只    已打倒 %d 只    Esc / Start 打开选单" % [
        GameMode.describe(), bench.get_alive(), bench.get_kills()]
    var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20).x
    var pos := Vector2((size.x - tw) * 0.5, 34.0)
    draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, 6, Color(0, 0, 0, 0.8))
    draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 20, Color(1, 1, 1, 0.9))
