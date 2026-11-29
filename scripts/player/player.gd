class_name Player
extends CharacterBody3D
## 原型主角：无定形免疫细胞。
## 类魂操作：身体有正面，转向移动方向；有索敌目标时打目标，没有时朝正面打。
## 攻击形态是挥扫。被淘汰的方案不留开关，从 git 历史找回：
## 四种旧瞄准方案在 3c64973，直刺在 fa090b9。

signal hit_landed(target: Node, strength: float)
signal health_changed(current: float, maximum: float)
## 血量归零。原型阶段不做死亡流程，发完信号直接回满
signal defeated
## 发起一次闪避，direction 是世界空间单位向量（记录垂直分量用）
signal dodged(direction: Vector3)
## 一次攻击正好落在闪避无敌时间里被躲掉（每次闪避最多发一次）
signal dodge_saved
## 发起一次弹射。direction = 朝目标的方向（记录仰角用），chain_index = 这是本条链的第几次弹射
signal bounced(direction: Vector3, chain_index: int)
## 弹射到达后的自动轻击结束，hit = 有没有打中
signal bounce_strike(hit: bool)
## 一条连招链结束。hits = 链里打中了几下（含开链那一下），bounces = 弹射了几次
signal chain_ended(hits: int, bounces: int, reason: String)
## 弹射飞到目标身边（自动轻击即将出手）
signal bounce_arrived
## 发出一击。kind = "L1"/"L2"/"L3"…（轻击第几段）、"H"（重击）、"auto"（弹射到达后的自动轻击）
signal attack_launched(kind: String)
## 一击挥完，hit = 有没有打中东西（算命中率用）
signal attack_resolved(kind: String, hit: bool)
## 一套轻击连段结束（回到待机或被别的动作打断），length = 这套打了几段
signal combo_ended(length: int)
## 锁定状态变化。kind = "on" / "off" / "switch"
signal lock_changed(kind: String)

## WINDUP = 前摇：轻击是刃在膜上成型（很短），重击是聚合段（看得见的蓄）
enum PodState { IDLE, WINDUP, EXTENDING, SWEEPING, HOLDING, RETRACTING }

@export_group("移动")
## 最大悬浮速度（米/秒）
@export var max_speed: float = 7.0
## 有输入时的加速响应。越大越跟手，越小越"滑"
@export var acceleration: float = 10.0
## 松开输入后的减速响应。越大停得越快
@export var deceleration: float = 6.0
## 上升/下降速度相对水平速度的比例
@export_range(0.0, 2.0) var vertical_speed_scale: float = 0.8

@export_group("朝向")
## 待机/移动时身体转向的速度（度/秒）
@export var turn_speed_deg: float = 720.0
## 重击聚合期间还能慢慢修正朝向的速度（度/秒）。0 = 聚合时完全锁死
@export var windup_turn_speed_deg: float = 180.0
## 按下攻击时若推着方向，立刻转过去再出招（类魂的"按方向+攻击"）
@export var snap_facing_on_attack: bool = true
## 朝向最多能抬头/低头多少度。上升/下降输入会让正面倾斜，0 = 正面永远水平
@export_range(0.0, 89.0) var facing_max_pitch_deg: float = 60.0

@export_group("索敌")
## 只有投影到屏幕上、离屏幕中心不超过"屏幕高度 × 此比例"的敌人才会被选中。
## 选中后攻击直接打向它，身体也转过去：镜头对准谁就打谁
@export_range(0.0, 1.0) var target_screen_radius: float = 0.3
## 伪足射程之外再多给多少米的余量（目标本身有体积，球心稍远一点也打得到）
@export var target_reach_slack: float = 1.0
## 选中标记悬在目标中心上方多高
@export var target_marker_height: float = 1.0
## 索敌点（也是准星位置）相对屏幕中心的偏移，单位是屏幕高度的比例，负 y = 往上。
## 镜头注视着主角，屏幕正中几乎就是主角自己；上移一点，准星才不会压在主角身上，
## 索敌也会优先选主角前上方的敌人，而不是被主角挡住的那只
@export var aim_point_offset: Vector2 = Vector2(0.0, -0.12)
## 当前目标的屏幕距离乘这个系数（<1 = 在位优势），新目标必须比它更近才抢得走。
## 2026-11-25 A/B：0.75（跟手）vs 0.5（粘手），开发者分不出，取余地更大的 0.75
@export_range(0.1, 1.0) var target_keep_bias: float = 0.75
## 换目标后至少锁这么久（秒），除非目标死亡或丢失
@export var target_min_hold: float = 0.15
## 正在前摇或冲刺的敌人，屏幕距离按这个系数打折：同样远时，扑过来的那只优先被选中
@export_range(0.1, 1.0) var threat_bias: float = 0.7
## 已锁定的目标允许多出多少射程、屏幕半径放宽多少倍才丢失，避免在边界上反复进出
@export var keep_extra_range: float = 1.5
@export var keep_screen_radius_scale: float = 1.3

@export_group("上下方向（没有选中目标时）")
## 开关 1：攻击的上下角度跟随镜头俯仰。右摇杆往上看，伪足就往上打
@export var vertical_from_camera: bool = true
## 镜头每偏离默认俯仰 1°，攻击抬高/压低多少度
@export_range(0.0, 2.0) var camera_pitch_follow_ratio: float = 1.0
## 镜头俯仰在默认值附近多少度内不影响攻击，免得轻碰右摇杆攻击就歪
@export_range(0.0, 30.0) var camera_pitch_deadzone_deg: float = 5.0
## 开关 3：方向攻击。按住上升/下降键出招 = 上挑/下砸（丝之歌式）。
## 优先级最高：按着方向时不自动选目标，玩家明确的输入压过自动索敌
@export var directional_attacks: bool = true
## 上挑/下砸的角度（度）。90 = 正上/正下
@export_range(0.0, 90.0) var directional_attack_pitch_deg: float = 70.0
## 方向攻击开启时，出招期间升降键只管方向，不再让身体上下移动
@export var directional_locks_vertical_move: bool = true

@export_group("攻击 · 连续轻击")
## 2026-11-27 开发者定：取消蓄力，改成只狼那种连续轻击。原话："不要太快也不要太慢，中等距离，不要打不到人"。
## 按下即出手（以前是松手才出手，那是轻击慢的大头）。
## 轻击刃长（从膜表面算起，米），固定，不随任何东西变化。
## 敌人保持约 5 米游走、冲刺后停在 1 米多：3 米刃长 + 身体半径 + 判定粗细 + 敌人半径 ≈ 中心 4.4 米内都够得着
@export var light_reach: float = 3.0
## 一套连段最多几下
@export var light_combo_segments: int = 3
## 每段挥扫的总角度（度）
@export_range(0.0, 300.0) var light_arc_deg: float = 100.0
## 2026-11-28 开发者："攻击没有任何间隔，我一直连它还是跟之前没区别。要有前摇后摇，一下一下的，是一次完整的攻击。"
## 所以每一下分成 前摇 → 判定（挥扫）→ 后摇 三段，段与段之间有边界；后摇里按攻击不排队，只有末尾一小段收缓冲
## 前摇（秒）：刃在膜上成型，看得见"要出手了"
@export var light_windup_time: float = 0.07
## 连段第二、三下的前摇按这个比例缩短（连段加速），但每一下仍然是离散的
@export_range(0.0, 1.0) var light_combo_windup_scale: float = 0.6
## 判定段：扫完整个弧的时间（秒）
@export var light_swing_time: float = 0.1
## 后摇（秒）：刃解聚、流回身体。期间不接受攻击输入
@export var light_recovery_time: float = 0.22
## 后摇的最后这么久（秒）才开始接受下一下的输入并缓冲；再早按的直接丢弃，不排队
@export var light_buffer_window: float = 0.08
## 后摇结束后这么久（秒）内再按，算同一套连段的下一下；过了就从第一下重新开始
@export var light_combo_link_time: float = 0.3
## 最后一段打完后额外的收招时间（秒），期间不能起新连段——一套打完要付一点代价
@export var light_finisher_recover: float = 0.2
## 刃在挥的过程中沿弧线成型：开始时有多长（相对刃长），挥到一半长满
@export_range(0.1, 1.0) var light_form_start: float = 0.35

@export_group("攻击 · 重击")
## 独立按键（手柄 RB / 键盘 E），不是蓄力。保留"看得见的聚合、看得见的长、门户大开"
@export var heavy_reach: float = 4.5
## 聚合段（秒）：膜鼓起、扇形预告。期间可以闪避取消
@export var heavy_windup_time: float = 0.35
@export_range(0.0, 300.0) var heavy_arc_deg: float = 150.0
## 伸出速度（米/秒）
@export var heavy_extend_speed: float = 25.0
@export var heavy_swing_time: float = 0.25
@export var heavy_hold_time: float = 0.25
@export var heavy_retract_speed: float = 14.0

@export_group("攻击 · 挥扫通用")
## 挥扫平面的倾角（度）。0 = 水平左右扫；90 = 竖直从上往下劈；45 = 斜劈；负数反向倾斜
@export_range(-90.0, 90.0) var swing_plane_deg: float = 0.0
## 连续出招时左右（或上下）交替挥扫
@export var swing_alternate: bool = true
## true = 一次挥扫打中路径上所有目标（每个只算一次）；false = 碰到第一个就停住
@export var swing_pass_through: bool = true
## 判定的角度步长（度）。挥得快、弧度大时防止一帧扫过头跳过目标；越小越准
@export_range(1.0, 20.0) var swing_check_step_deg: float = 4.0

## 提前按下的攻击记住多久（秒）：挥扫途中按下的，挥完立刻接下一段
@export var input_buffer_time: float = 0.2

@export_group("攻击 · 风险")
## 重击聚合期间的移动速度倍率
@export_range(0.0, 1.0) var move_scale_windup: float = 0.6
## 出招期间（伸、挥、停、收）的移动速度倍率：轻击 / 重击
@export_range(0.0, 1.0) var move_scale_light: float = 0.8
@export_range(0.0, 1.0) var move_scale_heavy: float = 0.2

@export_group("攻击 · 命中")
## 伪足的判定半径（粗细）
@export var pod_tip_radius: float = 0.35
## 伪足能打到的物理层
@export_flags_3d_physics var hit_mask: int = 2

@export_group("闪避")
## 一次闪避冲出去多远（米）
@export var dodge_distance: float = 4.5
## 冲刺持续多久（秒）
@export var dodge_duration: float = 0.22
## 从闪避开始算起的无敌时间（秒）
@export var dodge_iframe_time: float = 0.18
## 闪避结束后多久才能再闪（秒）
@export var dodge_cooldown: float = 0.6
## 闪避结束时保留多少冲刺速度（0..1），太小会有急刹车感
@export_range(0.0, 1.0) var dodge_exit_speed_scale: float = 0.35
## 重击聚合中能否闪避（会取消这次重击）。重击伸出后一律不能闪："门户大开"的代价不能被闪避抵消
@export var dodge_cancels_windup: bool = true
## 轻击挥完后的停留/收回阶段能否闪避取消。轻击本来就便宜，不让闪的话连按会被锁在原地
@export var dodge_cancels_light_recovery: bool = true
## 提前按下的闪避记住多久（秒）
@export var dodge_buffer_time: float = 0.15

@export_group("打击感（冲击系统）")
## 策划 2026-11-27 的阶梯：轻击 < 重击 < 弹反 < 受击 < Boss/剧情。
## **普通轻击永远在最低档**，留出往上走的余地（开发者原话大意："特效不要做得太满，时间停止留给技能或受击"）。
## 2026-11-28 起每档只填一个主强度 impact，定格、镜头抖、后坐、击退、敌人形变、粒子全由它算（DESIGN《冲击系统》）。
## 第 3、5 档现在没有东西用，只把位置留出来。为空时 _ready 里填默认值
@export var tier_light_hit: HitTier
@export var tier_heavy_hit: HitTier
## 第 3 档：弹反（第一章才有，未实现）
@export var tier_parry: HitTier
@export var tier_player_hurt: HitTier
## 第 5 档：Boss 技能、剧情瞬间（未实现）
@export var tier_boss: HitTier
## 冲击系统的基准（各通道的基准值和增长曲线）。为空时用全局默认那份
@export var impact_config: ImpactConfig
## 密度（DESIGN《质量系统》）：质量 = 密度 × 体积，主角默认体积 = 质量 1。
## 击退和后坐按两边的质量分：打重的东西它不怎么动、自己被弹开；打轻的东西它飞出去、自己几乎没感觉
@export var density: float = 1.0
## 命中后坐：命中时玩家被自己的攻击推着往后退（空洞骑士小骑士那种），传达"那东西比我重"。
## 大小由档位的主强度决定（ImpactConfig 的后坐那组）；这里只留一个成长用的总系数。
## 后坐力总体缩放。**后坐力是会成长的**：序章每砍一下都被推退半步，第一章改造后同样的攻击站得住。
## 现在不实现成长，只留这个系数（默认 1）
@export var recoil_scale: float = 1.0
## 后坐期间不吃移动输入的时间（秒），之后后退的速度很快衰减掉
@export var recoil_control_time: float = 0.1
## 命中粒子沿冲击方向（刃的运动方向）从目标的另一侧迸出（开发者 2026-11-28："穿过去从另一侧迸出"）。
## 溅射的兜底颜色：目标没有 CellLook 时用；有的话用目标自己的膜色提亮（"白"只留给命中那一闪）
@export var fx_cytoplasm_color: Color = Color(1.0, 0.97, 0.9)

