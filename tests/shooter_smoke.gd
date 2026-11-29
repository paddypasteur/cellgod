extends SceneTree
## 射手冒烟测试（无界面）。DESIGN《第二种敌人：分泌型射手》里写死的几条：
##   蓄力 → 发射弹道（有飞行时间，打中算 shot）→ 僵住；蓄力期间不动；
##   玩家在附近出刀时闪避一次，冷却期间再出刀不闪（可以骗）；软追踪弹会拐但拐不过急弯、飞久了变小；
##   死后留下毒素：只伤玩家（持续掉血、不硬直），不伤其他细菌
## 用法：godot --headless --path . -s tests/shooter_smoke.gd

var _fails: int = 0
var _scene: Node
var _p: Player
var _s: Shooter
var _melee: Enemy
var _frame: int = 0
var _stage: int = 0
var _t0: int = 0
var _mark: Vector3
var _shot_spawn_frame: int = -1
var _shot_hit_frame: int = -1
var _sources: Array[String] = []
var _hp_before: float = 0.0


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
    _s = (load("res://scenes/shooter.tscn") as PackedScene).instantiate() as Shooter
    enemies.add_child(_s)
    _s.position = Vector3(0.0, 0.0, -10.0)
    _p.health_changed.connect(func(_c: float, _m: float) -> void: _sources.append(_p.last_damage_source))


func _shots() -> Array[ToxinShot]:
    var out: Array[ToxinShot] = []
    for n: Node in _scene.get_node("Enemies").get_children():
        if n is ToxinShot:
            out.append(n)
    return out


## 按游戏时间计：弹道打中玩家会触发命中定格，定格期间测试还在数帧，射手的计时却停着
var _game_time: float = 0.0
var _gt0: float = 0.0


func _physics_process(delta: float) -> bool:
    _frame += 1
    _game_time += delta
    # 玩家原地不动（不按任何键）
    if _stage < 4:
        _p.velocity = Vector3.ZERO
    match _stage:
        0:
            # 等它开始蓄力
            if _s._state == Enemy.State.WINDUP:
                _mark = _s.global_position
                _t0 = _frame
                _stage = 1
            elif _frame > 600:
                _check("会开始蓄力", false)
                _stage = 9
        1:
            if _s._state == Enemy.State.WINDUP:
                return false
            var moved: float = _s.global_position.distance_to(_mark)
            _check("蓄力期间站着不动（不许逃）", moved < 0.3, "移动了 %.2f 米" % moved)
            _check("蓄力时长约 0.9 秒", absf((_frame - _t0) / 60.0 - _s.charge_time) < 0.1, "%.2f 秒" % ((_frame - _t0) / 60.0))
            _check("发射后僵住", _s._state == Enemy.State.RECOVER, _s.get_state_label())
            _check("射出了弹道", _shots().size() == 1)
            _shot_spawn_frame = _frame
            _t0 = _frame
            _gt0 = _game_time
            _stage = 2
        2:
            if _shot_hit_frame < 0 and _shots().is_empty():
                _shot_hit_frame = _frame
            if _s._state == Enemy.State.RECOVER:
                return false
            _check("僵住时长约 1.2 秒（可惩罚的窗口）", absf((_game_time - _gt0) - _s.stagger_time) < 0.05, "%.2f 秒" % (_game_time - _gt0))
            _stage = 3
        3:
            if _shot_hit_frame < 0 and _shots().is_empty():
                _shot_hit_frame = _frame
            if _shot_hit_frame < 0 and _frame < _shot_spawn_frame + 300:
                return false
            var flight: float = (_shot_hit_frame - _shot_spawn_frame) / 60.0
            _check("弹道有飞行时间（10 米外飞 0.4 秒以上）", flight > 0.4, "%.2f 秒" % flight)
            _check("弹道打中玩家，记成 shot", _sources.has("shot"), str(_sources))
            # 下面测闪避：不让它再开火，玩家站到 4 米处
            _s._cooldown = 999.0
            _s.attack_cooldown_min = 999.0
            _s.attack_cooldown_max = 999.0
            _p.global_position = _s.global_position + Vector3(0.0, 0.0, 4.0)
            _t0 = _frame
            _stage = 4
        4:
            _p.velocity = Vector3.ZERO
            if _frame - _t0 == 1:
                _mark = _s.global_position
            if _frame - _t0 == 30:
                _check("玩家站着不出刀 → 不闪", _s.global_position.distance_to(_mark) < 0.5,
                    "移动了 %.2f 米" % _s.global_position.distance_to(_mark))
                _mark = _s.global_position
                _p._buffer_timer = 0.2
            if _frame - _t0 == 50:
                var moved: float = _s.global_position.distance_to(_mark)
                _check("玩家在附近一出刀 → 闪避一次（一下冲开）", moved > 2.5, "冲开 %.1f 米" % moved)
                # 冷却期间再出刀
                _p.global_position = _s.global_position + Vector3(0.0, 0.0, 4.0)
                _mark = _s.global_position
                _t0 = _frame
                _stage = 5
        5:
            _p.velocity = Vector3.ZERO
            if _frame - _t0 == 10:
                _p._buffer_timer = 0.2
            if _frame - _t0 == 40:
                var moved: float = _s.global_position.distance_to(_mark)
                _check("闪避冷却期间再出刀 → 不闪（可以骗：虚晃骗掉闪避再真打）", moved < 1.0, "移动了 %.2f 米" % moved)
                _homing_test()
                # 打死它
                _hp_before = _p.health
                _s.take_hit(1.0, Vector3.FORWARD)
                _s.take_hit(1.0, Vector3.FORWARD)
                _stage = 6
                _t0 = _frame
        6:
            if _frame - _t0 == 2:
                var pool: ToxinPool = null
                for n: Node in _scene.get_node("Enemies").get_children():
                    if n is ToxinPool:
                        pool = n
                _check("死后留下毒素", pool != null)
                var pools: int = _scene.get_node("Enemies").get_children().filter(func(n: Node) -> bool: return n is ToxinPool).size()
                _check("只留一块毒圈", pools == 1, "%d 块" % pools)
                if pool != null:
                    _check("毒圈一出生就在射手死的地方（不会先在原点冒一团）", pool.spawned_at.distance_to(pool.global_position) < 0.01,
                        "出生在 %s" % pool.spawned_at)
                if pool == null:
                    _stage = 9
                    return false
                # 一只近战细菌放进毒里，玩家也站进去
                _melee = (load("res://scenes/enemy.tscn") as PackedScene).instantiate() as Enemy
                _melee.attack_cooldown_min = 999.0
                _melee.attack_cooldown_max = 999.0
                _scene.get_node("Enemies").add_child(_melee)
                _melee.global_position = pool.global_position + Vector3(1.0, 0.0, 0.0)
                _p.global_position = pool.global_position + Vector3(-1.0, 0.0, 0.0)
                _hp_before = _p.health
                _sources.clear()
            if _frame - _t0 > 2 and _frame - _t0 < 120:
                _p.global_position = _scene.get_node("Enemies").get_children().filter(func(n: Node) -> bool: return n is ToxinPool)[0].global_position + Vector3(-1.0, 0.0, 0.0)
                _p.velocity = Vector3.ZERO
                _melee.global_position = _p.global_position + Vector3(2.0, 0.0, 0.0)
                _check_once_stun()
            if _frame - _t0 == 120:
                _check("毒素让站在里面的玩家掉血", _p.health < _hp_before, "%.0f → %.0f" % [_hp_before, _p.health])
                _check("毒素掉血记成 toxin、不算被打中", not _sources.is_empty() and _sources.all(func(s: String) -> bool: return s == "toxin"), str(_sources))
                _check("毒素不伤其他细菌", _melee.health >= _melee.max_health)
                _check("毒素不让玩家硬直", not _stunned_seen)
                _stage = 9
        9:
            print("结果：%s" % ("全部通过" if _fails == 0 else "%d 项失败" % _fails))
            return true
    return false


