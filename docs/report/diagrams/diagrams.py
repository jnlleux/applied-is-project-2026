"""Report diagrams (SVG -> PNG) in the AutoRent showroom palette."""
import sys
from pathlib import Path
from playwright.sync_api import sync_playwright

OUT = Path(sys.argv[1]); OUT.mkdir(parents=True, exist_ok=True)
G, D, M, L, B, P, E = "#348b76", "#203b3a", "#607872", "#dcece3", "#bdcdc4", "#f4f4ee", "#a83922"
F = 'font-family="DejaVu Sans, Arial, sans-serif"'


def svg(w, h, body):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">'
            f'<defs><marker id="a" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="8" markerHeight="8" orient="auto">'
            f'<path d="M0,0 L10,5 L0,10 z" fill="{D}"/></marker></defs><rect width="{w}" height="{h}" fill="white"/>{body}</svg>')


def text(x, y, s, size=15, weight="normal", color=D, anchor="start", italic=False):
    st = ' font-style="italic"' if italic else ""
    return f'<text x="{x}" y="{y}" font-size="{size}" font-weight="{weight}" fill="{color}" text-anchor="{anchor}"{st} {F}>{s}</text>'


def line(x1, y1, x2, y2, dash=False, arrow=False, color=D, width=1.6):
    d = ' stroke-dasharray="7 5"' if dash else ""
    a = ' marker-end="url(#a)"' if arrow else ""
    return f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{color}" stroke-width="{width}"{d}{a}/>'


# ------------------------------------------------------------------ ER diagram
def entity(x, y, w, name, title, fields):
    h = 44 + 26 * len(fields) + 10
    s = f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="10" fill="white" stroke="{D}" stroke-width="1.6"/>'
    s += f'<path d="M{x},{y+10} a10,10 0 0 1 10,-10 h{w-20} a10,10 0 0 1 10,10 v34 h-{w} z" fill="{G}"/>'
    s += text(x + 12, y + 20, name, 16, "bold", "white") + text(x + w - 10, y + 20, title, 12, color="#e4ece4", anchor="end")
    s += text(x + 12, y + 37, "", 1)
    for i, (key, fname, ftype) in enumerate(fields):
        yy = y + 66 + 26 * i
        if key:
            colr = G if key.startswith("PK") else ("#438cda" if key.startswith("FK") else M)
            s += f'<rect x="{x+8}" y="{yy-15}" width="38" height="20" rx="4" fill="{L}"/>' + text(x + 27, yy, key, 11, "bold", colr, "middle")
        s += text(x + 54, yy, fname, 14, "bold" if key.startswith("PK") else "normal")
        s += text(x + w - 10, yy, ftype, 12, color=M, anchor="end")
    return s, h


def crow(x, y, direction, many=True, optional=True):
    """Crow's-foot end at (x, y); direction +1 = line comes from left, -1 = from right, 'down'/'up'."""
    s = ""
    if direction in (1, -1):
        d = direction
        if many:
            s += line(x, y, x - 14 * d, y - 9, width=1.6) + line(x, y, x - 14 * d, y + 9, width=1.6) + line(x, y, x - 14 * d, y, width=1.6)
        else:
            s += line(x - 8 * d, y - 9, x - 8 * d, y + 9)
        if optional:
            s += f'<circle cx="{x-22*d}" cy="{y}" r="5" fill="white" stroke="{D}" stroke-width="1.6"/>'
        else:
            s += line(x - 20 * d, y - 9, x - 20 * d, y + 9)
    return s


def rel(pts, label=None, lpos=None, dash=False, many_optional=True):
    """Polyline from the 'one' end (two bars) to the 'many' end (crow's foot + circle)."""
    import math
    s = "".join(line(*pts[k], *pts[k + 1], dash=dash) for k in range(len(pts) - 1))
    (sx, sy), (rx, ry) = pts[0], pts[1]
    d = math.hypot(rx - sx, ry - sy); ux, uy = (rx - sx) / d, (ry - sy) / d; nx, ny = -uy, ux
    for off in (8, 14):
        cx, cy = sx + ux * off, sy + uy * off
        s += line(cx - nx * 9, cy - ny * 9, cx + nx * 9, cy + ny * 9)
    (qx, qy), (px, py) = pts[-2], pts[-1]
    d = math.hypot(px - qx, py - qy); ux, uy = (px - qx) / d, (py - qy) / d; nx, ny = -uy, ux
    bx, by = px - ux * 14, py - uy * 14
    s += line(px, py, bx + nx * 9, by + ny * 9) + line(px, py, bx - nx * 9, by - ny * 9) + line(px, py, bx, by)
    if many_optional:
        s += f'<circle cx="{px - ux * 22}" cy="{py - uy * 22}" r="5" fill="white" stroke="{D}" stroke-width="1.6"/>'
    if label:
        s += text(*lpos, label, 13, color=M)
    return s


