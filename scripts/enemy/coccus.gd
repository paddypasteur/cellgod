class_name Coccus
extends Enemy
## 第三种敌人：球菌群体，第一步（DESIGN《第三种敌人：球菌群体》，2026-11-29 定案）。
## 开发者："一个巨大敌人，它是有很多球菌组成的一个群体感应的……打了之后身上会掉剩下的球菌。"
## 葡萄球菌（Staphylococcus）这个名字本身就是"葡萄串"：一大坨果冻状的膜，里面挤着一簇金黄色的球菌。
##
## 攻击：压扁成片 → 高速旋转 360°（像螺旋桨）。**不能做得像主角的细胞刀**：没有刃，就是整坨压成盘转起来。
## - 压扁本身就是预兆：巨大的全身姿态变化，隔着半个球面都看得见
## - 360° 让水平方向无处可逃，**唯一的出路是离开那个平面（上下）**
## - 旋转平面朝玩家转，但转得慢（转向惯性来自质量系统：它很大，转不动）——压扁 + 调角度就是玩家跑的时间
## 2026-11-29 第一版试玩后重写（DESIGN："威胁来自碎片，不是本体"）：
## 开发者："打起来很弱，攻击速度太慢，我可以疯狂地给他贪刀……越打越小那没啥威胁。"
## **本体攻击频率很低，本身不是威胁；威胁来自掉出来的碎片（CoccusFragment）。**
## **球菌总数守恒**：一共 N 个，打它只是把球菌从"本体里"挪到"散在外面"——
##   在本体里：慢、很少攻击、质量大；散在外面：快、撞击、单个很弱；
##   按固定节奏召集，散在外面的飞回来并入——**除非先被清掉，清掉的永久减少**。
## 所以数量永不失控（上限 N），而且出现一个真决定：先清碎片，还是推本体、让它重新长回来？
## 本体的体积按本体里剩几个球菌算 → 质量系统自动跟着走

@export_group("球菌 · 身体")
## 满血时整坨的半径（米）和最小半径（本体里只剩最后一两个球菌时）
@export var full_radius: float = 1.4
@export var min_radius: float = 0.5
## 一共多少个球菌（总数守恒的 N）；每个球菌的半径（相对整坨半径）
@export var ball_count: int = 10
@export_range(0.1, 0.6) var ball_radius_ratio: float = 0.34
## 每个球菌值多少血：本体每被打掉这么多，就有一个球菌掉出去变成碎片。本体总血量 = 本体里的球菌数 × 这个
@export var hp_per_ball: float = 12.0
## 碎片的场景。为空时运行时加载默认的——不用 preload：碎片脚本里引用了 Coccus 类型，preload 会形成导入时的循环依赖
@export var fragment_scene: PackedScene

@export_group("球菌 · 召集")
## 每隔多久（秒）召集一次散在外面的碎片：固定节奏，玩家能预期（开发者："有规律"）
@export var regroup_interval: float = 8.0
## 召集前多久（秒）开始预告（本体发亮、头顶显示"召集"）
@export var regroup_warning: float = 1.5
## 颜色：金黄色（金黄色葡萄球菌），和近战的橄榄黄绿、射手的紫红分开
@export var coccus_color: Color = Color(0.85, 0.68, 0.22)

@export_group("球菌 · 旋转攻击")
## 压扁 + 调整角度的时间（秒）：这一整段就是玩家躲的时间
@export var flatten_time: float = 1.3
## 转一整圈的时间（秒）
@export var spin_time: float = 0.5
## 转完之后摊着恢复的时间（秒），可惩罚的窗口
@export var unflatten_time: float = 1.0
## 压扁的程度：盘面内撑开到几倍、厚度压到几倍
@export var flat_spread: float = 1.7
@export var flat_thickness: float = 0.3
## 旋转能扫到多远（相对当前整坨半径）：会随着变小一起变短
@export var spin_reach_ratio: float = 3.0
## 盘面的厚度（米，单边）：离盘面这么近以内才会被扫到。离开盘面 = 躲开
@export var spin_half_thickness: float = 0.7
## 伤害（机械伤害，随质量变）、把玩家甩开的速度
@export var spin_damage: float = 20.0
@export var spin_knockback: float = 8.0
## 攻击间隔（秒）：本体攻击频率很低，它本身不是威胁
@export var spin_cooldown_min: float = 10.0
@export var spin_cooldown_max: float = 14.0

