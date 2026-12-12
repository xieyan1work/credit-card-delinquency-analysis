# -*- coding: utf-8 -*-
"""
UCI 350「Default of Credit Card Clients」→ CSV
=================================================
输入：data/uci350.zip（内含 default of credit card clients.xls）
输出：
    data/credit_customer.csv   30,000 行，一行一个客户，宽表（6 个月账单/还款并列）
    data/credit_repay_month.csv 180,000 行，长表（客户 × 账期），用于迁徙率/Vintage

为什么要宽表 + 长表：
    宽表是银行信贷系统导出的真实形态（一人一行、近 6 期并列），适合画像与分层；
    长表是把宽表 melt 出来的分析形态，SQL 里算「账龄迁徙」必须按账期纵向排。
"""
import os
import zipfile
import pandas as pd

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "data")
os.makedirs(DATA, exist_ok=True)

# 1) 解压
zpath = os.path.join(DATA, "uci350.zip")
with zipfile.ZipFile(zpath) as z:
    names = [n for n in z.namelist() if n.lower().startswith("default")]
    with z.open(names[0]) as f:
        df = pd.read_excel(f, header=1)   # 第一行是中文表头说明，第二行才是字段名

df.columns = [str(c).strip() for c in df.columns]

# 2) 列重命名：UCI 的 PAY_0 是最近一期（9 月），PAY_6 是最早一期（4 月）
rename = {
    "ID": "customer_id",
    "LIMIT_BAL": "limit_bal",
    "SEX": "sex",
    "EDUCATION": "education",
    "MARRIAGE": "marriage",
    "AGE": "age",
    "default payment next month": "target_default",
}
# UCI 原始列名是 PAY_0, PAY_2, PAY_3, PAY_4, PAY_5, PAY_6（没有 PAY_1）
SRC_PAY = ["PAY_0", "PAY_2", "PAY_3", "PAY_4", "PAY_5", "PAY_6"]
for i, src in enumerate(SRC_PAY, start=1):
    rename[src] = f"pay_{i}"          # pay_1 = 9月（最近），pay_6 = 4月（最早）
for i in range(1, 7):
    rename[f"BILL_AMT{i}"] = f"bill_{i}"
    rename[f"PAY_AMT{i}"] = f"payamt_{i}"

df = df.rename(columns=rename)

# 3) 口径清洗：edu 0/5/6 归为「其他」，marriage 0 归为「其他」
df["education"] = df["education"].where(df["education"].isin([1, 2, 3]), 4)
df["marriage"] = df["marriage"].where(df["marriage"].isin([1, 2]), 3)
df["sex"] = df["sex"].where(df["sex"].isin([1, 2]), 0)

# 4) 账龄状态：<=0 归为「正常」（-2 无消费、-1 全额还清、0 最低还款），1-9 为逾期月数
pay_cols = [f"pay_{i}" for i in range(1, 7)]
for c in pay_cols:
    df[c + "_m"] = df[c].clip(lower=0)   # 迁徙分析用的「逾期月数」，0 表示正常

wide = df[["customer_id", "limit_bal", "sex", "education", "marriage", "age",
           "target_default"] + pay_cols + [c + "_m" for c in pay_cols]
          + [f"bill_{i}" for i in range(1, 7)] + [f"payamt_{i}" for i in range(1, 7)]]
wide.to_csv(os.path.join(DATA, "credit_customer.csv"), index=False, encoding="utf-8-sig")

# 5) 长表：客户 × 账期（6 期，2005-04 ~ 2005-09）
MONTHS = ["2005-04", "2005-05", "2005-06", "2005-07", "2005-08", "2005-09"]
rows = []
for idx, m in enumerate(MONTHS, start=1):
    rows.append(pd.DataFrame({
        "customer_id": df["customer_id"],
        "month_label": m,
        "month_idx": idx,
        "pay_status": df[f"pay_{7 - idx}"],       # pay_6=4 月 ... pay_1=9 月
        "pay_status_m": df[f"pay_{7 - idx}_m"],
        "bill_amt": df[f"bill_{7 - idx}"],
        "pay_amt": df[f"payamt_{7 - idx}"],
    }))
long = pd.concat(rows, ignore_index=True)
long.to_csv(os.path.join(DATA, "credit_repay_month.csv"), index=False, encoding="utf-8-sig")

print("wide rows :", len(wide), "cols:", len(wide.columns))
print("long rows :", len(long))
print("default rate:", round(wide["target_default"].mean() * 100, 2), "%")

# 6) 同时导出 TSV：LOAD DATA 用制表符最稳（CSV 里字段含逗号/引号时容易切错行）
wide.to_csv(os.path.join(DATA, "credit_customer.tsv"), sep="\t", index=False)
long.to_csv(os.path.join(DATA, "credit_repay_month.tsv"), sep="\t", index=False)

print("saved to", DATA)
