-- ============================================================
-- 导入 TSV（制表符分隔：字段内含逗号也不会切错行），跳过表头
-- 前提（DBeaver）：
--   1) 连接 → 编辑连接 → 驱动属性 → allowLoadLocalInfile = true
--      否则报 ERROR 2068 (HY000): LOAD DATA LOCAL INFILE file request rejected
--   2) 把下面两处 <ABS_PATH> 换成你机器上 credit-risk-analysis 的绝对路径
--      例：C:/workspace/credit-risk-analysis/data/credit_customer.tsv
-- 在 DBeaver 里逐条执行（Ctrl+Enter 只跑光标所在语句）
-- ============================================================
USE credit_risk;

TRUNCATE TABLE credit_customer;
LOAD DATA LOCAL INFILE '<ABS_PATH>/data/credit_customer.tsv'
INTO TABLE credit_customer
CHARACTER SET utf8mb4
FIELDS TERMINATED BY '\t'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(customer_id, limit_bal, sex, education, marriage, age, target_default,
 pay_1, pay_2, pay_3, pay_4, pay_5, pay_6,
 pay_1_m, pay_2_m, pay_3_m, pay_4_m, pay_5_m, pay_6_m,
 bill_1, bill_2, bill_3, bill_4, bill_5, bill_6,
 payamt_1, payamt_2, payamt_3, payamt_4, payamt_5, payamt_6);

TRUNCATE TABLE credit_repay_month;
LOAD DATA LOCAL INFILE '<ABS_PATH>/data/credit_repay_month.tsv'
INTO TABLE credit_repay_month
CHARACTER SET utf8mb4
FIELDS TERMINATED BY '\t'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(customer_id, month_label, month_idx, pay_status, pay_status_m, bill_amt, pay_amt);

-- 校验：应当 30000 / 180000 / 30000
SELECT COUNT(*) AS customers FROM credit_customer;
SELECT COUNT(*) AS repay_rows, COUNT(DISTINCT customer_id) AS cust FROM credit_repay_month;
SELECT target_default, COUNT(*) AS n, ROUND(COUNT(*) * 100 / (SELECT COUNT(*) FROM credit_customer), 2) AS pct
FROM credit_customer GROUP BY target_default;
