-- =====================================================================
-- FRAUD DETECTION IN BANKING MANAGEMENT SYSTEM  (ADBMS Project)
-- Works on MySQL 8 / MariaDB 10.4+ (XAMPP)
-- Contains: tables, constraints, indexes, seed data, function, triggers,
--           stored procedures (with transaction), views
-- =====================================================================
DROP DATABASE IF EXISTS bank_fraud_db;
CREATE DATABASE bank_fraud_db;
USE bank_fraud_db;

-- ---------------------------- TABLES ---------------------------------
CREATE TABLE customers (
  customer_id INT AUTO_INCREMENT PRIMARY KEY,
  full_name   VARCHAR(100) NOT NULL,
  cnic        CHAR(15) NOT NULL UNIQUE,
  phone       VARCHAR(20),
  city        VARCHAR(50),
  created_at  DATETIME DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE accounts (
  account_id   INT AUTO_INCREMENT PRIMARY KEY,
  customer_id  INT NOT NULL,
  account_no   VARCHAR(20) NOT NULL UNIQUE,
  account_type ENUM('SAVINGS','CURRENT') NOT NULL DEFAULT 'SAVINGS',
  balance      DECIMAL(15,2) NOT NULL DEFAULT 0 CHECK (balance >= 0),
  status       ENUM('ACTIVE','FROZEN') NOT NULL DEFAULT 'ACTIVE',
  opened_at    DATETIME DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
);

CREATE TABLE transactions (
  txn_id       INT AUTO_INCREMENT PRIMARY KEY,
  from_account INT NULL,
  to_account   INT NULL,
  txn_type     ENUM('TRANSFER','WITHDRAWAL','DEPOSIT') NOT NULL,
  amount       DECIMAL(15,2) NOT NULL CHECK (amount > 0),
  location     VARCHAR(60) NOT NULL,
  txn_time     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  status       ENUM('SUCCESS','FLAGGED','BLOCKED') NOT NULL DEFAULT 'SUCCESS',
  FOREIGN KEY (from_account) REFERENCES accounts(account_id),
  FOREIGN KEY (to_account)   REFERENCES accounts(account_id),
  INDEX idx_from_time (from_account, txn_time),   -- speeds up fraud rules
  INDEX idx_status (status)
);

CREATE TABLE fraud_rules (
  rule_id     INT AUTO_INCREMENT PRIMARY KEY,
  rule_code   VARCHAR(30) NOT NULL UNIQUE,
  description VARCHAR(200) NOT NULL,
  threshold   DECIMAL(15,2) NOT NULL DEFAULT 0,
  risk_score  INT NOT NULL,
  is_active   TINYINT(1) NOT NULL DEFAULT 1
);

CREATE TABLE fraud_alerts (
  alert_id   INT AUTO_INCREMENT PRIMARY KEY,
  txn_id     INT NOT NULL,
  account_id INT NOT NULL,
  rule_id    INT NOT NULL,
  risk_score INT NOT NULL,
  reason     VARCHAR(255),
  status     ENUM('OPEN','REVIEWED','CONFIRMED','DISMISSED') NOT NULL DEFAULT 'OPEN',
  created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (txn_id)     REFERENCES transactions(txn_id),
  FOREIGN KEY (account_id) REFERENCES accounts(account_id),
  FOREIGN KEY (rule_id)    REFERENCES fraud_rules(rule_id),
  INDEX idx_alert_status (status)
);

CREATE TABLE audit_log (
  log_id     INT AUTO_INCREMENT PRIMARY KEY,
  table_name VARCHAR(40),
  action     VARCHAR(30),
  record_id  INT,
  details    VARCHAR(255),
  changed_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

-- ---------------------------- SEED DATA ------------------------------
INSERT INTO fraud_rules (rule_code, description, threshold, risk_score) VALUES
('HIGH_AMOUNT',   'Single transaction at or above threshold amount (Rs)',        500000, 40),
('RAPID_TXN',     'Too many transactions from one account within 10 minutes',         4, 35),
('DRAIN_BALANCE', 'Transaction uses 80% or more of balance (min Rs 50,000)',       0.80, 30),
('LOCATION_JUMP', 'Different city than previous transaction within 60 minutes',       0, 30),
('ODD_HOURS',     'Large transaction (Rs 100,000+) between 12 AM and 5 AM',      100000, 20);

INSERT INTO customers (full_name, cnic, phone, city) VALUES
('Ahmed Khan',      '42101-1234567-1', '0300-1111111', 'Karachi'),
('Sara Malik',      '35202-2345678-2', '0301-2222222', 'Lahore'),
('Bilal Hussain',   '61101-3456789-3', '0302-3333333', 'Islamabad'),
('Ayesha Siddiqui', '42201-4567890-4', '0303-4444444', 'Karachi'),
('Usman Tariq',     '17301-5678901-5', '0304-5555555', 'Peshawar'),
('Fatima Noor',     '54400-6789012-6', '0305-6666666', 'Quetta'),
('Hassan Raza',     '35201-7890123-7', '0306-7777777', 'Lahore'),
('Zainab Ali',      '42301-8901234-8', '0307-8888888', 'Karachi');

INSERT INTO accounts (customer_id, account_no, account_type, balance) VALUES
(1,'PK-1001','SAVINGS',3200000),(2,'PK-1002','CURRENT',1500000),
(3,'PK-1003','SAVINGS', 850000),(4,'PK-1004','SAVINGS', 420000),
(5,'PK-1005','CURRENT',2100000),(6,'PK-1006','SAVINGS', 150000),
(7,'PK-1007','SAVINGS', 980000),(8,'PK-1008','CURRENT', 640000),
(1,'PK-1009','SAVINGS', 275000),(3,'PK-1010','CURRENT', 530000);

-- normal historical transactions (inserted before triggers exist)
INSERT INTO transactions (from_account,to_account,txn_type,amount,location,txn_time,status) VALUES
(1,2,'TRANSFER', 25000,'Karachi',  NOW() - INTERVAL 9 DAY,'SUCCESS'),
(2,3,'TRANSFER', 12000,'Lahore',   NOW() - INTERVAL 8 DAY,'SUCCESS'),
(3,NULL,'WITHDRAWAL',5000,'Islamabad',NOW() - INTERVAL 8 DAY,'SUCCESS'),
(NULL,4,'DEPOSIT',50000,'Karachi', NOW() - INTERVAL 7 DAY,'SUCCESS'),
(4,7,'TRANSFER', 15000,'Karachi',  NOW() - INTERVAL 7 DAY,'SUCCESS'),
(5,NULL,'WITHDRAWAL',20000,'Peshawar',NOW() - INTERVAL 6 DAY,'SUCCESS'),
(7,8,'TRANSFER', 30000,'Lahore',   NOW() - INTERVAL 6 DAY,'SUCCESS'),
(8,1,'TRANSFER', 18000,'Karachi',  NOW() - INTERVAL 5 DAY,'SUCCESS'),
(1,NULL,'WITHDRAWAL',40000,'Karachi',NOW() - INTERVAL 5 DAY,'SUCCESS'),
(2,5,'TRANSFER', 60000,'Lahore',   NOW() - INTERVAL 4 DAY,'SUCCESS'),
(NULL,6,'DEPOSIT',35000,'Quetta',  NOW() - INTERVAL 4 DAY,'SUCCESS'),
(9,10,'TRANSFER',22000,'Karachi',  NOW() - INTERVAL 3 DAY,'SUCCESS'),
(10,3,'TRANSFER',9000,'Islamabad', NOW() - INTERVAL 3 DAY,'SUCCESS'),
(7,NULL,'WITHDRAWAL',10000,'Lahore',NOW() - INTERVAL 2 DAY,'SUCCESS');
-- two suspicious historical ones
INSERT INTO transactions (from_account,to_account,txn_type,amount,location,txn_time,status) VALUES
(5,2,'TRANSFER',750000,'Peshawar', NOW() - INTERVAL 2 DAY,'FLAGGED'),
(6,NULL,'WITHDRAWAL',140000,'Quetta', DATE_FORMAT(NOW() - INTERVAL 1 DAY,'%Y-%m-%d 03:15:00'),'FLAGGED');
INSERT INTO fraud_alerts (txn_id,account_id,rule_id,risk_score,reason,status) VALUES
(15,5,1,40,'High amount: Rs 750,000','OPEN'),
(16,6,5,20,'Large night transaction: Rs 140,000 at 03:15','OPEN');

DELIMITER $$

-- ------------------------ STORED FUNCTION ----------------------------
CREATE FUNCTION fn_risk_level(p_score INT) RETURNS VARCHAR(10) DETERMINISTIC
BEGIN
  IF p_score >= 70 THEN RETURN 'HIGH';
  ELSEIF p_score >= 30 THEN RETURN 'MEDIUM';
  ELSE RETURN 'LOW';
  END IF;
END$$

-- ----------------- TRIGGER 1: FRAUD DETECTION ENGINE -----------------
-- Runs automatically after every new transaction and applies all rules.
CREATE TRIGGER trg_detect_fraud AFTER INSERT ON transactions
FOR EACH ROW
BEGIN
  DECLARE v_id INT;
  DECLARE v_thr DECIMAL(15,2);
  DECLARE v_score INT;
  DECLARE v_cnt INT;
  DECLARE v_bal DECIMAL(15,2);
  DECLARE v_prev VARCHAR(60);

  IF NEW.from_account IS NOT NULL THEN

    -- Rule 1: high amount
    SET v_id = NULL;
    SELECT rule_id, threshold, risk_score INTO v_id, v_thr, v_score
      FROM fraud_rules WHERE rule_code='HIGH_AMOUNT' AND is_active=1;
    IF v_id IS NOT NULL AND NEW.amount >= v_thr THEN
      INSERT INTO fraud_alerts (txn_id, account_id, rule_id, risk_score, reason)
      VALUES (NEW.txn_id, NEW.from_account, v_id, v_score,
              CONCAT('High amount: Rs ', FORMAT(NEW.amount,0)));
    END IF;

    -- Rule 2: rapid transactions in 10 minutes
    SET v_id = NULL;
    SELECT rule_id, threshold, risk_score INTO v_id, v_thr, v_score
      FROM fraud_rules WHERE rule_code='RAPID_TXN' AND is_active=1;
    IF v_id IS NOT NULL THEN
      SELECT COUNT(*) INTO v_cnt FROM transactions
       WHERE from_account = NEW.from_account
         AND txn_time BETWEEN NEW.txn_time - INTERVAL 10 MINUTE AND NEW.txn_time;
      IF v_cnt >= v_thr THEN
        INSERT INTO fraud_alerts (txn_id, account_id, rule_id, risk_score, reason)
        VALUES (NEW.txn_id, NEW.from_account, v_id, v_score,
                CONCAT(v_cnt, ' transactions within 10 minutes'));
      END IF;
    END IF;

    -- Rule 3: draining the balance
    SET v_id = NULL;
    SELECT rule_id, threshold, risk_score INTO v_id, v_thr, v_score
      FROM fraud_rules WHERE rule_code='DRAIN_BALANCE' AND is_active=1;
    IF v_id IS NOT NULL AND NEW.txn_type IN ('TRANSFER','WITHDRAWAL') THEN
      SELECT balance INTO v_bal FROM accounts WHERE account_id = NEW.from_account;
      IF NEW.amount >= 50000 AND v_bal > 0 AND NEW.amount >= v_thr * v_bal THEN
        INSERT INTO fraud_alerts (txn_id, account_id, rule_id, risk_score, reason)
        VALUES (NEW.txn_id, NEW.from_account, v_id, v_score,
                CONCAT('Uses ', ROUND(NEW.amount / v_bal * 100), '% of account balance'));
      END IF;
    END IF;

    -- Rule 4: location jump within 60 minutes
    SET v_id = NULL;
    SELECT rule_id, risk_score INTO v_id, v_score
      FROM fraud_rules WHERE rule_code='LOCATION_JUMP' AND is_active=1;
    IF v_id IS NOT NULL THEN
      SET v_prev = NULL;
      SELECT location INTO v_prev FROM transactions
       WHERE from_account = NEW.from_account AND txn_id < NEW.txn_id
         AND txn_time >= NEW.txn_time - INTERVAL 60 MINUTE
       ORDER BY txn_id DESC LIMIT 1;
      IF v_prev IS NOT NULL AND v_prev <> NEW.location THEN
        INSERT INTO fraud_alerts (txn_id, account_id, rule_id, risk_score, reason)
        VALUES (NEW.txn_id, NEW.from_account, v_id, v_score,
                CONCAT('Location changed ', v_prev, ' -> ', NEW.location, ' within 1 hour'));
      END IF;
    END IF;

    -- Rule 5: odd hours
    SET v_id = NULL;
    SELECT rule_id, threshold, risk_score INTO v_id, v_thr, v_score
      FROM fraud_rules WHERE rule_code='ODD_HOURS' AND is_active=1;
    IF v_id IS NOT NULL AND HOUR(NEW.txn_time) BETWEEN 0 AND 4 AND NEW.amount >= v_thr THEN
      INSERT INTO fraud_alerts (txn_id, account_id, rule_id, risk_score, reason)
      VALUES (NEW.txn_id, NEW.from_account, v_id, v_score,
              CONCAT('Large night transaction: Rs ', FORMAT(NEW.amount,0)));
    END IF;

  END IF;
END$$

-- ----------------- TRIGGER 2/3: AUDIT TRAIL --------------------------
CREATE TRIGGER trg_audit_account_status AFTER UPDATE ON accounts
FOR EACH ROW
BEGIN
  IF OLD.status <> NEW.status THEN
    INSERT INTO audit_log (table_name, action, record_id, details)
    VALUES ('accounts', 'STATUS_CHANGE', NEW.account_id,
            CONCAT(NEW.account_no, ': ', OLD.status, ' -> ', NEW.status));
  END IF;
END$$

CREATE TRIGGER trg_audit_alert_status AFTER UPDATE ON fraud_alerts
FOR EACH ROW
BEGIN
  IF OLD.status <> NEW.status THEN
    INSERT INTO audit_log (table_name, action, record_id, details)
    VALUES ('fraud_alerts', 'ALERT_REVIEW', NEW.alert_id,
            CONCAT('Alert ', NEW.alert_id, ': ', OLD.status, ' -> ', NEW.status));
  END IF;
END$$

-- ----------- TRIGGER 4: transactions can never be deleted -------------
CREATE TRIGGER trg_no_delete_txn BEFORE DELETE ON transactions
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Transactions cannot be deleted (audit rule)';
END$$

-- ------------- STORED PROCEDURE: SAFE MONEY MOVEMENT ------------------
-- ACID transaction: validate -> insert txn (trigger scores it) -> block or move money
CREATE PROCEDURE sp_make_transaction(
  IN  p_from INT, IN p_to INT, IN p_type VARCHAR(20),
  IN  p_amount DECIMAL(15,2), IN p_location VARCHAR(60),
  OUT p_status VARCHAR(20), OUT p_risk INT, OUT p_message VARCHAR(200))
main: BEGIN
  DECLARE v_bal DECIMAL(15,2) DEFAULT NULL;
  DECLARE v_st  VARCHAR(10) DEFAULT NULL;
  DECLARE v_to  VARCHAR(10) DEFAULT NULL;
  DECLARE v_txn INT;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SET p_status = 'ERROR'; SET p_risk = 0;
    SET p_message = 'Database error: transaction rolled back';
  END;

  SET p_status = 'ERROR'; SET p_risk = 0; SET p_message = '';
  IF p_amount IS NULL OR p_amount <= 0 THEN
    SET p_message = 'Amount must be greater than zero'; LEAVE main;
  END IF;

  START TRANSACTION;

  IF p_type IN ('TRANSFER','WITHDRAWAL') THEN
    SELECT balance, status INTO v_bal, v_st FROM accounts WHERE account_id = p_from FOR UPDATE;
    IF v_bal IS NULL THEN ROLLBACK; SET p_message='Sender account not found'; LEAVE main; END IF;
    IF v_st = 'FROZEN' THEN ROLLBACK; SET p_message='Sender account is FROZEN'; LEAVE main; END IF;
    IF v_bal < p_amount THEN ROLLBACK; SET p_message='Insufficient balance'; LEAVE main; END IF;
  END IF;

  IF p_type IN ('TRANSFER','DEPOSIT') THEN
    SELECT status INTO v_to FROM accounts WHERE account_id = p_to;
    IF v_to IS NULL THEN ROLLBACK; SET p_message='Receiver account not found'; LEAVE main; END IF;
    IF p_type = 'TRANSFER' AND p_from = p_to THEN
      ROLLBACK; SET p_message='Cannot transfer to the same account'; LEAVE main;
    END IF;
  END IF;

  INSERT INTO transactions (from_account, to_account, txn_type, amount, location)
  VALUES (IF(p_type='DEPOSIT', NULL, p_from), IF(p_type='WITHDRAWAL', NULL, p_to),
          p_type, p_amount, p_location);
  SET v_txn = LAST_INSERT_ID();

  SELECT COALESCE(SUM(risk_score),0) INTO p_risk FROM fraud_alerts WHERE txn_id = v_txn;

  IF p_risk >= 70 THEN
    UPDATE transactions SET status = 'BLOCKED' WHERE txn_id = v_txn;
    INSERT INTO audit_log (table_name, action, record_id, details)
    VALUES ('transactions','BLOCKED', v_txn, CONCAT('Risk score ', p_risk, ' - money not moved'));
    SET p_status = 'BLOCKED';
    SET p_message = CONCAT('Transaction BLOCKED (risk score ', p_risk, '). Money was not moved.');
  ELSE
    IF p_type IN ('TRANSFER','WITHDRAWAL') THEN
      UPDATE accounts SET balance = balance - p_amount WHERE account_id = p_from;
    END IF;
    IF p_type IN ('TRANSFER','DEPOSIT') THEN
      UPDATE accounts SET balance = balance + p_amount WHERE account_id = p_to;
    END IF;
    IF p_risk > 0 THEN
      UPDATE transactions SET status = 'FLAGGED' WHERE txn_id = v_txn;
      SET p_status = 'FLAGGED';
      SET p_message = CONCAT('Transaction completed but FLAGGED for review (risk score ', p_risk, ').');
    ELSE
      SET p_status = 'SUCCESS';
      SET p_message = 'Transaction completed successfully.';
    END IF;
  END IF;

  COMMIT;
END$$

-- ----------------- STORED PROCEDURES: ALERT REVIEW --------------------
CREATE PROCEDURE sp_review_alert(IN p_alert INT, IN p_status VARCHAR(10))
BEGIN
  DECLARE v_acc INT;
  UPDATE fraud_alerts SET status = p_status WHERE alert_id = p_alert;
  IF p_status = 'CONFIRMED' THEN
    SELECT account_id INTO v_acc FROM fraud_alerts WHERE alert_id = p_alert;
    UPDATE accounts SET status = 'FROZEN' WHERE account_id = v_acc;
  END IF;
END$$

CREATE PROCEDURE sp_unfreeze_account(IN p_account INT)
BEGIN
  UPDATE accounts SET status = 'ACTIVE' WHERE account_id = p_account;
END$$

DELIMITER ;

-- ------------------------------ VIEWS ---------------------------------
CREATE VIEW v_txn_details AS
SELECT t.txn_id, t.txn_type, t.amount, t.location, t.txn_time, t.status,
       fa.account_no AS from_acc, fc.full_name AS from_name,
       ta.account_no AS to_acc,   tc.full_name AS to_name
FROM transactions t
LEFT JOIN accounts fa  ON fa.account_id = t.from_account
LEFT JOIN customers fc ON fc.customer_id = fa.customer_id
LEFT JOIN accounts ta  ON ta.account_id = t.to_account
LEFT JOIN customers tc ON tc.customer_id = ta.customer_id;

CREATE VIEW v_alert_details AS
SELECT a.alert_id, a.txn_id, ac.account_no, c.full_name, t.amount, t.location,
       t.txn_time, r.rule_code, a.risk_score, fn_risk_level(a.risk_score) AS risk_level,
       a.reason, a.status, a.created_at
FROM fraud_alerts a
JOIN transactions t ON t.txn_id = a.txn_id
JOIN accounts ac    ON ac.account_id = a.account_id
JOIN customers c    ON c.customer_id = ac.customer_id
JOIN fraud_rules r  ON r.rule_id = a.rule_id;

CREATE VIEW v_risky_accounts AS
SELECT ac.account_id, ac.account_no, c.full_name, ac.status,
       COUNT(a.alert_id) AS alert_count, SUM(a.risk_score) AS total_risk
FROM fraud_alerts a
JOIN accounts ac ON ac.account_id = a.account_id
JOIN customers c ON c.customer_id = ac.customer_id
GROUP BY ac.account_id, ac.account_no, c.full_name, ac.status;
