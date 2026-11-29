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
var _cloud: CPUParticles3D
## 刚加进场景时所在的位置（测试用：确认不是先在原点出生再挪过去）
var spawned_at: Vector3 = Vector3.INF


func _ready() -> void:
    spawned_at = global_position
    # 一团飘动的粒子云（2026-11-29 开发者："它怎么是一个圆圈的，看起来太简陋"——以前是一个半透明球）
    _cloud = CPUParticles3D.new()
    var mote := SphereMesh.new()
    mote.radius = 0.14
    mote.height = 0.28
    mote.radial_segments = 6
    mote.rings = 3
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.vertex_color_use_as_albedo = true
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mote.material = m
    _cloud.mesh = mote
    _cloud.amount = 90
    _cloud.lifetime = 2.0
    _cloud.lifetime_randomness = 0.5
    _cloud.preprocess = 1.0
    # 粒子跟着毒池走（本地坐标），预热出来的那一团不会落在别处
    _cloud.local_coords = true
    _cloud.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
    _cloud.emission_sphere_radius = radius * 0.85
    _cloud.direction = Vector3.UP
    _cloud.spread = 180.0
    _cloud.initial_velocity_min = 0.1
    _cloud.initial_velocity_max = 0.5
    _cloud.gravity = Vector3.ZERO
    _cloud.damping_min = 0.2
    _cloud.damping_max = 0.6
    _cloud.scale_amount_min = 0.6
    _cloud.scale_amount_max = 2.0
    # 淡入 → 飘着 → 淡出（不是一出现就满亮、到点啪地没了）
    var ramp := Gradient.new()
    ramp.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
    ramp.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.0)])
    _cloud.color_ramp = ramp
    _cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(_cloud)


func _physics_process(delta: float) -> void:
    _age += delta
    # 最后一段不再冒新的，现有的自然散掉，看得出它快没了；伤害在 duration 到点时停
    if _age >= duration - _cloud.lifetime * 0.5:
        _cloud.emitting = false
    if _age >= duration + _cloud.lifetime:
        queue_free()
        return
    if _age >= duration:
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
