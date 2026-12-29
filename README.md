# Fraud Detection in Banking Management System (ADBMS Project)

Stack: **MySQL / MariaDB (XAMPP)** + **Python Flask** + **HTML/Bootstrap/Chart.js** front end.
Saari fraud detection logic database ke andar hai (triggers + stored procedures), Python sirf screen dikhata hai.

## Kahan run karna hai (Windows laptop par)
1. **XAMPP** install karein (apachefriends.org). XAMPP Control Panel mein **MySQL** ka Start dabayen.
2. **Python 3.9+** install karein (python.org). Install ke waqt "Add Python to PATH" tick karein.
3. Project folder mein terminal / CMD kholen.

## Steps
**Step 1 - Database banayen** (koi ek tareeqa):
- phpMyAdmin: http://localhost/phpmyadmin -> Import -> `database/schema.sql` choose karein -> Go
- ya CMD: `C:\xampp\mysql\bin\mysql.exe -u root < database\schema.sql`
- ya MySQL Workbench: File -> Run SQL Script -> `schema.sql`

**Step 2 - Python packages:**
```
pip install -r requirements.txt
```
**Step 3 - Run:**
```
python app.py
```
**Step 4 - Browser mein kholen:** http://127.0.0.1:5000

Agar MySQL root ka password set hai to `app.py` ke top par `DB = dict(... password='...')` change karein.
(Front end ke Bootstrap/Chart.js CDN se aate hain, is liye internet chahiye.)

## Demo kaise dikhayen (viva / presentation)
1. Dashboard kholen -> **Run Fraud Attack Demo** dabayen: 6 transactions chalte hain, rules trigger hote hain,
   aakhri Rs 600,000 wala **BLOCKED** hota hai (paisa move nahi hota).
2. **Fraud Alerts** page: alert par **Confirm Fraud** dabayen -> account automatically FROZEN.
3. **New Transaction**: khud transfer karein, balance se zyada amount par error dekhein.
4. **Audit Log**: triggers ne jo log likha wo dikhayen.
5. `database/queries.sql` MySQL mein chala kar JOIN, GROUP BY, subquery, window function, CTE dikhayen.

## ADBMS concepts jo use hue
| Concept | Kahan |
|---|---|
| Normalization (3NF), PK/FK, UNIQUE, CHECK, ENUM | 6 tables in `schema.sql` |
| Indexes | `idx_from_time`, `idx_status`, `idx_alert_status` |
| Triggers | `trg_detect_fraud` (AFTER INSERT), 2 audit triggers (AFTER UPDATE), `trg_no_delete_txn` (BEFORE DELETE + SIGNAL) |
| Stored procedures | `sp_make_transaction`, `sp_review_alert`, `sp_unfreeze_account` |
| Stored function | `fn_risk_level` |
| Transactions (ACID) | START TRANSACTION / COMMIT / ROLLBACK + `FOR UPDATE` row lock + EXIT HANDLER |
| Views | `v_txn_details`, `v_alert_details`, `v_risky_accounts` |
| Advanced queries | `queries.sql` (HAVING, subquery, RANK() window, CTE, EXPLAIN) |

## Fraud rules (table `fraud_rules`, edit kar sakte hain)
| Rule | Condition | Risk |
|---|---|---|
| HIGH_AMOUNT | Amount >= Rs 500,000 | 40 |
| RAPID_TXN | 4+ transactions 10 minute mein | 35 |
| DRAIN_BALANCE | Balance ka 80%+ (min Rs 50,000) | 30 |
| LOCATION_JUMP | 1 ghante mein doosra city | 30 |
| ODD_HOURS | Raat 12-5 AM, Rs 100,000+ | 20 |

Total risk: 1-29 LOW, 30-69 MEDIUM (FLAGGED), 70+ HIGH (BLOCKED).

## Tables
customers, accounts, transactions, fraud_rules, fraud_alerts, audit_log
(ER diagram: MySQL Workbench -> Database -> Reverse Engineer)
