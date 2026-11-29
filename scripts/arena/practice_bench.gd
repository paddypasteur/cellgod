class_name PracticeBench
extends Node
## 单练（2026-11-29 开发者："给我设置一个简单的 UI，然后设计个模式，让我能单独体验每个敌人，我好对他们进行改动"）。
## 只刷一种敌人（GameMode.practice_kind × practice_count），全部打倒后过一会儿自动再刷一批；
## 玩家倒下就满血继续（沙盒规则），没有结束——这是用来分离"是哪个敌人的问题"的，不是挑战
## 单练的反馈能直接对上具体对象，不用再从一锅混战里分辨

## 全部打倒后多久（秒）再刷下一批
@export var respawn_delay: float = 2.0
## 离玩家多远刷出来（米），方向随机（上下也随机）
@export var spawn_distance: float = 8.0

var player: Player
var enemy_parent: Node3D
var arena_center: Vector3 = Vector3.ZERO
var arena_radius: float = 20.0

var _timer: float = 1.0
var _batches: int = 0
var _kills: int = 0
var _hud: Control


func _ready() -> void:
    add_to_group(&"practice_bench")
    var layer := CanvasLayer.new()
    layer.layer = 5
    add_child(layer)
    _hud = PracticeHud.new()
    _hud.bench = self
    layer.add_child(_hud)


func _process(delta: float) -> void:
    if _count_alive() > 0:
        return
    _timer -= delta
    if _timer <= 0.0:
        _spawn_batch()
        _timer = respawn_delay


func _count_alive() -> int:
    var n: int = 0
    for c: Node in enemy_parent.get_children():
        var e := c as Enemy
        if e != null and not e.is_queued_for_deletion() and e._state != Enemy.State.DEAD:
            n += 1
    return n


func _spawn_batch() -> void:
    _batches += 1
    var scene: PackedScene = GameMode.scene_for(GameMode.practice_kind)
    for i: int in GameMode.practice_count:
        var e := scene.instantiate() as Enemy
        e.respawn_delay = 0.0
        var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-0.6, 0.6), randf_range(-1.0, 1.0))
        if dir.length_squared() < 0.01:
            dir = Vector3.FORWARD
        var pos: Vector3 = player.global_position + dir.normalized() * spawn_distance
        var off: Vector3 = pos - arena_center
        if off.length() > arena_radius - 2.0:
            pos = arena_center + off.normalized() * (arena_radius - 2.0)
        enemy_parent.add_child(e)
        e.global_position = pos
        e.died.connect(_on_died.bind(e))
    var logger: Node = get_tree().get_first_node_in_group(&"playtest_logger")
    if logger != null:
        logger.call(&"log_event", "practice_batch", "%s/%d/%d" % [GameMode.practice_kind, GameMode.practice_count, _batches])


func _on_died(e: Enemy) -> void:
    if not (e is CoccusFragment):
        _kills += 1
    get_tree().create_timer(1.0, false).timeout.connect(e.queue_free)


func get_kills() -> int:
    return _kills


func get_alive() -> int:
    return _count_alive()
