extends SceneTree
## 复现 2026-11-29 开发者报的"打一下就卡没了"：命中定格时时间流速为 0，物理帧照跑但 delta = 0。
## 刀的画面状态里有"这一帧的变化量 ÷ delta"，0 ÷ 0 = NaN，带进收刀的弹簧之后刀方向、身体形变、核的位置全变 NaN，
## 膜着色器拿到 NaN 就整个画不出来，核停在原地——朝向标不走这条路，所以还在动。
## 这个测试直接喂一帧 delta = 0，再进收刀，检查状态还是不是有限数
## 用法：godot --headless --path . -s tests/visual_nan_repro.gd

var _fails: int = 0
var _p: Player
var _frame: int = 0


func _check(label: String, ok: bool, detail: String = "") -> void:
    print(("PASS " if ok else "FAIL ") + label + " " + detail)
    if not ok:
        _fails += 1


func _initialize() -> void:
    var scene: Node = (load("res://scenes/arena.tscn") as PackedScene).instantiate()
    scene.set("wave_mode", false)
    scene.get_node("PlaytestLogger").set("enabled", false)
    root.add_child(scene)
    _p = scene.get_node("Player")


func _finite_state() -> bool:
    return is_finite(_p._blade_angle) and is_finite(_p._blade_angle_vel) and is_finite(_p._blade_len) \
        and is_finite(_p._blade_len_vel) and _p._mass.is_finite() and _p._mass_vel.is_finite()


func _physics_process(_delta: float) -> bool:
    _frame += 1
    if _frame < 5:
        return false
    if _frame == 5:
        # 起一刀，推进到挥扫中间
        _p._buffer_timer = 0.2
    if _frame > 5 and _p._pod_state == Player.PodState.SWEEPING:
        # 命中定格那一帧：delta = 0
        _p._update_cell_motion(0.0)
        # 下一帧进收刀
        _p._pod_state = Player.PodState.HOLDING
        _p._update_cell_motion(1.0 / 60.0)
        _p._update_cell_motion(1.0 / 60.0)
        _check("delta = 0 的一帧之后，刀和身体的状态仍是有限数（没有变成 NaN）", _finite_state(),
            "角度 %s 角速度 %s 长度 %s 质量偏移 %s" % [_p._blade_angle, _p._blade_angle_vel, _p._blade_len, _p._mass])
        # 看门狗：硬塞一个 NaN 进去，看它会不会复位
        _p._blade_angle_vel = NAN
        _p._mass = Vector3(NAN, 0.0, 0.0)
        _p._watchdog()
        _check("看门狗发现 NaN 后复位成有限数", _finite_state())
        print("结果：%s" % ("全部通过" if _fails == 0 else "%d 项失败" % _fails))
        return true
    return _frame > 300
