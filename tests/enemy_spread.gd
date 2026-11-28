extends SceneTree
## 敌人占住球面的统计（无界面）：最坏情况——6 只敌人全刷在玩家正前方。跑 10 秒，
## 看它们散开没有：在镜头视野里（正前方 45° 以内）的有几只、两两之间最小夹角、上下各有几只。
## 中途让玩家转身 180°，检查它们不会跟着转到眼前。
## 用法：godot --headless --path . -s tests/enemy_spread.gd

const COUNT: int = 6

var _fails: int = 0
var _scene: Node
var _p: Player
var _cam: FollowCamera
var _enemies: Array[Enemy] = []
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
    _cam = _scene.get_node("FollowCamera")
    for n: Node in _scene.get_node("Enemies").get_children():
        n.remove_from_group(&"target")
        n.queue_free()
    var scene_enemy: PackedScene = load("res://scenes/enemy.tscn")
    for i: int in COUNT:
        var e := scene_enemy.instantiate() as Enemy
        # 只看站位：不让它们出手
        e.attack_cooldown_min = 999.0
        e.attack_cooldown_max = 999.0
        _scene.get_node("Enemies").add_child(e)
        # 全挤在正前方一小片里
        # 场景树要到第一帧才开始跑，这时只能设 position（Enemies 在原点，等于世界坐标）
        e.position = Vector3(randf_range(-1.5, 1.5), randf_range(-1.0, 1.0), -6.0)
        _enemies.append(e)


func _stats() -> Dictionary:
    var fwd: Vector3 = -_cam.global_basis.z
    var in_view: int = 0
    var up: int = 0
    var down: int = 0
    var min_angle: float = 180.0
    for i: int in _enemies.size():
        var d: Vector3 = (_enemies[i].global_position - _p.global_position).normalized()
        if d.angle_to(fwd) < deg_to_rad(45.0):
            in_view += 1
        if d.y > 0.35:
            up += 1
        elif d.y < -0.35:
            down += 1
        for j: int in range(i + 1, _enemies.size()):
            var d2: Vector3 = (_enemies[j].global_position - _p.global_position).normalized()
            min_angle = minf(min_angle, rad_to_deg(d.angle_to(d2)))
    return {"in_view": in_view, "min_angle": min_angle, "up": up, "down": down}


func _physics_process(_delta: float) -> bool:
    _frame += 1
    _p.global_position = Vector3.ZERO
    _p.velocity = Vector3.ZERO
    if _frame == 30:
        var s: Dictionary = _stats()
        print("开始：视野里 %d / %d 只，最小夹角 %.0f°" % [s.in_view, COUNT, s.min_angle])
    if _frame == 360:
        var s: Dictionary = _stats()
        _check("6 秒后不再全挤在视野里", s.in_view <= 3, "视野里 %d / %d 只" % [s.in_view, COUNT])
        _check("散开了（两两最小夹角 > 35°）", s.min_angle > 35.0, "%.0f°" % s.min_angle)
        _check("上下都有人", s.up >= 1 and s.down >= 1, "上 %d 下 %d" % [s.up, s.down])
        # 玩家（镜头）转身 180°
        _cam._yaw += PI
    if _frame == 380:
        var s: Dictionary = _stats()
        _check("转身那一刻视野里的没有一下子变多（它们不跟着镜头转）", s.in_view <= 3, "视野里 %d 只" % s.in_view)
    if _frame == 600:
        var s: Dictionary = _stats()
        _check("转身后过一会儿仍然散着", s.in_view <= 3 and s.min_angle > 35.0, "视野里 %d 只，最小夹角 %.0f°" % [s.in_view, s.min_angle])
        print("结果：%s" % ("全部通过" if _fails == 0 else "%d 项失败" % _fails))
        return true
    return false
