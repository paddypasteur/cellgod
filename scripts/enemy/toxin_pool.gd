class_name ToxinPool
extends Node3D
## 射手死后在原地留下的一片毒素（DESIGN《第二种敌人：分泌型射手》）。
## - **只伤玩家，不伤其他细菌**：真实的分泌系统里，同族细菌靠对应的免疫蛋白不受自家毒素影响。
##   所以它是纯粹的代价，不是玩家能利用的工具——"在哪杀它"才是个真决定
## - **不是墙**：待在里面持续掉血，能穿过去。做成不可通行会在球面上切断路径
## - 每隔一段时间结算一跳，而不是每帧扣：每帧扣会让血条和试玩记录都抖个不停

var radius: float = 2.2
var duration: float = 6.0
## 每秒掉多少血（按跳结算）
var dps: float = 6.0
var tick: float = 0.5
var player: Player
var color: Color = Color(0.75, 0.85, 0.25)

var _age: float = 0.0
var _tick_timer: float = 0.0
var _material: StandardMaterial3D


func _ready() -> void:
    var mesh := SphereMesh.new()
    mesh.radius = radius
    mesh.height = radius * 2.0
    mesh.radial_segments = 24
    mesh.rings = 12
    _material = StandardMaterial3D.new()
    _material.albedo_color = Color(color, 0.22)
    _material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    _material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    # 从里面看也看得见（玩家站在毒里时）
    _material.cull_mode = BaseMaterial3D.CULL_DISABLED
    mesh.material = _material
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(mi)


func _physics_process(delta: float) -> void:
    _age += delta
    # 最后一秒淡掉，看得出它快没了
    var fade: float = clampf(duration - _age, 0.0, 1.0)
    var pulse: float = 0.18 + 0.06 * sin(_age * 4.0)
    _material.albedo_color = Color(color, pulse * fade)
    if _age >= duration:
        queue_free()
        return
    if player == null or not is_instance_valid(player):
        return
    if global_position.distance_to(player.global_position) <= radius + player.body_radius * 0.5:
        _tick_timer += delta
        if _tick_timer >= tick:
            _tick_timer -= tick
            player.take_dot(dps * tick)
    else:
        # 离开再进来从头计时：擦边路过不扣
        _tick_timer = 0.0
