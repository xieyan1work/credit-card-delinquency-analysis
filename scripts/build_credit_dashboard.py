# -*- coding: utf-8 -*-
"""把 SQL 跑出来的结果表拼成一份可直接看的 Excel 看板。"""
import csv, os

from openpyxl import Workbook
from openpyxl.chart import BarChart, LineChart, PieChart, Reference
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(HERE, "results")
OUT = os.path.join(os.path.dirname(HERE), "贷后催收分析看板.xlsx")

NAVY = "1F3864"
BLUE = "2E5C8A"
GREY = "F2F5F9"
RED = "C00000"
FONT = "微软雅黑"

thin = Side(style="thin", color="D9D9D9")
BORDER = Border(left=thin, right=thin, top=thin, bottom=thin)


def read(name):
    path = os.path.join(RES, name)
    with open(path, encoding="utf-8-sig") as f:
        text = f.read().strip()
    # mysql -B 输出的是 Tab 分隔；手工另存的可能是逗号
    delim = "\t" if "\t" in text else ","
    return [r for r in csv.reader(text.splitlines(), delimiter=delim) if r]


def title(ws, text, sub=None):
    ws["A1"] = text
    ws["A1"].font = Font(name=FONT, size=16, bold=True, color=NAVY)
    if sub:
        ws["A2"] = sub
        ws["A2"].font = Font(name=FONT, size=9, color="7F7F7F")


def header(ws, row, cols):
    for i, c in enumerate(cols, 1):
        cell = ws.cell(row=row, column=i, value=c)
        cell.font = Font(name=FONT, size=10, bold=True, color="FFFFFF")
        cell.fill = PatternFill("solid", fgColor=NAVY)
        cell.alignment = Alignment(horizontal="center", vertical="center")
        cell.border = BORDER
    ws.row_dimensions[row].height = 22


def body(ws, row, values, bold_first=False, pct_cols=(), num_fmt=None):
    for i, v in enumerate(values, 1):
        cell = ws.cell(row=row, column=i, value=v)
        cell.font = Font(name=FONT, size=10, bold=(bold_first and i == 1))
        cell.alignment = Alignment(horizontal="center" if i > 1 else "left", vertical="center")
        cell.border = BORDER
        if i in pct_cols and isinstance(v, (int, float)):
            cell.number_format = '0.0"%"'
        elif isinstance(v, (int, float)) and num_fmt:
            cell.number_format = num_fmt


def widths(ws, spec):
    for col, w in spec.items():
        ws.column_dimensions[col].width = w


wb = Workbook()

# ---------------------------------------------------------------- 结论
ws = wb.active
ws.title = "三条结论"
title(ws, "信用卡贷后 · 三条结论", "数据：UCI Default of Credit Card Clients（30,000 客户 / 6 期账单 / 违约率 22.12%）")
widths(ws, {"A": 4, "B": 18, "C": 96})

rows = [
    ("结论一", "敞口高度集中在 M2，不在 M3+",
     "当前逾期 6,818 人、敞口 2.85 亿；M2 只有 2,667 人（占逾期 39%），却压着 1.65 亿（58% 的逾期敞口），"
     "人均 6.2 万——是 M1 的 2.3 倍。M3+ 人数少、额度低，人均敞口反而只有 5.1 万。"),
    ("结论二", "M2 是违约概率高 × 敞口最大的交汇点",
     "当期 M2 下月违约 69.14%，已逼近 M3+ 的 71.92%；但 M2 人均敞口 6.17 万最大（M3+ 只有 5.1 万）。"
     "钱要花在 M2 这一档——违约概率高、敞口又最大，是人力投入回报最高的拦截点。"),
    ("结论三", "坏客户不是「当期逾期的人」，是「还款比低 + 历史曾逾期的人」",
     "还款比 0（一分没还）的客户，下月违约率 39.77%，是全额还款组（15.50%）的 2.6 倍；"
     "当期正常但历史曾逾期的人，违约率 26.85%，是从未逾期组的 2.3 倍（11.71%）——这批人还没进催收名单，但已经是风险池。"),
    ("落地", "按 25% 人力覆盖 71% 敞口",
     "把逾期客户按「敞口 50 + 回收概率 20 + 客户价值 30」打分分四档：A 档 1,705 人（25%）占敞口 71.46%，"
     "配人工外呼；B 档电话+短信；C/D 档只走短信与核销观察。人力不变，钱先花在最值钱的 1,705 个人身上。"),
]

