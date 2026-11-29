class_name ToxinShot
extends Node3D
## 射手吐出的一小坨蛋白（DESIGN《第二种敌人：分泌型射手》：设定上是杀白细胞素，认得免疫细胞身上的受体）。
## 2026-11-29 按"香蕉球"重做（开发者：分泌要自然、形状不规则、参考潜影贝、轨迹像香蕉球、速度曲线要活）：
##   - **轨迹**：出手方向带一个大偏角，不朝玩家；沿一段圆弧弯回来，弧在出手那一刻就按玩家当时的位置定了。
##     所以看起来很准、实际躲得开——不做强力逐帧追踪，只有很弱的修正
##   - **方向可预测，速度不可预测**：方向只随飞过的**路程**转（不随时间），所以速度怎么变路线都一样；
##     速度由慢到快，上面叠低频的不规则起伏——知道它往哪去，不知道它什么时候到
##   - 过了玩家当时的位置就直着飞，边飞边缩小，伤害跟着大小降（甩开了就无害）
##   - 外形：一小坨表面在流动的膜（缩小版的细胞），边缘高光清楚，在背景里读得出来
## 只打玩家

var damage: float = 12.0
var knockback: float = 6.0
## 判定半径（米，加上玩家身体半径才算碰到）
var hit_radius: float = 0.3
var player: Player
var arena_center: Vector3 = Vector3.ZERO
var arena_radius: float = 20.0
var color: Color = Color(0.95, 0.45, 0.6)

## 出手时的参数（由射手给）
## 出手方向偏离"直接朝目标"多少度
var curve_deg: float = 40.0
## 速度：起始 / 弯到目标点时（米/秒）；起伏的幅度（比例）和频率（赫兹）
var speed_start: float = 7.0
var speed_end: float = 18.0
var speed_wobble: float = 0.3
var speed_wobble_hz: float = 1.2
## 很弱的修正（度/秒）：玩家站着不动时补一点偏差，但跑起来甩得掉
var track_deg: float = 12.0
## 过了目标点之后再飞多远（米）缩到没有
var fade_distance: float = 6.0

var _dir: Vector3 = Vector3.FORWARD
var _axis: Vector3 = Vector3.UP
## 每飞 1 米方向转多少弧度（圆弧的曲率）
var _curvature: float = 0.0
var _arc_length: float = 1.0
var _travelled: float = 0.0
var _age: float = 0.0
var _phase_a: float = 0.0
var _phase_b: float = 0.0
var _material: ShaderMaterial
var _blob: MeshInstance3D


## 出手：从 from 吐出，弧线弯向 target（玩家此刻的位置）。偏到哪一侧随机（side_hint 给了就按它）
func launch(from: Vector3, target: Vector3, side_hint: Vector3 = Vector3.ZERO) -> void:
    global_position = from
    var to_t: Vector3 = target - from
    var chord: float = maxf(to_t.length(), 0.5)
    var line: Vector3 = to_t / chord
    # 偏向一侧：在和弦垂直的平面里挑一个方向
    var side: Vector3 = side_hint - line * side_hint.dot(line)
    if side.length_squared() < 0.0001:
        side = line.cross(Vector3.UP)
        if side.length_squared() < 0.0001:
            side = line.cross(Vector3.RIGHT)
        side = side.normalized().rotated(line, randf() * TAU)
    side = side.normalized()
    var off: float = deg_to_rad(curve_deg)
    _dir = (line * cos(off) + side * sin(off)).normalized()
    # 圆弧：起点切线和弦夹角 off，弧长 = 弦长 × off / sin(off)，一路总共转 2·off
    var ax: Vector3 = _dir.cross(line)
    _axis = ax.normalized() if ax.length_squared() > 0.000001 else Vector3.UP
    _arc_length = chord * off / maxf(sin(off), 0.001) if off > 0.001 else chord
    _curvature = 2.0 * off / _arc_length
    _phase_a = randf() * TAU
    _phase_b = randf() * TAU


func get_direction() -> Vector3:
    return _dir


func _ready() -> void:
    var look := CellLook.bacteria_default()
    look.membrane_color = color
    look.membrane_alpha = 0.75
    look.rim_color = color.lightened(0.6)
    look.rim_strength = 3.0
    look.rim_pixels = 2.5
    look.flow_speed = 2.5
    look.flow_amplitude = 0.06
    look.flow_scale = 9.0
    _material = look.make_membrane_material()
    var mesh := SphereMesh.new()
    mesh.radius = hit_radius
    mesh.height = hit_radius * 2.0
    mesh.radial_segments = 16
    mesh.rings = 8
    _blob = MeshInstance3D.new()
    _blob.mesh = mesh
    _blob.material_override = _material
    _blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    # 不规则：三个轴各自随机一点
    _blob.scale = Vector3(randf_range(0.8, 1.25), randf_range(0.75, 1.1), randf_range(0.85, 1.3))
    add_child(_blob)


## 现在的大小（1 = 刚吐出来，0 = 散掉）：过了目标点之后按飞过的距离缩
func size_ratio() -> float:
    return 1.0 - clampf((_travelled - _arc_length) / maxf(fade_distance, 0.001), 0.0, 1.0)


## 现在的速度：由慢到快 + 低频不规则起伏（两个不同频率的正弦叠起来，不像节拍器）
func current_speed() -> float:
    var p: float = clampf(_travelled / maxf(_arc_length, 0.001), 0.0, 1.0)
    var base: float = lerpf(speed_start, speed_end, p)
    var wob: float = 0.6 * sin(TAU * speed_wobble_hz * _age + _phase_a) \
        + 0.4 * sin(TAU * speed_wobble_hz * 1.7 * _age + _phase_b)
    return maxf(base * (1.0 + speed_wobble * wob), speed_start * 0.4)


func _physics_process(delta: float) -> void:
    if delta <= 0.0:
        return
    _age += delta
    var v: float = current_speed()
    var ds: float = v * delta
    # 方向只随路程转（圆弧），所以速度起伏不改路线
    if _travelled < _arc_length:
        _dir = _dir.rotated(_axis, _curvature * ds).normalized()
    # 很弱的修正
    if player != null and is_instance_valid(player) and track_deg > 0.0:
        var want: Vector3 = (player.global_position - global_position).normalized()
        var ang: float = _dir.angle_to(want)
        var ax: Vector3 = _dir.cross(want)
        if ang > 0.0001 and ax.length_squared() > 0.000001:
            _dir = _dir.rotated(ax.normalized(), minf(deg_to_rad(track_deg) * delta, ang)).normalized()
    global_position += _dir * ds
    _travelled += ds
    if _material != null:
        _material.set_shader_parameter(&"anim_time", _age)
    # 朝飞的方向，越快拉得越长；过了目标点之后整体缩小
    var size: float = size_ratio()
    var stretch: float = 1.0 + clampf(v / speed_end, 0.0, 1.0) * 0.35
    var rot := Basis(Quaternion(Vector3.FORWARD, _dir)) if _dir.dot(Vector3.FORWARD) > -0.999 else Basis(Vector3.UP, PI)
    var s: float = maxf(size, 0.01)
    basis = rot * Basis.from_scale(Vector3(s, s, s * stretch))
    if size <= 0.0 or global_position.distance_to(arena_center) > arena_radius or _age > 8.0:
        queue_free()
        return
    if player == null or not is_instance_valid(player):
        return
    var reach: float = hit_radius * size + player.body_radius
    if global_position.distance_to(player.global_position) <= reach:
        player.take_damage(damage * size, _dir * knockback * size, "shot")
        queue_free()
