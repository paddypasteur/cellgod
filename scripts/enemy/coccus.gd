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
## 质量系统的展示柜：随血量可见地掉球菌、整坨变小 → 体积变小 → 质量下降 →
##   被打得更远、撞人更轻、转得更灵活、直线更慢，全部由质量系统按公式自动得出，这里没有一行特殊代码
## 只做第一步：**不分裂、不重聚**

@export_group("球菌 · 身体")
## 满血时整坨的半径（米）和最小半径（掉到只剩最后几个球菌时）
@export var full_radius: float = 1.4
@export var min_radius: float = 0.7
## 一共多少个球菌；每个球菌的半径（相对整坨半径）
@export var ball_count: int = 18
@export_range(0.1, 0.6) var ball_radius_ratio: float = 0.3
## 血量
@export var coccus_health: float = 120.0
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
## 攻击间隔（秒）
@export var spin_cooldown_min: float = 2.5
@export var spin_cooldown_max: float = 4.0

var _radius: float = 1.4
var _balls: Array[MeshInstance3D] = []
var _ball_home: Array[Vector3] = []
var _alive_balls: int = 0
## 旋转盘面的法线（世界方向）：前摇时慢慢转到"玩家在盘面里"
var _plane_normal: Vector3 = Vector3.UP
var _spin_angle: float = 0.0
var _spin_hit: bool = false


func _ready() -> void:
    max_health = coccus_health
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


func _state_name() -> String:
    return ["球菌", "压扁", "旋转", "摊开", "受击", "死亡"][_state]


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


## 被打之后：血量对应还剩几个球菌，多出来的从外圈掉下去，整坨缩小（体积按剩下的球菌算）
func take_hit(strength: float, direction: Vector3, contact: Vector3 = Vector3.INF, impulse: Vector3 = Vector3.ZERO,
        knockback: float = -1.0, wobble: float = -1.0) -> void:
    super.take_hit(strength, direction, contact, impulse, knockback, wobble)
    var want: int = clampi(ceili(ball_count * maxf(health, 0.0) / maxf(max_health, 0.001)), 0, ball_count)
    while _alive_balls > maxi(want, 1) and _state != State.DEAD:
        _drop_ball()
    var frac: float = float(_alive_balls) / ball_count
    _set_radius(lerpf(min_radius, full_radius, pow(frac, 1.0 / 3.0)) if frac < 1.0 else full_radius)


func _drop_ball() -> void:
    # 从外圈（离中心远的）先掉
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
    # 掉下来的球菌：一个独立的球飘开、变小、消失（第二步才会变成小追兵）
    var falling := MeshInstance3D.new()
    falling.mesh = ball.mesh
    falling.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    get_parent().add_child(falling)
    falling.global_transform = ball.global_transform
    var out: Vector3 = (ball.global_position - global_position).normalized()
    var tw := falling.create_tween()
    tw.set_parallel(true)
    tw.tween_property(falling, "global_position", falling.global_position + out * 1.5, 1.2) \
        .set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
    tw.tween_property(falling, "scale", Vector3.ONE * 0.01, 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
    tw.chain().tween_callback(falling.queue_free)


# ---------------------------------------------------------------- 行为

func _tick_state(delta: float) -> void:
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
    return b * Basis.from_scale(Vector3(spread, thick, spread))


static func _basis_y_to(dir: Vector3) -> Basis:
    var d: Vector3 = dir.normalized()
    if d.dot(Vector3.UP) < -0.9999:
        return Basis(Vector3.RIGHT, PI)
    return Basis(Quaternion(Vector3.UP, d))
