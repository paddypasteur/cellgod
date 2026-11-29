extends SceneTree
## 球菌群体（第一步）冒烟测试（无界面）。DESIGN《第三种敌人：球菌群体》：
##   出生时很重（质量从体型来）；挨打掉球菌、整坨变小 → 质量下降 → 同样一刀把它打得更远；
##   压扁 → 旋转：玩家在盘面里被扫到（记成 spin），离开盘面（上下）就躲开
## 用法：godot --headless --path . -s tests/coccus_smoke.gd

var _fails: int = 0
var _scene: Node
var _p: Player
var _c: Coccus
var _frame: int = 0
var _stage: int = 0
var _sources: Array[String] = []
var _hp_mark: float = 0.0
var _min_thick: float = 1.0


func _check(label: String, ok: bool, detail: String = "") -> void:
    print(("PASS " if ok else "FAIL ") + label + " " + detail)
    if not ok:
        _fails += 1


func _initialize() -> void:
    _scene = (load("res://scenes/arena.tscn") as PackedScene).instantiate()
    _scene.set("wave_mode", false)
    _scene.get_node("PlaytestLogger").set("enabled", false)
    root.add_child(_scene)
    _p = _scene.get_node("Player")
    var enemies: Node = _scene.get_node("Enemies")
    for n: Node in enemies.get_children():
        n.remove_from_group(&"target")
        n.queue_free()
    _c = (load("res://scenes/coccus.tscn") as PackedScene).instantiate() as Coccus
    enemies.add_child(_c)
    _c.position = Vector3(0.0, 0.0, -3.5)
    _p.health_changed.connect(func(_h: float, _m: float) -> void: _sources.append(_p.last_damage_source))


func _knock_from_light_hit() -> float:
    var t := HitTier.make("轻", 1.0)
    return t.get_knockback() * Mass.push_factor(_p.get_mass(), _c.get_mass())


func _physics_process(_delta: float) -> bool:
    _frame += 1
    _p.velocity = Vector3.ZERO
    if _frame < 5:
        return false
    match _stage:
        0:
            _check("出生时很重（体型大）", _c.get_mass() > 10.0, "质量 %.1f" % _c.get_mass())
            _check("出生时 18 个球菌", _c._alive_balls == 18)
            var knock_full: float = _knock_from_light_hit()
            var mass_full: float = _c.get_mass()
            var r_full: float = _c._radius
            # 打掉大半血
            for i: int in 10:
                _c.take_hit(0.0, Vector3.FORWARD)
            _check("挨打掉球菌", _c._alive_balls < 18, "剩 %d 个" % _c._alive_balls)
            _check("整坨变小", _c._radius < r_full, "%.2f → %.2f 米" % [r_full, _c._radius])
            _check("质量跟着下降", _c.get_mass() < mass_full * 0.8, "%.1f → %.1f" % [mass_full, _c.get_mass()])
            _check("同样一刀，变小后把它打得更远（一行特殊代码都没有，全靠质量系统）", _knock_from_light_hit() > knock_full,
                "%.2f → %.2f 米/秒" % [knock_full, _knock_from_light_hit()])
            _c.health = _c.max_health
            # 刚才那 10 下把它打飞了，速度清零、放回原位再测旋转
            _c.velocity = Vector3.ZERO
            _c.global_position = Vector3(0.0, 0.0, -2.6)
            _c._state = Enemy.State.APPROACH
            _c._cooldown = 0.0
            _stage = 1
        1:
            # 玩家待在原地（多半在盘面里），等它转一圈
            _p.global_position = Vector3.ZERO
            if _c._state == Enemy.State.WINDUP:
                var thick: float = _c._visual.basis.get_scale().y
                _min_thick = minf(_min_thick, thick)
            if _c._state == Enemy.State.RECOVER:
                _check("前摇时压扁了（厚度变薄）", _min_thick < 0.6, "最薄 %.2f 倍" % _min_thick)
                _check("玩家在盘面里 → 被扫到，记成 spin", _sources.has("spin"), str(_sources))
                _sources.clear()
                _stage = 2
            if _frame > 1500:
                _check("第一圈在时限内转完", false)
                _stage = 9
        2:
            _p.global_position = Vector3.ZERO
            if _c._state == Enemy.State.ATTACK:
                # 转起来的那一刻离开盘面（往盘面法线方向挪 2.5 米）
                _p.global_position = _c.global_position + (_p.global_position - _c.global_position) + _c._plane_normal * 2.5
                _stage = 3
            if _frame > 3000:
                _check("第二圈在时限内开始", false)
                _stage = 9
        3:
            if _c._state == Enemy.State.ATTACK:
                _p.global_position = Vector3.ZERO + _c._plane_normal * 2.5
            else:
                _check("离开盘面（上下）就躲开", not _sources.has("spin"), str(_sources))
                _stage = 9
        9:
            print("结果：%s" % ("全部通过" if _fails == 0 else "%d 项失败" % _fails))
            return true
    return false
