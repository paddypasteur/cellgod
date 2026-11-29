class_name ToxinShot
extends Node3D
## 射手射出的蛋白凝块（DESIGN《第二种敌人：分泌型射手》：设定上是"分泌出的杀白细胞素被射出"）。
## 2026-11-29 改成**软追踪**：会朝玩家拐，但转向速度有限，拐不过急转弯——靠持续机动甩开，不是靠一次闪避。
## 飞到后段边飞边缩小，伤害跟着大小一起降，到寿命就散掉：甩久了的子弹自然无害（这就是公平性出口，不再加"可以砍掉子弹"）。
## 只打玩家。飞出竞技场或飞够时间就消失

var velocity: Vector3 = Vector3.ZERO
var damage: float = 12.0
var knockback: float = 6.0
## 判定半径（米，加上玩家身体半径才算碰到）
var hit_radius: float = 0.3
var lifetime: float = 3.5
## 最大转向速度（弧度/秒）
var turn_rate: float = 1.2
## 从寿命的多少开始缩小
var shrink_start: float = 0.3
var player: Player
var arena_center: Vector3 = Vector3.ZERO
var arena_radius: float = 20.0
var color: Color = Color(0.95, 0.45, 0.6)

var _age: float = 0.0
var _tail: MeshInstance3D


func _ready() -> void:
    var mesh := SphereMesh.new()
    mesh.radius = hit_radius
    mesh.height = hit_radius * 2.0
    mesh.radial_segments = 12
    mesh.rings = 6
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.emission_enabled = true
    m.emission = color
    m.emission_energy_multiplier = 1.5
    mesh.material = m
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(mi)
    # 拖一条短尾巴，看得出往哪飞
    var tail := MeshInstance3D.new()
    var cyl := CylinderMesh.new()
    cyl.top_radius = hit_radius * 0.6
    cyl.bottom_radius = 0.0
    cyl.height = hit_radius * 5.0
    var tm := StandardMaterial3D.new()
    tm.albedo_color = Color(color, 0.5)
    tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    cyl.material = tm
    tail.mesh = cyl
    tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(tail)
    _tail = tail
    _orient_tail()


## 尾巴始终拖在飞行方向的后面（弹道会拐弯，尾巴要跟着转）
func _orient_tail() -> void:
    if _tail == null or velocity.length_squared() < 0.0001:
        return
    var back: Vector3 = -velocity.normalized()
    _tail.position = back * hit_radius * 2.5
    _tail.basis = Basis(Quaternion(Vector3.UP, -back)) if back.dot(Vector3.UP) > -0.999 else Basis(Vector3.RIGHT, PI)


## 现在的大小（1 = 刚射出来，0 = 散掉）：伤害和判定半径都按它缩
func size_ratio() -> float:
    var t: float = clampf(_age / maxf(lifetime, 0.001), 0.0, 1.0)
    return 1.0 - clampf((t - shrink_start) / maxf(1.0 - shrink_start, 0.001), 0.0, 1.0)


func _physics_process(delta: float) -> void:
    if delta <= 0.0:
        return
    _age += delta
    # 软追踪：朝玩家转，但每秒最多转 turn_rate
    if player != null and is_instance_valid(player) and velocity.length_squared() > 0.0001:
        var want: Vector3 = (player.global_position - global_position).normalized()
        var cur: Vector3 = velocity.normalized()
        var ang: float = cur.angle_to(want)
        var axis: Vector3 = cur.cross(want)
        if ang > 0.0001 and axis.length_squared() > 0.000001:
            velocity = cur.rotated(axis.normalized(), minf(turn_rate * delta, ang)) * velocity.length()
    global_position += velocity * delta
    _orient_tail()
    var size: float = size_ratio()
    scale = Vector3.ONE * maxf(size, 0.01)
    if size <= 0.0 or global_position.distance_to(arena_center) > arena_radius:
        queue_free()
        return
    if player == null or not is_instance_valid(player):
        return
    var reach: float = hit_radius * size + player.body_radius
    if global_position.distance_to(player.global_position) <= reach:
        player.take_damage(damage * size, velocity.normalized() * knockback * size, "shot")
        queue_free()
