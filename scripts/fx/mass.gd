class_name Mass
extends RefCounted
## 质量系统（DESIGN《质量系统：一个数推导所有物理后果》，2026-11-29 定案）。
## 开发者："我一直在说的质量系统，就是把击退也好、移动速度也好、攻击力也好、体积这些，全部综合起来的一个大致的系统。"
##
## - **质量 = 密度 × 体积**，场上都是细胞、密度默认相同 → 体型直接决定质量（画面和机制不会打架）。
##   以主角的默认体积为 1
## - 碰撞传递的冲量由约化质量决定：受到的击退 ∝ m攻 /(m攻 + m受)，造成的后坐 ∝ m受 /(m攻 + m受)
## - 管：击退、后坐、机械伤害、转向惯性、直线速度上限；削韧先留接口（get_mass）
## - **不管：血量**（独立的难度旋钮）、**化学伤害**（毒素和体型无关）、攻击时长与节奏

## 主角默认的身体半径（米）：它的体积定义为质量 1
const UNIT_RADIUS: float = 0.5


static func unit_volume() -> float:
    return sphere_volume(UNIT_RADIUS)


static func sphere_volume(r: float) -> float:
    return 4.0 / 3.0 * PI * r * r * r


## 胶囊：半径 r、总高 h（含两头半球）
static func capsule_volume(r: float, h: float) -> float:
    var cyl: float = maxf(h - 2.0 * r, 0.0)
    return PI * r * r * cyl + sphere_volume(r)


## 体积对应的等效半径（同体积的球）：转向惯性、速度都按它算
static func equivalent_radius(volume: float) -> float:
    return pow(volume * 3.0 / (4.0 * PI), 1.0 / 3.0)


## 击退 / 后坐的质量系数。按"两边一样重时 = 1"归一化，所以等质量时和冲击系统给的值完全一样：
## 2 × m_from /(m_from + m_to)。m_from = 施力的一方，m_to = 被推的一方
static func push_factor(m_from: float, m_to: float) -> float:
    var total: float = m_from + m_to
    if total <= 0.0:
        return 1.0
    return 2.0 * m_from / total