var _radius: float = 1.4
var _balls: Array[MeshInstance3D] = []
var _ball_home: Array[Vector3] = []
var _alive_balls: int = 0
## 旋转盘面的法线（世界方向）：前摇时慢慢转到"玩家在盘面里"
var _plane_normal: Vector3 = Vector3.UP
var _spin_angle: float = 0.0
var _spin_hit: bool = false
## 散在外面的碎片（活着的）
var _fragments: Array[CoccusFragment] = []
## 被清掉的球菌数（永久减少）
var _lost: int = 0
var _regroup_timer: float = 0.0


func _ready() -> void:
    max_health = ball_count * hp_per_ball
    move_speed = 2.5
    windup_time = flatten_time
    recover_time = unflatten_time
    attack_cooldown_min = spin_cooldown_min
    attack_cooldown_max = spin_cooldown_max
    color_idle = coccus_color
    # 压扁时不再额外膨胀（膨胀是近战的前摇信号）
    windup_swell = 1.0
    windup_move_scale = 0.0
    if look == null:
        look = CellLook.bacteria_default()
        look.membrane_color = coccus_color
        look.membrane_alpha = 0.35
        # 果冻感：膜起伏更大、更慢
        look.flow_amplitude = 0.09
        look.flow_speed = 0.8
        look.flow_scale = 2.2
    _radius = full_radius
    super._ready()
    # 实核换成一簇球菌
    var core: Node = _mesh.get_node_or_null(^"Core")
    if core != null:
        core.queue_free()
    _build_balls()
    _set_radius(full_radius)
    preferred_distance = full_radius * spin_reach_ratio * 0.75
    _design_mass = get_mass()
    _design_radius = Mass.equivalent_radius(get_volume())
    _regroup_timer = regroup_interval


func _state_name() -> String:
    if _state == State.APPROACH and _fragments.size() > 0 and _regroup_timer <= regroup_warning:
        return "召集"
    return ["菌团", "压扁", "旋转", "摊开", "受击", "死亡"][_state]


## 总数守恒的账：本体里 + 散在外面 + 被清掉 = N（测试用）
func get_ball_accounting() -> Dictionary:
    return {"body": _alive_balls, "outside": _fragments.size(), "lost": _lost, "total": ball_count}


# ---------------------------------------------------------------- 身体

func _build_balls() -> void:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = coccus_color
    mat.roughness = 0.35
    mat.emission_enabled = true
    mat.emission = coccus_color * 0.25
    # 球菌在整坨里大致均匀地堆着（斐波那契球面 + 一半往里收），掉的时候从外圈先掉
    for i: int in ball_count:
        var f: float = (i + 0.5) / ball_count
        var phi: float = acos(1.0 - 2.0 * f)
        var theta: float = PI * (1.0 + sqrt(5.0)) * i
        var dir := Vector3(cos(theta) * sin(phi), cos(phi), sin(theta) * sin(phi))
        var depth: float = 0.55 if i % 2 == 0 else 0.25
        var mesh := SphereMesh.new()
        mesh.radius = 1.0
        mesh.height = 2.0
        mesh.radial_segments = 12
        mesh.rings = 6
        mesh.material = mat
        var mi := MeshInstance3D.new()
        mi.mesh = mesh
        mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        _visual.add_child(mi)
        _balls.append(mi)
        _ball_home.append(dir * depth)
    _alive_balls = ball_count


## 整坨的半径：膜（胶囊做成的球）、碰撞体、球菌的位置一起跟着变
func _set_radius(r: float) -> void:
    _radius = r
    var body := _mesh.mesh as CapsuleMesh
    if body != null:
        body.radius = r
        body.height = r * 2.0
    var shape := _collision.shape as SphereShape3D
    if shape != null:
        if not shape.resource_local_to_scene:
            shape = shape.duplicate()
            shape.resource_local_to_scene = true
            _collision.shape = shape
        shape.radius = r
    body_radius = r
    var br: float = full_radius * ball_radius_ratio * clampf(r / full_radius, 0.6, 1.0)
    for i: int in _balls.size():
        _balls[i].scale = Vector3.ONE * br
        _balls[i].position = _ball_home[i] * r


