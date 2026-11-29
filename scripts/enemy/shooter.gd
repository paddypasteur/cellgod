class_name Shooter
extends Enemy
## 第二种敌人：分泌型射手（DESIGN《第二种敌人：分泌型射手》，2026-11-29 定案）。
## 开发者："可以整一个远程的，通过分泌蛋白来攻击，就是那种射手，血量薄一点，有攻击间隔的。"
##
## 行为循环：退开到偏好距离 → 站定 → 蓄力（看得见 + 3D 定位音）→ 发射弹道 → 僵住
##            → 玩家还贴着、后退冷却也好了：再退；否则站着继续下一轮
## 两个可惩罚的窗口：蓄力、僵住——这是游戏里第一个能让重击有用武之地的硬直（重击的数值一个都没动）。
## 必须守住：
##   - 蓄力期间不许逃（它的承诺，否则玩家永远追不上）
##   - 后退有冷却：零重力球面没有墙，会后退的远程敌人能无限后退，把战斗拖成追不上的风筝局
##   - 平时不追岗位：近战敌人的"岗位"跟着玩家走，玩家冲过来岗位也跟着退，等于一直在逃。
##     射手只在"离太远"时靠近、只在"后退冷却好了"时后退，其余时间站着
## 死后留一片只伤玩家的毒素（ToxinPool）

@export_group("射手 · 站位")
## 偏好距离（米）和容差：比这个范围远就靠近，在范围内就站着
@export var shoot_distance: float = 10.0
@export var distance_tolerance: float = 2.5
## 玩家贴到多近（米）才考虑后退
@export var retreat_trigger_distance: float = 5.0
## 后退的速度（米/秒）和一次退多久（秒）
@export var retreat_speed: float = 7.0
@export var retreat_time: float = 0.8
## 退一次之后要站着多久才能再退（秒）。这段冷却也是一个可惩罚的窗口
@export var retreat_cooldown: float = 4.0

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
## 弹道：速度（米/秒，别太快——要能看准躲开）、伤害、把玩家推开的速度、判定半径（米）
@export var shot_speed: float = 9.0
@export var shot_damage: float = 12.0
@export var shot_knockback: float = 6.0
@export var shot_radius: float = 0.3

@export_group("射手 · 死亡残留")
## 毒素的半径（米）、持续时间（秒）、每秒伤害。先给保守值
@export var pool_radius: float = 2.2
@export var pool_duration: float = 6.0
@export var pool_dps: float = 6.0

@export_group("射手 · 外观")
## 血量薄：靠距离活着（近战敌人 40）
@export var shooter_health: float = 20.0
## 膜色：和近战的橄榄黄绿分开，一眼认出"这只是射手"
@export var shooter_color: Color = Color(0.72, 0.32, 0.48)

const SHOOTER_LABELS: PackedStringArray = ["射手", "蓄力", "发射", "僵住", "受击", "死亡"]

var _retreat_left: float = 0.0
var _retreat_cd: float = 0.0


func _ready() -> void:
    # 这几项借用近战敌人的同名机制：前摇 = 蓄力，硬直 = 僵住，攻击间隔 = 射击间隔
    max_health = shooter_health
    windup_time = charge_time
    recover_time = stagger_time
    attack_cooldown_min = fire_cooldown_min
    attack_cooldown_max = fire_cooldown_max
    preferred_distance = shoot_distance
    color_idle = shooter_color
    if look == null:
        look = CellLook.bacteria_default()
        look.membrane_color = shooter_color
        look.core_color = Color(0.3, 0.08, 0.15)
    super._ready()


func _state_name() -> String:
    return SHOOTER_LABELS[_state]


func _tick_state(delta: float) -> void:
    _retreat_cd -= delta
    match _state:
        State.APPROACH:
            _cooldown -= delta
            # 方位照样和其他敌人互相排斥（占住球面），只是不一定去岗位
            _update_home_dir(delta)
            var to_player: Vector3 = _player.global_position - global_position
            var dist: float = to_player.length()
            if _retreat_left > 0.0:
                _retreat_left -= delta
                _move_toward_velocity(-to_player.normalized() * retreat_speed, delta)
            elif dist < retreat_trigger_distance and _retreat_cd <= 0.0:
                _retreat_left = retreat_time
                _retreat_cd = retreat_time + retreat_cooldown
            elif dist > shoot_distance + distance_tolerance:
                _steer_to_post(delta, 1.0)
            else:
                # 站着：不跟着玩家的岗位走
                _move_toward_velocity(Vector3.ZERO, delta)
            if _cooldown <= 0.0 and _retreat_left <= 0.0 and dist <= fire_max_range:
                _enter(State.WINDUP)

        State.WINDUP:
            # 蓄力：站定，不许逃；方向一直跟着玩家，到最后一小段才定住（发射前有一瞬间是固定的，躲得开）
            _move_toward_velocity(Vector3.ZERO, delta)
            if _windup_progress() < windup_track_until:
                _attack_dir = _dir_to_player()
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


func _move_toward_velocity(target: Vector3, delta: float) -> void:
    velocity = velocity.lerp(target, 1.0 - exp(-acceleration * 2.0 * delta))


## 射手没有冲撞
func _after_attack_move() -> void:
    pass


func _fire() -> void:
    var shot := ToxinShot.new()
    shot.velocity = _attack_dir * shot_speed
    shot.damage = shot_damage
    shot.knockback = shot_knockback
    shot.hit_radius = shot_radius
    shot.player = _player
    shot.arena_center = _player.arena_center
    shot.arena_radius = _player.arena_radius
    shot.color = shooter_color.lightened(0.3)
    get_parent().add_child(shot)
    shot.global_position = global_position + _attack_dir * 0.6
    var sfx: Node = get_node_or_null(^"/root/Sfx")
    if sfx != null:
        sfx.call(&"play_at", &"swing", global_position)


func _on_died() -> void:
    var pool := ToxinPool.new()
    pool.radius = pool_radius
    pool.duration = pool_duration
    pool.dps = pool_dps
    pool.player = _player
    get_parent().add_child(pool)
    pool.global_position = global_position
