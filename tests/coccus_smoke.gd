extends SceneTree
## 球菌群体（第一步）冒烟测试（无界面）。DESIGN《第三种敌人：球菌群体》：
##   出生时很重；挨打掉出碎片（真正的小敌人）、本体变小；总数守恒（本体里 + 外面 + 清掉 = N）；
##   按节奏召集，碎片飞回来并入、本体长回来；清掉的永久减少；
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
var _frags: Array[CoccusFragment] = []
var _body_before: int = 0
var _t0: int = 0


func _fragments() -> Array[CoccusFragment]:
    var out: Array[CoccusFragment] = []
    for n: Node in _scene.get_node("Enemies").get_children():
        var f := n as CoccusFragment
        if f != null and not f.is_queued_for_deletion() and f._state != Enemy.State.DEAD:
            out.append(f)
    return out


func _accounting_ok() -> bool:
    var a: Dictionary = _c.get_ball_accounting()
    return a.body + a.outside + a.lost == a.total


func _check_once_rammed() -> void:
    pass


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
            _check("出生时 10 个球菌都在本体里", _c._alive_balls == 10)
            _c.regroup_interval = 1.0
            _c.regroup_warning = 0.3
            _c._regroup_timer = 1.0
            var mass_full: float = _c.get_mass()
            # 打掉 3 个球菌的血
            for i: int in 3:
                _c.take_hit(0.0, Vector3.FORWARD)
                _c.take_hit(0.0, Vector3.FORWARD)
            _frags = _fragments()
            _check("挨打掉出碎片（真正的小敌人）", _frags.size() >= 2, "%d 个" % _frags.size())
            if _frags.size() > 0:
                _check("碎片刚出生打不到（不在索敌里）", _frags[0].is_invulnerable() and not _frags[0].is_in_group(&"target"))
                _check("碎片是杂兵：打中不定格", _frags[0].minor)
            _check("本体变小、质量下降", _c.get_mass() < mass_full, "%.1f → %.1f" % [mass_full, _c.get_mass()])
            _check("总数守恒：本体里 + 散在外面 + 清掉的 = 10", _accounting_ok(), str(_c.get_ball_accounting()))
            _check("碎片比本体轻得多（一砍就飞）", _frags.size() > 0 and _frags[0].get_mass() < 0.5,
                "%.2f" % (_frags[0].get_mass() if _frags.size() > 0 else -1.0))
            # 清掉一个碎片
            if _frags.size() > 0:
                _frags[0].take_hit(1.0, Vector3.FORWARD)
            _body_before = _c._alive_balls
            _t0 = _frame
            _stage = 10
        10:
            _p.global_position = Vector3(0.0, 0.0, 20.0)
            _check_once_rammed()
            if _frame - _t0 == 40:
                var alive: Array[CoccusFragment] = _fragments()
                if alive.size() > 0:
                    _check("出生无敌结束后能打到了", not alive[0].is_invulnerable() and alive[0].is_in_group(&"target"))
                    var hs: Node = root.get_node_or_null(^"HitStop")
                    _p._attack_is_heavy = false
                    _p._last_contact = alive[0].global_position
                    _p._deal_hit(alive[0], Vector3.FORWARD)
                    _check("砍中碎片不触发命中定格（不卡顿）", hs != null and not hs.call(&"is_active"))
            if _frame - _t0 == 2:
                _check("清掉的碎片算永久减少", _c.get_ball_accounting().lost == 1, str(_c.get_ball_accounting()))
                _check("清掉之后账仍然对得上", _accounting_ok(), str(_c.get_ball_accounting()))
            # 等召集：1 秒一次，碎片飞回来
            if _frame - _t0 == 300:
                var acc: Dictionary = _c.get_ball_accounting()
                _check("召集后碎片飞回来并入，本体长回来", _c._alive_balls > _body_before, "本体 %d → %d" % [_body_before, _c._alive_balls])
                _check("飞回来之后账仍然对得上（数量永不超过 10）", _accounting_ok() and acc.body + acc.outside <= 10, str(acc))
                _check("被清掉的不会回来（本体最多 9 个）", _c._alive_balls <= 9, "%d" % _c._alive_balls)
                _c.health = _c.max_health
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