def er():
    W, H = 1600, 1150
    body = text(30, 44, "AutoRent деректер қорының ER-моделі (логикалық деңгей)", 24, "bold")
    body += text(30, 72, "SQLite · SQLModel · 8 кесте + users.json · сыртқы кілттер PRAGMA foreign_keys=ON арқылы тексеріледі", 14, color=M)
    parts = []
    cat, hc = entity(40, 120, 330, "category", "Санат / тариф",
                     [("PK", "id", "INTEGER"), ("UQ", "name", "VARCHAR"), ("CK", "daily_rate", "INTEGER > 0")])
    car, hcar = entity(40, 400, 330, "car", "Көлік",
                       [("PK", "id", "INTEGER"), ("", "brand", "VARCHAR"), ("", "model", "VARCHAR"),
                        ("UQ", "plate", "VARCHAR"), ("FK", "category_id", "→ category.id")])
    mnt, hm = entity(40, 760, 330, "maintenance", "Техникалық қызмет",
                     [("PK", "id", "INTEGER"), ("FK", "car_id", "→ car.id"), ("", "start_date", "DATE"),
                      ("CK", "end_date", "DATE > start_date"), ("", "reason", "VARCHAR"), ("CK", "cost", "INTEGER ≥ 0")])
    rent, hr = entity(560, 200, 400, "rental", "Бронь (жалға алу)",
                      [("PK", "id", "INTEGER"), ("FK", "car_id", "→ car.id"), ("FK", "client_id", "→ client.id"),
                       ("", "start_date", "DATE"), ("CK", "end_date", "DATE > start_date"), ("CK", "daily_rate", "INTEGER > 0"),
                       ("UQ", "qr_token", "VARCHAR, кездейсоқ"), ("", "picked_up_at", "DATETIME, NULL"),
                       ("", "returned_at", "DATETIME, NULL"), ("", "extras_daily", "INTEGER ≥ 0"), ("", "late_fee", "INTEGER ≥ 0")])
    rx, hrx = entity(560, 800, 330, "rentalextra", "Броньдағы қызмет",
                     [("PK", "rental_id", "→ rental.id"), ("PK", "extra_id", "→ extra.id"), ("", "daily_price", "INTEGER")])
    ext, he = entity(940, 800, 280, "extra", "Қосымша қызмет",
                     [("PK", "id", "INTEGER"), ("UQ", "name", "VARCHAR"), ("CK", "daily_price", "INTEGER > 0"), ("", "description", "VARCHAR")])
    cli, hcl = entity(1220, 120, 340, "client", "Клиент",
                      [("PK", "id", "INTEGER"), ("", "full_name", "VARCHAR"), ("UQ", "license_number", "VARCHAR")])
    acc, ha = entity(1220, 330, 340, "users.json", "Есептік жазба",
                     [("PK", "username", "string"), ("", "role", "admin|viewer|client"),
                      ("", "password_hash", "PBKDF2-SHA256"), ("FK", "client_id", "→ client.id, тек client")])
    rev, hv = entity(1220, 560, 340, "review", "Пікір",
                     [("PK", "id", "INTEGER"), ("FK", "rental_id", "→ rental.id, UQ"), ("FK", "car_id", "→ car.id"),
                      ("FK", "client_id", "→ client.id"), ("CK", "rating", "1…5"), ("", "comment", "VARCHAR"),
                      ("", "created_at", "DATETIME")])
    body += cat + car + mnt + rent + rx + ext + cli + acc + rev
    body += rel([(205, 120 + hc), (205, 400)], "1 санатта 0..* көлік", (215, 352))
    body += rel([(205, 400 + hcar), (205, 760)], "1 көлікте 0..* жөндеу", (215, 700))
    body += rel([(370, 470), (465, 470), (465, 266), (560, 266)]) + text(380, 496, "1 көлікке", 13, color=M) + text(380, 514, "0..* бронь", 13, color=M)
    body += rel([(1220, 186), (1090, 186), (1090, 266), (960, 266)]) + text(985, 300, "1 клиентке 0..* бронь", 13, color=M)
    body += rel([(725, 200 + hr), (725, 800)], "1 броньда 0..* қызмет", (735, 760))
    body += rel([(940, 880), (890, 880)])
    body += text(895, 865, "1 : 0..*", 13, color=M)
    body += rel([(960, 470), (1140, 470), (1140, 650), (1220, 650)], "1 броньға 0..1 пікір", (970, 458))
    body += line(1390, 330, 1390, 120 + hcl, dash=True) + text(1400, 318, "0..1 аккаунт", 13, color=M)
    ly = 1080
    body += f'<rect x="30" y="{ly-34}" width="1540" height="84" rx="10" fill="{P}"/>'
    for i, (k, t) in enumerate([("PK", "бастапқы кілт"), ("FK", "сыртқы кілт"), ("UQ", "бірегей"), ("CK", "CHECK шектеуі")]):
        x = 50 + i * 220
        body += f'<rect x="{x}" y="{ly-15}" width="38" height="20" rx="4" fill="{L}"/>' + text(x + 19, ly, k, 11, "bold", G if k == "PK" else ("#438cda" if k == "FK" else M), "middle") + text(x + 46, ly, t, 13)
    body += text(950, ly - 6, "—|| ... ○<  бір — нөл немесе көп", 13) + text(950, ly + 18, "- - -  қосымша деңгейіндегі байланыс (users.json)", 13, color=M)
    body += text(950, ly + 40, "review.car_id / client_id сызықтары жеңілдету үшін көрсетілмеген", 12, color=M)
    return svg(W, H, body)


