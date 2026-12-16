import os
from datetime import date, timedelta
from functools import wraps
import psycopg
from psycopg import errors as E
from psycopg.rows import dict_row
from flask import Flask, request, session, redirect, render_template, flash, url_for

app = Flask(__name__)
app.secret_key = os.getenv("SECRET_KEY", "pvz-dev-key")
DSN = os.getenv("PVZ_DSN", "host=localhost port=5433 dbname=olist user=pvz_app "
                "password=app_pass options='-c search_path=psyd,public'")
ROLES = {"Администратор": "pvz_admin", "Сотрудник ПВЗ": "pvz_employee"}
ST_ID = "(SELECT order_status_id FROM order_status WHERE name=%s)"
ACC = ("EXISTS (SELECT 1 FROM operation x JOIN operation_type xt ON xt.operation_type_id=x.operation_type_id "
       "WHERE x.order_number=o.order_number AND xt.name='Приёмка' AND x.product_number IS NULL)")
PST_ID = "(SELECT product_status_id FROM product_status WHERE name=%s)"


def db(*stmts, fetch=False, auth=False):
    """Все statements выполняются в одной транзакции под ролью БД текущего пользователя."""
    with psycopg.connect(DSN, row_factory=dict_row) as c:
        if not auth:
            c.execute("SET ROLE " + ROLES[session["role"]])
        cur = None
        for s in stmts:
            cur = c.execute(s) if isinstance(s, str) else c.execute(*s)
        return cur.fetchall() if fetch else None


def login_required(f):
    @wraps(f)
    def w(*a, **k):
        return f(*a, **k) if "role" in session else redirect(url_for("login"))
    return w


@app.errorhandler(psycopg.Error)
def db_error(e):
    known = {E.UniqueViolation: "Запись с таким значением уже существует (нарушена уникальность).",
             E.ForeignKeyViolation: "Операция невозможна: есть связанные записи (товары, история операций).",
             E.InsufficientPrivilege: "Недостаточно прав: операция запрещена для вашей роли на уровне БД.",
             E.CheckViolation: "Данные не прошли проверку БД (пустое или недопустимое значение)."}
    msg = next((m for t, m in known.items() if isinstance(e, t)), None) or e.diag.message_primary or "Ошибка БД"
    flash(msg, "err")
    if request.endpoint == "orders":
        return f"Ошибка БД: {msg}", 500
    return redirect(request.referrer or url_for("orders")) if request.method == "POST" else redirect(url_for("orders"))


# ---------- вход ----------
@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        lg = request.form["login"].strip()
        r = db(("SELECT * FROM authenticate(%s,%s)", (lg, request.form["password"])), fetch=True, auth=True)
        if r:
            session.clear()
            session.update(login=lg, name=r[0]["full_name"], role=r[0]["role_name"])
            return redirect(url_for("home"))
        flash("Неверный логин или пароль", "err")
    return render_template("login.html")


@app.route("/logout")
def logout():
    session.clear()
    return redirect(url_for("login"))


# ---------- заказы ----------
@app.route("/orders")
@login_required
def orders():
    q, st = request.args.get("q", "").strip(), request.args.get("status", "")
    rows = db(("""SELECT o.order_number, o.customer_name, o.customer_phone, s.name AS status,
                  l.designation AS cell, o.received_at
                  FROM customer_order o JOIN order_status s ON s.order_status_id=o.order_status_id
                  LEFT JOIN storage_location l ON l.storage_location_id=o.storage_location_id
                  WHERE (%(q)s='' OR o.order_number ILIKE %(p)s OR o.customer_name ILIKE %(p)s
                         OR o.customer_phone ILIKE %(p)s
                         OR EXISTS (SELECT 1 FROM product p WHERE p.order_number=o.order_number
                                    AND (p.name ILIKE %(p)s OR p.product_number ILIKE %(p)s)))
                    AND (%(st)s='' OR s.name=%(st)s)
                  AND """ + ACC + """ ORDER BY o.received_at DESC LIMIT 200""",
               {"q": q, "p": f"%{q}%", "st": st}), fetch=True)
    sts = db("SELECT name FROM order_status ORDER BY order_status_id", fetch=True)
    return render_template("orders.html", rows=rows, q=q, st=st, statuses=sts)