r = 4
for tag, head, text in rows:
    ws.cell(row=r, column=2, value=tag).font = Font(name=FONT, size=10, bold=True, color=RED)
    ws.cell(row=r, column=3, value=head).font = Font(name=FONT, size=12, bold=True, color=NAVY)
    ws.row_dimensions[r].height = 24
    ws.cell(row=r + 1, column=3, value=text).alignment = Alignment(wrap_text=True, vertical="top")
    ws.cell(row=r + 1, column=3).font = Font(name=FONT, size=10)
    ws.row_dimensions[r + 1].height = 70
    r += 3

ws.cell(row=r, column=3, value="口径：逾期 = 当期账龄 ≥ M1；敞口 = max(账单 − 还款, 0)；下月违约率对应原始字段 default.payment.next.month。").font = Font(name=FONT, size=9, color="7F7F7F")

# ---------------------------------------------------------------- 敞口结构
ws = wb.create_sheet("账龄与敞口")
title(ws, "账龄分布与敞口结构", "2005-09 当期状态 | 逾期 6,818 人、敞口 2.85 亿")
labels = {"M0": "M0 正常", "M1": "M1 逾期1期", "M2": "M2 逾期2期", "M3+": "M3+ 逾期3期+"}
b = read("r1_bucket.csv")
header(ws, 4, ["账龄", "客户数", "敞口（元）", "人均敞口（元）", "人均额度（元）"])
r = 5
for row in b:
    body(ws, r, [labels.get(row[0], row[0]), int(row[1]), int(float(row[2])), int(float(row[3])), int(float(row[4]))],
         bold_first=True, num_fmt="#,##0")
    r += 1
widths(ws, {"A": 16, "B": 12, "C": 16, "D": 16, "E": 16})

ch = BarChart()
ch.type = "col"
ch.title = "各账龄敞口（元）"
ch.y_axis.title = "敞口"
ch.add_data(Reference(ws, min_col=3, min_row=4, max_row=r - 1), titles_from_data=True)
ch.set_categories(Reference(ws, min_col=1, min_row=5, max_row=r - 1))
ch.height, ch.width = 8, 12
ch.legend = None
ws.add_chart(ch, "G4")

# ---------------------------------------------------------------- 迁徙矩阵
ws = wb.create_sheet("迁徙矩阵")
title(ws, "账龄迁徙矩阵（2005-08 → 2005-09）", "行 = 本月状态，列 = 下月状态，单位：人 / 行占比")
mig = read("r3_migration.csv")
order = ["M0", "M1", "M2", "M3+"]
cols = ["M0 正常", "M1", "M2", "M3+"]
matrix = {a: {} for a in order}
for a, bb, n in mig:
    matrix.setdefault(a, {})[bb] = int(n)

header(ws, 4, ["本月 \\ 下月"] + cols + ["合计", "流失到更差档"])
r = 5
for a in order:
    total = sum(matrix.get(a, {}).values())
    worse = sum(v for k, v in matrix.get(a, {}).items() if order.index(k) > order.index(a))
    vals = [f"{labels[a]}"]
    for c in order:
        n = matrix.get(a, {}).get(c, 0)
        vals.append(f"{n}（{n * 100.0 / total:.1f}%）" if total else 0)
    body(ws, r, vals + [total, f"{worse * 100.0 / total:.1f}%" if total else 0], bold_first=True)
    r += 1
widths(ws, {"A": 16, "B": 16, "C": 16, "D": 16, "E": 16, "F": 10, "G": 14})

ws.cell(row=r + 1, column=1, value="注：UCI 原始数据 4–8 月的 PAY_2~PAY_6 几乎不出现「1」、却有一坨「2」，是账单系统历史编码问题；").font = Font(name=FONT, size=9, color=RED)
ws.cell(row=r + 2, column=1, value="    且 8 月本身也异常（M1 仅 28、M2 却 3,927），所以迁徙矩阵只作方向参考，主结论改用「当期账龄 × 下月违约率」。").font = Font(name=FONT, size=9, color=RED)