@export_group("连招弹射")
## 是否拥有弹射能力。2026-11-26 起弹射降级为"装备/符文授予的能力"，默认没有。
## 运行中 F3 / 十字键下开关（给"有无弹射"对比试玩用）
@export var ability_chain_launch: bool = false
## 命中后弹射窗口开多久（秒，游戏时间）。
## 2026-11-26 A/B：0.25（短）vs 0.5（长），开发者选长："B 更顺手"；行为上 B 的 ≥2 下连招占比也是 A 的两倍
@export var bounce_window_time: float = 0.5
## 在输入方向多大的锥形里找下一个目标（半角，度）。上下和水平一视同仁
@export_range(5.0, 90.0) var bounce_cone_deg: float = 50.0
## 多远以内的敌人能被弹过去（米）
@export var bounce_range: float = 12.0
## 弹射飞行速度（米/秒）。比闪避（约 20）略快，弹射是进攻性的突进
@export var bounce_speed: float = 24.0
## 离目标中心多近算到达（米），到达后自动出一次轻击。要在轻击够得着的范围内
@export var bounce_arrive_distance: float = 2.2
## 到达点往目标侧面偏多少（0 = 沿飞行方向直接停在目标前，1 = 完全停在目标侧面）。
## 不偏的话，从正上方俯冲下去会停在目标正上方，镜头从斜上方看时主角正好挡住目标、两者叠成一团
## （2026-11-26 截图确认）。侧面 = 相对镜头的左右，取玩家飞来的那一侧
@export_range(0.0, 1.0) var bounce_arrive_side_weight: float = 0.8
## 一条链最多弹射几次
@export var bounce_max_chain: int = 3
## 方向输入至少多大才算"指了方向"（0..1）。小于它按攻击 = 普通原地接招
@export_range(0.0, 1.0) var bounce_input_threshold: float = 0.3
## 弹射窗口开着时身体染上这个颜色，提示"现在可以弹"
@export var bounce_window_tint: Color = Color(1.0, 0.85, 0.3)

@export_group("生命与受击")
@export var max_health: float = 100.0
## 受击后的无敌时间（秒），防止同一下攻击连续扣血
@export var hurt_invuln_time: float = 0.5
## 受击后失去操控的时间（秒），期间只被击退带着走
@export var hurt_stun_time: float = 0.2
## 受击失控期间击退速度的衰减响应。越小被打得越远
@export var hurt_knockback_damping: float = 4.0
## 受击的定格和镜头抖在"打击感"组的 tier_player_hurt 里
## 受击闪红
@export var hurt_flash_color: Color = Color(1.0, 0.2, 0.2)
@export var hurt_flash_time: float = 0.25

@export_group("显示")
## 身体半径。要和碰撞形状、身体网格保持一致
@export var body_radius: float = 0.5
## 重击聚合时显示一片扇形，预告将要扫过的范围
@export var show_reach_preview: bool = true
## 细胞观感（半透明膜 + 实核 + 膜流动 + 边缘高光）。免疫族配色；为空时用默认值
@export var look: CellLook

@export_group("攻击动作（全细胞）")
## 2026-11-28 开发者："一个细胞的攻击应该化为一个全身性的动作……整个细胞的惯性，包括整个胞质流动，
## 它应该是浑然一体的，不是机械地伸出来、挥完再收回去。"（DESIGN《攻击动作 = 全细胞惯性》）
## 所以没有刃模型：刃是膜被拉出去的那一段（着色器顶点形变）。判定照旧按挥扫走，
## 画面上的刃用弹簧追判定——追得慢一点就有"甩"和尾部的弯，到头收不住就是过冲，收回后晃一会儿就是沉
## 蓄：整团质量往出手方向的反面聚的程度（轻击 / 重击）
@export_range(0.0, 1.0) var mass_squash_light: float = 0.45
@export_range(0.0, 1.0) var mass_squash_heavy: float = 0.9
## 发：刃伸出去时整团质量跟着往前冲的程度（轻击 / 重击）
## （2026-11-28 体积守恒之后调小：身体要为刃付出物质而缩小，不能同时往前鼓）
@export_range(0.0, 1.0) var mass_follow_light: float = 0.15
@export_range(0.0, 1.0) var mass_follow_heavy: float = 0.2
## 整团质量的弹簧：刚度越大跟得越紧；阻尼越小，收招后晃得越久
@export var mass_stiffness: float = 160.0
@export var mass_damping: float = 8.0
## 画面上的刃方向 = 判定方向，不再用弹簧追（2026-11-28 策划：判定和画面必须对得上，刀碰到了才掉血）
## 刃长度的弹簧
@export var blade_length_stiffness: float = 380.0
@export var blade_length_damping: float = 16.0
## 弹性放在出刀和收刀，利落留在判定段（2026-11-29 开发者："现在刀的攻击方式还是有点太利落了，
## 没有那种流体刃的变化。加一点韧性跟弹性，尤其是出刀跟收刀"）。判定段（挥扫）完全不动。
## 出刀（前摇）的弹性：0 = 身体往后聚时稳稳当当，1 = 晃得明显；出手那一下整团往前一冲再弹回
@export_range(0.0, 1.0) var windup_elasticity: float = 0.6
## 出手那一下整团往前冲的力度
@export var launch_kick: float = 2.5
## 收刀（后摇）的弹性：0 = 挥到头稳稳停住，1 = 带着惯性冲过头再被拉回、回弹两下，收回时也有弹性
@export_range(0.0, 1.0) var recovery_elasticity: float = 0.6
## 收刀时刃方向被拉回的刚度（越大回得越快）
@export var recovery_stiffness: float = 260.0
## 挥扫的速度曲线：角度 = 进度 ^ 这个数。1 = 匀速；大于 1 = 起手慢、越挥越快。
## 那一下"唰"是加速度给的。判定和画面都按这条曲线走
@export var swing_ease_power: float = 2.0
## 到头的缓冲（0 = 满速硬停，1 = 完全平滑地停）。2026-11-28 开发者："出刀特别快，有点机械了"——
## 一刀之内要有起有收；两刀之间的边界不动
@export_range(0.0, 1.0) var swing_end_soften: float = 0.3
## 根部有多宽（度）：膜上离出手方向这么多度以内的部分会被拉成刃
@export_range(20.0, 85.0) var blade_root_deg: float = 72.0
## 刃的形状（2026-11-28 开发者："本质还是圆锥""要尽可能去模仿正常的那种冷兵器的样子"；
## 之后又补："它有可能两边都薄……只有自然地薄下来，它才是比较好的一个收尾的片状体，也比较好浑然一体。
## 关键是它前面不要有一个两个凸出来专门的尖"）。
## 所以：大部分长度几乎等宽；末段平滑收窄但不汇成尖点，剩下的一截变透明化掉；两侧都薄；单向弯，顺着挥击的弧
## 刃宽（米）。2026-11-28 开发者："刀跟细胞的宽度是一样，显得笨重。武士刀比较细，但打起来还是很有力量感"
@export var blade_width: float = 0.45
## 刀面朝镜头最多翻多少度：刀细了以后，从默认镜头（俯角 35°）看平躺的刀面会被压成一条线，翻一点就还是一个面。
## 只翻刀面，挥击的轨迹和判定不变
@export_range(0.0, 80.0) var blade_face_roll_max_deg: float = 35.0
## 软硬分在宽度上（DESIGN：刃口是硬的，刀身后缘是软的）：后缘的硬度（越小越透明、越跟着膜流动）；
## 后缘往外飘出多少（相对半刃宽，每次出手随机起伏，前缘每次一样）
@export_range(0.0, 1.0) var blade_back_hardness: float = 0.15
@export_range(0.0, 2.0) var blade_back_ragged: float = 0.6
## 刃两条长边的白边宽度（相对半刃宽）：和膜一样的边缘光
@export_range(0.0, 1.0) var blade_edge_rim: float = 0.25
## 截面厚度 / 宽度（≤ 0.2 才像刀）
@export_range(0.02, 0.5) var blade_thickness_ratio: float = 0.15
## 从全长的多少开始收窄（之前几乎等宽）
@export_range(0.3, 0.95) var blade_tip_start: float = 0.7
## 末端最窄还剩多宽（相对刃宽）。不收到 0 = 没有尖点
@export_range(0.0, 1.0) var blade_end_width: float = 0.15
## 收窄段从多少开始变透明（0 = 一开始收窄就开始化，1 = 只在最末端）
@export_range(0.0, 1.0) var blade_fade_start: float = 0.35
## 等宽段到收尖前宽度只收窄到多少（1 = 完全等宽）
@export_range(0.5, 1.0) var blade_keep_width: float = 0.9
## 根部从身体鼓起来铺开成片的过渡段占全长多少：要短，不然整条看起来都在收细
@export_range(0.02, 0.5) var blade_root_blend: float = 0.15
## 刀身单向的弯曲（弧度，末端处），顺着挥击的弧往后弯——"自然而然呼过去"。是固定的形状，不是晃出来的
@export var blade_curve: float = 0.25
## 体积守恒（DESIGN：一体感 = 体积守恒。鼓出去多少，身上就少多少）。刃完全伸出时：
## 身体整体缩小多少（半径比例）、刃根周围再凹进去多少（半径比例）。收回时按刃的长度鼓回来
@export_range(0.0, 0.6) var body_shrink: float = 0.18
@export_range(0.0, 0.8) var body_dent: float = 0.25
## 胞质被带着走：挥击时膜纹顺挥击方向流动，挥完按这个速度散回乱流（每秒）
@export var flow_align_decay: float = 2.5
@export var flow_advect_speed: float = 5.0
## 核跟着整团质量走的程度（重心移动）
@export var core_follow: float = 0.6
## 挥刀拖尾：一条连续的带（2026-11-29 开发者："横扫那个粒子还是不太对……太小了，看起来不显眼，而且很杂乱、很割裂"）。
## 粒子永远会读成"一堆小东西"，怎么调都是杂乱，所以改成带状网格：每帧记下刀身中段到刀尖这一截的位置，连成一条带，很快淡掉
@export var trail_enabled: bool = true
## 2026-11-29 第二版："一片一片矩形硬弯成那样，并不能完全覆盖它扫过的区域"——以前每帧只记刀身中段和刀尖两个点、
## 连成直线（弯刀被拉成直的），而且一帧就扫过约 17°（折角）。现在沿弯刀取一排点保住弧形，两帧之间按刀的角度插值补列
## 一段带子留多久（秒）
@export var trail_life: float = 0.16
## 沿刀长取几个点（越多越贴合弯刀）
@export_range(2, 12) var trail_rows: int = 6
## 两帧之间每隔多少度补一列（越小越平滑）
@export var trail_step_deg: float = 2.5
## 后缘（最老那一端）的随机：每一排淡掉的快慢按这一刀的随机种子错开这么多（比例）。刀口那一侧不随机
@export_range(0.0, 1.0) var trail_tail_jitter: float = 0.35
## 带子从刀的哪里开始（沿刀长 0..1，到刀尖）
@export_range(0.0, 0.9) var trail_inner_t: float = 0.35
## 最亮处的不透明度
@export_range(0.0, 1.0) var trail_alpha: float = 0.55

@export_group("锁定")
## R3 / Q / 鼠标中键 锁定或解锁；十字键 ← → （键盘 Z / C）切换到画面上左边 / 右边相邻的目标。
## 锁定决定攻击朝向和身体转向，镜头由 FollowCamera 完整接管（2026-11-28 策划改方案）
## 多远以内能锁上（米）
@export var lock_range: float = 18.0
## 超过多远自动解锁（米）
@export var lock_break_range: float = 25.0
## 锁定时在离准星多远的范围里找目标（屏幕高度的比例），比普通索敌宽
@export_range(0.0, 1.0) var lock_acquire_screen_radius: float = 0.45
## 锁定标记的颜色（敌人描边也换成这个颜色）
@export var lock_color: Color = Color(1.0, 0.3, 0.55)

## 竞技场边界由 Arena 在运行时写入，不在这里调
var arena_center: Vector3 = Vector3.ZERO
var arena_radius: float = 20.0

