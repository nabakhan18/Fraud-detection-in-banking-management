USE bank_fraud_db;
-- 1. Most risky accounts (view + ORDER BY)
SELECT * FROM v_risky_accounts ORDER BY total_risk DESC;
-- 2. Rules that triggered more than once (GROUP BY + HAVING)
SELECT r.rule_code, COUNT(*) AS times_triggered
FROM fraud_alerts a JOIN fraud_rules r ON r.rule_id = a.rule_id
GROUP BY r.rule_code HAVING COUNT(*) >= 1;
-- 3. Customers with total balance across all accounts
SELECT c.full_name, COUNT(*) AS accounts, SUM(ac.balance) AS total_balance
FROM customers c JOIN accounts ac ON ac.customer_id = c.customer_id
GROUP BY c.customer_id, c.full_name HAVING COUNT(*) >= 1 ORDER BY total_balance DESC;
-- 4. Subquery: transactions bigger than the average transaction
SELECT txn_id, amount, location FROM transactions
WHERE amount > (SELECT AVG(amount) FROM transactions);
-- 5. Window function: rank each account's transactions by amount
SELECT from_account, txn_id, amount,
       RANK() OVER (PARTITION BY from_account ORDER BY amount DESC) AS amount_rank
FROM transactions WHERE from_account IS NOT NULL;
-- 6. CTE: daily transaction summary
WITH daily AS (
  SELECT DATE(txn_time) AS day, COUNT(*) AS txns, SUM(amount) AS volume FROM transactions GROUP BY DATE(txn_time)
) SELECT * FROM daily ORDER BY day DESC;
-- 7. Show that the index is used by the fraud rules
EXPLAIN SELECT COUNT(*) FROM transactions
WHERE from_account = 1 AND txn_time >= NOW() - INTERVAL 10 MINUTE;
-- 8. Call the stored procedure manually
CALL sp_make_transaction(1, 2, 'TRANSFER', 5000, 'Karachi', @status, @risk, @msg);
SELECT @status, @risk, @msg;