@app.route("/orders/new", methods=["GET", "POST"])
@login_required
def new_order():
    if request.method == "GET":
        return render_template("new_order.html")
    f = request.form
    num, name = f["number"].strip(), f["name"].strip()
    if not num or not name:
        flash("Номер заказа и ФИО заказчика обязательны", "err")
        return redirect(url_for("new_order"))
    s = [("INSERT INTO customer_order(order_number, order_status_id, customer_name, customer_phone) "
          "VALUES (%s," + ST_ID + ",%s,%s)", (num, "поступил", name, f["phone"].strip() or None))]
    for line in filter(str.strip, f["products"].splitlines()):
        pn, _, pname = line.partition(";")
        s.append(("INSERT INTO product(product_number, order_number, product_status_id, name) "
                  "VALUES (%s,%s," + PST_ID + ",%s)", (pn.strip(), num, "поступил", pname.strip())))
    s.append(("CALL log_operation(%s,%s,%s,%s,%s,%s)",
              (num, session["login"], "Приёмка", None, "поступил", "Регистрация поступления заказа")))
    db(*s)
    flash(f"Заказ {num} зарегистрирован", "ok")
    return redirect(url_for("order", n=num))


def get_order(n):
    r = db(("""SELECT o.*, s.name AS status, l.designation AS cell FROM customer_order o
               JOIN order_status s ON s.order_status_id=o.order_status_id
               LEFT JOIN storage_location l ON l.storage_location_id=o.storage_location_id
               WHERE o.order_number=%s""", (n,)), fetch=True)
    return r[0] if r else None


def history(n=""):
    return db(("""SELECT op.operated_at AS "Дата", t.name AS "Операция", op.order_number AS "Заказ",
                  op.product_number AS "Товар", e.full_name AS "Сотрудник",
                  ps.name AS "Было", ns.name AS "Стало", op.description AS "Описание"
                  FROM operation op JOIN operation_type t ON t.operation_type_id=op.operation_type_id
                  JOIN employee e ON e.employee_id=op.employee_id
                  LEFT JOIN order_status ps ON ps.order_status_id=op.previous_order_status_id
                  LEFT JOIN order_status ns ON ns.order_status_id=op.new_order_status_id
                  WHERE (%s='' OR op.order_number=%s) ORDER BY op.operated_at DESC, op.operation_id DESC
                  LIMIT 200""", (n, n)), fetch=True)


@app.route("/orders/<n>")
@login_required
def order(n):
    o = get_order(n)
    if not o:
        flash("Заказ не найден", "err")
        return redirect(url_for("orders"))
    prods = db(("SELECT p.*, s.name AS status FROM product p JOIN product_status s "
                "ON s.product_status_id=p.product_status_id WHERE p.order_number=%s ORDER BY 1", (n,)), fetch=True)
    free = db("SELECT storage_location_id, designation FROM storage_location WHERE NOT is_occupied ORDER BY 2", fetch=True)
    return render_template("order.html", o=o, products=prods, free=free, ops=history(n))


def step(n, new, op, extra=""):
    cur = get_order(n)["status"]
    return [(f"UPDATE customer_order SET order_status_id={ST_ID}{extra} WHERE order_number=%s", (new, n)),
            (f"UPDATE product SET product_status_id={PST_ID} WHERE order_number=%s", (new, n)),
            ("CALL log_operation(%s,%s,%s,%s,%s,%s)",
             (n, session["login"], op, cur, new, f"{cur} → {new}"))]


@app.post("/orders/<n>/place")
@login_required
def place(n):
    cur = get_order(n)["status"]
    loc = request.form["loc"]
    cell = db(("SELECT designation FROM storage_location WHERE storage_location_id=%s", (loc,)),
              fetch=True)[0]["designation"]
    db((f"UPDATE customer_order SET storage_location_id=%s, order_status_id={ST_ID} WHERE order_number=%s",
        (loc, "принят на хранение", n)),
       (f"UPDATE product SET product_status_id={PST_ID}, placed_at=now() WHERE order_number=%s",
        ("принят на хранение", n)),
       ("CALL log_operation(%s,%s,%s,%s,%s,%s)",
        (n, session["login"], "Размещение", cur, "принят на хранение", f"Размещение заказа в ячейке {cell}")))
    flash(f"Заказ размещён в ячейке {cell}", "ok")
    return redirect(url_for("order", n=n))


@app.post("/orders/<n>/status")
@login_required
def status(n):
    new = request.form["status"]
    op = {"принят на хранение": "Размещение", "готов к выдаче": "Подготовка к выдаче"}[new]
    db(*step(n, new, op))
    flash(f"Статус изменён на «{new}»", "ok")
    return redirect(url_for("order", n=n))


@app.post("/orders/<n>/issue")
@login_required
def issue(n):
    db(("CALL issue_pvz_order(%s,%s)", (n, session["login"])))
    flash("Заказ выдан, ячейка освобождена", "ok")
    return redirect(url_for("order", n=n))