var health: float = 0.0
## 正在结算的这一下伤害来自哪里（health_changed 发出时有效），给试玩记录分来源用
var last_damage_source: String = ""
var _invuln_timer: float = 0.0
var _stun_timer: float = 0.0
var _hurt_flash_timer: float = 0.0
## 身体膜的材质（受击闪红、无敌发白等都改它的颜色参数）
var _body_material: ShaderMaterial = null
var _body_base_color: Color = Color.WHITE
## 全细胞动作的状态：整团质量偏移（矢量弹簧）、画面上的刃（方向角、长度各一个弹簧）、胞质流动
var _mass: Vector3 = Vector3.ZERO
var _mass_vel: Vector3 = Vector3.ZERO
var _blade_angle: float = 0.0
var _blade_angle_vel: float = 0.0
var _blade_len: float = 0.0
var _blade_len_vel: float = 0.0
var _blade_base: Vector3 = Vector3.FORWARD
var _blade_axis: Vector3 = Vector3.UP
var _flow_align: float = 0.0
var _flow_advect: float = 0.0
var _flow_dir: Vector3 = Vector3.RIGHT
var _core: MeshInstance3D = null
var _core_base: Vector3 = Vector3.ZERO
## 拖尾扫掠面：网格 + 历史采样（每列 = 沿弯刀的一排世界坐标点，带年龄和所属那一刀的随机种子）
var _trail_mesh: ImmediateMesh = null
var _trail_node: MeshInstance3D = null
var _trail_cols: Array[PackedVector3Array] = []
var _trail_age: PackedFloat32Array = PackedFloat32Array()
var _trail_seed: PackedFloat32Array = PackedFloat32Array()
## 上一次采样时刀的角度（两帧之间按它插值补列）；-INF = 这一刀还没采过
var _trail_last_angle: float = -INF
var _trail_cur_seed: float = 0.0
## 膜的动画时间，按游戏时间累加（命中定格时停住）
var _anim_time: float = 0.0
var _blade_angle_prev: float = 0.0
## 刀面朝向（厚度方向），每帧按镜头算；后缘随机种子，每次出手换一个
var _blade_face: Vector3 = Vector3.UP
var _blade_seed: float = 0.0
var _blade_len_prev: float = 0.0
## 本次判定取样时，刃上离目标最近的点（世界坐标），交给目标做受击形变
var _last_contact: Vector3 = Vector3.ZERO

## 锁定目标（null = 没锁）
var _lock_target: Node3D = null
var _lock_marker: MeshInstance3D = null

## 当前这次前摇是重击的（否则是轻击）
var _windup_is_heavy: bool = false
var _windup_duration: float = 0.0
## 轻击后摇还剩多久（只在后摇末尾 light_buffer_window 内接受下一下的输入）
var _recovery_left: float = 0.0
## 后摇结束后，还能接同一套连段的剩余时间
var _combo_link_timer: float = 0.0

var _dodge_timer: float = 0.0
var _dodge_cooldown_timer: float = 0.0
var _dodge_buffer: float = 0.0
var _iframe_timer: float = 0.0
var _dodge_dir: Vector3 = Vector3.FORWARD
var _dodge_saved_once: bool = false

## 弹射窗口剩余时间（游戏时间：命中定格冻结物理帧，所以定格不会吃掉窗口）
var _bounce_window: float = 0.0
var _bouncing: bool = false
var _bounce_target: Node3D = null
var _bounce_timer: float = 0.0
## 到达点相对目标的偏移，起跳时算好，飞行中跟着目标移动
var _bounce_offset: Vector3 = Vector3.ZERO
## 当前这一击是弹射到达后的自动轻击
var _auto_attack: bool = false
## 当前这一击是否已经打中过东西（第一次打中时开窗口）
var _attack_hit_any: bool = false
var _chain_active: bool = false
var _chain_hits: int = 0
var _chain_bounces: int = 0
## 本条链打过的敌人，不能再弹向它们（逼玩家规划路线）
var _chain_visited: Array[int] = []

## 窗口内推了方向、按了攻击，但锥形里没找到目标（这次会退回原地接招）。
## 用来区分"不想弹"和"想弹但没弹出来"——后者多说明弹射难触发
var _bounce_attempt_failed: bool = false

## 命中后坐期间剩余时间
var _recoil_timer: float = 0.0
## 本次轻击的刃正在沿弧线成型（没有伸出段）
var _light_forming: bool = false

var _pod_state: PodState = PodState.IDLE
var _windup_time: float = 0.0
var _hold_timer: float = 0.0
var _buffer_timer: float = 0.0
var _heavy_buffer: float = 0.0
## 当前按住的动作，用来区分"新的一次按下"和"按住期间扳机位置的变化"
var _held_actions: Dictionary = {}
## 当前这一击是重击
var _attack_is_heavy: bool = false
var _attack_kind: String = ""
## 当前轻击连段打到第几段（0 = 不在连段中）
var _combo_index: int = 0
## 连段打满后的收招剩余时间
var _finisher_timer: float = 0.0

## 当前瞄准方向（已含索敌），世界空间单位向量
var _aim_dir: Vector3 = Vector3.FORWARD
## 当前选中的目标，没有则为 null
var _target: Node3D = null
## 刚换目标后的最短锁定时间，期间除非目标失效否则不换
var _target_hold_timer: float = 0.0

## 身体正面。存成偏航+俯仰两个角而不是向量，
## 这样转身用 rotate_toward 就不会遇到"正好转 180°时方向不确定"的问题
var _facing_yaw: float = 0.0
var _facing_pitch: float = 0.0

## 本次攻击出手时锁定的参数。strength：轻击 0、重击 1（敌人按它算伤害和击退，打击档位也按它选）
var _attack_dir: Vector3 = Vector3.FORWARD
var _attack_strength: float = 0.0
var _target_length: float = 0.0
## 当前伪足从膜表面伸出的长度
var _pod_length: float = 0.0

## 挥扫绕这根轴转；_attack_dir 是弧的正中，起点/终点是相对正中的角度
var _swing_axis: Vector3 = Vector3.UP
var _swing_start: float = 0.0
var _swing_end: float = 0.0
var _swing_duration: float = 0.1
## 挥扫进度 0..1
var _swing_t: float = 0.0
## 下一次挥扫从哪一侧开始，+1 / -1
var _swing_side: float = 1.0
## 本次挥扫已经打中过的目标，避免同一个目标被一次挥扫判定多次
var _swing_hit_ids: Array[int] = []

## 判定沿弯刃分几段取样
const HIT_SAMPLES: int = 5
var _pod_capsule: CapsuleShape3D = CapsuleShape3D.new()
var _pod_query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()

@onready var _aim_marker: MeshInstance3D = $AimMarker
@onready var _facing_pivot: Node3D = $Facing
@onready var _swing_preview: MeshInstance3D = $SwingPreview
@onready var _target_marker: MeshInstance3D = $TargetMarker
@onready var _body_mesh: MeshInstance3D = $Body


func _ready() -> void:
    add_to_group(&"hud_hint")
    _pod_query.shape = _pod_capsule
    _pod_query.collide_with_bodies = true
    _pod_query.collide_with_areas = false
    _pod_query.exclude = [get_rid()]
    health = max_health
    _ensure_tiers()
    _apply_look()
    _create_lock_marker()


func _unhandled_input(event: InputEvent) -> void:
    # 按下事件走 _unhandled_input 而不是在物理帧里轮询 just_pressed：
    # 命中定格时物理帧暂停，轮询会漏掉定格期间的按键
    if _is_fresh_press(event, &"pseudopod"):
        # 不是任何时候按都排队：挥扫和后摇前段按的直接丢弃，攻击之间才有边界
        if _light_press_accepted():
            _buffer_timer = maxf(_recovery_left, 0.0) + light_buffer_window
    elif _is_fresh_press(event, &"lock_on"):
        _toggle_lock()
    elif _is_fresh_press(event, &"lock_prev"):
        _switch_lock(-1.0)
    elif _is_fresh_press(event, &"lock_next"):
        _switch_lock(1.0)
    elif _is_fresh_press(event, &"heavy_attack"):
        _heavy_buffer = input_buffer_time
    elif _is_fresh_press(event, &"dodge"):
        _dodge_buffer = dodge_buffer_time
    elif event.is_action_pressed(&"toggle_ability"):
        ability_chain_launch = not ability_chain_launch
        if not ability_chain_launch:
            _end_chain("disabled")


## 只认"从没按到按下"的那一刻。
## 手柄扳机（RT 轻击）是模拟轴：拉下去的过程中会连续上报好几个位置，Godot 把每个超过死区的
## 都当成一次 is_action_pressed。实测拉一次 = 5 次"按下"，于是一按就接出三段连击——
## 开发者说的"一下打三下"就是这个（2026-11-27）。按钮没有这个问题，但统一走这里更保险
func _is_fresh_press(event: InputEvent, action: StringName) -> bool:
    if not event.is_action(action):
        return false
    if event.is_action_released(action):
        _held_actions.erase(action)
        return false
    if event.is_action_pressed(action) and not _held_actions.has(action):
        _held_actions[action] = true
        return true
    return false


## 有些松开没有事件（比如脚本里 Input.action_release），每帧对一下实际按键状态，免得卡在"按住"
func _sync_held_actions() -> void:
    for action: StringName in _held_actions.keys():
        if not Input.is_action_pressed(action):
            _held_actions.erase(action)


func _physics_process(delta: float) -> void:
    _sync_held_actions()
    _invuln_timer = maxf(_invuln_timer - delta, 0.0)
    _stun_timer = maxf(_stun_timer - delta, 0.0)
    _hurt_flash_timer = maxf(_hurt_flash_timer - delta, 0.0)
    _target_hold_timer = maxf(_target_hold_timer - delta, 0.0)
    _dodge_cooldown_timer = maxf(_dodge_cooldown_timer - delta, 0.0)
    _dodge_buffer = maxf(_dodge_buffer - delta, 0.0)
    _iframe_timer = maxf(_iframe_timer - delta, 0.0)
    _bounce_timer = maxf(_bounce_timer - delta, 0.0)
    _recoil_timer = maxf(_recoil_timer - delta, 0.0)
    _finisher_timer = maxf(_finisher_timer - delta, 0.0)
    _update_combo_link(delta)
    _update_lock(delta)
    if _bounce_window > 0.0:
        _bounce_window -= delta
        if _bounce_window <= 0.0 and not _bouncing:
            _end_chain("timeout")
    _update_facing(delta)
    _update_aim()
    _try_start_bounce()
    _try_start_dodge()
    _update_pseudopod(delta)
    _update_movement(delta)
    _update_cell_motion(delta)
    _update_visuals()
    _watchdog()


# ---------------------------------------------------------------- 朝向

## 转身速度按攻击状态分档：待机快速转，重击聚合时慢慢修正，
## 伪足伸出后完全锁死——出招后不能再改方向，这是类魂的核心约束
func _update_facing(delta: float) -> void:
    var turn_deg: float = 0.0
    match _pod_state:
        PodState.IDLE:
            turn_deg = turn_speed_deg
        PodState.WINDUP:
            turn_deg = windup_turn_speed_deg
    if turn_deg <= 0.0:
        return
    var step: float = deg_to_rad(turn_deg) * delta
    # 锁定时身体始终转向目标（类魂锁定：边走位边面朝对手），不跟移动方向
    if _lock_target != null:
        var to: Vector3 = _lock_target.global_position - global_position
        var flat: float = Vector2(to.x, to.z).length()
        if flat > 0.0001:
            _facing_yaw = rotate_toward(_facing_yaw, atan2(-to.x, -to.z), step)
        _facing_pitch = move_toward(_facing_pitch, _clamp_facing_pitch(atan2(to.y, flat)), step)
        return
    var wish: Vector3 = _move_input_world(1.0)
    var planar_len: float = Vector2(wish.x, wish.z).length()
    if planar_len > 0.0001:
        _facing_yaw = rotate_toward(_facing_yaw, atan2(-wish.x, -wish.z), step)
    # 没有输入时俯仰慢慢回到水平，否则停下来后会一直歪着头
    var pitch_target: float = 0.0
    if wish.length_squared() > 0.0001:
        pitch_target = _clamp_facing_pitch(atan2(wish.y, planar_len))
    _facing_pitch = move_toward(_facing_pitch, pitch_target, step)


func _snap_facing_to_input() -> void:
    var wish: Vector3 = _move_input_world(1.0)
    if wish.length_squared() < 0.0001:
        return
    var planar_len: float = Vector2(wish.x, wish.z).length()
    if planar_len > 0.0001:
        _facing_yaw = atan2(-wish.x, -wish.z)
    _facing_pitch = _clamp_facing_pitch(atan2(wish.y, planar_len))


func _clamp_facing_pitch(pitch: float) -> float:
    var limit: float = deg_to_rad(facing_max_pitch_deg)
    return clampf(pitch, -limit, limit)


func _facing_basis() -> Basis:
    return Basis(Vector3.UP, _facing_yaw) * Basis(Vector3.RIGHT, _facing_pitch)


# ---------------------------------------------------------------- 瞄准

