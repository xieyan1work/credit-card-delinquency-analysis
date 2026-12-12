-- ============================================================
-- Day 1 数据体检：先证明「这份数据能用」，再谈分析
-- 贷后体检看三件事：账龄分布合理吗、金额有没有脏值、标签有没有偏
-- ============================================================
USE credit_risk;

-- 1.1 规模与标签：违约率是所有贷后指标的锚
SELECT COUNT(*) AS accounts,
       SUM(target_default) AS bad_accounts,
       ROUND(SUM(target_default) * 100.0 / COUNT(*), 2) AS bad_rate_pct,
       ROUND(AVG(limit_bal), 0) AS avg_limit,
       ROUND(AVG(age), 1) AS avg_age
FROM credit_customer;

-- 1.2 账龄状态分布（9 月，最近一期）：看清「正常 / 最低还款 / 逾期」各占多少
SELECT pay_1 AS pay_status_9m,
       CASE WHEN pay_1 <= 0 THEN '正常（含全额/最低还款）'
            WHEN pay_1 = 1 THEN 'M1 逾期1期'
            WHEN pay_1 = 2 THEN 'M2 逾期2期'
            ELSE 'M3+ 逾期3期及以上' END AS bucket,
       COUNT(*) AS accounts,
       ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM credit_customer), 2) AS pct
FROM credit_customer
GROUP BY pay_1, bucket
ORDER BY pay_1;

-- 1.3 六期逾期率走势（长表）：风险在恶化还是收敛？
SELECT month_label,
       COUNT(*) AS accounts,
       SUM(pay_status_m >= 1) AS overdue_accounts,
       ROUND(SUM(pay_status_m >= 1) * 100.0 / COUNT(*), 2) AS overdue_rate_pct,
       SUM(pay_status_m >= 3) AS m3plus_accounts,
       ROUND(SUM(pay_status_m >= 3) * 100.0 / COUNT(*), 2) AS m3plus_rate_pct
FROM credit_repay_month
GROUP BY month_label
ORDER BY month_label;

-- 1.4 金额脏值检查：账单可以为负（退款/溢缴款），实还不能为负
SELECT SUM(bill_1 < 0) AS neg_bill_9m,
       SUM(payamt_1 < 0) AS neg_pay_9m,
       SUM(bill_1 = 0) AS zero_bill_9m,
       SUM(payamt_1 = 0) AS zero_pay_9m,
       SUM(limit_bal <= 0) AS zero_limit,
       MAX(bill_1) AS max_bill, MAX(payamt_1) AS max_pay
FROM credit_customer;

-- 1.5 额度和违约的关系（分四档）：看「高额度是否低风险」
SELECT CASE WHEN limit_bal < 50000 THEN '1. <5万'
            WHEN limit_bal < 150000 THEN '2. 5-15万'
            WHEN limit_bal < 300000 THEN '3. 15-30万'
            ELSE '4. ≥30万' END AS limit_band,
       COUNT(*) AS accounts,
       ROUND(AVG(target_default) * 100, 2) AS bad_rate_pct,
       ROUND(AVG(age), 1) AS avg_age
FROM credit_customer
GROUP BY limit_band
ORDER BY limit_band;

-- 1.6 额度分位（MySQL 8 没有 PERCENTILE，用 NTILE 近似；面试会问你怎么算分位）
WITH t AS (
  SELECT limit_bal, NTILE(4) OVER (ORDER BY limit_bal) AS q
  FROM credit_customer
)
SELECT q AS quartile, MIN(limit_bal) AS min_bal, MAX(limit_bal) AS max_bal, COUNT(*) AS n
FROM t GROUP BY q ORDER BY q;