# ------------------------------------------------------------------ roles diagram
def roles():
    W, H = 1300, 1000
    body = text(30, 46, "Броньға қатысатын рөлдер", 28, "bold") + text(30, 76, "AutoRent / Клиент, әкімші, қараушы және сервер", 16, color=M)
    body += line(30, 96, 1270, 96, color=B)
    cols = [("Клиент", 690), ("Әкімші", 850), ("Қараушы", 1010), ("Сервер", 1170)]
    for name, x in cols:
        body += f'<rect x="{x-70}" y="120" width="140" height="44" rx="10" fill="{L}" stroke="{B}"/>' + text(x, 148, name, 17, "bold", anchor="middle")
    body += text(40, 150, "Броньдағы әрекет", 18, "bold")
    groups = [("Тіркелу және брондау", [
        ("Тіркеліп, каталогтан көлік таңдайды.", "", ("Клиент", "Сервер")),
        ("Бос емес күндерді алады.", "Клиенттердің аты көрсетілмейді.", ("Сервер", "Клиент")),
        ("Өзіне бронь жасайды.", "Тарифті сервер санаттан алады.", ("Клиент", "Сервер")),
        ("Бронь мен бірегей QR береді.", "AR1:&lt;кездейсоқ токен&gt;", ("Сервер", "Клиент")),
    ]), ("Көлікті беру және қайтару", [
        ("QR-талонды көрсетеді.", "Мобильді қосымшадағы «Брондарым».", ("Клиент", "Әкімші")),
        ("QR арқылы броньды табады.", "Қараушы да тексере алады.", ("Әкімші", "Сервер")),
        ("Көлікті береді, уақыт жазылады.", "picked_up_at", ("Әкімші", "Сервер")),
        ("Қайтаруды қабылдайды.", "returned_at", ("Әкімші", "Сервер")),
    ]), ("Бақылау және есептер", [
        ("Көрсеткіштер мен есептерді қарайды.", "GET /stats, 12 есеп", ("Қараушы", "Сервер")),
        ("Басталмаған броньнан бас тартады.", "Басталғанын тек әкімші өзгертеді.", ("Клиент", "Сервер")),
        ("Қайтару мерзімін ұзартады.", "Келесі бронь не жөндеу болса — 409.", ("Клиент", "Сервер")),
        ("Қайтарылған броньға пікір қалдырады.", "Бір броньға бір пікір, 1–5 жұлдыз.", ("Клиент", "Сервер")),
        ("Көлікті жөндеуге жібереді.", "Сол күндері брондау жабылады.", ("Әкімші", "Сервер")),
        ("Кешіккен қайтаруға айыппұл есептейді.", "late_fee = күн × баға × 1,5", ("Сервер", "Әкімші")),
    ])]
    y = 200
    xs = dict(cols)
    for title, rows in groups:
        body += f'<rect x="30" y="{y}" width="1240" height="40" fill="#e4ece4"/>' + text(44, y + 27, title, 17, "bold")
        y += 40
        for main, sub, (a, b) in rows:
            body += text(44, y + 30, main, 16, "bold")
            if sub:
                body += text(44, y + 52, sub, 13, color=M)
            x1, x2 = xs[a], xs[b]
            body += f'<circle cx="{x1}" cy="{y+34}" r="6" fill="white" stroke="{G}" stroke-width="2.5"/>'
            body += line(x1 + (7 if x2 > x1 else -7), y + 34, x2 - (4 if x2 > x1 else -4), y + 34, arrow=True, color=G, width=2.5)
            body += line(30, y + 66, 1270, y + 66, color="#e4ece4")
            y += 66
        y += 14
    for _, x in cols:
        body += f'<line x1="{x}" y1="180" x2="{x}" y2="{y-10}" stroke="{B}" stroke-dasharray="4 5"/>'
    body = body.replace('<rect x="30"', '<rect x="30"')  # keep order
    body += line(30, y + 6, 1270, y + 6, color=B) + text(30, y + 38, "Көлікті беру мен қайтаруды тек әкімші растайды; сервер әр сұраныста рөлді қайта тексереді.", 15, color=M)
    return svg(W, y + 60, body)