## 优先级：方向攻击（按着升降键）> 屏幕中心索敌 > 身体正面（俯仰叠加镜头偏移）
func _update_aim() -> void:
    # 有锁定目标 → 一切听锁定的：攻击朝它，准星索敌和方向攻击都不参与（策划 2026-11-28 定）
    if _lock_target != null:
        _target = _lock_target
        _aim_dir = (_lock_target.global_position - global_position).normalized()
        return
    var vertical: float = Input.get_axis(&"move_down", &"move_up")
    var directional: bool = directional_attacks and absf(vertical) > 0.5

    if directional:
        _target = null
    else:
        _target = _select_target(body_radius + _current_reach_length())
    if _target != null:
        _aim_dir = (_target.global_position - global_position).normalized()
        return

    var pitch: float = _facing_pitch
    if directional:
        pitch = signf(vertical) * deg_to_rad(directional_attack_pitch_deg)
    elif vertical_from_camera:
        pitch += _camera_pitch_offset()
    pitch = clampf(pitch, deg_to_rad(-89.0), deg_to_rad(89.0))
    _aim_dir = (Basis(Vector3.UP, _facing_yaw) * Basis(Vector3.RIGHT, pitch)) * Vector3.FORWARD


## 选投影离准星最近、且伪足够得着的目标，但带粘性：
## 以前每帧从零重选，别的目标只要近 1 像素就抢走选择，这就是"锁定乱跳"的直接原因。
## 现在：当前目标的距离打折（新目标必须明显更近才抢得走）；刚换目标后有最短锁定时间；
## 重击聚合中完全不换（不然聚合到一半目标跳走，这一下就打歪了）；扑过来的敌人优先
func _select_target(reach: float) -> Node3D:
    var cam: Camera3D = get_viewport().get_camera_3d()
    if cam == null:
        return null
    var screen: Vector2 = get_viewport().get_visible_rect().size
    var max_px: float = screen.y * target_screen_radius
    var max_dist: float = reach + pod_tip_radius + target_reach_slack

    # 先在无类型变量上检查有效性：已释放的对象赋给 Node3D 类型变量本身就会报错
    var current: Node3D = _target if is_instance_valid(_target) else null
    var current_score: float = -1.0
    if current != null and current.is_in_group(&"target"):
        # 已锁定的目标用放宽后的范围判定，避免在射程/屏幕边界上反复进出
        current_score = _target_score(cam, current,
            max_dist + keep_extra_range, max_px * keep_screen_radius_scale)
    if current_score < 0.0:
        current = null
    elif _pod_state == PodState.WINDUP or _target_hold_timer > 0.0:
        return current

    var best: Node3D = current
    var best_score: float = INF
    if current != null:
        best_score = current_score * target_keep_bias
    for node: Node in get_tree().get_nodes_in_group(&"target"):
        var t := node as Node3D
        if t == null or t == current:
            continue
        var score: float = _target_score(cam, t, max_dist, max_px)
        if score >= 0.0 and score < best_score:
            best_score = score
            best = t
    if best != current:
        _target_hold_timer = target_min_hold
    return best


## 目标的屏幕距离（越小越优先），不合格返回 -1。正在前摇/冲刺的敌人打折
func _target_score(cam: Camera3D, t: Node3D, max_dist: float, max_px: float) -> float:
    var dist: float = t.global_position.distance_to(global_position)
    if dist < 0.001 or dist > max_dist:
        return -1.0
    if cam.is_position_behind(t.global_position):
        return -1.0
    var px: float = cam.unproject_position(t.global_position).distance_to(get_aim_screen_point())
    if px > max_px:
        return -1.0
    if t.has_method(&"is_threatening") and t.call(&"is_threatening"):
        px *= threat_bias
    return px


func has_target() -> bool:
    return _target != null


## 索敌用的屏幕点，准星画在同一个位置，保证"看到的准星"和"实际索敌点"永远一致
func get_aim_screen_point() -> Vector2:
    var screen: Vector2 = get_viewport().get_visible_rect().size
    return screen * 0.5 + aim_point_offset * screen.y


## 有目标时身体直接转向攻击方向，让"正面"和"打向哪"保持一致，否则小方块指着别处会误导
func _face_toward(dir: Vector3) -> void:
    var flat_len: float = Vector2(dir.x, dir.z).length()
    if flat_len > 0.0001:
        _facing_yaw = atan2(-dir.x, -dir.z)
    _facing_pitch = _clamp_facing_pitch(atan2(dir.y, flat_len))


## 镜头俯仰相对"默认俯仰"的偏移。以默认俯仰而不是水平为零点，
## 否则镜头本来就俯视 35°，攻击一开始就会朝下 35°
func _camera_pitch_offset() -> float:
    var cam: Camera3D = get_viewport().get_camera_3d()
    if cam == null:
        return 0.0
    var cam_pitch: float = asin(clampf(-cam.global_basis.z.y, -1.0, 1.0))
    var neutral: float = 0.0
    var follow := cam as FollowCamera
    if follow != null:
        neutral = deg_to_rad(follow.pitch_deg)
    var offset: float = cam_pitch - neutral
    var deadzone: float = deg_to_rad(camera_pitch_deadzone_deg)
    offset = signf(offset) * maxf(absf(offset) - deadzone, 0.0)
    return offset * camera_pitch_follow_ratio


func _camera_flat_forward() -> Vector3:
    var cam: Camera3D = get_viewport().get_camera_3d()
    if cam == null:
        return Vector3.FORWARD
    var f: Vector3 = -cam.global_basis.z
    f.y = 0.0
    if f.length_squared() < 0.0001:
        return Vector3.FORWARD
    return f.normalized()


# ---------------------------------------------------------------- 伪足

func _update_pseudopod(delta: float) -> void:
    _buffer_timer = maxf(_buffer_timer - delta, 0.0)
    _heavy_buffer = maxf(_heavy_buffer - delta, 0.0)

    match _pod_state:
        PodState.IDLE:
            # 闪避、弹射途中不起手，按键留在缓冲里，结束后立刻接；一套连段打满后的收招期间也不起手
            if _dodge_timer > 0.0 or _bouncing or _finisher_timer > 0.0:
                return
            if _heavy_buffer > 0.0:
                _heavy_buffer = 0.0
                _buffer_timer = 0.0
                _end_combo()
                _begin_attack_facing()
                _begin_windup(true)
            elif _buffer_timer > 0.0:
                _buffer_timer = 0.0
                _begin_attack_facing()
                # 后摇结束后不久再按 = 同一套连段的下一下；否则从第一下开始
                if _combo_index > 0 and _combo_index < light_combo_segments and _combo_link_timer > 0.0:
                    _combo_index += 1
                else:
                    _end_combo()
                    _combo_index = 1
                _begin_windup(false)

        PodState.WINDUP:
            # 前摇：轻击是刃在膜上成型（很短），重击是看得见的聚合。到时间自动出手，不需要松手
            _windup_time += delta
            if _target != null:
                _face_toward(_aim_dir)
            if _windup_time >= _windup_duration:
                if _windup_is_heavy:
                    _launch_attack(true, _aim_dir, "H")
                else:
                    _launch_attack(false, _aim_dir, "L%d" % _combo_index)

        PodState.EXTENDING:
            # 只有重击有伸出段：相当于抬手，不判定；伸到位后才开始扫
            _pod_length = move_toward(_pod_length, _target_length, heavy_extend_speed * delta)
            if _pod_length >= _target_length:
                _pod_state = PodState.SWEEPING
                _play_sfx(&"swing", 0.8)
                # 先检查起始姿态：伸到位时可能已经压在目标身上
                if _sweep_swing_to(0.0):
                    _enter_hold()

        PodState.SWEEPING:
            var next_t: float = 1.0
            if _swing_duration > 0.0:
                next_t = minf(_swing_t + delta / _swing_duration, 1.0)
            if _light_forming:
                # 刃沿弧线成型：挥到一半时长满。判定用当前长度，所以刚出手时够得着的距离也短
                _pod_length = _target_length * lerpf(light_form_start, 1.0, minf(next_t * 2.0, 1.0))
            var stopped: bool = _sweep_swing_to(next_t)
            if stopped or _swing_t >= 1.0:
                _enter_hold()

        PodState.HOLDING, PodState.RETRACTING:
            # 后摇：这一下的收尾。轻击的后摇不接受取消，按键只在末尾一小段才被缓冲，攻击之间因此有边界
            var light_recovery: bool = not _attack_is_heavy
            if light_recovery:
                _recovery_left = maxf(_recovery_left - delta, 0.0)
            if _pod_state == PodState.HOLDING:
                _hold_timer -= delta
                if _hold_timer <= 0.0:
                    _pod_state = PodState.RETRACTING
            else:
                var speed: float = heavy_retract_speed
                if light_recovery:
                    # 轻击的收回时长由后摇时长决定：刃流回身体，正好在后摇结束时收完
                    speed = _target_length / maxf(light_recovery_time * 0.7, 0.01)
                _pod_length = move_toward(_pod_length, 0.0, speed * delta)
                if _pod_length <= 0.0:
                    _pod_state = PodState.IDLE
                    _recovery_left = 0.0
                    if _combo_index >= light_combo_segments:
                        _end_combo()
                    elif _combo_index > 0:
                        _combo_link_timer = light_combo_link_time


## 什么时候按轻击才算数：待机、轻击后摇的最后 light_buffer_window 秒、或者弹射窗口开着的时候。
## 前摇、挥扫、后摇前段按的直接丢弃（不排队）——这正是"一下一下"的边界
func _light_press_accepted() -> bool:
    if _bounce_window > 0.0:
        return true
    match _pod_state:
        PodState.IDLE:
            return true
        PodState.HOLDING, PodState.RETRACTING:
            return not _attack_is_heavy and _recovery_left <= light_buffer_window
    return false


func _begin_windup(heavy: bool) -> void:
    _windup_is_heavy = heavy
    _windup_time = 0.0
    if heavy:
        _windup_duration = heavy_windup_time
    else:
        _windup_duration = light_windup_time * (1.0 if _combo_index <= 1 else light_combo_windup_scale)
    _pod_state = PodState.WINDUP


## 后摇结束后的"连段衔接"计时：过了还没按，这套连段就结束了
func _update_combo_link(delta: float) -> void:
    if _combo_link_timer <= 0.0:
        return
    _combo_link_timer -= delta
    if _combo_link_timer <= 0.0 and _pod_state == PodState.IDLE:
        _end_combo()


## 出手前的转身：推着方向就转过去（类魂的"按方向+攻击"），有索敌目标就朝目标
func _begin_attack_facing() -> void:
    if snap_facing_on_attack and _lock_target == null:
        _snap_facing_to_input()
        # 立刻刷新，否则这一帧的鼓包和瞄准点还指着旧方向
        _update_aim()
    if _target != null:
        _face_toward(_aim_dir)


## 一套连段结束：衔接超时、打满、被闪避/弹射/重击打断。打满一整套要付一点收招时间
func _end_combo() -> void:
    _combo_link_timer = 0.0
    if _combo_index <= 0:
        return
    combo_ended.emit(_combo_index)
    if _combo_index >= light_combo_segments:
        _finisher_timer = light_finisher_recover
    _combo_index = 0


# ---------------------------------------------------------------- 全细胞动作

