-- ============================================================
-- Day 2 账龄迁徙矩阵：贷后分析的核心动作
-- 一句话：把「这期 M1 的人，下期有多少变成 M2」算成一张 4×4 的表。
-- 这张表就是催收策略的地基——M1→M2 迁徙率高，说明要在 M1 就下场催。
-- ============================================================
--
-- ⚠️⚠️ 数据限制（务必先读）：
-- 本数据源 PAY_2~PAY_6（4~8 月）几乎不出现「1」、却有一大坨「2」——
-- 历史账单系统把「1」错编成了「2」（8 月 PAY_2 的 M1 仅 28 人、M2 却 3,927 人）。
-- 后果：下面 2.1~2.4 用「全部 5 期」做迁徙，会把 M1 错当 M2，算出假的 M0→M2（6,209 人）；
-- 2.5 虽然只取 8→9 月，源头（8 月）同样受污染。因此【本数据集不存在干净的月→月迁徙矩阵】，
-- 所有迁徙数字只作「逾期越深越难治愈」的方向参考，不能当精确滚动率用。
-- 主结论请用 day3_exposure.sql 的「当期账龄(9月) × 下月违约率」，那对字段是干净的。
--
USE credit_risk;

-- 2.1 迁徙矩阵
-- 思路：把每期状态归成 M0/M1/M2/M3+ 四档，自己和自己错一位账期 JOIN
WITH b AS (
  SELECT customer_id,
         month_idx,
         CASE WHEN pay_status_m = 0 THEN 'M0 正常'
              WHEN pay_status_m = 1 THEN 'M1'
              WHEN pay_status_m = 2 THEN 'M2'
              ELSE 'M3+' END AS bucket
  FROM credit_repay_month
),
pair AS (
  SELECT a.bucket AS from_bucket,
         b2.bucket AS to_bucket,
         COUNT(*) AS accounts
  FROM b a
  JOIN b b2 ON b2.customer_id = a.customer_id
           AND b2.month_idx = a.month_idx + 1
  GROUP BY a.bucket, b2.bucket
)
SELECT from_bucket,
       MAX(CASE WHEN to_bucket = 'M0 正常' THEN accounts END) AS to_m0,
       MAX(CASE WHEN to_bucket = 'M1' THEN accounts END) AS to_m1,
       MAX(CASE WHEN to_bucket = 'M2' THEN accounts END) AS to_m2,
       MAX(CASE WHEN to_bucket = 'M3+' THEN accounts END) AS to_m3plus,
       SUM(accounts) AS total,
       ROUND(MAX(CASE WHEN to_bucket = 'M1' THEN accounts END) * 100.0 / SUM(accounts), 2) AS m1_rate_pct,
       ROUND(MAX(CASE WHEN to_bucket = 'M2' THEN accounts END) * 100.0 / SUM(accounts), 2) AS m2_rate_pct,
       ROUND(MAX(CASE WHEN to_bucket = 'M3+' THEN accounts END) * 100.0 / SUM(accounts), 2) AS m3_rate_pct
FROM pair
GROUP BY from_bucket
ORDER BY from_bucket;

-- 2.2 长格式版本（画热力图更好用，直接贴进 Excel / Power BI）
WITH b AS (
  SELECT customer_id, month_idx,
         CASE WHEN pay_status_m = 0 THEN 'M0 正常'
              WHEN pay_status_m = 1 THEN 'M1'
              WHEN pay_status_m = 2 THEN 'M2'
              ELSE 'M3+' END AS bucket
  FROM credit_repay_month
),
pair AS (
  SELECT a.bucket AS from_bucket, b2.bucket AS to_bucket, COUNT(*) AS accounts
  FROM b a
  JOIN b b2 ON b2.customer_id = a.customer_id AND b2.month_idx = a.month_idx + 1
  GROUP BY a.bucket, b2.bucket
)
SELECT from_bucket, to_bucket, accounts,
       ROUND(accounts * 100.0 / SUM(accounts) OVER (PARTITION BY from_bucket), 2) AS pct_of_from
FROM pair
ORDER BY from_bucket, to_bucket;

-- 2.3 关键单点指标：M1 迁到 M2 的比例（催收效率的核心 KPI）
WITH b AS (
  SELECT customer_id, month_idx,
         CASE WHEN pay_status_m = 0 THEN 'M0'
              WHEN pay_status_m = 1 THEN 'M1'
              WHEN pay_status_m = 2 THEN 'M2'
              ELSE 'M3+' END AS bucket
  FROM credit_repay_month
)
SELECT ROUND(SUM(b2.bucket = 'M2') * 100.0 / COUNT(*), 2) AS m1_to_m2_pct
FROM b a
JOIN b b2 ON b2.customer_id = a.customer_id AND b2.month_idx = a.month_idx + 1
WHERE a.bucket = 'M1';

-- 2.4 反向指标：M2/M3+ 里有多少人「爬回来」变正常（说明催收有救）
WITH b AS (
  SELECT customer_id, month_idx,
         CASE WHEN pay_status_m = 0 THEN 'M0'
              WHEN pay_status_m = 1 THEN 'M1'
              WHEN pay_status_m = 2 THEN 'M2'
              ELSE 'M3+' END AS bucket
  FROM credit_repay_month
)
SELECT a.bucket AS from_bucket,
       COUNT(*) AS accounts,
       SUM(b2.bucket = 'M0') AS back_to_normal,
       ROUND(SUM(b2.bucket = 'M0') * 100.0 / COUNT(*), 2) AS cure_rate_pct
FROM b a
JOIN b b2 ON b2.customer_id = a.customer_id AND b2.month_idx = a.month_idx + 1
WHERE a.bucket IN ('M1', 'M2', 'M3+')
GROUP BY a.bucket
ORDER BY a.bucket;

-- ============================================================
-- 2.5 最近一期（2005-08 → 2005-09）的迁徙矩阵
-- ⚠️ 注意：8 月（PAY_2）本身也是异常月（M1 仅 28 人、M2 却 3,927 人），
-- 所以这张表同样只作「逾期越深越难治愈」的方向参考，不能当精确滚动率用。
-- 其中 M1 行 28 人「100% 停在 M1」也违反月度滚动常识，进一步印证编码异常。
-- 主结论请用 day3_exposure.sql 的「当期账龄 × 下月违约率」。
-- ============================================================
WITH b AS (
  SELECT customer_id, month_idx,
         CASE WHEN pay_status_m = 0 THEN 'M0 正常'
              WHEN pay_status_m = 1 THEN 'M1'
              WHEN pay_status_m = 2 THEN 'M2'
              ELSE 'M3+' END AS bucket
  FROM credit_repay_month
),
pair AS (
  SELECT a.bucket AS from_bucket, b2.bucket AS to_bucket, COUNT(*) AS accounts
  FROM b a
  JOIN b b2 ON b2.customer_id = a.customer_id AND b2.month_idx = a.month_idx + 1
  WHERE a.month_idx = 5
  GROUP BY a.bucket, b2.bucket
)
SELECT from_bucket, to_bucket, accounts,
       ROUND(accounts * 100.0 / SUM(accounts) OVER (PARTITION BY from_bucket), 2) AS pct_of_from
FROM pair
ORDER BY from_bucket, to_bucket;