@app.post("/orders/<n>/return")
@login_required
def do_return(n):
    db(*step(n, "возвращен", "Возврат", ", returned_at=now(), storage_location_id=NULL"))
    flash("Возврат оформлен, ячейка освобождена", "ok")
    return redirect(url_for("order", n=n))


@app.post("/orders/<n>/edit")
@login_required
def edit(n):
    name = request.form["name"].strip()
    if not name:
        flash("ФИО заказчика не может быть пустым", "err")
        return redirect(url_for("order", n=n))
    db(("UPDATE customer_order SET customer_name=%s, customer_phone=%s WHERE order_number=%s",
        (name, request.form["phone"].strip() or None, n)))
    flash("Данные заказчика обновлены", "ok")
    return redirect(url_for("order", n=n))


@app.post("/orders/<n>/delete")
@login_required
def delete_order(n):
    db(("DELETE FROM customer_order WHERE order_number=%s", (n,)))
    flash("Заказ удалён", "ok")
    return redirect(url_for("orders"))


@app.post("/products/<pn>/delete")
@login_required
def delete_product(pn):
    db(("DELETE FROM product WHERE product_number=%s", (pn,)))
    flash("Товар удалён", "ok")
    return redirect(request.referrer or url_for("orders"))


# ---------- приёмка заказов и товаров, уже загруженных из внешних систем ----------
PROD_ACC = ("(" + ACC + " OR EXISTS (SELECT 1 FROM operation y JOIN operation_type yt ON "
            "yt.operation_type_id=y.operation_type_id WHERE y.product_number=p.product_number AND yt.name='Приёмка'))")


def accept_order(n):
    if get_order(n)["status"] != "поступил":
        flash("Заказ уже в обработке, приёмка невозможна", "err")
        return False
    db(("UPDATE customer_order SET received_at=now() WHERE order_number=%s", (n,)),
       ("CALL log_operation(%s,%s,%s,%s,%s,%s)", (n, session["login"], "Приёмка", None, "поступил", "Приёмка заказа")))
    return True


@app.route("/receive")
@login_required
def receive():
    n = request.args.get("n", "").strip()
    found = None
    if n:
        r = db(("SELECT order_number FROM customer_order WHERE order_number=%s UNION "
                "SELECT order_number FROM product WHERE product_number=%s", (n, n)), fetch=True)
        if not r:
            flash(f"«{n}» не найден ни среди заказов, ни среди товаров", "err")
        else:
            on = r[0]["order_number"]
            prods = db((f"""SELECT p.product_number, p.name, {PROD_ACC} AS accepted FROM product p
                            JOIN customer_order o ON o.order_number=p.order_number
                            WHERE p.order_number=%s ORDER BY 1""", (on,)), fetch=True)
            acc = db((f"SELECT {ACC} AS a FROM customer_order o WHERE o.order_number=%s", (on,)), fetch=True)[0]["a"]
            found = {"o": get_order(on), "prods": prods, "accepted": acc, "hi": n}
    pending = db(("""SELECT o.order_number, o.customer_name, o.customer_phone, COUNT(p.product_number) AS cnt
                     FROM customer_order o LEFT JOIN product p ON p.order_number=o.order_number
                     WHERE NOT """ + ACC + """ GROUP BY 1,2,3 ORDER BY 1""",), fetch=True)
    return render_template("receive.html", found=found, pending=pending, n=n)


@app.post("/receive/order/<n>")
@login_required
def receive_order(n):
    if accept_order(n):
        flash(f"Заказ {n} принят: все товары поступили", "ok")
        if maybe_ready(n):
            flash("Все товары размещены: заказ готов к выдаче", "ok")
    return redirect(url_for("receive", n=n))


@app.post("/receive/order/<n>/auto")
@login_required
def receive_auto(n):
    o = get_order(n)
    if o["status"] != "поступил":
        flash("Заказ уже в обработке, приёмка невозможна", "err")
        return redirect(url_for("receive", n=n))
    free = db("SELECT storage_location_id, designation FROM storage_location "
              "WHERE NOT is_occupied ORDER BY designation LIMIT 1", fetch=True)
    if not free:
        flash("Свободных ячеек нет: заказ не принят. Освободите место или примите заказ без размещения", "err")
        return redirect(url_for("receive", n=n))
    loc = free[0]
    # приёмка и размещение выполняются одной транзакцией: при ошибке откатывается всё
    db(("UPDATE customer_order SET received_at=now() WHERE order_number=%s", (n,)),
       ("CALL log_operation(%s,%s,%s,%s,%s,%s)",
        (n, session["login"], "Приёмка", None, "поступил", "Приёмка заказа")),
       (f"UPDATE customer_order SET storage_location_id=%s, order_status_id={ST_ID} WHERE order_number=%s",
        (loc["storage_location_id"], "принят на хранение", n)),
       (f"UPDATE product SET product_status_id={PST_ID}, placed_at=now() WHERE order_number=%s",
        ("принят на хранение", n)),
       ("CALL log_operation(%s,%s,%s,%s,%s,%s)",
        (n, session["login"], "Размещение", "поступил", "принят на хранение",
         f"Автоматическое размещение в ячейке {loc['designation']}")))
    flash(f"Заказ {n} принят и размещён в ячейке {loc['designation']}", "ok")
    if maybe_ready(n):
        flash("Все товары размещены: заказ готов к выдаче", "ok")    
    return redirect(url_for("receive", n=n))


