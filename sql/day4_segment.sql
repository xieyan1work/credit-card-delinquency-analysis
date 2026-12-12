-- ============================================================
-- Day 4 逾期客户分层：把「该催谁」变成一个可执行的名单
-- 两个维度定生死：欠得多不多（敞口）、拖得久不久（账龄）
-- ============================================================
USE credit_risk;

-- 4.1 先看敞口分位，确定「高敞口」的阈值（别拍脑袋定 1 万）
WITH e AS (
  SELECT customer_id, GREATEST(bill_1 - payamt_1, 0) AS exposure
  FROM credit_customer WHERE pay_1 >= 1
),
q AS (SELECT exposure, NTILE(4) OVER (ORDER BY exposure) AS bucket FROM e)
SELECT bucket AS exposure_quartile, COUNT(*) AS n,
       MIN(exposure) AS min_e, MAX(exposure) AS max_e, ROUND(AVG(exposure), 0) AS avg_e
FROM q GROUP BY bucket ORDER BY bucket;

-- 4.2 四象限分层（阈值取 P75，可在下面 CTE 里改，改完对比结果怎么变）
WITH base AS (
  SELECT customer_id, pay_1_m AS status_m,
         GREATEST(bill_1 - payamt_1, 0) AS exposure,
         limit_bal, age, target_default,
         GREATEST(pay_1_m, pay_2_m, pay_3_m, pay_4_m, pay_5_m, pay_6_m) AS worst_6m
  FROM credit_customer
  WHERE pay_1 >= 1
),
t AS (SELECT PERCENT_RANK() OVER (ORDER BY exposure) AS pr FROM base),
thr AS (SELECT MIN(exposure) AS p75 FROM (SELECT exposure, PERCENT_RANK() OVER (ORDER BY exposure) AS pr FROM base) x WHERE pr >= 0.75),
seg AS (
  SELECT b.*,
         CASE WHEN b.exposure >= (SELECT p75 FROM thr) THEN '高敞口' ELSE '低敞口' END AS exp_band,
         CASE WHEN b.status_m <= 2 THEN '近期（M1-M2）' ELSE '长期（M3+）' END AS age_band
  FROM base b
)
SELECT CONCAT(exp_band, ' · ', age_band) AS segment,
       COUNT(*) AS accounts,
       ROUND(SUM(exposure), 0) AS exposure,
       ROUND(SUM(exposure) * 100.0 / SUM(SUM(exposure)) OVER (), 2) AS exposure_pct,
       ROUND(AVG(worst_6m), 1) AS avg_worst_6m,
       ROUND(AVG(age), 1) AS avg_age,
       ROUND(AVG(limit_bal), 0) AS avg_limit
FROM seg
GROUP BY segment
ORDER BY exposure DESC;

-- 4.3 各层的「回款能力」证据：历史上从当前状态爬回正常的比例（来自迁徙数据）
-- 用来判断某层是「催得动」还是「该核销」
WITH b AS (
  SELECT customer_id, month_idx,
         CASE WHEN pay_status_m = 0 THEN 'M0'
              WHEN pay_status_m = 1 THEN 'M1'
              WHEN pay_status_m = 2 THEN 'M2'
              ELSE 'M3+' END AS bucket
  FROM credit_repay_month
),
cure AS (
  SELECT a.bucket AS from_bucket,
         COUNT(*) AS n,
         SUM(b2.bucket = 'M0') AS cured,
         ROUND(SUM(b2.bucket = 'M0') * 100.0 / COUNT(*), 2) AS cure_rate_pct
  FROM b a JOIN b b2 ON b2.customer_id = a.customer_id AND b2.month_idx = a.month_idx + 1
  GROUP BY a.bucket
)
SELECT * FROM cure WHERE from_bucket IN ('M1', 'M2', 'M3+') ORDER BY from_bucket;