# ------------------------------------------------------------------ architecture
def arch():
    W, H = 1400, 650
    body = text(30, 44, "AutoRent жүйесінің архитектурасы", 24, "bold") + text(30, 72, "Үш клиент бір REST API-ге және бір деректер қорына қосылады", 14, color=M)

    def box(x, y, w, h, title, sub, fill="white", stroke=B, tcol=D):
        s = f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="14" fill="{fill}" stroke="{stroke}" stroke-width="1.6"/>'
        s += text(x + w / 2, y + 34, title, 18, "bold", tcol, "middle")
        for i, part in enumerate(sub):
            s += text(x + w / 2, y + 60 + 22 * i, part, 13, color=M if tcol == D else "#e4ece4", anchor="middle")
        return s
    body += box(40, 110, 380, 150, "Мобильді қосымша (Flutter)", ["Клиент: каталог, шебер, QR, пікір", "Персонал: QR-сканер, CRUD, техқызмет, CSV", "http · shared_preferences · офлайн кэш"])
    body += box(510, 110, 380, 150, "Веб-әкімші панелі (Streamlit)", ["Басты бет, QR-қабылдау, брондар", "Техқызмет, пікірлер, 12 есеп", "requests · altair · qrcode · OpenCV"])
    body += box(980, 110, 380, 150, "3D-шоурум (Three.js)", ["Жария каталог және баға есебі", "Сол API-дің GET /cars, /categories", "app/static/showroom"])
    body += box(300, 330, 800, 130, "FastAPI сервері", ["items · customer · qr · rules модульдері · HTTP Basic · рөлдер admin / viewer / client",
                                                       "Pydantic тексеруі (422) · қақтығыс (409) · BEGIN IMMEDIATE транзакциясы"], fill=G, stroke=G, tcol="white")
    body += box(300, 520, 380, 110, "SQLite (database.db)", ["category · car · client · rental", "extra · rentalextra · review · maintenance"])
    body += box(720, 520, 380, 100, "users.json", ["логин, рөл, PBKDF2 хеш"])
    for x in (230, 700, 1170):
        body += line(x, 260, 700 if x == 700 else (500 if x == 230 else 900), 330, arrow=True)
    body += text(130, 305, "HTTP JSON", 13, color=M) + text(940, 300, "GET (жария)", 13, color=M)
    body += line(490, 460, 490, 520, arrow=True) + line(910, 460, 910, 520, arrow=True)
    body += text(500, 500, "SQLModel", 13, color=M) + text(920, 500, "оқу / атомарлы жазу", 13, color=M)
    return svg(W, H, body)


