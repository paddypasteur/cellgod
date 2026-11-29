class_name ModeMenu
extends CanvasLayer
## 选模式的简单选单（2026-11-29 开发者："给我设置一个简单的 UI……让我能单独体验每个敌人"）。
## Esc / 手柄 Start 打开或关上；打开时游戏暂停。手柄十字键上下选、A 确认；键盘方向键 + 回车，鼠标也能点。
## 选好之后重新加载场景，GameMode 的静态变量记着选了什么

var _panel: PanelContainer
var _count_label: Label
var _first: Button
var _was_paused: bool = false


func _ready() -> void:
    layer = 10
    process_mode = Node.PROCESS_MODE_ALWAYS
    var root := Control.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(root)
    _panel = PanelContainer.new()
    _panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    root.add_child(_panel)
    var box := VBoxContainer.new()
    box.add_theme_constant_override(&"separation", 8)
    _panel.add_child(box)
    var title := Label.new()
    title.text = "选模式（现在：%s）" % GameMode.describe()
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    box.add_child(title)
    _first = _button(box, "波次测试台（5 波，死了就结束）", func() -> void: _start("wave", GameMode.practice_kind))
    for kind: String in GameMode.KINDS:
        _button(box, "单练：%s" % GameMode.KIND_NAMES[kind], func() -> void: _start("practice", kind))
    var row := HBoxContainer.new()
    row.alignment = BoxContainer.ALIGNMENT_CENTER
    box.add_child(row)
    var lbl := Label.new()
    lbl.text = "单练每批几只："
    row.add_child(lbl)
    _button(row, " − ", func() -> void: _change_count(-1))
    _count_label = Label.new()
    _count_label.custom_minimum_size = Vector2(32, 0)
    _count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    row.add_child(_count_label)
    _button(row, " + ", func() -> void: _change_count(1))
    _button(box, "重开当前模式", func() -> void: _start(GameMode.mode, GameMode.practice_kind))
    _button(box, "关掉选单（Esc / Start）", close)
    _update_count()
    _panel.visible = false


func _button(parent: Node, text: String, action: Callable) -> Button:
    var b := Button.new()
    b.text = text
    b.focus_mode = Control.FOCUS_ALL
    b.pressed.connect(action)
    parent.add_child(b)
    return b


func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed(&"menu"):
        if _panel.visible:
            close()
        else:
            open()
        get_viewport().set_input_as_handled()


func open() -> void:
    _was_paused = get_tree().paused
    get_tree().paused = true
    _panel.visible = true
    # 面板在屏幕正中（尺寸要等内容排好才知道）
    _panel.reset_size()
    _panel.position = (_panel.get_viewport_rect().size - _panel.size) * 0.5
    _first.grab_focus()


func close() -> void:
    _panel.visible = false
    get_tree().paused = _was_paused


func is_open() -> bool:
    return _panel.visible


func _change_count(d: int) -> void:
    GameMode.practice_count = clampi(GameMode.practice_count + d, 1, 5)
    _update_count()


func _update_count() -> void:
    _count_label.text = str(GameMode.practice_count)


func _start(mode: String, kind: String) -> void:
    GameMode.mode = mode
    GameMode.practice_kind = kind
    get_tree().paused = false
    get_tree().reload_current_scene()
