class_name Shooter
extends Enemy
## 第二种敌人：分泌型射手（DESIGN《第二种敌人：分泌型射手》，2026-11-29 定案）。
## 开发者："可以整一个远程的，通过分泌蛋白来攻击，就是那种射手，血量薄一点，有攻击间隔的。"
##
## 行为循环：靠近到偏好距离 → 站定 → 蓄力（看得见 + 3D 定位音）→ 发射软追踪弹 → 僵住 → 站着继续下一轮
## 玩家在附近出刀时：**闪避一次**（离散的一下冲开），然后冷却。
## 2026-11-29 开发者提出用闪避代替持续后退：后退是连续的，玩家读不到"现在能不能追上"；
## 闪避是一次性、看得见、有冷却的，所以**可以被骗出来**——虚晃一刀骗掉闪避，再趁冷却真打。
## 可惩罚的窗口：蓄力、僵住、闪避冷却。必须守住：
##   - 蓄力期间不许闪避（它的承诺）；僵住期间也不闪（那是给重击的窗口）
##   - 平时不追岗位：近战敌人的"岗位"跟着玩家走，玩家冲过来岗位也跟着退，等于一直在逃。射手只在"离太远"时靠近
## 死后留一片只伤玩家的毒素（ToxinPool）

@export_group("射手 · 站位")
## 偏好距离（米）和容差：比这个范围远就靠近，在范围内就站着
@export var shoot_distance: float = 10.0
@export var distance_tolerance: float = 2.5
## 闪避：玩家在这么近（米）以内开始出刀（含出手前的准备）就闪。重击伸出去约 5 米，所以给到 6
@export var dodge_trigger_distance: float = 6.0
## 闪避的速度（米/秒）和持续时间（秒）：短促的一下冲开，偏向侧面（还带一点往后）
@export var dodge_speed: float = 16.0
@export var dodge_time: float = 0.25
## 闪一次之后多久（秒）才能再闪。这段冷却是可惩罚的窗口：骗掉闪避之后的真打就在这里
@export var dodge_cooldown: float = 4.0

@export_group("射手 · 攻击")
## 蓄力（秒）：站着不动、膨胀变色、3D 起手音。蓄力中被打会被打断
@export var charge_time: float = 0.9
## 发射后僵住多久（秒）：和重击对照着给——重击前摇 0.35 + 伸出约 0.2 + 挥 0.25，再加上冲过去的时间
@export var stagger_time: float = 1.2
## 两轮射击之间的间隔（秒，在范围内随机）
@export var fire_cooldown_min: float = 2.0
@export var fire_cooldown_max: float = 3.5
## 超过这个距离（米）不开火
@export var fire_max_range: float = 18.0
## 子弹按"香蕉球"飞（2026-11-29 第二次重做，见 ToxinShot）：出手偏一个大角度，沿圆弧弯回玩家**出手时**的位置。
## 方向可预测（只随路程转），速度不可预测（由慢到快 + 低频起伏）。设定上它认得免疫细胞身上的受体（CD11b 等）
## 出手偏角（度）
@export var shot_curve_deg: float = 40.0
## 速度：起始 / 弯到目标点时（米/秒）；起伏幅度（比例）、起伏频率（赫兹）
@export var shot_speed_start: float = 7.0
@export var shot_speed_end: float = 18.0
@export_range(0.0, 0.8) var shot_speed_wobble: float = 0.3
@export var shot_speed_wobble_hz: float = 1.2
## 很弱的修正（度/秒）：不做强力追踪，轨迹基本在出手那一刻就定了
@export var shot_track_deg: float = 12.0
## 过了目标点之后再飞多远（米）缩到没有（伤害跟着大小降）
@export var shot_fade_distance: float = 6.0
@export var shot_damage: float = 12.0
@export var shot_knockback: float = 6.0
@export var shot_radius: float = 0.3

@export_group("射手 · 死亡残留")
## 毒素的半径（米）、持续时间（秒）、每秒伤害。2026-11-29 开发者："属实没什么危险"（2.2 → 3.5）
@export var pool_radius: float = 3.5
@export var pool_duration: float = 6.0
@export var pool_dps: float = 6.0

@export_group("射手 · 外观")
## 血量薄：靠距离活着（近战敌人 40）
@export var shooter_health: float = 20.0
## 膜色：和近战的橄榄黄绿分开，一眼认出"这只是射手"
@export var shooter_color: Color = Color(0.72, 0.32, 0.48)

const SHOOTER_LABELS: PackedStringArray = ["射手", "蓄力", "发射", "僵住", "受击", "死亡"]

## 吐出来那一下的身体前伸（1 → 0 衰减）
var _spit_pulse: float = 0.0
## 这一次死亡已经留过毒池了（一次死亡只留一个，复活时清掉）
var _pool_spawned: bool = false
var _dodge_left: float = 0.0
var _dodge_cd: float = 0.0
var _dodge_dir: Vector3 = Vector3.ZERO


func _ready() -> void:
    # 这几项借用近战敌人的同名机制：前摇 = 蓄力，硬直 = 僵住，攻击间隔 = 射击间隔
    max_health = shooter_health
    windup_time = charge_time
    recover_time = stagger_time
    attack_cooldown_min = fire_cooldown_min
    attack_cooldown_max = fire_cooldown_max
    preferred_distance = shoot_distance
    color_idle = shooter_color
    # 分泌要全身出力（2026-11-29 开发者"用尽全力的那个感觉"）：蓄力时整个身体往里收缩（近战是膨胀），吐出时猛地往前一伸
    windup_swell = 0.72
    if look == null:
        look = CellLook.bacteria_default()
        look.membrane_color = shooter_color
        look.core_color = Color(0.3, 0.08, 0.15)
    super._ready()


