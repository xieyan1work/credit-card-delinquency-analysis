-- ============================================================
-- Day 5 催收优先级打分：把「该催谁」变成「按顺序催谁」
-- 打分 = 敞口 50 分 + 回收概率 20 分 + 客户价值 30 分
-- 三个分项都能在面试里解释清楚，避免"黑箱模型"
-- 注意：本文用 PERCENT_RANK 而非写死阈值，避免"额度 5 万以上全都满分"的并列
-- ============================================================
USE credit_risk;

-- 5.1 回收概率表：各账龄桶「下一期回到正常」的比例（催收可行性的地基）
WITH s AS (
  SELECT customer_id, month_idx,
         CASE WHEN pay_status_m = 0 THEN 'M0'
              WHEN pay_status_m = 1 THEN 'M1'
              WHEN pay_status_m = 2 THEN 'M2'
              ELSE 'M3+' END AS bucket
  FROM credit_repay_month
)
SELECT a.bucket,
       COUNT(*) AS transitions,
       SUM(b.bucket = 'M0') AS cured,
       ROUND(SUM(b.bucket = 'M0') * 100.0 / COUNT(*), 2) AS cure_rate_pct
FROM s a
JOIN s b ON b.customer_id = a.customer_id AND b.month_idx = a.month_idx + 1
GROUP BY a.bucket
ORDER BY a.bucket;

-- 5.2 优先级名单（Top 50）：当前有逾期的人里，谁最值得先打
WITH s AS (
  SELECT customer_id, month_idx,
         CASE WHEN pay_status_m = 0 THEN 'M0'
              WHEN pay_status_m = 1 THEN 'M1'
              WHEN pay_status_m = 2 THEN 'M2'
              ELSE 'M3+' END AS bucket
  FROM credit_repay_month
),
cure AS (
  SELECT a.bucket, ROUND(SUM(b.bucket = 'M0') * 100.0 / COUNT(*), 2) AS cure_pct
  FROM s a
  JOIN s b ON b.customer_id = a.customer_id AND b.month_idx = a.month_idx + 1
  GROUP BY a.bucket
),
base AS (
  SELECT customer_id, limit_bal,
         CASE WHEN pay_1_m = 1 THEN 'M1'
              WHEN pay_1_m = 2 THEN 'M2'
              WHEN pay_1_m >= 3 THEN 'M3+' ELSE 'M0' END AS bucket,
         GREATEST(bill_1 - payamt_1, 0) AS exposure
  FROM credit_customer
  WHERE pay_1 >= 1
),
scored AS (
  SELECT b.customer_id, b.bucket, b.exposure, b.limit_bal,
         ROUND(PERCENT_RANK() OVER (ORDER BY b.exposure) * 50, 1) AS s_exposure,
         ROUND(COALESCE(c.cure_pct, 0) / MAX(COALESCE(c.cure_pct, 0)) OVER () * 20, 1) AS s_cure,
         ROUND(PERCENT_RANK() OVER (ORDER BY b.limit_bal) * 30, 1) AS s_value
  FROM base b
  LEFT JOIN cure c ON c.bucket = b.bucket
)
SELECT customer_id, bucket, limit_bal, exposure, s_exposure, s_cure, s_value,
       ROUND(s_exposure + s_cure + s_value, 1) AS total_score
FROM scored
ORDER BY total_score DESC, exposure DESC
LIMIT 50;

-- 5.3 分档汇总：按分数分位切四档，每档多少人、多少钱 —— 决定人力怎么投
WITH s AS (
  SELECT customer_id, month_idx,
         CASE WHEN pay_status_m = 0 THEN 'M0'
              WHEN pay_status_m = 1 THEN 'M1'
              WHEN pay_status_m = 2 THEN 'M2'
              ELSE 'M3+' END AS bucket
  FROM credit_repay_month
),
cure AS (
  SELECT a.bucket, ROUND(SUM(b.bucket = 'M0') * 100.0 / COUNT(*), 2) AS cure_pct
  FROM s a
  JOIN s b ON b.customer_id = a.customer_id AND b.month_idx = a.month_idx + 1
  GROUP BY a.bucket
),
base AS (
  SELECT customer_id, limit_bal,
         CASE WHEN pay_1_m = 1 THEN 'M1'
              WHEN pay_1_m = 2 THEN 'M2'
              WHEN pay_1_m >= 3 THEN 'M3+' ELSE 'M0' END AS bucket,
         GREATEST(bill_1 - payamt_1, 0) AS exposure
  FROM credit_customer
  WHERE pay_1 >= 1
),
scored AS (
  SELECT b.exposure,
         PERCENT_RANK() OVER (ORDER BY b.exposure) * 50
         + COALESCE(c.cure_pct, 0) / MAX(COALESCE(c.cure_pct, 0)) OVER () * 20
         + PERCENT_RANK() OVER (ORDER BY b.limit_bal) * 30 AS total_score
  FROM base b
  LEFT JOIN cure c ON c.bucket = b.bucket
),
tiered AS (
  SELECT exposure, total_score,
         NTILE(4) OVER (ORDER BY total_score DESC) AS q
  FROM scored
)
SELECT CASE q WHEN 1 THEN 'A 立即人工（Top 25%）'
              WHEN 2 THEN 'B 电话 + 短信'
              WHEN 3 THEN 'C 短信 / 模板触达'
              ELSE 'D 观察或核销' END AS tier,
       COUNT(*) AS accounts,
       ROUND(SUM(exposure), 0) AS exposure,
       ROUND(SUM(exposure) * 100.0 / SUM(SUM(exposure)) OVER (), 2) AS exposure_pct,
       ROUND(AVG(total_score), 1) AS avg_score
FROM tiered
GROUP BY q, tier
ORDER BY q;