# ------------------------------------------------------------------ QR path
def qrpath():
    W, H = 1500, 380
    body = text(30, 44, "QR-талоннан көлікті беруге дейінгі дерек жолы", 24, "bold")
    steps = [("1. Бронь жасалды", ["rental жазбасы", "qr_token = кездейсоқ"]), ("2. QR-талон", ["Клиент қосымшасында", "мәтін: AR1:&lt;token&gt;"]),
             ("3. Сканерлеу", ["камера / сурет / қолмен", "OpenCV, mobile_scanner"]), ("4. Іздеу", ["GET /rentals/qr/{code}", "персонал рөлі"]),
             ("5. Тексеру", ["көлік, клиент, куәлік", "кезең, сома, күйі"]), ("6. Беру / қайтару", ["POST /pickup, /return", "уақыт сақталады"])]
    w, gap, y = 220, 22, 90
    for i, (t, sub) in enumerate(steps):
        x = 30 + i * (w + gap)
        fill, tc = (G, "white") if i in (1, 5) else ("white", D)
        body += f'<rect x="{x}" y="{y}" width="{w}" height="120" rx="14" fill="{fill}" stroke="{G if fill == G else B}" stroke-width="1.6"/>'
        body += text(x + w / 2, y + 36, t, 17, "bold", tc, "middle")
        for k, s in enumerate(sub):
            body += text(x + w / 2, y + 66 + 24 * k, s, 13, color="#e4ece4" if fill == G else M, anchor="middle")
        if i < len(steps) - 1:
            body += line(x + w + 2, y + 60, x + w + gap - 2, y + 60, arrow=True)
    body += f'<rect x="30" y="250" width="1440" height="96" rx="12" fill="{P}"/>'
    body += text(50, 284, "QR-кодта аты-жөні, телефон немесе куәлік нөмірі жоқ: тек AR1 префиксі мен 16 таңбалы кездейсоқ мән.", 15)
    body += text(50, 312, "Талонды қайта сканерлеу уақытты өзгертпейді: екінші рет беру 409 қайтарады. Қайтару тек берілгеннен кейін мүмкін.", 15, color=M)
    body += text(50, 336, "Көлік алдыңғы клиенттен қайтарылмаса, келесі броньға беру де 409 қайтарады.", 15, color=M)
    return svg(W, H, body)


# ------------------------------------------------------------------ status states
def states():
    W, H = 1300, 370
    body = text(30, 44, "Броньның күйлері және ауысу шарттары", 24, "bold")

    def node(x, y, t, sub, fill="white", tc=D):
        s = f'<rect x="{x}" y="{y}" width="230" height="86" rx="43" fill="{fill}" stroke="{G}" stroke-width="2"/>'
        return s + text(x + 115, y + 38, t, 19, "bold", tc, "middle") + text(x + 115, y + 62, sub, 12, color=M if tc == D else "#e4ece4", anchor="middle")
    body += node(40, 90, "Күтілуде", "booked")
    body += node(420, 90, "Жалда", "active · picked_up_at", fill=G, tc="white")
    body += node(820, 90, "Қайтарылды", "returned · returned_at")
    body += node(420, 250, "Мерзімі өтті", "overdue · бүгін > end_date")
    body += node(40, 250, "Алынбады", "expired · бүгін ≥ end_date")
    body += line(270, 133, 420, 133, arrow=True) + text(285, 120, "QR → «Беру»", 13)
    body += line(650, 133, 820, 133, arrow=True) + text(665, 120, "QR → «Қайтару»", 13)
    body += line(535, 176, 535, 250, arrow=True) + text(545, 220, "мерзім өтті", 13, color=E)
    body += line(650, 290, 900, 176, arrow=True) + text(770, 250, "кеш қайтарылды → айыппұл", 13)
    body += line(155, 176, 155, 250, arrow=True) + text(165, 220, "ешкім алмады", 13, color=M)
    body += text(40, 360, "Күй күндерден емес, нақты беру/қайтару уақытынан анықталады; клиент тек «Күтілуде» күйіндегі болашақ броньнан бас тарта алады.", 14, color=M)
    return svg(W, H, body)