## 被打之后：血量对应本体里还剩几个球菌，多出来的掉出去变成碎片（真正的小敌人，会撞人）
func take_hit(strength: float, direction: Vector3, contact: Vector3 = Vector3.INF, impulse: Vector3 = Vector3.ZERO,
        knockback: float = -1.0, wobble: float = -1.0) -> void:
    super.take_hit(strength, direction, contact, impulse, knockback, wobble)
    var want: int = clampi(ceili(maxf(health, 0.0) / maxf(hp_per_ball, 0.001)), 0, ball_count)
    while _alive_balls > want:
        _release_fragment(direction)
    _update_size()


## 本体的大小按本体里剩几个球菌算（体积 ∝ 个数）
func _update_size() -> void:
    var frac: float = float(_alive_balls) / ball_count
    _set_radius(maxf(full_radius * pow(frac, 1.0 / 3.0), min_radius) if _alive_balls > 0 else min_radius)


## 一个球菌从外圈掉出去：藏起本体里那个球，在它的位置生成一个碎片，往外弹开
func _release_fragment(hit_dir: Vector3) -> void:
    var best: int = -1
    var best_d: float = -1.0
    for i: int in _balls.size():
        if _balls[i].visible and _ball_home[i].length() > best_d:
            best_d = _ball_home[i].length()
            best = i
    if best < 0:
        return
    var ball: MeshInstance3D = _balls[best]
    ball.visible = false
    _alive_balls -= 1
    if fragment_scene == null:
        fragment_scene = load("res://scenes/coccus_fragment.tscn")
    var frag := fragment_scene.instantiate() as CoccusFragment
    frag.body = self
    frag.respawn_delay = 0.0
    get_parent().add_child(frag)
    var out: Vector3 = (ball.global_position - global_position)
    out = out.normalized() if out.length_squared() > 0.0001 else -hit_dir.normalized()
    frag.global_position = global_position + out * (_radius + 0.4)
    frag.velocity = (out + hit_dir.normalized() * 0.5).normalized() * frag.burst_speed
    frag.died.connect(_on_fragment_died.bind(frag))
    _fragments.append(frag)


func _on_fragment_died(frag: CoccusFragment) -> void:
    # 清掉的永久减少
    if _fragments.has(frag):
        _fragments.erase(frag)
        _lost += 1


## 碎片飞回来并入：本体多一个球菌、补回一份血；碎片不算被杀
func absorb_fragment(frag: CoccusFragment) -> void:
    if not _fragments.has(frag):
        return
    _fragments.erase(frag)
    for i: int in _balls.size():
        if not _balls[i].visible:
            _balls[i].visible = true
            break
    _alive_balls += 1
    health = minf(health + hp_per_ball, max_health)
    _update_size()
    frag.remove_from_group(&"target")
    frag.remove_from_group(&"enemy")
    frag.queue_free()


## 召集的节奏：散在外面有碎片时计时，到点叫它们飞回来；本体死了就不再召集
func _tick_regroup(delta: float) -> void:
    _fragments = _fragments.filter(func(f: CoccusFragment) -> bool: return is_instance_valid(f))
    if _fragments.is_empty():
        _regroup_timer = regroup_interval
        return
    _regroup_timer -= delta
    if _regroup_timer <= 0.0:
        for f: CoccusFragment in _fragments:
            f.start_return()
        _regroup_timer = regroup_interval


# ---------------------------------------------------------------- 行为

func _tick_state(delta: float) -> void:
    _tick_regroup(delta)
    match _state:
        State.APPROACH:
            _cooldown -= delta
            preferred_distance = _radius * spin_reach_ratio * 0.75
            _steer_to_post(delta, 1.0)
            _turn_plane_toward_player(delta)
            var dist: float = global_position.distance_to(_player.global_position)
            if _cooldown <= 0.0 and dist <= _radius * spin_reach_ratio * 0.9:
                _enter(State.WINDUP)

        State.WINDUP:
            # 压扁 + 慢慢把盘面转到"玩家在盘面里"：这一整段是玩家跑的时间
            velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-4.0 * delta))
            _turn_plane_toward_player(delta)
            if _state_timer <= 0.0:
                _enter(State.ATTACK)
                _spin_angle = 0.0
                _spin_hit = false
                _state_timer = spin_time

        State.ATTACK:
            velocity = Vector3.ZERO
            _spin_angle += TAU * delta / maxf(spin_time, 0.01)
            _check_spin_hit()
            if _spin_angle >= TAU:
                _enter(State.RECOVER)

        State.RECOVER, State.HITSTUN:
            velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-knockback_damping * delta))
            if _state_timer <= 0.0:
                _enter(State.APPROACH)


