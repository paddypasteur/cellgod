"""跨局统计：玩家待的高度 vs 受击率（2026-11-29 策划要求，按局单列）。

担心的是一个退化策略："贴着球顶比较安全"——如果是真的，球形战场会被压回平面。
这里只观察，不下结论：样本少、混淆多（敌人种类、模式、开发者状态都在变）。

用法：python tests/altitude_vs_hurt.py [最短时长秒数，默认 60]
只统计 2026-11-28 之后（波次测试台上线后、敌人会散开占住球面）的记录。
"""
import csv
import glob
import os
import statistics
import sys

sys.stdout.reconfigure(encoding="utf-8")

TOP_Y = 8.0  # 高于这个（米）算"贴着上半球顶"（竞技场半径 20）


def rank(values: list) -> list:
    order = sorted(range(len(values)), key=lambda i: values[i])
    r = [0.0] * len(values)
    for pos, i in enumerate(order):
        r[i] = float(pos)
    return r


def spearman(a: list, b: list) -> float:
    if len(a) < 3:
        return float("nan")
    ra, rb = rank(a), rank(b)
    ma, mb = statistics.mean(ra), statistics.mean(rb)
    num = sum((x - ma) * (y - mb) for x, y in zip(ra, rb))
    den = (sum((x - ma) ** 2 for x in ra) * sum((y - mb) ** 2 for y in rb)) ** 0.5
    return num / den if den else float("nan")


def main() -> None:
    min_secs = float(sys.argv[1]) if len(sys.argv) > 1 else 60.0
    folder = os.path.join(os.environ["APPDATA"], "Godot", "app_userdata", "CellGod", "playtest")
    rows_out = []
    for path in sorted(glob.glob(os.path.join(folder, "session_*.csv"))):
        name = os.path.basename(path)
        if name < "session_2026-11-28T22":
            continue
        rows = list(csv.DictReader(open(path, encoding="utf-8")))
        if not rows:
            continue
        dur = max(float(r["t"]) for r in rows)
        if dur < min_secs:
            continue
        ys = [float(r["y"]) for r in rows if r["event"] == "sample"]
        if not ys:
            continue
        hurt = sum(r["event"] == "hurt" for r in rows)
        mode = next((r["info"] for r in rows if r["event"] == "mode"), "波次测试台")
        end = next((r["info"] for r in rows if r["event"] == "run_end"), "")
        result = ""
        if end:
            kind, wave, _ = end.split("/")
            result = f"{'全清' if kind == 'win' else '倒在第' + wave + '波'}"
        top_share = 100.0 * sum(y > TOP_Y for y in ys) / len(ys)
        rows_out.append((name[8:24], mode, dur, statistics.median(ys), top_share, 60.0 * hurt / dur, result))
    print(f"{'记录':<17} {'模式':<12} {'时长':>5} {'高度中位数':>9} {'贴顶占比':>8} {'受击/分':>7}  结果")
    for name, mode, dur, med, top, rate, result in rows_out:
        print(f"{name:<17} {mode:<12} {dur:>4.0f}s {med:>8.1f}m {top:>7.0f}% {rate:>7.1f}  {result}")
    meds = [r[3] for r in rows_out]
    rates = [r[5] for r in rows_out]
    tops = [r[4] for r in rows_out]
    print(f"\n共 {len(rows_out)} 局（≥ {min_secs:.0f} 秒）。秩相关（-1..1，负 = 越高越少挨打）：")
    print(f"  高度中位数 vs 受击率：{spearman(meds, rates):+.2f}")
    print(f"  贴顶占比   vs 受击率：{spearman(tops, rates):+.2f}")
    print("  ⚠ 局数少、混淆多（模式、敌人版本、开发者状态都在变），只看方向，不下结论")


if __name__ == "__main__":
    main()
