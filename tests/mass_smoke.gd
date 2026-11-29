extends SceneTree
## 质量系统冒烟测试（无界面）。DESIGN《质量系统》：
##   质量从体型来（主角 = 1）；击退 ∝ m攻 /(m攻+m受)、后坐 ∝ m受 /(m攻+m受)，等质量时和冲击系统给的值一样；
##   同一刀砍重的（近战）它退得少、自己被弹得多，砍轻的（射手）反过来；
##   血量不随质量；体积变小后直线速度、机械伤害跟着变，出生时就是设计值；越大转得越慢
## 用法：godot --headless --path . -s tests/mass_smoke.gd

var _fails: int = 0
var _scene: Node
var _p: Player
var _melee: Enemy
var _shooter: Shooter
var _frame: int = 0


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
        if n.name != "EnemySide":
            n.remove_from_group(&"target")
            n.queue_free()
    _melee = enemies.get_node("EnemySide")
    _shooter = (load("res://scenes/shooter.tscn") as PackedScene).instantiate() as Shooter
    enemies.add_child(_shooter)


func _recoil_and_knock(target: Enemy) -> Array:
    _p.velocity = Vector3.ZERO
    target.velocity = Vector3.ZERO
    target._state = Enemy.State.APPROACH
    _p._attack_is_heavy = false
    _p._attack_hit_any = false
    _p._last_contact = target.global_position
    _p._deal_hit(target, Vector3.FORWARD)
    return [target.velocity.length(), _p.velocity.length()]


func _physics_process(_delta: float) -> bool:
    _frame += 1
    if _frame < 5:
        return false
    if _frame == 5:
        for e: Enemy in [_melee, _shooter]:
            e.set_physics_process(false)
            e.attack_cooldown_min = 999.0
        _check("主角质量 = 1", absf(_p.get_mass() - 1.0) < 0.001, "%.2f" % _p.get_mass())
        _check("近战比主角重（杆状身体）", _melee.get_mass() > 1.2, "%.2f" % _melee.get_mass())
        _check("射手比近战轻", _shooter.get_mass() < _melee.get_mass(), "%.2f" % _shooter.get_mass())
        _check("等质量时击退系数 = 1（和冲击系统给的值一样）", absf(Mass.push_factor(1.0, 1.0) - 1.0) < 0.0001)
        _check("推重 5 倍的东西：它只退 1/3，自己被弹 5/3", absf(Mass.push_factor(1.0, 5.0) - 2.0 / 6.0) < 0.001 and absf(Mass.push_factor(5.0, 1.0) - 10.0 / 6.0) < 0.001)
        var a: Array = _recoil_and_knock(_melee)
        var b: Array = _recoil_and_knock(_shooter)
        _check("同一刀：射手被打飞得比近战远", b[0] > a[0], "射手 %.1f / 近战 %.1f 米/秒" % [b[0], a[0]])
        _check("同一刀：砍近战自己被弹得比砍射手多", a[1] > b[1], "近战 %.1f / 射手 %.1f 米/秒" % [a[1], b[1]])
        _check("血量不随质量（近战 40、射手 20，都是设定值）", _melee.max_health == 40.0 and _shooter.max_health == 20.0)
        # 体积变小（模拟球菌掉球）：直线速度、机械伤害跟着变；出生时是设计值
        _check("出生时速度系数 = 1", absf(_melee._speed_scale() - 1.0) < 0.001)
        var turn_big: float = _melee.get_turn_rate()
        var mesh := _melee._mesh.mesh as CapsuleMesh
        mesh.radius *= 0.7
        mesh.height *= 0.7
        _check("变小后直线变慢（大 ≠ 慢的反面）", _melee._speed_scale() < 1.0, "%.2f" % _melee._speed_scale())
        _check("变小后转得更快（转动惯量随半径五次方）", _melee.get_turn_rate() > turn_big * 3.0, "%.1f → %.1f 弧度/秒" % [turn_big, _melee.get_turn_rate()])
        _check("变小后质量下降", _melee.get_mass() < _melee._design_mass * 0.5, "%.2f → %.2f" % [_melee._design_mass, _melee.get_mass()])
        print("结果：%s" % ("全部通过" if _fails == 0 else "%d 项失败" % _fails))
        return true
    return false
