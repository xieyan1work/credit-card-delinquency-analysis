-- ============================================================
-- 信贷贷后分析 · 建表（MySQL 8.0）
-- 数据源：UCI 350 Default of Credit Card Clients（台湾地区信用卡，2005-04 ~ 2005-09）
-- 两张表：
--   credit_customer      一人一行（银行导出宽表形态）—— 画像、分层、违约标签
--   credit_repay_month   一人 × 6 期（长表）—— 账龄迁徙、Vintage、还款行为
-- ============================================================
CREATE DATABASE IF NOT EXISTS credit_risk DEFAULT CHARSET utf8mb4;
USE credit_risk;

DROP TABLE IF EXISTS credit_customer;
CREATE TABLE credit_customer (
  customer_id    INT PRIMARY KEY COMMENT '客户号（UCI ID）',
  limit_bal      DECIMAL(14,0) COMMENT '授信额度 NT$',
  sex            TINYINT COMMENT '1 男 / 2 女 / 0 未知',
  education      TINYINT COMMENT '1 研究生 / 2 大学 / 3 高中 / 4 其他',
  marriage       TINYINT COMMENT '1 已婚 / 2 单身 / 3 其他',
  age            INT COMMENT '年龄',
  pay_1          TINYINT COMMENT '9月账龄状态：-2 无消费 / -1 全额还清 / 0 最低还款 / 1-9 逾期月数',
  pay_2          TINYINT COMMENT '8月账龄状态',
  pay_3          TINYINT COMMENT '7月账龄状态',
  pay_4          TINYINT COMMENT '6月账龄状态',
  pay_5          TINYINT COMMENT '5月账龄状态',
  pay_6          TINYINT COMMENT '4月账龄状态',
  pay_1_m        TINYINT COMMENT '9月逾期月数（正常=0）',
  pay_2_m        TINYINT COMMENT '8月逾期月数（正常=0）',
  pay_3_m        TINYINT COMMENT '7月逾期月数（正常=0）',
  pay_4_m        TINYINT COMMENT '6月逾期月数（正常=0）',
  pay_5_m        TINYINT COMMENT '5月逾期月数（正常=0）',
  pay_6_m        TINYINT COMMENT '4月逾期月数（正常=0）',
  bill_1         DECIMAL(14,0) COMMENT '9月账单金额',
  bill_2         DECIMAL(14,0) COMMENT '8月账单金额',
  bill_3         DECIMAL(14,0) COMMENT '7月账单金额',
  bill_4         DECIMAL(14,0) COMMENT '6月账单金额',
  bill_5         DECIMAL(14,0) COMMENT '5月账单金额',
  bill_6         DECIMAL(14,0) COMMENT '4月账单金额',
  payamt_1       DECIMAL(14,0) COMMENT '9月实还金额',
  payamt_2       DECIMAL(14,0) COMMENT '8月实还金额',
  payamt_3       DECIMAL(14,0) COMMENT '7月实还金额',
  payamt_4       DECIMAL(14,0) COMMENT '6月实还金额',
  payamt_5       DECIMAL(14,0) COMMENT '5月实还金额',
  payamt_6       DECIMAL(14,0) COMMENT '4月实还金额',
  target_default TINYINT COMMENT '标签：1=下月违约（2005-10），0=正常'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='信用卡客户宽表';

DROP TABLE IF EXISTS credit_repay_month;
CREATE TABLE credit_repay_month (
  id          BIGINT AUTO_INCREMENT PRIMARY KEY,
  customer_id INT NOT NULL,
  month_label CHAR(7) NOT NULL COMMENT '账期 YYYY-MM',
  month_idx   TINYINT NOT NULL COMMENT '1=2005-04 … 6=2005-09',
  pay_status  TINYINT COMMENT '原始账龄状态（含 -2/-1/0）',
  pay_status_m TINYINT COMMENT '逾期月数（正常=0）',
  bill_amt    DECIMAL(14,0) COMMENT '当期账单金额',
  pay_amt     DECIMAL(14,0) COMMENT '当期实还金额',
  KEY idx_customer (customer_id),
  KEY idx_month (month_idx)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='信用卡还款长表';
