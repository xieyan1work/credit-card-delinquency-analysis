# -*- coding: utf-8 -*-
"""从 SQL 产出（results/r*.csv）与原始数据（data/credit_customer.csv）生成看板配图。

生成 5 张 PNG 到 results/，用于 README「可视化产出」章节内联展示：
  fig_default_rate.png  当期账龄 x 下月违约率（核心结论：M2 是关键拦截点）
  fig_exposure.png      各账龄敞口结构（结论一：敞口集中在 M2）
  fig_payratio.png      还款行为 x 下月违约率（结论三：0 元未还最危险）
  fig_monthly.png       月度逾期率 / M3+ 率趋势
  fig_priority.png      催收优先级四档敞口占比

运行：  python scripts/make_figs.py
依赖：  pandas + matplotlib（中文需系统有微软雅黑 / 黑体）
"""
import os

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(HERE, "data")
RESULTS = os.path.join(HERE, "results")

# ---- 中文字体 ----
plt.rcParams["font.sans-serif"] = ["Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "Arial Unicode MS", "sans-serif"]
plt.rcParams["axes.unicode_minus"] = False
plt.rcParams["figure.dpi"] = 110

BLUE = "#4C72B0"
GREEN = "#55A868"
ORANGE = "#C44E52"
GREY = "#8172B3"
HIGHLIGHT = "#C44E52"  # 重点（M2 / 0 元未还）用红


def _bar(ax, labels, values, title, ylabel, highlight=None, color=None, value_fmt="%.1f"):
    colors = [HIGHLIGHT if highlight is not None and l == highlight else (color or BLUE) for l in labels]
    bars = ax.bar(labels, values, color=colors)
    ax.set_title(title, fontsize=12, fontweight="bold", pad=10)
    ax.set_ylabel(ylabel)
    for b, v in zip(bars, values):
        ax.annotate(value_fmt % v, (b.get_x() + b.get_width() / 2, b.get_height()),
                    ha="center", va="bottom", fontsize=9, xytext=(0, 3), textcoords="offset points")
    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    ax.tick_params(axis="x", labelsize=9)


def fig_default_rate():
    """当期账龄 x 下月违约率：直接用原始数据 pay_1（9 月账龄）x target_default（下月是否违约）。"""
    df = pd.read_csv(os.path.join(DATA, "credit_customer.csv"))

    def bucket(pay):
        if pay <= 0:
            return "M0 正常"
        if pay == 1:
            return "M1"
        if pay == 2:
            return "M2"
        return "M3+"

    df["bucket"] = df["pay_1"].apply(bucket)
    order = ["M0 正常", "M1", "M2", "M3+"]
    rate = df.groupby("bucket")["target_default"].mean().reindex(order) * 100
    cnt = df.groupby("bucket")["customer_id"].count().reindex(order)

    fig, ax = plt.subplots(figsize=(7, 4.2))
    _bar(ax, order, rate.values, "当期账龄 x 下月违约率（%）", "下月违约率 %", highlight="M2")
    for i, (l, c) in enumerate(zip(order, cnt.values)):
        ax.text(i, rate.values[i] - 3, f"n={c:,}", ha="center", va="top", color="white", fontsize=8)
    fig.tight_layout()
    fig.savefig(os.path.join(RESULTS, "fig_default_rate.png"), bbox_inches="tight")
    plt.close(fig)


def fig_exposure():
    """各账龄敞口结构（结论一）。"""
    r1 = pd.read_csv(os.path.join(RESULTS, "r1_bucket.csv"), sep="\t", header=None,
                     names=["bucket", "cnt", "exposure", "avg_exposure", "avg_limit"])
    fig, ax = plt.subplots(figsize=(7, 4.2))
    vals = r1["exposure"] / 1e8  # 亿元
    _bar(ax, r1["bucket"].tolist(), vals.values, "各账龄逾期敞口（亿元）", "敞口（亿元）", highlight="M2",
         value_fmt="%.2f")
    for i, (b, c) in enumerate(zip(r1["bucket"], r1["cnt"])):
        ax.text(i, vals.values[i] - 0.2, f"n={c:,}", ha="center", va="top", color="white", fontsize=8)
    fig.tight_layout()
    fig.savefig(os.path.join(RESULTS, "fig_exposure.png"), bbox_inches="tight")
    plt.close(fig)


def fig_payratio():
    """还款行为 x 下月违约率（结论三）。"""
    r4 = pd.read_csv(os.path.join(RESULTS, "r4_payratio.csv"), sep="\t", header=None,
                     names=["code", "cnt", "rate"])
    name = {
        "zero_pay": "0 元未还",
        "lt10": "还款 < 10%",
        "10to50": "还款 10%-50%",
        "50to99": "还款 50%-99%",
        "full": "全额还清",
        "no_bill": "无账单",
    }
    r4["label"] = r4["code"].map(name)
    # 按违约率排序，突出最危险的 0 元未还
    r4 = r4.sort_values("rate")
    fig, ax = plt.subplots(figsize=(7, 4.2))
    _bar(ax, r4["label"].tolist(), r4["rate"].values, "还款行为 x 下月违约率（%）", "下月违约率 %",
         highlight="0 元未还")
    fig.tight_layout()
    fig.savefig(os.path.join(RESULTS, "fig_payratio.png"), bbox_inches="tight")
    plt.close(fig)


def fig_monthly():
    """月度逾期率 / M3+ 率趋势。"""
    r2 = pd.read_csv(os.path.join(RESULTS, "r2_monthly.csv"), sep="\t", header=None,
                     names=["month", "cnt", "overdue", "m3plus"])
    x = r2["month"].tolist()
    fig, ax = plt.subplots(figsize=(7, 4.2))
    ax.plot(x, r2["overdue"], marker="o", color=BLUE, label="逾期率 %")
    ax.plot(x, r2["m3plus"], marker="s", color=HIGHLIGHT, label="M3+ 率 %")
    for xi, yi in zip(x, r2["overdue"]):
        ax.annotate(f"{yi:.1f}", (xi, yi), ha="center", va="bottom", fontsize=8, xytext=(0, 3),
                    textcoords="offset points")
    ax.set_title("月度逾期率与 M3+ 率趋势", fontsize=12, fontweight="bold", pad=10)
    ax.set_ylabel("%")
    ax.legend(frameon=False)
    ax.spines["top"].set_visible(False)
    ax.spines["right"].set_visible(False)
    fig.tight_layout()
    fig.savefig(os.path.join(RESULTS, "fig_monthly.png"), bbox_inches="tight")
    plt.close(fig)


def fig_priority():
    """催收优先级四档敞口占比（结论五）。"""
    r6 = pd.read_csv(os.path.join(RESULTS, "r6_tiers.csv"), sep="\t", header=None,
                     names=["tier", "cnt", "exposure", "share", "score"])
    labels = r6["tier"].tolist()
    shares = r6["share"].values
    colors = [HIGHLIGHT, ORANGE, GREEN, GREY]
    fig, ax = plt.subplots(figsize=(7, 4.2))
    wedges, _, autotexts = ax.pie(shares, labels=labels, colors=colors, autopct="%.1f%%",
                                   startangle=90, counterclock=False,
                                   wedgeprops=dict(width=0.5, edgecolor="white"))
    for t in autotexts:
        t.set_color("white")
        t.set_fontsize(9)
    ax.set_title("催收优先级四档敞口占比", fontsize=12, fontweight="bold", pad=10)
    fig.tight_layout()
    fig.savefig(os.path.join(RESULTS, "fig_priority.png"), bbox_inches="tight")
    plt.close(fig)


if __name__ == "__main__":
    fig_default_rate()
    fig_exposure()
    fig_payratio()
    fig_monthly()
    fig_priority()
    print("done ->", RESULTS)
