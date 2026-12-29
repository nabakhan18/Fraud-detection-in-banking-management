"""Fraud Detection in Banking Management System - Flask front end.
All fraud logic lives inside the database (triggers + stored procedures).
Change DB below if your MySQL password is not empty."""
from decimal import Decimal
import mysql.connector
from flask import Flask, render_template, request, redirect, url_for, flash

DB = dict(host='localhost', user='root', password='', database='bank_fraud_db')

app = Flask(__name__)
app.secret_key = 'adbms-fraud-demo'
CITIES = ['Karachi', 'Lahore', 'Islamabad', 'Peshawar', 'Quetta', 'Dubai (Online)']


def run(sql, args=(), fetch=True):
    cn = mysql.connector.connect(**DB)
    cur = cn.cursor(dictionary=True)
    cur.execute(sql, args)
    rows = cur.fetchall() if fetch else None
    if not fetch:
        cn.commit()
    cur.close(); cn.close()
    return rows


def one(sql, args=()):
    rows = run(sql, args)
    return rows[0] if rows else None


def make_txn(frm, to, typ, amount, loc):
    """Calls the stored procedure and returns (status, risk, message)."""
    cn = mysql.connector.connect(**DB)
    cur = cn.cursor()
    res = cur.callproc('sp_make_transaction', (frm, to, typ, Decimal(str(amount)), loc, '', 0, ''))
    cn.commit(); cur.close(); cn.close()
    return res[5], res[6], res[7]


@app.template_filter('money')
def money(v):
    return f"Rs {float(v or 0):,.0f}"


@app.route('/')
def dashboard():
    stats = one("""SELECT COUNT(*) AS total, COALESCE(SUM(status='FLAGGED'),0) AS flagged,
                   COALESCE(SUM(status='BLOCKED'),0) AS blocked, COALESCE(SUM(amount),0) AS volume
                   FROM transactions""")
    open_alerts = one("SELECT COUNT(*) AS c FROM fraud_alerts WHERE status='OPEN'")['c']
    frozen = one("SELECT COUNT(*) AS c FROM accounts WHERE status='FROZEN'")['c']
    by_status = run("SELECT status, COUNT(*) AS c FROM transactions GROUP BY status")
    by_rule = run("""SELECT r.rule_code, COUNT(*) AS c FROM fraud_alerts a
                     JOIN fraud_rules r ON r.rule_id=a.rule_id GROUP BY r.rule_code""")
    recent = run("SELECT * FROM v_alert_details ORDER BY alert_id DESC LIMIT 6")
    risky = run("SELECT * FROM v_risky_accounts ORDER BY total_risk DESC LIMIT 5")
    return render_template('dashboard.html', stats=stats, open_alerts=open_alerts, frozen=frozen,
                           by_status=by_status, by_rule=by_rule, recent=recent, risky=risky)


@app.route('/accounts')
def accounts():
    rows = run("""SELECT a.*, c.full_name, c.city FROM accounts a
                  JOIN customers c ON c.customer_id=a.customer_id ORDER BY a.account_id""")
    return render_template('accounts.html', rows=rows)


@app.route('/accounts/<int:aid>/unfreeze', methods=['POST'])
def unfreeze(aid):
    run("CALL sp_unfreeze_account(%s)", (aid,), fetch=False)
    flash('Account unfrozen.', 'success')
    return redirect(url_for('accounts'))


@app.route('/transactions')
def transactions():
    st = request.args.get('status')
    if st in ('SUCCESS', 'FLAGGED', 'BLOCKED'):
        rows = run("SELECT * FROM v_txn_details WHERE status=%s ORDER BY txn_id DESC LIMIT 200", (st,))
    else:
        rows = run("SELECT * FROM v_txn_details ORDER BY txn_id DESC LIMIT 200")
    return render_template('transactions.html', rows=rows, st=st)


@app.route('/new', methods=['GET', 'POST'])
def new_txn():
    if request.method == 'POST':
        typ = request.form['type']
        frm = int(request.form['from']) if request.form.get('from') else None
        to = int(request.form['to']) if request.form.get('to') else None
        if typ == 'WITHDRAWAL': to = None
        if typ == 'DEPOSIT': frm = None
        try:
            status, risk, msg = make_txn(frm, to, typ, request.form['amount'], request.form['location'])
        except Exception as e:
            status, msg = 'ERROR', str(e)
        cat = {'SUCCESS': 'success', 'FLAGGED': 'warning', 'BLOCKED': 'danger'}.get(status, 'secondary')
        flash(msg, cat)
        return redirect(url_for('new_txn'))
    accs = run("""SELECT a.account_id, a.account_no, c.full_name, a.balance, a.status
                  FROM accounts a JOIN customers c ON c.customer_id=a.customer_id ORDER BY a.account_id""")
    rules = run("SELECT * FROM fraud_rules ORDER BY rule_id")
    return render_template('new_txn.html', accs=accs, rules=rules, cities=CITIES)


@app.route('/simulate', methods=['POST'])
def simulate():
    """Demo: a fraudster makes rapid transfers from different cities, then one huge transfer."""
    acc = run("SELECT account_id FROM accounts WHERE status='ACTIVE' ORDER BY balance DESC LIMIT 2")
    src, dst = acc[0]['account_id'], acc[1]['account_id']
    steps = [(2000, 'Karachi'), (3000, 'Lahore'), (2500, 'Dubai (Online)'),
             (4000, 'Karachi'), (5000, 'Islamabad'), (600000, 'Dubai (Online)')]
    results = []
    for amt, city in steps:
        status, risk, _ = make_txn(src, dst, 'TRANSFER', amt, city)
        results.append(f"Rs {amt:,} from {city}: {status} (risk {risk})")
    flash('Fraud simulation finished -> ' + ' | '.join(results), 'info')
    return redirect(url_for('alerts'))


@app.route('/alerts')
def alerts():
    st = request.args.get('status')
    if st in ('OPEN', 'REVIEWED', 'CONFIRMED', 'DISMISSED'):
        rows = run("SELECT * FROM v_alert_details WHERE status=%s ORDER BY alert_id DESC", (st,))
    else:
        rows = run("SELECT * FROM v_alert_details ORDER BY alert_id DESC")
    return render_template('alerts.html', rows=rows, st=st)


@app.route('/alerts/<int:aid>/review', methods=['POST'])
def review(aid):
    new = request.form['status']
    if new in ('REVIEWED', 'CONFIRMED', 'DISMISSED'):
        run("CALL sp_review_alert(%s,%s)", (aid, new), fetch=False)
        flash(f'Alert #{aid} marked {new}.' + (' Account frozen.' if new == 'CONFIRMED' else ''), 'success')
    return redirect(request.referrer or url_for('alerts'))


@app.route('/audit')
def audit():
    return render_template('audit.html', rows=run("SELECT * FROM audit_log ORDER BY log_id DESC LIMIT 200"))


if __name__ == '__main__':
    app.run(debug=True)