## 蓄 → 发 → 过冲 → 沉，全部来自弹簧：
##   蓄：前摇时整团质量的目标点在出手方向的反面 → 背面鼓、前面瘪、核往后挪
##   发：刃的方向、长度追判定，追得慢 → 尾部被甩在后面而弯；整团质量跟着往前冲；胞质顺挥击方向流
##   过冲：判定停了，刃的方向弹簧还带着速度 → 冲过头再被拽回来
##   沉：刃收回后质量弹簧和胞质流动还在晃，慢慢散掉
func _update_cell_motion(delta: float) -> void:
    # 命中定格时时间流速为 0，物理帧照跑但 delta = 0。下面有"变化量 ÷ delta"，0 ÷ 0 = NaN，
    # NaN 一旦带进收刀的弹簧，刀方向、身体形变、核的位置全变 NaN，膜着色器整个画不出来、核停在原地——
    # 2026-11-29 开发者报的"打一下就卡没了，只剩朝向标在动"就是这个（tests/visual_nan_repro.gd 复现过）。
    # 定格时画面本来就该纹丝不动，直接跳过
    if delta <= 0.0:
        return
    var mass_goal: Vector3 = Vector3.ZERO
    var len_goal: float = 0.0
    var attacking: bool = false
    match _pod_state:
        PodState.WINDUP:
            var axis: Vector3 = _swing_axis_for(_aim_dir)
            var start_dir: Vector3 = _aim_dir.rotated(axis, _swing_half_arc(_windup_is_heavy) * _swing_side)
            var squash: float = mass_squash_heavy if _windup_is_heavy else mass_squash_light
            mass_goal = -start_dir * squash * _windup_progress()
        PodState.EXTENDING, PodState.SWEEPING, PodState.HOLDING, PodState.RETRACTING:
            attacking = true
            len_goal = _pod_length
    var recovering: bool = _pod_state == PodState.HOLDING or _pod_state == PodState.RETRACTING
    if attacking and recovering and recovery_elasticity > 0.0:
        # 收刀：不再判定，画面可以离开判定——带着挥扫的速度冲过头，被弹簧拉回终点，回弹几下
        var zeta: float = lerpf(1.0, 0.2, recovery_elasticity)
        var acc: float = (_swing_end - _blade_angle) * recovery_stiffness                 - _blade_angle_vel * 2.0 * zeta * sqrt(recovery_stiffness)
        _blade_angle_vel += acc * delta
        _blade_angle += _blade_angle_vel * delta
        _blade_angle_prev = _blade_angle
        var follow_r: float = mass_follow_heavy if _attack_is_heavy else mass_follow_light
        mass_goal = _blade_dir() * follow_r * clampf(_blade_len / maxf(_target_length, 0.001), 0.0, 1.0)
    elif attacking:
        # 画面上的刃方向就是判定方向（判定也沿这把弯刃取样），一点都不能差
        var ang: float = lerpf(_swing_start, _swing_end, _swing_progress())
        # 判定细分时已经把 _blade_angle 同步过了，速度要和上一帧末比
        _blade_angle_vel = (ang - _blade_angle_prev) / delta
        _blade_angle = ang
        _blade_angle_prev = ang
        var follow: float = mass_follow_heavy if _attack_is_heavy else mass_follow_light
        mass_goal = _blade_dir() * follow * clampf(_blade_len / maxf(_target_length, 0.001), 0.0, 1.0)
    if attacking and _pod_state != PodState.RETRACTING:
        # 伸出、挥、停住时长度也和判定完全一致；只有收回（不判定）时用弹簧，收得有弹性
        _blade_len_vel = (len_goal - _blade_len_prev) / delta
        _blade_len = len_goal
    else:
        # 收回的弹性：阻尼随 recovery_elasticity 变小，缩回去的时候会回弹
        var len_damp: float = blade_length_damping * lerpf(1.0, 0.45, recovery_elasticity) if recovering else blade_length_damping
        var len_acc: float = (len_goal - _blade_len) * blade_length_stiffness - _blade_len_vel * len_damp
        _blade_len_vel += len_acc * delta
        _blade_len = maxf(_blade_len + _blade_len_vel * delta, 0.0)
    if _blade_len <= 0.0 and _blade_len_vel < 0.0:
        # 收到底的那股冲劲交给整团质量：刃不是消失，是流回身体里晃一下
        _mass_vel += _blade_dir() * _blade_len_vel * 0.15
        _blade_len_vel = 0.0
    _blade_len_prev = _blade_len
    # 出刀的弹性：前摇时整团质量的阻尼变小，往后聚的时候会晃
    var m_damp: float = mass_damping * lerpf(1.0, 0.35, windup_elasticity) if _pod_state == PodState.WINDUP else mass_damping
    var m_acc: Vector3 = (mass_goal - _mass) * mass_stiffness - _mass_vel * m_damp
    _mass_vel += m_acc * delta
    _mass += _mass_vel * delta

    # 胞质流动：挥动时顺挥击方向对齐，之后慢慢散回乱流
    var speed: float = absf(_blade_angle_vel)
    if _pod_state == PodState.SWEEPING and _blade_len > 0.05:
        _flow_align = 1.0
        _flow_dir = (_blade_axis.cross(_blade_dir()) * signf(_blade_angle_vel + 0.0001)).normalized()
    else:
        _flow_align *= exp(-flow_align_decay * delta)
    _flow_advect += _flow_align * flow_advect_speed * delta

    var bend: float = _blade_curve_now()
    _anim_time += delta
    if _body_material != null:
        _body_material.set_shader_parameter(&"anim_time", _anim_time)
        # Player 自身不旋转，身体网格的模型空间就是世界朝向
        var m_len: float = _mass.length()
        _body_material.set_shader_parameter(&"stretch_dir", _mass / m_len if m_len > 0.0001 else Vector3.FORWARD)
        _body_material.set_shader_parameter(&"stretch_amount", m_len)
        _body_material.set_shader_parameter(&"pod_dir", _blade_dir())
        _body_material.set_shader_parameter(&"pod_len", _blade_len)
        _body_material.set_shader_parameter(&"pod_axis", _blade_axis)
        _update_blade_face()
        _body_material.set_shader_parameter(&"pod_face", _blade_face)
        var motion: Vector3 = _blade_axis.cross(_blade_dir()) * signf(_swing_end - _swing_start)
        _body_material.set_shader_parameter(&"pod_lead_sign", signf(_blade_face.cross(_blade_dir()).dot(motion) + 0.0001))
        _body_material.set_shader_parameter(&"pod_seed", _blade_seed)
        _body_material.set_shader_parameter(&"pod_back_hardness", blade_back_hardness)
        _body_material.set_shader_parameter(&"pod_back_ragged", blade_back_ragged)
        _body_material.set_shader_parameter(&"pod_edge_rim", blade_edge_rim)
        _body_material.set_shader_parameter(&"pod_curve", bend)
        _body_material.set_shader_parameter(&"pod_root_cos", cos(deg_to_rad(blade_root_deg)))
        _body_material.set_shader_parameter(&"pod_width", blade_width)
        _body_material.set_shader_parameter(&"pod_thickness_ratio", blade_thickness_ratio)
        _body_material.set_shader_parameter(&"pod_tip_start", blade_tip_start)
        _body_material.set_shader_parameter(&"pod_keep_width", blade_keep_width)
        _body_material.set_shader_parameter(&"pod_root_blend", blade_root_blend)
        _body_material.set_shader_parameter(&"pod_end_width", blade_end_width)
        _body_material.set_shader_parameter(&"pod_fade_start", blade_fade_start)
        var out_ratio: float = clampf(_blade_len / maxf(_target_length, 0.001), 0.0, 1.0)
        _body_material.set_shader_parameter(&"pod_shrink", body_shrink * out_ratio)
        _body_material.set_shader_parameter(&"pod_dent", body_dent * out_ratio)
        _body_material.set_shader_parameter(&"flow_dir", _flow_dir)
        _body_material.set_shader_parameter(&"flow_align", _flow_align)
        _body_material.set_shader_parameter(&"flow_advect", _flow_advect)
    if _core != null:
        _core.position = _core_base + _mass * body_radius * core_follow
        # 核跟着身体一起缩：只缩膜不缩核，刃根那里就剩一个硬球，像刀柄头
        var shrink_now: float = body_shrink * clampf(_blade_len / maxf(_target_length, 0.001), 0.0, 1.0)
        _core.scale = Vector3.ONE * (1.0 - shrink_now)

    _update_trail(attacking, speed, delta)


## 拖尾扫掠面：挥扫时每帧从上次的刀角度到现在的刀角度，每隔 trail_step_deg 补一列（每列沿弯刀取 trail_rows 个点），
## 相邻列连成面——就是刀真正扫过的区域。所有列一起变老、变透明；老的那一端每排淡得快慢不一（后缘随机）。
## 命中定格时 delta = 0（这个函数在 _update_cell_motion 里，定格时整体跳过），扫掠面跟着停住
func _update_trail(attacking: bool, _speed: float, delta: float) -> void:
    if _trail_mesh == null:
        return
    for i: int in _trail_age.size():
        _trail_age[i] += delta
    var max_life: float = trail_life * (1.0 + trail_tail_jitter)
    while _trail_age.size() > 0 and _trail_age[0] >= max_life:
        _trail_age.remove_at(0)
        _trail_cols.remove_at(0)
        _trail_seed.remove_at(0)
    if trail_enabled and attacking and _pod_state == PodState.SWEEPING and _blade_len > 0.3:
        var now: float = _blade_angle
        var from: float = now if _trail_last_angle == -INF else _trail_last_angle
        var n: int = maxi(1, ceili(absf(now - from) / deg_to_rad(maxf(trail_step_deg, 0.5))))
        if _trail_last_angle == -INF:
            n = 1
        for k: int in range(1, n + 1):
            var f: float = float(k) / n
            _blade_angle = lerpf(from, now, f)
            var col := PackedVector3Array()
            for r: int in trail_rows:
                var t: float = lerpf(trail_inner_t, 0.97, float(r) / maxf(trail_rows - 1, 1))
                col.append(global_position + _blade_point(t, 0.0))
            _trail_cols.append(col)
            # 补出来的列按它在这一帧里的先后算年龄
            _trail_age.append(delta * (1.0 - f))
            _trail_seed.append(_trail_cur_seed)
        _blade_angle = now
        _trail_last_angle = now
    _trail_mesh.clear_surfaces()
    if _trail_cols.size() < 2:
        return
    var col_c: Color = look.membrane_color.lightened(0.5) if look != null else Color(0.8, 1.0, 1.0)
    _trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
    for c: int in range(_trail_cols.size() - 1):
        for r: int in range(trail_rows - 1):
            var quad: Array = [[c, r], [c + 1, r], [c + 1, r + 1], [c, r], [c + 1, r + 1], [c, r + 1]]
            for v: Array in quad:
                _trail_mesh.surface_set_color(Color(col_c, _trail_alpha(v[0], v[1])))
                _trail_mesh.surface_add_vertex(_trail_cols[v[0]][v[1]])
    _trail_mesh.surface_end()


## 一个顶点的不透明度：越老越淡；刀尖亮、靠身体淡；每排的寿命按这一刀的种子错开（后缘参差，每刀不同）
func _trail_alpha(c: int, r: int) -> float:
    var radial: float = float(r) / maxf(trail_rows - 1, 1)
    var jitter: float = 0.5 + 0.5 * sin(_trail_seed[c] * 3.7 + r * 2.3) * sin(_trail_seed[c] * 1.3 + r * 0.9)
    var life: float = trail_life * (1.0 + trail_tail_jitter * (jitter - 0.5) * 2.0)
    var fade: float = clampf(1.0 - _trail_age[c] / maxf(life, 0.001), 0.0, 1.0)
    return trail_alpha * fade * lerpf(0.25, 1.0, radial)


## 刃上一点（相对身体中心）：t = 0..1 沿刃长，edge = -1..1 横跨刃宽。和着色器里的刃形用同一套公式，
## 判定取样和拖尾发射点都用它，保证三者是同一把刀
func _blade_point(t: float, edge: float) -> Vector3:
    var dir: Vector3 = _blade_dir()
    var along: float = lerpf(body_radius * 0.35, body_radius + _blade_len, t)
    var ew: Vector3 = _blade_face.cross(dir).normalized()
    var x: float = clampf((t - blade_tip_start) / (1.0 - blade_tip_start), 0.0, 1.0)
    var w: float = lerpf(1.0, blade_keep_width, t / blade_tip_start) if t < blade_tip_start \
            else blade_keep_width * lerpf(1.0, blade_end_width, smoothstep(0.0, 1.0, x))
    var hw: float = 0.5 * blade_width * w * clampf(_blade_len, 0.3, 1.0)
    var p: Vector3 = dir * along + ew * hw * edge
    return p.rotated(_blade_axis, _blade_curve_now() * t * t)


## 刀面朝镜头翻一点（只翻刀面，不动挥击轨迹）：把挥动轴绕刀的长度方向转向镜头，最多 blade_face_roll_max_deg
func _update_blade_face() -> void:
    var dir: Vector3 = _blade_dir()
    var n0: Vector3 = _blade_axis
    var cam: Camera3D = get_viewport().get_camera_3d()
    if cam == null:
        _blade_face = n0
        return
    var to_cam: Vector3 = cam.global_position - (global_position + dir * (body_radius + _blade_len * 0.5))
    to_cam -= dir * to_cam.dot(dir)
    if to_cam.length_squared() < 0.0001:
        _blade_face = n0
        return
    to_cam = to_cam.normalized()
    # 刀面两面一样，取离镜头近的那一面来翻
    if n0.dot(to_cam) < 0.0:
        n0 = -n0
    var ang: float = n0.signed_angle_to(to_cam, dir)
    var lim: float = deg_to_rad(blade_face_roll_max_deg)
    _blade_face = n0.rotated(dir, clampf(ang, -lim, lim))


## 刀身的弯（弧度，末端处）：顺着挥击的弧往后弯
func _blade_curve_now() -> float:
    return -signf(_swing_end - _swing_start) * blade_curve