# ------------------------------------------------------------------ user flow
def userflow():
    W, H = 1600, 700
    body = text(30, 44, "Мобильді қосымшаның экрандар картасы (User Flow)", 24, "bold")
    body += text(30, 72, "Кіргеннен кейін рөлге қарай екі түрлі интерфейс ашылады; көрсеткі — экраннан экранға өту", 14, color=M)

    def scr(x, y, t, sub="", fill="white", w=200):
        tc = "white" if fill == G else D
        s = f'<rect x="{x}" y="{y}" width="{w}" height="64" rx="12" fill="{fill}" stroke="{G}" stroke-width="1.6"/>'
        s += text(x + w / 2, y + 28, t, 15, "bold", tc, "middle")
        if sub:
            s += text(x + w / 2, y + 50, sub, 12, color="#e4ece4" if fill == G else M, anchor="middle")
        return s

    def arr(x1, y1, x2, y2):
        return line(x1, y1, x2, y2, arrow=True)
    body += scr(30, 300, "Кіру", "логин · құпия сөз", G, 170) + scr(30, 410, "Тіркелу", "клиент аккаунты", w=170)
    body += arr(115, 364, 115, 410)
    # client lane
    body += f'<rect x="240" y="100" width="1330" height="250" rx="16" fill="{P}"/>' + text(260, 128, "КЛИЕНТ", 14, "bold", G)
    body += scr(260, 150, "Каталог", "іздеу · санат · ♡ · күндер")
    body += scr(500, 150, "Көлік беті", "күнтізбе · пікірлер")
    body += scr(740, 150, "Брондау шебері", "күн → қызмет → растау")
    body += scr(980, 150, "Брондарым", "еске салу · сүзгі")
    body += scr(1220, 150, "QR-талон", "ұзарту · пікір · бас тарту", G, 220)
    body += scr(260, 260, "Профиль", "түнгі тақырып · ҚАЗ/РУС")
    body += arr(460, 182, 500, 182) + arr(700, 182, 740, 182) + arr(940, 182, 980, 182) + arr(1180, 182, 1220, 182)
    body += arr(200, 320, 260, 200)
    # staff lane
    body += f'<rect x="240" y="380" width="1330" height="290" rx="16" fill="{P}"/>' + text(260, 408, "ӘКІМШІ / ҚАРАУШЫ", 14, "bold", G)
    body += scr(260, 430, "Басты бет", "көрсеткіштер · хабарлама", G)
    body += scr(500, 430, "QR-сканер", "камера / код енгізу")
    body += scr(740, 430, "Беру / қайтару", "picked_up · returned")
    body += scr(500, 520, "Көліктер → көлік", "CRUD · техқызмет")
    body += scr(740, 520, "Брондар → бронь", "қызметтер · айыппұл")
    body += scr(980, 520, "Клиенттер", "тарихы · CRUD")
    body += scr(980, 430, "Есептер", "7/30 күн · CSV жіберу")
    body += scr(1220, 430, "Профиль", "техқызмет · пікірлер", w=220)
    body += scr(1220, 520, "Жаңа бронь", "клиент үшін", w=220)
    body += arr(460, 462, 500, 462) + arr(700, 462, 740, 462) + arr(200, 340, 260, 462)
    body += arr(360, 494, 500, 552) + text(500, 625, "Басты беттен жылдам әрекеттер: QR-сканер, Есептер, Жаңа бронь; қалғаны — төменгі навигация мен профиль арқылы", 13, color=M)
    body += text(500, 650, "Төменгі навигация: Басты · Көліктер · Брондар · Клиенттер · Профиль", 13, color=M)
    body += text(500, 300, "Төменгі навигация: Каталог · Брондарым · Профиль", 13, color=M)
    return svg(W, H, body)


pages = {"er": er(), "roles": roles(), "arch": arch(), "qrpath": qrpath(), "states": states(), "userflow": userflow()}
with sync_playwright() as p:
    b = p.chromium.launch()
    for name, s in pages.items():
        (OUT / f"{name}.svg").write_text(s)
        page = b.new_page(device_scale_factor=2, viewport={"width": 1600, "height": 1400})
        page.set_content(f'<html><body style="margin:0;background:white">{s}</body></html>')
        page.locator("svg").screenshot(path=str(OUT / f"{name}.png"))
    b.close()
print("ok", list(pages))