## 身体姿态：蓄力收缩（基类按 windup_swell 缩）；吐出那一下沿出手方向拉长、两侧收窄，然后弹回
func _visual_basis(facing: Vector3, scale_factor: float) -> Basis:
    var b: Basis = super._visual_basis(facing, scale_factor)
    if _spit_pulse > 0.0:
        _spit_pulse = maxf(_spit_pulse - get_physics_process_delta_time() / 0.25, 0.0)
        var p: float = sin(_spit_pulse * PI * 0.5)
        # 基类的朝向是 -Z 指向出手方向
        b = b * Basis.from_scale(Vector3(1.0 - 0.2 * p, 1.0 - 0.2 * p, 1.0 + 0.6 * p))
    return b


func _state_name() -> String:
    if _dodge_left > 0.0:
        return "闪避"
    return SHOOTER_LABELS[_state]


func _tick_state(delta: float) -> void:
    _dodge_cd -= delta
    match _state:
        State.APPROACH:
            _cooldown -= delta
            # 方位照样和其他敌人互相排斥（占住球面），只是不一定去岗位
            _update_home_dir(delta)
            var to_player: Vector3 = _player.global_position - global_position
            var dist: float = to_player.length()
            if _dodge_left > 0.0:
                # 闪避：一下冲开，直接给速度（不走加速度），干脆；冲完立刻刹住，不往外滑
                _dodge_left -= delta
                velocity = _dodge_dir * dodge_speed
                if _dodge_left <= 0.0:
                    velocity *= 0.1
            elif _dodge_cd <= 0.0 and dist < dodge_trigger_distance and _player_is_attacking():
                _start_dodge(to_player)
            elif dist > shoot_distance + distance_tolerance:
                _steer_to_post(delta, 1.0)
            else:
                # 站着：不跟着玩家的岗位走
                _move_toward_velocity(Vector3.ZERO, delta)
            if _cooldown <= 0.0 and _dodge_left <= 0.0 and dist <= fire_max_range:
                _enter(State.WINDUP)

        State.WINDUP:
            # 蓄力：站定，不许逃；方向一直跟着玩家，到最后一小段才定住（发射前有一瞬间是固定的，躲得开）
            _move_toward_velocity(Vector3.ZERO, delta)
            if _windup_progress() < windup_track_until:
                _track_attack_dir(delta)
            if _state_timer <= 0.0:
                # 发射是一瞬间的事：同一帧射出并进入僵住
                _enter(State.ATTACK)
                _fire()
                _enter(State.RECOVER)

        State.ATTACK:
            _enter(State.RECOVER)

        State.RECOVER, State.HITSTUN:
            velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-knockback_damping * delta))
            if _state_timer <= 0.0:
                _enter(State.APPROACH)


## 玩家开始出刀了没有（含出手前的准备）：骗闪避靠的就是这个
func _player_is_attacking() -> bool:
    return _player._pod_state != Player.PodState.IDLE and _player._pod_state != Player.PodState.RETRACTING


## 往侧面冲开，带一点往后；侧向随机。冲完要冷却
func _start_dodge(to_player: Vector3) -> void:
    var away: Vector3 = -to_player.normalized()
    var side: Vector3 = away.cross(Vector3.UP)
    if side.length_squared() < 0.01:
        side = away.cross(Vector3.RIGHT)
    side = side.normalized() * (1.0 if randf() < 0.5 else -1.0)
    _dodge_dir = (side + away * 0.5).normalized()
    _dodge_left = dodge_time
    _dodge_cd = dodge_cooldown
    var sfx: Node = get_node_or_null(^"/root/Sfx")
    if sfx != null:
        sfx.call(&"play_at", &"swing", global_position)


func _move_toward_velocity(target: Vector3, delta: float) -> void:
    velocity = velocity.lerp(target, 1.0 - exp(-acceleration * 2.0 * delta))


## 射手没有冲撞
func _after_attack_move() -> void:
    pass


func _fire() -> void:
    var shot := ToxinShot.new()
    shot.curve_deg = shot_curve_deg
    shot.speed_start = shot_speed_start
    shot.speed_end = shot_speed_end
    shot.speed_wobble = shot_speed_wobble
    shot.speed_wobble_hz = shot_speed_wobble_hz
    shot.track_deg = shot_track_deg
    shot.fade_distance = shot_fade_distance
    shot.damage = shot_damage
    shot.knockback = shot_knockback
    shot.hit_radius = shot_radius
    shot.player = _player
    shot.arena_center = _player.arena_center
    shot.arena_radius = _player.arena_radius
    shot.color = shooter_color.lightened(0.3)
    get_parent().add_child(shot)
    shot.launch(global_position + _attack_dir * 0.6, _player.global_position)
    # 吐出来的那一下：全身往前一伸再弹回（见 _visual_basis）
    _spit_pulse = 1.0
    var sfx: Node = get_node_or_null(^"/root/Sfx")
    if sfx != null:
        sfx.call(&"play_at", &"swing", global_position)


func _on_died() -> void:
    if _pool_spawned:
        return
    _pool_spawned = true
    var pool := ToxinPool.new()
    pool.radius = pool_radius
    pool.duration = pool_duration
    pool.dps = pool_dps
    pool.player = _player
    # **先**放好位置再加进场景：毒雾的粒子有预热，加进场景的那一刻就开始模拟。
    # 以前是先加进去再挪位置，预热的那一团粒子留在了场景原点——开发者看到的"在别处同时生成第二块毒圈"就是它
    var parent := get_parent() as Node3D
    pool.position = parent.to_local(global_position) if parent != null else global_position
    get_parent().add_child(pool)


func _respawn() -> void:
    _pool_spawned = false
    super._respawn()