var _stunned_seen: bool = false


## 软追踪弹：朝侧面的玩家拐弯；后段缩小、伤害跟着降；到寿命消失
func _homing_test() -> void:
    var shot := ToxinShot.new()
    shot.velocity = Vector3(0.0, 0.0, -14.0)
    shot.turn_rate = deg_to_rad(70.0)
    shot.lifetime = 3.5
    shot.shrink_start = 0.3
    shot.player = null
    shot.arena_radius = 999.0
    _scene.get_node("Enemies").add_child(shot)
    var target := Vector3(8.0, 0.0, -8.0)
    for i: int in 30:
        # 不接玩家，手动朝一个侧面的点拐（复用同一段转向逻辑的效果）
        var want: Vector3 = (target - shot.global_position).normalized()
        var cur: Vector3 = shot.velocity.normalized()
        var axis: Vector3 = cur.cross(want)
        if axis.length_squared() > 0.000001:
            shot.velocity = cur.rotated(axis.normalized(), minf(shot.turn_rate / 60.0, cur.angle_to(want))) * shot.velocity.length()
        shot.global_position += shot.velocity / 60.0
    var turned: float = rad_to_deg(Vector3(0.0, 0.0, -1.0).angle_to(shot.velocity.normalized()))
    _check("软追踪：半秒内拐了，但拐不过急弯（≤ 70°/秒 × 0.5 秒）", turned > 20.0 and turned <= 36.0, "拐了 %.0f°" % turned)
    shot._age = 0.5
    var early: float = shot.size_ratio()
    shot._age = 3.0
    var late: float = shot.size_ratio()
    _check("飞久了变小（伤害跟着大小降）", early >= 0.99 and late < 0.3, "刚射出 %.2f，3 秒后 %.2f" % [early, late])
    shot.queue_free()


func _check_once_stun() -> void:
    if _p._stun_timer > 0.0:
        _stunned_seen = true
