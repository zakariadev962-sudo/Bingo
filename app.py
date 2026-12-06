import os, sqlite3, secrets
from pathlib import Path
from functools import wraps
from flask import Flask, render_template, request, redirect, url_for, session, flash, abort
from werkzeug.security import generate_password_hash, check_password_hash
from werkzeug.utils import secure_filename

BASE = Path(__file__).resolve().parent
DATA = Path(os.getenv("DATA_DIR", BASE / "data"))
UPLOADS = DATA / "uploads"
DATA.mkdir(exist_ok=True)
UPLOADS.mkdir(exist_ok=True)

app = Flask(__name__)
app.secret_key = os.getenv("SECRET_KEY", secrets.token_hex(32))
app.config["MAX_CONTENT_LENGTH"] = 2 * 1024 * 1024
DB = DATA / "hosting.db"

def db():
    con = sqlite3.connect(DB)
    con.row_factory = sqlite3.Row
    return con

def init_db():
    with db() as con:
        con.execute("""CREATE TABLE IF NOT EXISTS users(
            id INTEGER PRIMARY KEY AUTOINCREMENT, username TEXT UNIQUE NOT NULL,
            password TEXT NOT NULL, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)""")
        con.execute("""CREATE TABLE IF NOT EXISTS projects(
            id INTEGER PRIMARY KEY AUTOINCREMENT, user_id INTEGER NOT NULL,
            name TEXT NOT NULL, filename TEXT NOT NULL, status TEXT DEFAULT 'Waiting for runner',
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            FOREIGN KEY(user_id) REFERENCES users(id))""")

init_db()

def login_required(fn):
    @wraps(fn)
    def wrapper(*args, **kwargs):
        if "uid" not in session:
            return redirect(url_for("login"))
        return fn(*args, **kwargs)
    return wrapper

@app.route("/")
def home():
    if "uid" in session:
        return redirect(url_for("dashboard"))
    return redirect(url_for("login"))

@app.route("/register", methods=["GET", "POST"])
def register():
    if request.method == "POST":
        username = request.form.get("username", "").strip()
        password = request.form.get("password", "")
        if len(username) < 3 or len(password) < 8:
            flash("اسم المستخدم 3 أحرف على الأقل وكلمة المرور 8 أحرف على الأقل.")
            return render_template("auth.html", mode="register")
        try:
            with db() as con:
                con.execute("INSERT INTO users(username,password) VALUES(?,?)",
                            (username, generate_password_hash(password)))
            flash("تم إنشاء الحساب. سجّل الدخول الآن.")
            return redirect(url_for("login"))
        except sqlite3.IntegrityError:
            flash("اسم المستخدم مستخدم بالفعل.")
    return render_template("auth.html", mode="register")

@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        username = request.form.get("username", "").strip()
        password = request.form.get("password", "")
        with db() as con:
            user = con.execute("SELECT * FROM users WHERE username=?", (username,)).fetchone()
        if user and check_password_hash(user["password"], password):
            session.clear()
            session["uid"] = user["id"]
            session["username"] = user["username"]
            return redirect(url_for("dashboard"))
        flash("بيانات الدخول غير صحيحة.")
    return render_template("auth.html", mode="login")

@app.route("/logout")
def logout():
    session.clear()
    return redirect(url_for("login"))

@app.route("/dashboard")
@login_required
def dashboard():
    with db() as con:
        projects = con.execute("SELECT * FROM projects WHERE user_id=? ORDER BY id DESC",
                               (session["uid"],)).fetchall()
    return render_template("dashboard.html", projects=projects)

@app.route("/upload", methods=["POST"])
@login_required
def upload():
    f = request.files.get("script")
    name = request.form.get("name", "").strip()[:50]
    if not f or not f.filename:
        flash("اختر ملف Python أولاً.")
        return redirect(url_for("dashboard"))
    safe = secure_filename(f.filename)
    if not safe.lower().endswith(".py"):
        flash("يسمح بملفات .py فقط.")
        return redirect(url_for("dashboard"))
    if not name:
        name = safe[:-3]
    # Store under a generated opaque name; never trust the uploaded filename as a path.
    stored = f"{session['uid']}_{secrets.token_hex(12)}.py"
    user_dir = UPLOADS / str(session["uid"])
    user_dir.mkdir(exist_ok=True)
    f.save(user_dir / stored)
    with db() as con:
        con.execute("INSERT INTO projects(user_id,name,filename,status) VALUES(?,?,?,?)",
                    (session["uid"], name, stored, "بانتظار إعداد مشغّل آمن"))
    flash("تم حفظ الملف. التشغيل غير مفعّل في هذه النسخة حتى إعداد عامل تشغيل معزول.")
    return redirect(url_for("dashboard"))

@app.route("/project/<int:pid>/delete", methods=["POST"])
@login_required
def delete_project(pid):
    with db() as con:
        p = con.execute("SELECT * FROM projects WHERE id=? AND user_id=?",
                        (pid, session["uid"])).fetchone()
        if not p:
            abort(404)
        path = UPLOADS / str(session["uid"]) / p["filename"]
        path.unlink(missing_ok=True)
        con.execute("DELETE FROM projects WHERE id=? AND user_id=?", (pid, session["uid"]))
    flash("تم حذف المشروع.")
    return redirect(url_for("dashboard"))

@app.errorhandler(413)
def too_large(_):
    flash("حجم الملف يتجاوز الحد المسموح (2MB).")
    return redirect(url_for("dashboard"))

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "5000")), debug=False)