## 盘面法线慢慢转向"和玩家方向垂直、离现在最近"的那个方向，转速来自质量（大 = 转不动）
func _turn_plane_toward_player(delta: float) -> void:
    var to_p: Vector3 = _dir_to_player()
    var want: Vector3 = _plane_normal - to_p * _plane_normal.dot(to_p)
    if want.length_squared() < 0.0001:
        want = to_p.cross(Vector3.RIGHT)
    want = want.normalized()
    var ang: float = _plane_normal.angle_to(want)
    if ang < 0.0001:
        return
    var axis: Vector3 = _plane_normal.cross(want)
    if axis.length_squared() < 0.000001:
        return
    _plane_normal = _plane_normal.rotated(axis.normalized(), minf(get_turn_rate() * delta, ang)).normalized()


## 转的这一圈里：玩家在盘面附近、又在半径以内，就扫到（一圈只扫一次）
func _check_spin_hit() -> void:
    if _spin_hit:
        return
    var d: Vector3 = _player.global_position - global_position
    var off_plane: float = absf(d.dot(_plane_normal))
    var in_plane: float = (d - _plane_normal * d.dot(_plane_normal)).length()
    if off_plane <= spin_half_thickness + _player.body_radius and in_plane <= _radius * spin_reach_ratio:
        _spin_hit = true
        # 机械伤害随质量（按出生时归一化），甩开的力按两边质量分
        var damage: float = spin_damage * pow(get_mass() / maxf(_design_mass, 0.0001), damage_mass_exp)
        var out: Vector3 = (d - _plane_normal * d.dot(_plane_normal)).normalized()
        var push: float = spin_knockback * Mass.push_factor(get_mass(), _player.get_mass())
        _player.take_damage(damage, out * push, "spin")


## 球菌没有冲撞
func _after_attack_move() -> void:
    pass


## 压扁成盘（盘面 = 和 _plane_normal 垂直的平面）+ 旋转。整坨在盘面里撑开、沿法线压薄
func _visual_basis(_facing: Vector3, _scale_factor: float) -> Basis:
    var flat: float = 0.0
    match _state:
        State.WINDUP:
            flat = smoothstep(0.0, 1.0, _windup_progress())
        State.ATTACK:
            flat = 1.0
        State.RECOVER:
            flat = clampf(_state_timer / maxf(unflatten_time, 0.01), 0.0, 1.0)
    var b: Basis = _basis_y_to(_plane_normal)
    if _state == State.ATTACK:
        b = Basis(_plane_normal, _spin_angle) * b
    var spread: float = lerpf(1.0, flat_spread, flat)
    var thick: float = lerpf(1.0, flat_thickness, flat)
    # 召集预告：本体一鼓一鼓地发亮（快到点了，碎片要飞回来）
    if _state == State.APPROACH and _fragments.size() > 0 and _regroup_timer <= regroup_warning:
        var pulse: float = 0.5 + 0.5 * sin(_anim_time * 12.0)
        _material.set_shader_parameter(&"rim_strength", look.rim_strength * (2.0 + 3.0 * pulse))
        _material.set_shader_parameter(&"rim_color", Color(1.0, 0.95, 0.6))
        var s: float = 1.0 + 0.06 * pulse
        spread *= s
        thick *= s
    return b * Basis.from_scale(Vector3(spread, thick, spread))


static func _basis_y_to(dir: Vector3) -> Basis:
    var d: Vector3 = dir.normalized()
    if d.dot(Vector3.UP) < -0.9999:
        return Basis(Vector3.RIGHT, PI)
    return Basis(Quaternion(Vector3.UP, d))