def maybe_ready(n):
    """Если включена галочка и заказ размещён целиком, переводит его в «готов к выдаче»."""
    if not session.get("auto_ready"):
        return False
    o = get_order(n)
    if o["status"] != "принят на хранение" or o["storage_location_id"] is None:
        return False
    not_placed = db(("SELECT COUNT(*) AS c FROM product p JOIN product_status s "
                     "ON s.product_status_id=p.product_status_id "
                     "WHERE p.order_number=%s AND s.name<>'принят на хранение'", (n,)), fetch=True)[0]["c"]
    if not_placed:
        return False
    db(*step(n, "готов к выдаче", "Подготовка к выдаче"))
    return True


@app.post("/receive/auto-ready")
@login_required
def auto_ready_toggle():
    session["auto_ready"] = "on" in request.form
    return redirect(request.referrer or url_for("receive"))


@app.post("/receive/product/<pn>")
@login_required
def receive_product(pn):
    on = db(("SELECT order_number FROM product WHERE product_number=%s", (pn,)), fetch=True)[0]["order_number"]
    db(("CALL log_operation(%s,%s,%s,%s,%s,%s,%s)",
        (on, session["login"], "Приёмка", None, None, "Приёмка товара", pn)))
    left = db((f"SELECT COUNT(*) AS c FROM product p JOIN customer_order o ON o.order_number=p.order_number "
               f"WHERE p.order_number=%s AND NOT {PROD_ACC}", (on,)), fetch=True)[0]["c"]
    flash(f"Товар {pn} принят", "ok")
    if left == 0 and accept_order(on):
        flash(f"Все товары приняты, заказ {on} принят полностью", "ok")
        if maybe_ready(on):
            flash("Все товары размещены: заказ готов к выдаче", "ok")
    return redirect(url_for("receive", n=pn))


# ---------- главная и товары ----------
@app.route("/")
@login_required
def home():
    o = db(("""SELECT s.name, COUNT(o.order_number) AS cnt FROM order_status s
               LEFT JOIN customer_order o ON o.order_status_id=s.order_status_id AND """ + ACC + """
               GROUP BY s.order_status_id, s.name ORDER BY s.order_status_id""",), fetch=True)
    p = db(("""SELECT s.name, COUNT(p.product_number) AS cnt FROM product_status s
               LEFT JOIN (product p JOIN customer_order o ON o.order_number=p.order_number AND """ + ACC + """)
                 ON p.product_status_id=s.product_status_id
               GROUP BY s.product_status_id, s.name ORDER BY s.product_status_id""",), fetch=True)
    prod = {r["name"]: r["cnt"] for r in p}
    stats = [{"name": r["name"], "orders": r["cnt"], "products": prod.get(r["name"], 0)} for r in o]
    return render_template("home.html", stats=stats, last=history()[:10])


@app.route("/products")
@login_required
def products():
    q, st = request.args.get("q", "").strip(), request.args.get("status", "")
    rows = db(("""SELECT p.product_number, p.name, s.name AS status, p.order_number, l.designation AS cell
                  FROM product p JOIN product_status s ON s.product_status_id=p.product_status_id
                  JOIN customer_order o ON o.order_number=p.order_number
                  LEFT JOIN storage_location l ON l.storage_location_id=o.storage_location_id
                  WHERE (%(q)s='' OR p.product_number ILIKE %(p)s OR p.name ILIKE %(p)s)
                  AND (%(st)s='' OR s.name=%(st)s) AND """+ACC+""" ORDER BY 1 LIMIT 200""", {"q": q, "p": f"%{q}%", "st": st}), fetch=True)
    return render_template("products.html", rows=rows, q=q, st=st,
                           statuses=db("SELECT name FROM product_status ORDER BY product_status_id", fetch=True), order=request.args.get("order", ""))


