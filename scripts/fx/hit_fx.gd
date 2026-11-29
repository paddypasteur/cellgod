class_name HitFx
extends Node3D
## 命中溅射（白盒版）。DESIGN《命中特效的结构》（2026-11-28，按行业做法重写）：
## 命中特效分三层，能量全压在前面：
##   1 一闪（1–4 帧，接触点一片白）——画在目标自己的膜上，见 HitWobble.strike / 膜着色器
##   2 斩痕（横过接触点的一道痕）——同上，画在膜上，所以永远在目标轮廓之内
##   3 溅射（本脚本）：沿锥轴的**拉长条**，边走边淡；外加少量碎屑
## 2026-11-29：**溅射挂在被击中的目标身上、跟着它走**。以前用世界坐标，敌人被击退飞出两个身位，
## 溅射留在原地——开发者看到的"旁边空地上一坨"就是敌人刚才待过的地方。
## 按开发者的示意图（docs/img/hit_fx_sketch_2026-11-29.jpg）：主体是几条贴着接触点、顺着切口的细长划痕，
## 短条只有十来个，全部贴着接触点，散开一点点就没
## 硬规矩：
##   - 溅射不是白的（"白"只在一闪里）：颜色取目标自己的膜色提亮
##   - 飞得最远也不超过目标半径：初速按目标半径钳制（飞行距离 ≈ 初速 ÷ 黏滞）
##   - 淡出跟着减速走：停下来的时候已经透明，不在半空悬着（以前那一坨白点就是悬停的粒子）
##   - 总寿命 < 轻击最短出刀间隔：下一刀来之前清干净（调用方给 max_life）
## 自己用 _process 推，命中定格时全局时间冻结、delta = 0，溅射停在那一帧

## 黏滞：速度每秒衰减到 exp(-DRAG) 倍。15 ≈ 0.2 秒衰减到 5%
const DRAG: float = 15.0
## 速度降到初速的这个比例以下就完全透明
const FADE_SPEED_RATIO: float = 0.15

var _pos: PackedVector3Array = PackedVector3Array()
var _vel: PackedVector3Array = PackedVector3Array()
var _v0: PackedFloat32Array = PackedFloat32Array()
var _len: PackedFloat32Array = PackedFloat32Array()
var _debris: PackedByteArray = PackedByteArray()
var _age: float = 0.0
var _max_life: float = 0.3
var _mm: MultiMesh = null
var _color: Color = Color.WHITE
var _stretch: float = 3.0
var _thickness: float = 0.03


## parent：被击中的目标（溅射挂在它身上跟着走）；at：表面接触点；normal：那里的外法线；
## slash_dir：刀在命中点的运动方向（溅射锥逆着它张开、划痕顺着它画）；
## target_radius：目标半径（钳制飞行距离）；max_life：总寿命上限（秒）；color：溅射颜色（目标的膜色提亮）
static func spawn(parent: Node, at: Vector3, normal: Vector3, slash_dir: Vector3, tier: HitTier,
        target_radius: float, max_life: float, color: Color) -> void:
    if parent == null or tier == null:
        return
    var fx := HitFx.new()
    parent.add_child(fx)
    fx.global_position = at
    # 目标会转（敌人的身体节点不转，但以后的目标不一定）：只跟位置，不跟朝向
    fx.top_level = false
    fx._build(normal.normalized(), slash_dir.normalized(), tier, target_radius, max_life, color)


## 锥轴：在"刀来的方向"和"表面法线"之间取，斜砍时整体偏向来向一侧；保证朝外，不往身体里溅
static func cone_axis(normal: Vector3, slash_dir: Vector3, toward_incoming: float) -> Vector3:
    var axis: Vector3 = (-slash_dir * toward_incoming + normal * (1.0 - toward_incoming)).normalized()
    if axis.dot(normal) < 0.2:
        axis = (axis + normal * (0.2 - axis.dot(normal) + 0.05)).normalized()
    return axis


