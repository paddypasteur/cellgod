class_name CoccusFragment
extends Enemy
## 球菌群体掉出来的碎片（DESIGN《第三种敌人：球菌群体》2026-11-29 重写："威胁来自碎片，不是本体"）。
## 开发者："它本体的攻击频率应该是很低的，要是打完散出来很多小菌体、也像撞击的攻击会好一点。"
## 散在外面：快、撞击攻击、单个很弱（近战的那套前摇 → 冲撞，只是更小更快）。
## 本体按固定节奏召集时飞回去并入——**除非先被清掉；清掉的永久减少**。飞回去的路上不攻击，但打得到

@export_group("碎片")
@export var fragment_health: float = 8.0
@export var fragment_damage: float = 5.0
## 飞回本体的速度（米/秒）
@export var return_speed: float = 7.0
## 刚掉出来时被弹开的速度（米/秒）
@export var burst_speed: float = 8.0
@export var fragment_color: Color = Color(0.92, 0.75, 0.25)
## 刚掉出来的这么久（秒）碰不到：以前一出来就被顺手砍掉（2026-11-29 开发者："一出来就被斩，感觉很没用"）。
## 这段时间半透明，看得出"现在打不着"
@export var spawn_invuln_time: float = 0.25

## 所属的本体（召集时飞回它那里）
var body: Coccus
var _returning: bool = false


func _ready() -> void:
    max_health = fragment_health
    attack_damage = fragment_damage
    move_speed = 8.0
    acceleration = 6.0
    preferred_distance = 3.0
    engage_tolerance = 1.5
    windup_time = 0.45
    lunge_speed = 18.0
    lunge_distance = 5.0
    recover_time = 0.6
    attack_cooldown_min = 1.2
    attack_cooldown_max = 2.5
    attack_knockback = 5.0
    color_idle = fragment_color
    body_radius = 0.35
    # 杂兵：打中不定格
    minor = true
    if look == null:
        look = CellLook.bacteria_default()
        look.membrane_color = fragment_color
        look.core_color = Color(0.55, 0.38, 0.08)
        look.core_scale = 0.6
    super._ready()
    # 出生无敌：先不进索敌、碰撞关掉（基类 _ready 会把它加进索敌，所以要在它之后），到点再打开
    if spawn_invuln_time > 0.0:
        remove_from_group(&"target")
        _invulnerable = true
        _collision.disabled = true


var _invulnerable: bool = false


func _physics_process(delta: float) -> void:
    super._physics_process(delta)
    if _invulnerable:
        spawn_invuln_time -= delta
        _collision.disabled = true
        _material.set_shader_parameter(&"body_alpha", 0.12)
        if spawn_invuln_time <= 0.0:
            _invulnerable = false
            _collision.disabled = false
            _material.set_shader_parameter(&"body_alpha", look.membrane_alpha)
            if _state != State.DEAD:
                add_to_group(&"target")


func is_invulnerable() -> bool:
    return _invulnerable


func _state_name() -> String:
    return "回聚" if _returning else ("球菌" if _state == State.APPROACH else super._state_name())


## 被召集：停下手上的事，飞回本体
func start_return() -> void:
    if _state == State.DEAD:
        return
    _returning = true
    _enter(State.APPROACH)


func is_returning() -> bool:
    return _returning


func _tick_state(delta: float) -> void:
    if not _returning:
        super._tick_state(delta)
        return
    if body == null or not is_instance_valid(body) or body._state == State.DEAD:
        # 本体没了：没处可回，接着打
        _returning = false
        return
    var to_body: Vector3 = body.global_position - global_position
    # 碰到就并入：两边的碰撞体会互相顶住，所以把两边的半径都算上
    if to_body.length() <= body._radius + body_radius + 0.25:
        body.absorb_fragment(self)
        return
    velocity = velocity.lerp(to_body.normalized() * return_speed, 1.0 - exp(-4.0 * delta))