@app.post("/products/add")
@login_required
def add_product():
    f = request.form
    n, pn, name = f["order"].strip(), f["number"].strip(), f["name"].strip()
    if not (n and pn and name):
        flash("Укажите заказ, номер и наименование товара", "err")
        return redirect(request.referrer or url_for("products"))
    o = get_order(n)
    if not o:
        flash(f"Заказ {n} не найден", "err")
        return redirect(request.referrer or url_for("products"))
    if o["status"] in ("выдан", "возвращен"):
        flash("Нельзя добавить товар в выданный или возвращённый заказ", "err")
        return redirect(request.referrer or url_for("products"))
    db(("INSERT INTO product(product_number, order_number, product_status_id, name, description, placed_at) "
        "VALUES (%s,%s," + PST_ID + ",%s,%s, CASE WHEN %s THEN now() END)",
        (pn, n, o["status"], name, f["description"].strip() or None, o["cell"] is not None)))
    flash(f"Товар {pn} добавлен в заказ {n}", "ok")
    return redirect(url_for("order", n=n))


# ---------- ячейки, история ----------
@app.route("/locations", methods=["GET", "POST"])
@login_required
def locations():
    if request.method == "POST":
        db(("INSERT INTO storage_location(designation, location) VALUES (%s,%s)",
            (request.form["designation"].strip(), request.form["location"].strip())))
        flash("Ячейка добавлена", "ok")
        return redirect(url_for("locations"))
    rows = db("""SELECT l.designation AS "Ячейка", l.location AS "Расположение",
                 CASE WHEN l.is_occupied THEN 'занята' ELSE 'свободна' END AS "Состояние",
                 o.order_number AS "Заказ" FROM storage_location l
                 LEFT JOIN customer_order o ON o.storage_location_id=l.storage_location_id ORDER BY 1""", fetch=True)
    return render_template("table.html", title="Места хранения", rows=rows, form="loc")


@app.route("/history")
@login_required
def hist():
    return render_template("table.html", title="История операций", rows=history(request.args.get("n", "").strip()))


# ---------- сотрудники ----------
@app.route("/employees", methods=["GET", "POST"])
@login_required
def employees():
    if request.method == "POST":
        f = request.form
        db(("INSERT INTO employee(role_id, full_name, login, password_hash) "
            "VALUES (%s,%s,%s,crypt(%s, gen_salt('bf')))",
            (f["role_id"], f["full_name"].strip(), f["login"].strip(), f["password"])))
        flash("Сотрудник добавлен", "ok")
        return redirect(url_for("employees"))
    rows = db("""SELECT e.employee_id, e.full_name, e.login, e.role_id, r.name AS role, e.is_active
                 FROM employee e JOIN role r ON r.role_id=e.role_id ORDER BY 1""", fetch=True)
    return render_template("employees.html", rows=rows, roles=db("SELECT * FROM role ORDER BY 1", fetch=True))


@app.post("/employees/<int:i>/update")
@login_required
def emp_update(i):
    f = request.form
    name, lg = f["full_name"].strip(), f["login"].strip()
    if not name or not lg:
        flash("ФИО и логин не могут быть пустыми", "err")
        return redirect(url_for("employees"))
    old = db(("SELECT login FROM employee WHERE employee_id=%s", (i,)), fetch=True)[0]["login"]
    db(("UPDATE employee SET full_name=%s, login=%s, role_id=%s, is_active=%s, "
        "password_hash = CASE WHEN %s <> '' THEN crypt(%s, gen_salt('bf')) ELSE password_hash END "
        "WHERE employee_id=%s",
        (name, lg, f["role_id"], "active" in f, f["password"], f["password"], i)))
    if old == session["login"]:  # админ поменял собственные данные
        session["login"], session["name"] = lg, name
    flash("Данные сотрудника обновлены", "ok")
    return redirect(url_for("employees"))


@app.post("/employees/<int:i>/delete")
@login_required
def emp_delete(i):
    db(("DELETE FROM employee WHERE employee_id=%s", (i,)))
    flash("Сотрудник удалён", "ok")
    return redirect(url_for("employees"))


# ---------- отчёт ----------
@app.route("/report")
@login_required
def report():
    d2 = request.args.get("to") or date.today().isoformat()
    d1 = request.args.get("from") or (date.today() - timedelta(days=30)).isoformat()
    r = db(("SELECT * FROM get_pvz_report(%s::date, %s::date + 1)", (d1, d2)), fetch=True)[0]
    return render_template("report.html", r=r, d1=d1, d2=d2)


if __name__ == "__main__":
    app.run(debug=True)