## 看门狗（2026-11-29 策划要求）：刀和身体的画面状态出现非有限数、或者身体 / 核离开了玩家，
## 就把当时的完整状态写进试玩记录和控制台，再强制复位——下次再犯就是一条可查的记录，而且这一局不会报废
func _watchdog() -> void:
    var bad: PackedStringArray = []
    for pair: Array in [["blade_angle", _blade_angle], ["blade_angle_vel", _blade_angle_vel], ["blade_len", _blade_len],
            ["blade_len_vel", _blade_len_vel], ["flow_advect", _flow_advect]]:
        if not is_finite(float(pair[1])):
            bad.append(str(pair[0]))
    if not _mass.is_finite() or not _mass_vel.is_finite():
        bad.append("mass")
    if _core != null and not _core.position.is_finite():
        bad.append("core_pos")
    if _body_mesh.global_position.distance_to(global_position) > 0.5:
        bad.append("body_detached")
    if bad.is_empty():
        return
    var info: String = "%s|state=%s|len=%s|angle=%s|vel=%s|mass=%s|core=%s|body_top=%s|body_dist=%.2f|hitstop=%s" % [
        ",".join(bad), PodState.keys()[_pod_state], _blade_len, _blade_angle, _blade_angle_vel, _mass,
        _core.position if _core != null else "-", _body_mesh.top_level,
        _body_mesh.global_position.distance_to(global_position), Engine.time_scale]
    push_warning("[看门狗] 玩家画面状态异常，已复位：" + info)
    var logger: Node = get_tree().get_first_node_in_group(&"playtest_logger")
    if logger != null:
        logger.call(&"log_event", "watchdog", info.replace(",", ";"))
    # 复位：刀收回、形变清零、身体和核回到原位
    _blade_angle = _swing_end
    _blade_angle_prev = _swing_end
    _blade_angle_vel = 0.0
    _blade_len = 0.0
    _blade_len_prev = 0.0
    _blade_len_vel = 0.0
    _mass = Vector3.ZERO
    _mass_vel = Vector3.ZERO
    _flow_advect = 0.0
    if _core != null:
        _core.position = _core_base
    _body_mesh.top_level = false
    _body_mesh.position = Vector3.ZERO


## 画面上的刃当前指向（和判定一致）
func _blade_dir() -> Vector3:
    return _blade_base.rotated(_blade_axis, _blade_angle)


## 出手那一刻：画面上的刃从判定起点开始
func _reset_blade_for_swing() -> void:
    _blade_base = _attack_dir
    _blade_axis = _swing_axis
    _blade_angle = _swing_start
    _blade_angle_prev = _swing_start
    # 出手那一下：整团质量往出手方向一冲（前摇时它在往后聚），再被弹簧拉回——出刀的弹性
    _mass_vel += _attack_dir * launch_kick * windup_elasticity
    _blade_seed = randf() * 100.0
    _blade_angle_vel = 0.0
    _trail_last_angle = -INF
    _trail_cur_seed = randf() * 100.0


func _create_trail() -> void:
    _trail_mesh = ImmediateMesh.new()
    _trail_node = MeshInstance3D.new()
    _trail_node.name = "SwingTrail"
    _trail_node.mesh = _trail_mesh
    var m := StandardMaterial3D.new()
    m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.vertex_color_use_as_albedo = true
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    m.cull_mode = BaseMaterial3D.CULL_DISABLED
    _trail_node.material_override = m
    _trail_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(_trail_node)
    # 带子的顶点用世界坐标，节点本身不跟着玩家走
    _trail_node.top_level = true
    _trail_node.global_transform = Transform3D.IDENTITY


# ---------------------------------------------------------------- 锁定

func _create_lock_marker() -> void:
    var ring := TorusMesh.new()
    ring.inner_radius = 1.05
    ring.outer_radius = 1.2
    ring.rings = 32
    ring.ring_segments = 4
    var m := StandardMaterial3D.new()
    m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.albedo_color = lock_color
    # 不被目标自己挡住：锁定环永远画在最上面
    m.no_depth_test = true
    ring.material = m
    _lock_marker = MeshInstance3D.new()
    _lock_marker.name = "LockMarker"
    _lock_marker.mesh = ring
    _lock_marker.top_level = true
    _lock_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _lock_marker.visible = false
    add_child(_lock_marker)


func get_lock_target() -> Node3D:
    return _lock_target


## 准星索敌当前选中的（锁定时就是锁定目标）
func get_screen_target() -> Node3D:
    return _target


func _toggle_lock() -> void:
    if _lock_target != null:
        _set_lock(null, "off")
        return
    # 先锁准星正在选中的；没有就在更宽的屏幕范围、更远的距离里找离准星最近的
    var pick: Node3D = _target if is_instance_valid(_target) and _target.is_in_group(&"target") else null
    if pick == null:
        var cam: Camera3D = get_viewport().get_camera_3d()
        if cam != null:
            var max_px: float = get_viewport().get_visible_rect().size.y * lock_acquire_screen_radius
            var best: float = INF
            for node: Node in get_tree().get_nodes_in_group(&"target"):
                var t := node as Node3D
                if t == null:
                    continue
                var score: float = _target_score(cam, t, lock_range, max_px)
                if score >= 0.0 and score < best:
                    best = score
                    pick = t
    if pick != null:
        _set_lock(pick, "on")


func _set_lock(target: Node3D, kind: String) -> void:
    _lock_target = target
    lock_changed.emit(kind)


## 每帧：目标死了、跑太远就自动解锁
func _update_lock(_delta: float) -> void:
    if _lock_target == null:
        return
    if not is_instance_valid(_lock_target) or not _lock_target.is_in_group(&"target")             or _lock_target.global_position.distance_to(global_position) > lock_break_range:
        _set_lock(null, "off")


## 按画面上的左右切换（不是世界坐标的左右）：玩家按的是"画面上更左边那只"。
## side = -1 往左、+1 往右；选这一侧水平距离最近的，上下差得多的稍微靠后。那一侧没有就不动
func _switch_lock(side: float) -> void:
    var cam: Camera3D = get_viewport().get_camera_3d()
    if cam == null or _lock_target == null:
        return
    var from: Vector2 = get_aim_screen_point()
    if not cam.is_position_behind(_lock_target.global_position):
        from = cam.unproject_position(_lock_target.global_position)
    var best: Node3D = null
    var best_score: float = INF
    for node: Node in get_tree().get_nodes_in_group(&"target"):
        var t := node as Node3D
        if t == null or t == _lock_target:
            continue
        if t.global_position.distance_to(global_position) > lock_range:
            continue
        if cam.is_position_behind(t.global_position):
            continue
        var v: Vector2 = cam.unproject_position(t.global_position) - from
        var dx: float = v.x * side
        if dx < 4.0:
            continue
        var score: float = dx + absf(v.y) * 0.5
        if score < best_score:
            best_score = score
            best = t
    if best != null:
        _set_lock(best, "switch")


## 当前状态下伪足"能伸到"的长度，用于索敌范围和预告
func _current_reach_length() -> float:
    match _pod_state:
        PodState.IDLE:
            return light_reach
        PodState.WINDUP:
            return heavy_reach if _windup_is_heavy else light_reach
        _:
            return _target_length


func _windup_progress() -> float:
    if _pod_state != PodState.WINDUP:
        return 0.0
    return clampf(_windup_time / maxf(_windup_duration, 0.001), 0.0, 1.0)


## 发出一击。kind："L1"… 轻击第几段 / "H" 重击 / "auto" 弹射到达后的自动轻击（属于当前弹射链）
func _launch_attack(heavy: bool, direction: Vector3, kind: String) -> void:
    var auto: bool = kind == "auto"
    if not auto:
        # 弹射窗口里不指方向按攻击 = 原地接招，按规格这不是弹射，旧链到此结束。
        # 推了方向但锥形里没目标的单独记成 no_target
        _end_chain("no_target" if _bounce_attempt_failed else "followup")
    _bounce_attempt_failed = false
    _auto_attack = auto
    _attack_hit_any = false
    _bounce_window = 0.0
    _attack_is_heavy = heavy
    _attack_kind = kind
    _attack_strength = 1.0 if heavy else 0.0
    _target_length = heavy_reach if heavy else light_reach
    _attack_dir = direction
    if _target != null or auto:
        _face_toward(_attack_dir)
    _pod_length = 0.0
    _swing_axis = _swing_axis_for(_attack_dir)
    var half: float = _swing_half_arc(heavy)
    _swing_start = half * _swing_side
    _swing_end = -half * _swing_side
    _swing_duration = heavy_swing_time if heavy else light_swing_time
    _swing_t = 0.0
    _swing_hit_ids.clear()
    _reset_blade_for_swing()
    if swing_alternate:
        _swing_side = -_swing_side
    attack_launched.emit(kind)
    _light_forming = not heavy
    if _light_forming:
        # 轻击：聚合与挥击合并，没有"先伸后挥"，出手即到位。重击走伸出段（风险住在那里）
        _pod_length = _target_length * light_form_start
        _pod_state = PodState.SWEEPING
        _play_sfx(&"swing", 1.15)
        if _sweep_swing_to(0.0):
            _enter_hold()
    else:
        _pod_state = PodState.EXTENDING


func _enter_hold() -> void:
    if _light_forming:
        # 碰到第一个就停的设置下挥扫可能提前结束，刃要按完整长度收回
        _light_forming = false
        _pod_length = maxf(_pod_length, _target_length * light_form_start)
    # 轻击：后摇的前 30% 停住（刃还硬着，看得见这一下打完了），后 70% 流回身体
    _hold_timer = heavy_hold_time if _attack_is_heavy else light_recovery_time * 0.3
    _recovery_left = 0.0 if _attack_is_heavy else light_recovery_time
    _pod_state = PodState.HOLDING
    attack_resolved.emit(_attack_kind, _attack_hit_any)
    # 挥扫结束：弹射到达后的那一击到这里就知道有没有打中
    if _auto_attack:
        _auto_attack = false
        bounce_strike.emit(_attack_hit_any)
        if not _attack_hit_any:
            _end_chain("miss")


func _deal_hit(target: Object, direction: Vector3) -> void:
    if target == null:
        return
    if target.has_method(&"take_hit"):
        # 接触点 + 冲击方向（刃的运动方向）给目标做"先脆后晃"的受击形变
        # 击退和形变幅度也来自同一个主强度
        var impulse: Vector3 = _swing_axis.cross(_pod_dir()).normalized() * signf(_swing_end - _swing_start)
        var t: HitTier = _current_tier()
        var knock: float = t.get_knockback() * Mass.push_factor(get_mass(), _mass_of(target))
        target.call(&"take_hit", _attack_strength, direction, _last_contact, impulse, knock, t.get_wobble())
    if target is Node:
        hit_landed.emit(target, _attack_strength)
    var first_hit_of_attack: bool = not _attack_hit_any
    _on_chain_hit(target)
    # 打击档位：轻击永远是第 1 档（最低），重击第 2 档
    var tier: HitTier = _current_tier()
    _play_sfx(&"hit_crisp", 0.8 if _attack_is_heavy else 1.15)
    var cam := get_viewport().get_camera_3d() as FollowCamera
    if cam != null:
        cam.add_shake(tier.get_shake())
    _spawn_hit_fx(target as Node3D, tier)
    # 后坐力：被自己的攻击推着往后退。一击只推一次，一刀扫中多个时不重复推；弹射途中不推
    if first_hit_of_attack and not _bouncing:
        # 后坐按质量分：砍在重东西上像砍在墙上，被弹开；砍轻的几乎没感觉
        var push: float = tier.get_recoil() * recoil_scale * Mass.push_factor(_mass_of(target), get_mass())
        velocity = -_attack_dir * push
        _recoil_timer = recoil_control_time
    # 按路径取 autoload 而不是直接写 HitStop：单脚本语法检查不加载 autoload，
    # 直接引用会让 --check-only 报"找不到标识符"
    var hit_stop: Node = get_node_or_null(^"/root/HitStop")
    var minor_target: bool = target is Enemy and (target as Enemy).minor
    if hit_stop != null and not minor_target:
        hit_stop.call(&"trigger", tier.get_hitstop())


## 命中特效：一闪和斩痕画在目标自己的膜上（show_hit_mark），溅射从真实接触点朝刀来的那一侧出（HitFx）。
## 总寿命 < 轻击最短出刀间隔：下一刀来之前清干净（DESIGN《命中特效的结构》）
func _spawn_hit_fx(target: Node3D, tier: HitTier) -> void:
    if target == null or tier == null:
        return
    # 绕轴转动的点的速度方向 = 轴 × 半径方向；挥扫角度在减小时方向反过来
    var slash: Vector3 = _swing_axis.cross(_pod_dir()).normalized() * signf(_swing_end - _swing_start)
    var point: Vector3
    var normal: Vector3
    var radius: float = 0.45
    if target.has_method(&"surface_point_near"):
        var res: Array = target.call(&"surface_point_near", _last_contact)
        point = res[0]
        normal = res[1]
        radius = float(res[2]) if res.size() >= 3 else 0.45
    else:
        var radius_v: Variant = target.get("body_radius")
        radius = float(radius_v) if radius_v != null else 0.6
        normal = (_last_contact - target.global_position).normalized()
        point = target.global_position + normal * radius
    var life: float = _fx_max_life()
    if target.has_method(&"show_hit_mark"):
        target.call(&"show_hit_mark", point, normal, slash, life)
    # 溅射用目标自己的膜色提亮，不用白（"白"只在一闪里）
    var color: Color = fx_cytoplasm_color
    var look_v: Variant = target.get("look")
    if look_v is CellLook:
        color = (look_v as CellLook).membrane_color.lightened(0.35)
    # 溅射挂在目标身上：目标被击退飞走，溅射跟着走（以前挂在场景上，留在敌人刚才待过的地方）
    HitFx.spawn(target, point, normal, slash, tier, radius, life, color)