func _build(normal: Vector3, slash_dir: Vector3, tier: HitTier, target_radius: float, max_life: float, color: Color) -> void:
    var cfg: ImpactConfig = tier.config if tier.config != null else ImpactConfig.get_default()
    _max_life = minf(max_life, cfg.splash_time + cfg.debris_time)
    _color = color
    _stretch = cfg.streak_stretch
    _thickness = tier.get_particle_size() * 0.15
    var count: int = tier.get_particle_count()
    if count <= 0 or _max_life <= 0.0:
        queue_free()
        return
    var axis: Vector3 = cone_axis(normal, slash_dir, cfg.splash_toward_incoming)
    # 划痕方向：刀的运动方向去掉法线分量，贴着表面
    var along: Vector3 = slash_dir - normal * slash_dir.dot(normal)
    if along.length_squared() < 0.0001:
        along = normal.cross(Vector3.UP)
    along = along.normalized()
    var across: Vector3 = normal.cross(along).normalized()
    # 飞得最远（初速 ÷ 黏滞）不超过目标半径 × 比例
    var speed: float = minf(tier.get_particle_speed(), target_radius * cfg.splash_reach_ratio * DRAG)
    var base_len: float = tier.get_particle_size()
    var box := BoxMesh.new()
    box.size = Vector3.ONE
    var m := StandardMaterial3D.new()
    m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.vertex_color_use_as_albedo = true
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    box.material = m
    var scratches: int = cfg.scratch_count
    _mm = MultiMesh.new()
    _mm.transform_format = MultiMesh.TRANSFORM_3D
    _mm.use_colors = true
    _mm.mesh = box
    _mm.instance_count = count + scratches
    var mmi := MultiMeshInstance3D.new()
    mmi.multimesh = _mm
    mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(mmi)
    var side_a: Vector3 = axis.cross(Vector3.UP)
    if side_a.length_squared() < 0.01:
        side_a = axis.cross(Vector3.RIGHT)
    side_a = side_a.normalized()
    var side_b: Vector3 = axis.cross(side_a).normalized()
    var half: float = deg_to_rad(cfg.splash_cone_deg * 0.5)
    for i: int in count + scratches:
        if i >= count:
            # 划痕：几条细长线，顺着切口、横过接触点，长度按目标半径，彼此错开一点；几乎不动
            var k: int = i - count
            var offset: Vector3 = across * (k - (scratches - 1) * 0.5) * target_radius * 0.12 + along * randf_range(-0.1, 0.1) * target_radius
            _pos.append(offset + normal * 0.02)
            _vel.append(along * target_radius * 1.5)
            _v0.append(target_radius * 1.5)
            _len.append(target_radius * cfg.scratch_length_ratio * randf_range(0.8, 1.2))
            _debris.append(2)
            continue
        # 短条：空心锥里散开一点点
        var spread: float = lerpf(half * cfg.splash_hollow, half, randf())
        var around: float = randf() * TAU
        var dir: Vector3 = (axis * cos(spread) + (side_a * cos(around) + side_b * sin(around)) * sin(spread)).normalized()
        var v: float = minf(speed * randf_range(0.7, 1.3), target_radius * cfg.splash_reach_ratio * DRAG)
        _pos.append(Vector3.ZERO)
        _vel.append(dir * v)
        _v0.append(maxf(v, 0.001))
        _len.append(base_len * randf_range(0.8, 1.2))
        _debris.append(0)
    _write()
    # 计时器跟着游戏时间走：命中定格冻结时不会提前删
    get_tree().create_timer(_max_life + 0.05, false).timeout.connect(queue_free)


func _process(delta: float) -> void:
    if _mm == null or delta <= 0.0:
        return
    _age += delta
    var keep: float = exp(-DRAG * delta)
    for i: int in _pos.size():
        _pos[i] += _vel[i] * delta
        _vel[i] = _vel[i] * keep
    _write()


## 第 i 颗现在的不透明度。淡出跟着减速走：停下时已经透明；总寿命到了无论如何清零
func alpha_of(i: int) -> float:
    var life: float = maxf(_max_life, 0.001)
    var ratio: float = _vel[i].length() / _v0[i]
    var a: float = clampf((ratio - FADE_SPEED_RATIO) / (1.0 - FADE_SPEED_RATIO), 0.0, 1.0)
    return a * (1.0 - clampf((_age - life * 0.7) / (life * 0.3), 0.0, 1.0))


func _write() -> void:
    for i: int in _pos.size():
        var v: Vector3 = _vel[i]
        var ratio: float = v.length() / _v0[i]
        var a: float = alpha_of(i)
        # 拉长条：顺着速度方向，越快越长（速度感）；碎屑不拉长
        var length: float = _len[i] if _debris[i] == 2 else _len[i] * (1.0 + _stretch * ratio)
        var basis := Basis.IDENTITY
        if v.length_squared() > 0.000001:
            basis = _basis_y_to(v)
        basis = basis * Basis.from_scale(Vector3(_thickness, length, _thickness))
        # 溅射挂在目标身上：位置是相对接触点的局部坐标，目标飞到哪就跟到哪
        _mm.set_instance_transform(i, Transform3D(basis, _pos[i]))
        _mm.set_instance_color(i, Color(_color, 0.95 * a))


static func _basis_y_to(dir: Vector3) -> Basis:
    var d: Vector3 = dir.normalized()
    if d.length_squared() < 0.0001:
        return Basis.IDENTITY
    if d.dot(Vector3.UP) < -0.9999:
        return Basis(Vector3.RIGHT, PI)
    return Basis(Quaternion(Vector3.UP, d))
