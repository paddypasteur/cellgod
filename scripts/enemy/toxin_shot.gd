class_name ToxinShot
extends Node3D
## 射手射出的蛋白凝块（DESIGN《第二种敌人：分泌型射手》：设定上是"分泌出的杀白细胞素被射出"）。
## 直线飞、有飞行时间——看准能躲（玩家可能从背后被打，要靠起手音 + 飞行时间两重机会）。
## 只打玩家。飞出竞技场或飞够时间就消失

var velocity: Vector3 = Vector3.ZERO
var damage: float = 12.0
var knockback: float = 6.0
## 判定半径（米，加上玩家身体半径才算碰到）
var hit_radius: float = 0.3
var lifetime: float = 3.0
var player: Player
var arena_center: Vector3 = Vector3.ZERO
var arena_radius: float = 20.0
var color: Color = Color(0.95, 0.45, 0.6)

var _age: float = 0.0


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
    if velocity.length_squared() > 0.0001:
        var back: Vector3 = -velocity.normalized()
        tail.position = back * hit_radius * 2.5
        tail.basis = Basis(Quaternion(Vector3.UP, -back)) if back.dot(Vector3.UP) > -0.999 else Basis(Vector3.RIGHT, PI)


func _physics_process(delta: float) -> void:
    _age += delta
    global_position += velocity * delta
    if _age > lifetime or global_position.distance_to(arena_center) > arena_radius:
        queue_free()
        return
    if player == null or not is_instance_valid(player):
        return
    var reach: float = hit_radius + player.body_radius
    if global_position.distance_to(player.global_position) <= reach:
        player.take_damage(damage, velocity.normalized() * knockback, "shot")
        queue_free()
