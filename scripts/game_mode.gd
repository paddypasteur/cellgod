class_name GameMode
extends RefCounted
## 当前玩的是哪个模式（静态变量：重新加载场景也保留，选单换模式就是改这里再重载场景）。
##   wave     = 波次测试台（默认）
##   practice = 单练：只刷一种敌人，打完自动再刷，倒下了满血继续（2026-11-29 开发者："让我能单独体验每个敌人，我好对他们进行改动"）

const KINDS: PackedStringArray = ["melee", "shooter", "coccus"]
const KIND_NAMES: Dictionary = {"melee": "近战", "shooter": "射手", "coccus": "球菌"}

static var mode: String = "wave"
static var practice_kind: String = "melee"
static var practice_count: int = 1


static func describe() -> String:
    if mode == "practice":
        return "单练：%s × %d" % [KIND_NAMES.get(practice_kind, practice_kind), practice_count]
    return "波次测试台"


static func scene_for(kind: String) -> PackedScene:
    match kind:
        "shooter":
            return load("res://scenes/shooter.tscn")
        "coccus":
            return load("res://scenes/coccus.tscn")
    return load("res://scenes/enemy.tscn")