## 命中特效最多活多久：轻击最短出刀间隔（连段中：后摇 + 缩短的前摇 + 挥扫）的 90%
func _fx_max_life() -> float:
    var interval: float = light_recovery_time + light_windup_time * light_combo_windup_scale + light_swing_time
    return interval * 0.9


## 把观感资源套到身体、伪足、鼓包上，并在身体里放一个实核。
## 核用代码生成而不是放进场景：它的大小和位置是观感参数的一部分，跟着 CellLook 走
func _apply_look() -> void:
    if look == null:
        look = CellLook.immune_default()
    _body_material = look.make_membrane_material()
    _body_mesh.material_override = _body_material
    _body_base_color = look.membrane_color
    # 刃是身体的膜拉出来的，需要足够细的网格才拉得出平滑的长条
    var fine := SphereMesh.new()
    fine.radius = body_radius
    fine.height = body_radius * 2.0
    fine.radial_segments = 96
    fine.rings = 64
    _body_mesh.mesh = fine
    var core_mesh := SphereMesh.new()
    core_mesh.radius = body_radius * look.core_scale
    core_mesh.height = body_radius * look.core_scale * 2.0
    core_mesh.material = look.make_core_material()
    var core := MeshInstance3D.new()
    core.name = "Core"
    core.mesh = core_mesh
    core.position = look.core_offset * body_radius * 2.0
    _body_mesh.add_child(core)
    _core = core
    _core_base = core.position
    _create_trail()


## 五档里没在检查器里配的，填上默认值。轻击压在最低档；受击比以前（定格 0.06、抖 0.6）往上调了一点
func _ensure_tiers() -> void:
    if tier_light_hit == null:
        tier_light_hit = HitTier.make("1 轻击命中", 1.0)
    if tier_heavy_hit == null:
        tier_heavy_hit = HitTier.make("2 重击命中", 2.5)
    if tier_parry == null:
        tier_parry = HitTier.make("3 弹反（未实现）", 3.5)
    if tier_player_hurt == null:
        # 受击：定格按主强度走（2.0 ≈ 0.09 秒），镜头要抖得比定格"重"得多（0.7），这正是单项倍率的用处；不出命中粒子
        tier_player_hurt = HitTier.make("4 玩家受击", 2.0)
        tier_player_hurt.shake_mult = 3.45
        tier_player_hurt.particle_mult = 0.0
    if tier_boss == null:
        tier_boss = HitTier.make("5 Boss / 剧情（未实现）", 5.0)
    if impact_config != null:
        for t: HitTier in [tier_light_hit, tier_heavy_hit, tier_parry, tier_player_hurt, tier_boss]:
            if t.config == null:
                t.config = impact_config


## 这一击用哪一档
func _current_tier() -> HitTier:
    return tier_heavy_hit if _attack_is_heavy else tier_light_hit


# ---------------------------------------------------------------- 挥扫

## 挥扫轴：默认取"攻击方向的上方"，绕它转就是左右扫；
## 按倾角把轴往"攻击方向的右方"转，就变成斜劈或竖劈
func _swing_axis_for(dir: Vector3) -> Vector3:
    var right: Vector3 = dir.cross(Vector3.UP)
    if right.length_squared() < 0.0001:
        # 正朝上/下打时"右方"没定义，借用身体正面的右方
        right = _facing_basis().x
    right = right.normalized()
    var up: Vector3 = right.cross(dir).normalized()
    var tilt: float = deg_to_rad(swing_plane_deg)
    return (up * cos(tilt) + right * sin(tilt)).normalized()


func _swing_half_arc(heavy: bool) -> float:
    return deg_to_rad(heavy_arc_deg if heavy else light_arc_deg) * 0.5


## 伪足当前实际指向，随挥扫进度转动
func _pod_dir() -> Vector3:
    return _attack_dir.rotated(_swing_axis, lerpf(_swing_start, _swing_end, _swing_progress()))


## 挥扫的角度进度（0..1）：起手慢、越挥越快、到头硬停
func _swing_progress() -> float:
    var t: float = clampf(_swing_t, 0.0, 1.0)
    return lerpf(pow(t, swing_ease_power), smoothstep(0.0, 1.0, t), swing_end_soften)


## 把挥扫推进到 to_t，按角度步长逐段检测，防止一帧扫过头跳过目标。
## 返回 true 表示碰到目标且不穿透，挥扫应当停在这里
func _sweep_swing_to(to_t: float) -> bool:
    var from_t: float = _swing_t
    var swept_deg: float = rad_to_deg(absf(_swing_end - _swing_start) * (to_t - from_t))
    # 角度按速度曲线走，末段比匀速快 swing_ease_power 倍，步数按最快的那段算
    var steps: int = maxi(1, ceili(swept_deg * maxf(swing_ease_power, 1.0) / swing_check_step_deg))
    for i: int in range(1, steps + 1):
        _swing_t = lerpf(from_t, to_t, float(i) / float(steps))
        if _check_pod_overlap() and not swing_pass_through:
            return true
    _swing_t = to_t
    return false


## 判定沿画面上那把弯刃取样（2026-11-28 策划：判定跟着画面走，不是反过来）：
## 沿刃的中线分几段，每段一根胶囊。中线比刃口靠后半个刃宽，所以有误差也是偏"晚"——
## 刀碰到之后才扣血读起来是实的，碰到之前扣血读起来是坏的
func _check_pod_overlap() -> bool:
    _sync_blade_to_swing()
    var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
    _pod_query.collision_mask = hit_mask
    _pod_capsule.radius = pod_tip_radius
    var hit_any: bool = false
    var prev: Vector3 = _blade_point(0.0, 0.0)
    for i: int in range(1, HIT_SAMPLES + 1):
        var cur: Vector3 = _blade_point(float(i) / HIT_SAMPLES, 0.0)
        var seg: Vector3 = cur - prev
        var seg_len: float = seg.length()
        if seg_len > 0.001:
            _pod_capsule.height = seg_len + pod_tip_radius * 2.0
            _pod_query.transform = Transform3D(_basis_y_to(seg), global_position + (prev + cur) * 0.5)
            for result: Dictionary in space.intersect_shape(_pod_query, 8):
                var target: Object = result.get("collider")
                if target == null:
                    continue
                var id: int = target.get_instance_id()
                if _swing_hit_ids.has(id):
                    continue
                _swing_hit_ids.append(id)
                var a: Vector3 = global_position + prev
                var c: Vector3 = (target as Node3D).global_position if target is Node3D else a
                _last_contact = Geometry3D.get_closest_point_to_segment(c, a, global_position + cur)
                _deal_hit(target, _pod_dir())
                hit_any = true
        prev = cur
    return hit_any


## 判定在一帧里会细分成好几小步，每一步都要让刃的画面状态（方向、长度）跟上，取样才是这一步的刃
func _sync_blade_to_swing() -> void:
    _blade_base = _attack_dir
    _blade_axis = _swing_axis
    _blade_angle = lerpf(_swing_start, _swing_end, _swing_progress())
    if _pod_state != PodState.RETRACTING:
        _blade_len = _pod_length


# ---------------------------------------------------------------- 移动

func _update_movement(delta: float) -> void:
    if _bouncing:
        _update_bounce_flight()
    elif _dodge_timer > 0.0:
        _dodge_timer -= delta
        velocity = _dodge_dir * (dodge_distance / maxf(dodge_duration, 0.01))
        if _dodge_timer <= 0.0:
            velocity *= dodge_exit_speed_scale
    elif _stun_timer > 0.0:
        # 受击失控：不吃输入，只让击退速度慢慢衰减
        velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-hurt_knockback_damping * delta))
    elif _recoil_timer > 0.0:
        # 命中后坐：短时间不吃移动输入，让"被推退"被看见；之后正常移动的加速度会把它接管
        velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-8.0 * delta))
    else:
        var wish: Vector3 = _move_input_world(vertical_speed_scale)
        if _vertical_move_locked():
            wish.y = 0.0
        wish = wish.limit_length(1.0)
        var target_velocity: Vector3 = wish * max_speed * _move_scale()
        var rate: float = acceleration if wish.length_squared() > 0.0001 else deceleration
        velocity = velocity.lerp(target_velocity, 1.0 - exp(-rate * delta))

    move_and_slide()
    _apply_arena_bounds()


## 移动输入换算到世界空间（相对镜头水平朝向），未归一化。
## 移动和转身共用这一份换算，保证"往哪走"和"往哪转"完全一致
func _move_input_world(vertical_scale: float) -> Vector3:
    var fwd: Vector3 = _camera_flat_forward()
    var right: Vector3 = fwd.cross(Vector3.UP).normalized()
    var planar: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
    var vertical: float = Input.get_axis(&"move_down", &"move_up")
    return right * planar.x - fwd * planar.y + Vector3.UP * vertical * vertical_scale


# ---------------------------------------------------------------- 连招弹射
#
# 普通连招是时间上的序列，弹射连招是空间上的序列：命中后指一个方向，把自己甩向那边的下一个敌人，
# 到达自动出一次轻击，打中再开下一个窗口。在球形战场里"打谁"同时决定"我下一秒在哪一层"。
# 风险结构：只有命中才开窗口（打空照样走完收回挨罚）；弹射没有无敌（否则它严格优于闪避）。


## 每一击第一次打中东西时开窗口；同一击扫中多个只算链里的一下，但它们都记为"打过了"
func _on_chain_hit(target: Object) -> void:
    if not ability_chain_launch:
        # 没有弹射能力：不开窗口、不记链，只记"这一击打中过"
        _attack_hit_any = true
        return
    if target != null:
        _chain_visited.append(target.get_instance_id())
    if _attack_hit_any:
        return
    _attack_hit_any = true
    if not _chain_active:
        _chain_active = true
        _chain_hits = 0
        _chain_bounces = 0
        # 刚打中的目标在上面已经记入，这里只清掉更早的
        var keep: int = target.get_instance_id() if target != null else 0
        _chain_visited = [keep]
    _chain_hits += 1
    if _chain_bounces < bounce_max_chain:
        _bounce_window = bounce_window_time
    else:
        _end_chain("max")


## 窗口内 有方向输入 + 按攻击 + 锥形里有没打过的敌人 → 弹射。
## 任何一条不满足都不弹，攻击键留在缓冲里走原来的"原地接招"，玩家永远不会被甩到不想去的地方
func _try_start_bounce() -> void:
    if not ability_chain_launch:
        return
    if _bounce_window <= 0.0 or _bouncing or _buffer_timer <= 0.0 or _stun_timer > 0.0:
        return
    var wish: Vector3 = _move_input_world(1.0)
    if wish.length() < bounce_input_threshold:
        return
    var target: Node3D = _find_bounce_target(wish.normalized())
    if target == null:
        _bounce_attempt_failed = true
        return
    _buffer_timer = 0.0
    _bounce_window = 0.0
    # 取消剩下的停留和收回：这正是弹射的价值，否则链条中间有停顿
    _pod_state = PodState.IDLE
    _pod_length = 0.0
    _bouncing = true
    _bounce_target = target
    _bounce_timer = bounce_range / maxf(bounce_speed, 0.1) + 0.3
    _chain_bounces += 1
    var dir: Vector3 = (target.global_position - global_position).normalized()
    _bounce_offset = _compute_arrive_offset(target)
    _face_toward(dir)
    _play_sfx(&"swing", 1.4)
    bounced.emit(dir, _chain_bounces)


## 锥形内找目标；多个时用准星当裁判（复用索敌判据），没在屏幕上的按夹角排在后面
func _find_bounce_target(dir: Vector3) -> Node3D:
    var cam: Camera3D = get_viewport().get_camera_3d()
    var cos_limit: float = cos(deg_to_rad(bounce_cone_deg))
    var best: Node3D = null
    var best_score: float = INF
    for node: Node in get_tree().get_nodes_in_group(&"target"):
        var t := node as Node3D
        if t == null or _chain_visited.has(t.get_instance_id()):
            continue
        var to: Vector3 = t.global_position - global_position
        var dist: float = to.length()
        if dist < 0.001 or dist > bounce_range:
            continue
        var cos_angle: float = dir.dot(to / dist)
        if cos_angle < cos_limit:
            continue
        var score: float = 100000.0 + (1.0 - cos_angle) * 1000.0
        if cam != null and not cam.is_position_behind(t.global_position):
            score = cam.unproject_position(t.global_position).distance_to(get_aim_screen_point())
        if score < best_score:
            best_score = score
            best = t
    return best


