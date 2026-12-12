-- ============================================================
-- Day 3 风险敞口与还款行为：钱到底压在哪
-- 迁徙矩阵告诉你「人」在怎么流动，这一步回答「钱」有多少、能不能收回
-- ============================================================
USE credit_risk;

-- 3.1 账龄 × 敞口：逾期的人欠了多少钱（敞口 = 9 月账单 − 9 月实还）
SELECT CASE WHEN pay_1 <= 0 THEN 'M0 正常'
            WHEN pay_1 = 1 THEN 'M1'
            WHEN pay_1 = 2 THEN 'M2'
            ELSE 'M3+' END AS bucket,
       COUNT(*) AS accounts,
       ROUND(SUM(GREATEST(bill_1 - payamt_1, 0)), 0) AS exposure,
       ROUND(AVG(GREATEST(bill_1 - payamt_1, 0)), 0) AS avg_exposure,
       ROUND(AVG(limit_bal), 0) AS avg_limit,
       ROUND(AVG(age), 1) AS avg_age
FROM credit_customer
GROUP BY bucket
ORDER BY bucket;

-- 3.2 敞口集中度：Top 1% / 5% / 10% 逾期客户占了多少未还金额
-- 结论通常很难看：少数大额户吃掉大半催收资源
WITH e AS (
  SELECT customer_id, GREATEST(bill_1 - payamt_1, 0) AS exposure
  FROM credit_customer
  WHERE pay_1 >= 1
),
r AS (
  SELECT exposure,
         ROW_NUMBER() OVER (ORDER BY exposure DESC) AS rn,
         COUNT(*) OVER () AS total_n,
         SUM(exposure) OVER () AS total_e
  FROM e
)
SELECT
  ROUND(SUM(CASE WHEN rn <= total_n * 0.01 THEN exposure ELSE 0 END) * 100.0 / MAX(total_e), 2) AS top1_pct,
  ROUND(SUM(CASE WHEN rn <= total_n * 0.05 THEN exposure ELSE 0 END) * 100.0 / MAX(total_e), 2) AS top5_pct,
  ROUND(SUM(CASE WHEN rn <= total_n * 0.10 THEN exposure ELSE 0 END) * 100.0 / MAX(total_e), 2) AS top10_pct,
  MAX(total_n) AS overdue_accounts,
  ROUND(MAX(total_e), 0) AS total_exposure
FROM r;

-- 3.3 还款行为：还款额 / 账单额 的分布（<10% 基本是只还最低、甚至不还）
SELECT CASE WHEN bill_1 <= 0 THEN '无账单'
            WHEN payamt_1 / bill_1 = 0 THEN '0 未还'
            WHEN payamt_1 / bill_1 < 0.1 THEN '1. <10%'
            WHEN payamt_1 / bill_1 < 0.5 THEN '2. 10-50%'
            WHEN payamt_1 / bill_1 < 1 THEN '3. 50-99%'
            ELSE '4. 全额及以上' END AS pay_ratio_band,
       COUNT(*) AS accounts,
       ROUND(AVG(target_default) * 100, 2) AS next_month_bad_rate_pct
FROM credit_customer
GROUP BY pay_ratio_band
ORDER BY pay_ratio_band;

-- 3.4 历史最坏账龄：一个人过去 6 期最差到过哪一档（比「当期」更能识别惯犯）
-- 注：因「1」被错编成「2」，此处 max_status ≥ 2 实际应读作「曾逾期 ≥ M1」
SELECT max_status AS worst_status_in_6m,
       COUNT(*) AS accounts,
       ROUND(AVG(target_default) * 100, 2) AS next_month_bad_rate_pct,
       ROUND(AVG(GREATEST(bill_1 - payamt_1, 0)), 0) AS avg_exposure
FROM (
  SELECT customer_id, target_default, bill_1, payamt_1,
         GREATEST(pay_1_m, pay_2_m, pay_3_m, pay_4_m, pay_5_m, pay_6_m) AS max_status
  FROM credit_customer
) t
GROUP BY max_status
ORDER BY max_status;

-- 3.5 交叉验证：当期正常但历史曾逾期的人，风险是否显著更高？
-- 判据说明：历史账龄的「1」被账单系统错编成「2」，故「历史最大账龄 ≥ 2」实际等价于「曾逾期 ≥ M1」。
-- 这是「循环信用客户」最典型的画像，也是提前催收的抓手
SELECT CASE WHEN pay_1_m = 0 AND GREATEST(pay_2_m, pay_3_m, pay_4_m, pay_5_m, pay_6_m) >= 2 THEN '当期正常/历史曾逾期'
            WHEN pay_1_m = 0 THEN '当期正常/历史从未逾期'
            WHEN pay_1_m = 1 THEN '当期M1'
            ELSE '当期M2+' END AS group_name,
       COUNT(*) AS accounts,
       ROUND(AVG(target_default) * 100, 2) AS next_month_bad_rate_pct
FROM credit_customer
GROUP BY group_name
ORDER BY group_name;