# ---------------------------------------------------------------- 还款行为
ws = wb.create_sheet("还款行为与风险")
title(ws, "还款行为 → 下月违约率", "还款比 = 9 月还款额 / 9 月账单额")
band = {"no_bill": "无账单", "zero_pay": "0 元未还", "lt10": "<10%（只还最低）",
        "10to50": "10%–50%", "50to99": "50%–99%", "full": "全额及以上"}
p = read("r4_payratio.csv")
_rank = {"zero_pay": 1, "lt10": 2, "10to50": 3, "50to99": 4, "full": 5, "no_bill": 6}
p.sort(key=lambda x: _rank.get(x[0], 99))
header(ws, 4, ["还款行为", "客户数", "下月违约率"])
r = 5
for row in p:
    body(ws, r, [band.get(row[0], row[0]), int(row[1]), float(row[2])], bold_first=True, pct_cols=(3,))
    r += 1
widths(ws, {"A": 22, "B": 12, "C": 14, "D": 18})
ch = BarChart()
ch.type = "bar"
ch.title = "下月违约率（%）"
ch.add_data(Reference(ws, min_col=3, min_row=4, max_row=r - 1), titles_from_data=True)
ch.set_categories(Reference(ws, min_col=1, min_row=5, max_row=r - 1))
ch.height, ch.width = 8, 11
ch.legend = None
ws.add_chart(ch, "E4")

g = read("r5_groups.csv")
gname = {"cur_m1": "当期 M1", "cur_m2plus": "当期 M2+", "normal_clean": "当期正常 · 从未逾期",
         "normal_hist_bad": "当期正常 · 历史曾逾期"}
base = r + 2
ws.cell(row=base, column=1, value="当期状态 × 历史最坏账龄（谁已经进了风险池）").font = Font(name=FONT, size=12, bold=True, color=NAVY)
header(ws, base + 1, ["分组", "客户数", "下月违约率", "人均敞口（元）"])
rr = base + 2
for row in g:
    body(ws, rr, [gname.get(row[0], row[0]), int(row[1]), float(row[2]), int(float(row[3]))],
         bold_first=True, pct_cols=(3,), num_fmt="#,##0")
    rr += 1

# ---------------------------------------------------------------- 优先级
ws = wb.create_sheet("催收优先级")
title(ws, "催收优先级四档", "分数 = 敞口 50 + 回收概率 20 + 客户价值 30；按分数分位切四档")
t = read("r6_tiers.csv")
header(ws, 4, ["分档", "客户数", "敞口（元）", "敞口占比", "平均分"])
r = 5
for row in t:
    body(ws, r, [row[0], int(row[1]), int(float(row[2])), float(row[3]), float(row[4])],
         bold_first=True, pct_cols=(4,), num_fmt="#,##0")
    r += 1
widths(ws, {"A": 26, "B": 12, "C": 18, "D": 12, "E": 10})
pie = PieChart()
pie.title = "敞口占比：A 档吃掉七成"
pie.add_data(Reference(ws, min_col=3, min_row=4, max_row=r - 1), titles_from_data=True)
pie.set_categories(Reference(ws, min_col=1, min_row=5, max_row=r - 1))
pie.height, pie.width = 8, 12
ws.add_chart(pie, "G4")

# ---------------------------------------------------------------- 月度趋势
ws = wb.create_sheet("月度逾期趋势")
title(ws, "月度逾期率趋势（2005-04 → 2005-09）", "9 月逾期率跳升到 22.73%，M3+ 稳定在 1.5% 左右")
mo = read("r2_monthly.csv")
header(ws, 4, ["账期", "账户数", "逾期率", "M3+ 率"])
r = 5
for row in mo:
    body(ws, r, [row[0], int(row[1]), float(row[2]), float(row[3])], bold_first=True, pct_cols=(3, 4))
    r += 1
widths(ws, {"A": 14, "B": 12, "C": 12, "D": 12})
ln = LineChart()
ln.title = "逾期率 / M3+ 率（%）"
ln.add_data(Reference(ws, min_col=3, max_col=4, min_row=4, max_row=r - 1), titles_from_data=True)
ln.set_categories(Reference(ws, min_col=1, min_row=5, max_row=r - 1))
ln.height, ln.width = 8, 14
ws.add_chart(ln, "F4")

wb.save(OUT)
print("saved", OUT)