func _update_bounce_flight() -> void:
    var target := _bounce_target
    if target == null or not is_instance_valid(target) or not target.is_in_group(&"target"):
        # 目标在路上死了：停下，链结束
        _bouncing = false
        velocity *= 0.3
        _end_chain("lost")
        return
    var goal: Vector3 = target.global_position + _bounce_offset
    var to_goal: Vector3 = goal - global_position
    var dist: float = to_goal.length()
    var to_target: Vector3 = (target.global_position - global_position).normalized()
    if dist <= 0.4 or _bounce_timer <= 0.0:
        _bouncing = false
        # 到达时留一点前冲的惯性，不要急刹
        velocity = to_target * max_speed * 0.5
        bounce_arrived.emit()
        _launch_attack(false, to_target, "auto")
        return
    # 每帧重新瞄准：敌人在动，直线飞向出发时的位置会扑空。离到达点很近时减速，避免一帧冲过头
    velocity = to_goal / dist * minf(bounce_speed, dist / maxf(get_physics_process_delta_time(), 0.001))
    _face_toward(to_target)


## 到达点 = 目标 + 偏移。偏移由"沿来路退回"和"往镜头左/右侧让开"按权重混合，长度 = 到达距离
func _compute_arrive_offset(target: Node3D) -> Vector3:
    var from_target: Vector3 = global_position - target.global_position
    var back: Vector3 = from_target.normalized() if from_target.length_squared() > 0.0001 else Vector3.BACK
    var side: Vector3 = back
    var cam: Camera3D = get_viewport().get_camera_3d()
    if cam != null:
        var cam_right: Vector3 = cam.global_basis.x
        cam_right.y = 0.0
        if cam_right.length_squared() > 0.0001:
            cam_right = cam_right.normalized()
            var s: float = signf(from_target.dot(cam_right))
            side = cam_right * (s if s != 0.0 else 1.0)
    var mixed: Vector3 = back.lerp(side, bounce_arrive_side_weight)
    if mixed.length_squared() < 0.0001:
        mixed = side
    return mixed.normalized() * bounce_arrive_distance


func _end_chain(reason: String) -> void:
    _bounce_window = 0.0
    if reason != "no_target" and reason != "followup":
        _bounce_attempt_failed = false
    if not _chain_active:
        return
    _chain_active = false
    chain_ended.emit(_chain_hits, _chain_bounces, reason)


func is_bouncing() -> bool:
    return _bouncing


## 闪避方向 = 当前移动输入（含上升/下降），所以能往上、往下躲；没推方向就往身后撤。
## 只能在待机或蓄力时闪：伪足伸出去之后"门户大开"是长伪足的代价，不能用闪避抵消
func _try_start_dodge() -> void:
    if _dodge_buffer <= 0.0 or _dodge_timer > 0.0 or _dodge_cooldown_timer > 0.0 or _stun_timer > 0.0:
        return
    # 弹射途中不能闪：两个位移叠在一起读不清，而且弹射本来就是"选择了暴露"
    if _bouncing:
        return
    match _pod_state:
        PodState.IDLE:
            pass
        PodState.WINDUP:
            if not dodge_cancels_windup:
                return
            _pod_state = PodState.IDLE
            _end_combo()
        PodState.HOLDING, PodState.RETRACTING:
            # 轻击挥完后的收招可以闪掉；重击不行（门户大开）
            if _attack_is_heavy or _auto_attack or not dodge_cancels_light_recovery:
                return
            _pod_state = PodState.IDLE
            _pod_length = 0.0
            _end_combo()
        _:
            return
    _dodge_buffer = 0.0
    var dir: Vector3 = _move_input_world(1.0)
    if dir.length_squared() < 0.01:
        dir = -(_facing_basis() * Vector3.FORWARD)
    _dodge_dir = dir.normalized()
    _dodge_timer = dodge_duration
    _iframe_timer = dodge_iframe_time
    _dodge_cooldown_timer = dodge_duration + dodge_cooldown
    _dodge_saved_once = false
    _play_sfx(&"swing", 1.7)
    dodged.emit(_dodge_dir)


func is_dodging() -> bool:
    return _dodge_timer > 0.0


## 血条下面那行提示：弹射开关状态常驻（试玩时开发者要知道自己在玩哪种），闪避冷却中再加一句
func get_hud_hint() -> String:
    var hint: String = "弹射：%s（F3 / 十字键下）" % ("开" if ability_chain_launch else "关")
    if _dodge_cooldown_timer > 0.0:
        hint += "    闪避冷却中"
    return hint


## 质量（主角默认 = 1）。以后体积会变（伸伪足消耗、吞噬回补），现在只看身体半径
func get_mass() -> float:
    return density * Mass.sphere_volume(body_radius) / Mass.unit_volume()


func _mass_of(target: Object) -> float:
    if target != null and target.has_method(&"get_mass"):
        return float(target.call(&"get_mass"))
    return 1.0


## 持续伤害（射手死后留下的毒素）：只掉血，不硬直、不击退、不定格、不抖镜头，也不受无敌时间影响——
## 否则每一跳都要冻一下画面。来源记成 toxin，试玩记录按它分开统计
func take_dot(amount: float) -> void:
    if amount <= 0.0 or health <= 0.0:
        return
    last_damage_source = "toxin"
    health -= amount
    _hurt_flash_timer = maxf(_hurt_flash_timer, hurt_flash_time * 0.4)
    if health <= 0.0:
        health = max_health
        defeated.emit()
    health_changed.emit(health, max_health)
    last_damage_source = ""


## 敌人攻击命中时调用。返回 false 表示处于无敌时间、这一下没生效。
## source = 伤害来源（"" = 近战冲撞，"shot" = 射手的弹道），只给试玩记录用
func take_damage(amount: float, knockback: Vector3, source: String = "") -> bool:
    if _iframe_timer > 0.0:
        if not _dodge_saved_once:
            _dodge_saved_once = true
            dodge_saved.emit()
        return false
    if _invuln_timer > 0.0:
        return false
    # 弹射没有无敌：途中被打中就被打断，链结束
    if _bouncing:
        _bouncing = false
        _end_chain("hurt")
    last_damage_source = source
    health -= amount
    _invuln_timer = hurt_invuln_time
    _stun_timer = hurt_stun_time
    _hurt_flash_timer = hurt_flash_time
    # 直接替换速度而不是叠加：被打中那一刻原来的移动应该被打断
    velocity = knockback
    _play_sfx(&"hurt", 1.0)

    var cam := get_viewport().get_camera_3d() as FollowCamera
    if cam != null:
        cam.add_shake(tier_player_hurt.get_shake())
    var hit_stop: Node = get_node_or_null(^"/root/HitStop")
    if hit_stop != null:
        hit_stop.call(&"trigger", tier_player_hurt.get_hitstop())

    if health <= 0.0:
        health = max_health
        defeated.emit()
    health_changed.emit(health, max_health)
    last_damage_source = ""
    return true


## 音效走 autoload，按路径取，理由同 HitStop
func _play_sfx(sound: StringName, pitch: float) -> void:
    var sfx: Node = get_node_or_null(^"/root/Sfx")
    if sfx != null:
        sfx.call(&"play", sound, pitch)


## 方向攻击下升降键在出招期间被借去定方向，身体不应该同时往上飘
func _vertical_move_locked() -> bool:
    return directional_attacks \
        and directional_locks_vertical_move \
        and _pod_state != PodState.IDLE


func _move_scale() -> float:
    match _pod_state:
        PodState.WINDUP:
            return move_scale_windup
        PodState.EXTENDING, PodState.SWEEPING, PodState.HOLDING, PodState.RETRACTING:
            return move_scale_heavy if _attack_is_heavy else move_scale_light
        _:
            return 1.0


## 球形边界用代码硬约束而不是碰撞体：内凹球面做碰撞容易卡，而且这里只需要"出不去"
func _apply_arena_bounds() -> void:
    var offset: Vector3 = global_position - arena_center
    var limit: float = arena_radius - body_radius
    if offset.length() <= limit:
        return
    var n: Vector3 = offset.normalized()
    global_position = arena_center + n * limit
    var outward: float = velocity.dot(n)
    if outward > 0.0:
        velocity -= n * outward


# ---------------------------------------------------------------- 表现

func _update_visuals() -> void:
    var idle_or_windup: bool = _pod_state == PodState.IDLE or _pod_state == PodState.WINDUP

    _facing_pivot.basis = _facing_basis()

    if _body_material != null:
        var t: float = _hurt_flash_timer / maxf(hurt_flash_time, 0.001)
        var color: Color = _body_base_color.lerp(hurt_flash_color, t)
        # 无敌时间内身体发白，玩家能看出"这段时间被打不到"
        if _iframe_timer > 0.0:
            color = color.lerp(Color.WHITE, 0.6)
        # 弹射窗口开着时身体发黄：窗口只有零点几秒，不提示的话玩家不知道它存在
        elif _bounce_window > 0.0:
            color = color.lerp(bounce_window_tint, 0.7)
        _body_material.set_shader_parameter(&"base_color", color)

    _aim_marker.visible = idle_or_windup
    if _aim_marker.visible:
        _aim_marker.position = _aim_dir * (body_radius + 0.35)

    # 标记是 top_level，直接用世界坐标挂在目标头顶。锁定时换成锁定环，不叠两个标记
    _target_marker.visible = idle_or_windup and _target != null and _lock_target == null
    if _target_marker.visible:
        _target_marker.global_position = _target.global_position + Vector3.UP * target_marker_height

    # 锁定环：套在目标身上、始终正对镜头，出招过程中也一直显示——"一眼看出锁的是谁"
    _lock_marker.visible = _lock_target != null
    if _lock_marker.visible:
        var cam: Camera3D = get_viewport().get_camera_3d()
        var to_cam: Vector3 = Vector3.BACK
        if cam != null:
            to_cam = (cam.global_position - _lock_target.global_position).normalized()
        _lock_marker.global_transform = Transform3D(_basis_y_to(to_cam), _lock_target.global_position)

    var winding_up: bool = _pod_state == PodState.WINDUP

    _swing_preview.visible = show_reach_preview and winding_up and _windup_is_heavy
    if _swing_preview.visible:
        _draw_swing_preview(heavy_reach * _windup_progress(), _swing_half_arc(true))

    # 朝向小方块只在待机时显示：出手时整团质量的形变已经说明了方向，再挂个方块就是"球 + 挂件"
    _facing_pivot.visible = _pod_state == PodState.IDLE


## 扇形环带：从膜表面到伪足能伸到的距离，覆盖即将扫过的整个弧
func _draw_swing_preview(reach: float, half: float) -> void:
    var mesh := _swing_preview.mesh as ImmediateMesh
    if mesh == null:
        return
    mesh.clear_surfaces()
    var axis: Vector3 = _swing_axis_for(_aim_dir)
    var segments: int = maxi(2, ceili(rad_to_deg(half * 2.0) / 5.0))
    var inner: float = body_radius
    var outer: float = body_radius + reach
    mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
    for i: int in segments:
        var d0: Vector3 = _aim_dir.rotated(axis, lerpf(half, -half, float(i) / segments))
        var d1: Vector3 = _aim_dir.rotated(axis, lerpf(half, -half, float(i + 1) / segments))
        mesh.surface_add_vertex(d0 * inner)
        mesh.surface_add_vertex(d0 * outer)
        mesh.surface_add_vertex(d1 * outer)
        mesh.surface_add_vertex(d0 * inner)
        mesh.surface_add_vertex(d1 * outer)
        mesh.surface_add_vertex(d1 * inner)
    mesh.surface_end()


## 让网格的 Y 轴指向 dir（圆柱、椭球默认沿 Y 轴）
static func _basis_y_to(dir: Vector3) -> Basis:
    var d: Vector3 = dir.normalized()
    # 正好朝下时四元数弧线构造会退化，单独处理
    if d.dot(Vector3.UP) < -0.9999:
        return Basis(Vector3.RIGHT, PI)
    return Basis(Quaternion(Vector3.UP, d))


# ---------------------------------------------------------------- 调试

func get_debug_text() -> String:
    var state_name: String = PodState.keys()[_pod_state]
    var attack: String = "—"
    if _combo_index > 0:
        attack = "连段第 %d 段" % _combo_index
    elif _attack_is_heavy and _pod_state != PodState.IDLE:
        attack = "重击"
    return "目标: %s   上下: [%s镜头] [%s方向]   攻击俯仰 %+.0f°\n伪足: %s   %s   长度 %.1f / %.1f\n速度 %.1f" % [
        str(_target.name) if _target != null else "无",
        "√" if vertical_from_camera else "×",
        "√" if directional_attacks else "×",
        rad_to_deg(asin(clampf(_aim_dir.y, -1.0, 1.0))),
        state_name,
        attack,
        _pod_length,
        _current_reach_length(),
        velocity.length(),
    ]
