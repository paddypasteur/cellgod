extends SceneTree
## 单练模式 + 选单的冒烟测试（无界面）：
##   单练刷选定的敌人种类和数量；全打倒后自动再刷一批；玩家倒下满血继续、不暂停；
##   选单打开时游戏暂停、关上恢复
## 用法：godot --headless --path . -s tests/practice_smoke.gd

var _fails: int = 0
var _scene: Node
var _p: Player
var _bench: PracticeBench
var _menu: ModeMenu
var _frame: int = 0
var _stage: int = 0
var _t0: int = 0


func _check(label: String, ok: bool, detail: String = "") -> void:
    print(("PASS " if ok else "FAIL ") + label + " " + detail)
    if not ok:
        _fails += 1


func _initialize() -> void:
    GameMode.mode = "practice"
    GameMode.practice_kind = "shooter"
    GameMode.practice_count = 2
    _scene = (load("res://scenes/arena.tscn") as PackedScene).instantiate()
    _scene.get_node("PlaytestLogger").set("enabled", false)
    root.add_child(_scene)
    _p = _scene.get_node("Player")


func _shooters() -> Array[Shooter]:
    var out: Array[Shooter] = []
    for n: Node in _scene.get_node("Enemies").get_children():
        var s := n as Shooter
        if s != null and not s.is_queued_for_deletion() and s._state != Enemy.State.DEAD:
            out.append(s)
    return out


func _process(_delta: float) -> bool:
    _frame += 1
    if _bench == null:
        _bench = _scene.get_node_or_null("PracticeBench")
        _menu = null
        for c: Node in _scene.get_children():
            if c is ModeMenu:
                _menu = c
        if _bench != null:
            _check("单练模式：没有波次测试台", _scene.get_node_or_null("WaveBench") == null)
            _bench.respawn_delay = 0.3
        return false
    match _stage:
        0:
            if _shooters().size() == 2:
                _check("单练刷出选定的种类和数量（射手 × 2）", true)
                for s: Shooter in _shooters():
                    s.take_hit(1.0, Vector3.FORWARD)
                    s.take_hit(1.0, Vector3.FORWARD)
                _t0 = _frame
                _stage = 1
            elif _frame > 600:
                _check("单练刷出选定的种类和数量（射手 × 2）", false, "%d 只" % _shooters().size())
                _stage = 9
        1:
            if _frame - _t0 > 5 and _shooters().size() == 2:
                _check("全打倒后自动再刷一批", true)
                _check("打倒数记上了", _bench.get_kills() == 2, "%d" % _bench.get_kills())
                _p.take_damage(10000.0, Vector3.ZERO)
                _stage = 2
                _t0 = _frame
            elif _frame - _t0 > 600:
                _check("全打倒后自动再刷一批", false)
                _stage = 9
        2:
            if _frame - _t0 == 3:
                _check("单练里倒下：满血继续、不暂停", _p.health == _p.max_health and not paused, "血 %.0f 暂停 %s" % [_p.health, paused])
                _menu.open()
                _check("选单打开时游戏暂停", paused and _menu.is_open())
                _menu.close()
                _check("选单关上后恢复", not paused and not _menu.is_open())
                _stage = 9
        9:
            GameMode.mode = "wave"
            print("结果：%s" % ("全部通过" if _fails == 0 else "%d 项失败" % _fails))
            return true
    return false
