"""AutoRent web admin panel (Streamlit). Run: python -m streamlit run app/frontend/ui.py"""
import html
import sys
from datetime import date, timedelta
from pathlib import Path

# lib.py sits next to this file; frontend/app.py (old launch command) execs this file from another folder.
_here = Path(__file__).resolve().parent
sys.path[:0] = [str(_here), str(_here.parent / "app" / "frontend")]

import pandas as pd
import streamlit as st
import streamlit.components.v1 as components

from lib import (QR_PREFIX, SHOWROOM_URL, STATUS, api, day, decode_qr, is_admin, lookup, moment, money, money_short,
                 qr_png, stars, status_label, status_of, ticket_html, total)

st.set_page_config(page_title="AutoRent — әкімші панелі", page_icon=":material/directions_car:", layout="wide")
# Palette of the 3D showroom (app/static/showroom/style.css) so all AutoRent screens look alike.
GREEN, DARK, MUTED, LIGHT, BORDER = "#348b76", "#203b3a", "#607872", "#dcece3", "#bdcdc4"
STATUS_COLORS = {"Күтілуде": "#438cda", "Жалда": "#348b76", "Мерзімі өтті": "#a83922",
                 "Қайтарылды": "#bacbc0", "Алынбады": "#637d73"}
st.markdown(f"""<style>
html, body, [class*="css"] {{ font-family: system-ui, -apple-system, "Segoe UI", sans-serif; }}
h1 {{ letter-spacing: -1.5px; font-weight: 800 !important; color: {DARK}; }}
h2, h3 {{ color: {DARK}; }}
[data-testid="stSidebar"] {{ border-right: 1px solid #d5ddd6; }}
[data-testid="stMetric"], [data-testid="stDataFrame"], [data-testid="stForm"], [data-testid="stExpander"] {{
  background: white; border-radius: 20px; padding: 14px 18px; border: 1px solid #d5ddd6; }}
[data-testid="stMetricValue"] {{ color: {DARK}; font-weight: 700; font-size: 2rem; }}
.stButton button, .stDownloadButton button, .stLinkButton a, [data-testid="stFormSubmitButton"] button {{
  border-radius: 10px; border: 1px solid {BORDER}; }}
.eyebrow {{ font-size: 12px; letter-spacing: 1px; color: {MUTED}; text-transform: uppercase; margin-bottom: -10px; }}
.logo {{ font-size: 25px; font-weight: 800; color: {DARK}; }} .logo b {{ color: {GREEN}; }}
/* sidebar navigation */
.nav-group {{ font-size: 11px; letter-spacing: 1.2px; text-transform: uppercase; color: {MUTED}; margin: 18px 0 6px 4px !important;
  line-height: 1.6; }}
[class*="st-key-nav_"] button {{ justify-content: flex-start; border: none !important; background: transparent;
  padding: 6px 12px; min-height: 40px; color: {DARK}; box-shadow: none; }}
[class*="st-key-nav_"] button > div {{ justify-content: flex-start; }}
[class*="st-key-nav_"] button:hover {{ background: #e4ece4; color: {DARK}; }}
[class*="st-key-nav_"] button[kind="primary"] {{ background: {LIGHT}; color: #227d72; font-weight: 700;
  box-shadow: inset 3px 0 0 {GREEN}; }}
[class*="st-key-nav_"] button[kind="primary"] p {{ font-weight: 700; }}
[data-testid="stSidebar"] [data-testid="stVerticalBlock"] {{ gap: 0.15rem; }}
.who {{ display: flex; gap: 10px; align-items: center; background: white; border: 1px solid #d5ddd6; border-radius: 14px;
  padding: 10px 12px; margin: 14px 0 12px; }}
.who .avatar {{ width: 36px; height: 36px; font-size: 14px; }}
.who small {{ display: block; color: {MUTED}; }}
/* cards */
[class*="st-key-card_"] {{ background: white; border: 1px solid #d5ddd6; border-radius: 20px; padding: 18px 18px 14px;
  gap: 0.6rem; transition: box-shadow .15s; }}
[class*="st-key-card_"]:hover {{ box-shadow: 0 6px 22px rgba(32,59,58,.08); }}
[class*="st-key-card_"] button {{ min-height: 34px; padding: 2px 8px; }}
.card-head {{ display: flex; gap: 12px; align-items: center; }}
.grow {{ flex: 1; min-width: 0; }}
.avatar {{ width: 48px; height: 48px; border-radius: 14px; display: flex; align-items: center; justify-content: center;
  color: white; font-weight: 700; font-size: 17px; flex-shrink: 0; }}
.avatar.round {{ border-radius: 50%; }}
.card-title {{ font-size: 18px; font-weight: 700; color: {DARK}; line-height: 1.25; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }}
.card-sub .pill {{ margin-left: 6px; font-size: 11px; padding: 2px 8px; }}
.card-sub, .muted {{ font-size: 13px; color: {MUTED}; }}
.pill {{ font-size: 12px; font-weight: 600; padding: 4px 10px; border-radius: 999px; white-space: nowrap; }}
.row {{ display: flex; justify-content: space-between; align-items: center; margin-top: 14px; }}
.plate {{ font: 600 15px ui-monospace, Menlo, monospace; letter-spacing: 1px; border: 2px solid {DARK}; border-radius: 6px;
  padding: 2px 8px 2px 0; color: {DARK}; display: inline-flex; align-items: center; gap: 8px; }}
.plate i {{ font: 700 10px system-ui; background: #2f6fb5; color: white; padding: 6px 5px; border-radius: 3px 0 0 3px; font-style: normal; }}
.stats {{ display: grid; grid-template-columns: repeat(3, 1fr); gap: 8px; margin: 14px 0 8px; }}
.stats div {{ background: #f4f4ee; border-radius: 12px; padding: 8px 10px; }}
.stats b {{ display: block; font-size: 16px; color: {DARK}; white-space: nowrap; }}
.stats span {{ font-size: 12px; color: {MUTED}; }}
.note {{ white-space: nowrap; overflow: hidden; text-overflow: ellipsis; margin-bottom: 10px;
  font-size: 13px; color: {MUTED}; margin-top: 12px; padding-top: 10px; border-top: 1px dashed #d5ddd6; }}
.price {{ font-size: 28px; font-weight: 800; color: {DARK}; margin-top: 14px; letter-spacing: -0.5px; }}
.price span {{ font-size: 14px; font-weight: 400; color: {MUTED}; }}
.tags {{ margin: 12px 0 10px; display: flex; flex-wrap: wrap; gap: 6px; }}
.tag {{ font-size: 12px; background: {LIGHT}; color: #227d72; border-radius: 999px; padding: 3px 9px; }}
.chips {{ display: flex; flex-wrap: wrap; gap: 10px; margin-bottom: 6px; }}
.chip {{ background: white; border: 1px solid #d5ddd6; border-radius: 14px; padding: 8px 14px; color: {MUTED}; font-size: 13px; }}
.chip b {{ color: {DARK}; font-size: 18px; margin-right: 6px; }}
.tariff-top {{ margin: -18px -18px 0; padding: 18px 20px; border-radius: 19px 19px 0 0; color: white; display: flex;
  justify-content: space-between; align-items: center; }}
.tariff-top svg {{ opacity: .85; width: 34px; height: 34px; }}
.tariff-name {{ font-size: 20px; font-weight: 800; }}
.tariff-sub {{ font-size: 13px; opacity: .85; }}
.tariff-price {{ font-size: 30px; font-weight: 800; color: {DARK}; margin-top: 16px; letter-spacing: -0.5px; }}
.tariff-price span {{ font-size: 14px; font-weight: 400; color: {MUTED}; letter-spacing: 0; }}
.tariff-calc {{ display: flex; gap: 8px; margin-top: 10px; }}
.tariff-calc span {{ flex: 1; background: #f4f4ee; border-radius: 10px; padding: 6px 10px; font-size: 12px; color: {MUTED}; }}
.tariff-calc b {{ display: block; font-size: 14px; color: {DARK}; }}
.tariff-cars {{ list-style: none; padding: 0; margin: 14px 0 0; }}
.tariff-cars li {{ display: flex; justify-content: space-between; align-items: center; padding: 7px 0;
  border-bottom: 1px solid #eef1ee; font-size: 14px; color: {DARK}; min-height: 38px; margin: 0; }}
.tariff-cars li .plate {{ font-size: 11px; border-width: 1.5px; padding: 0 6px 0 0; }}
.tariff-cars li .plate i {{ padding: 3px 4px; font-size: 8px; }}
.tariff-cars li.empty span, .tariff-cars li.more {{ color: #bacbc0; }}
.tariff-foot {{ margin: 14px 0 10px; }}
.tariff-foot div:first-child {{ display: flex; justify-content: space-between; font-size: 13px; color: {MUTED}; }}
.tariff-foot b {{ color: {DARK}; font-size: 15px; }}
.share {{ background: #eef1ee; height: 8px; border-radius: 4px; margin: 6px 0 4px; overflow: hidden; }}
.share i {{ display: block; height: 100%; border-radius: 4px; transform-origin: left; animation: ar-grow-x 1s ease-out both; }}
.tariff-foot small {{ color: {MUTED}; font-size: 12px; }}
@keyframes ar-grow-x {{ from {{ transform: scaleX(0); }} }}
@keyframes card-in {{ from {{ opacity: 0; transform: translateY(8px); }} }}
[class*="st-key-card_"] {{ animation: card-in .45s ease-out both; }}
.hist {{ display: flex; justify-content: space-between; align-items: center; gap: 10px; padding: 10px 0; border-bottom: 1px solid #eef1ee; }}
</style>""", unsafe_allow_html=True)


def header(eyebrow, title):
    st.markdown(f'<p class="eyebrow">{eyebrow}</p>', unsafe_allow_html=True)
    st.title(title)


def notice(text):
    st.session_state["notice"] = text
    st.rerun()


# ---------------------------------------------------------------- login
def login_box():
    st.sidebar.subheader("Кіру")
    with st.sidebar.form("login"):
        login = st.text_input("Логин")
        password = st.text_input("Құпия сөз", type="password")
        if st.form_submit_button("Кіру", width="stretch"):
            if not login or not password:
                st.error("Логин мен құпия сөзді толтырыңыз")
            else:
                st.session_state["creds"] = {"login": login, "password": password}
                user = api("GET", "/auth/me")
                if user and user.get("role") in ("admin", "viewer"):
                    st.session_state["user"] = user
                    st.rerun()
                st.session_state.pop("creds", None)
                if user:
                    st.error("Әкімші панелі тек персоналға арналған. Клиенттер мобильді қосымшаны пайдаланады.")


user = st.session_state.get("user")
st.sidebar.markdown('<div class="logo">AutoRent <b>Admin</b></div>', unsafe_allow_html=True)
st.sidebar.caption("Әкімші панелі • FastAPI + Streamlit")
if not user:
    login_box()
    header("Автопарк • әкімші панелі", "Көлік прокатын басқару.")
    st.info("Жалғастыру үшін сол жақта әкімші (admin) немесе қараушы (viewer) ретінде кіріңіз.")
    cars = api("GET", "/cars", quiet=True) or []
    st.caption(f"Жария каталогта {len(cars)} көлік бар.")
    st.link_button("AutoRent 3D-шоурумды ашу ↗", SHOWROOM_URL)
    st.stop()

NAV = [("Жұмыс", [("Басты бет", ":material/space_dashboard:"), ("QR-қабылдау", ":material/qr_code_scanner:"),
                  ("Брондар", ":material/event_note:")]),
       ("Анықтамалық", [("Көліктер", ":material/directions_car:"), ("Клиенттер", ":material/group:"),
                        ("Санаттар", ":material/sell:"), ("Қызметтер", ":material/add_circle:"),
                        ("Техқызмет", ":material/build:")]),
       ("Талдау", [("Пікірлер", ":material/reviews:"), ("Есептер", ":material/bar_chart:")])]
PAGES = [name for _, items in NAV for name, _ in items]
page = st.session_state.get("page") if st.session_state.get("page") in PAGES else PAGES[0]
for group, items in NAV:
    st.sidebar.markdown(f'<p class="nav-group">{group}</p>', unsafe_allow_html=True)
    for name, icon in items:
        if st.sidebar.button(name, icon=icon, key=f"nav_{PAGES.index(name)}", width="stretch",
                             type="primary" if name == page else "secondary"):
            st.session_state["page"] = name
            st.rerun()
role = "Әкімші" if is_admin() else "Қараушы"
st.sidebar.markdown(f'<div style="padding-bottom:12px"><div class="who"><div class="avatar round" style="background:{GREEN}">'
                    f'{html.escape(user["username"][:1].upper())}</div><div><b>{html.escape(user["username"])}</b>'
                    f'<small>{role}</small></div></div></div>', unsafe_allow_html=True)
s1, s2 = st.sidebar.columns(2)
s1.link_button("Шоурум", SHOWROOM_URL, icon=":material/view_in_ar:", width="stretch")
if s2.button("Шығу", icon=":material/logout:", width="stretch"):
    st.session_state.clear()
    st.rerun()
if "notice" in st.session_state:
    st.toast(st.session_state.pop("notice"), icon="✅")


# ---------------------------------------------------------------- animated charts (SVG + CSS, no JS)
CHART_CSS = """<style>
@keyframes ar-grow { from { transform: scaleY(0); } }
@keyframes ar-grow-x { from { transform: scaleX(0); } }
@keyframes ar-draw { from { stroke-dasharray: 0 1000; } }
@keyframes ar-fade { from { opacity: 0; transform: translateY(6px); } }
body { margin: 0; background: transparent; overflow: hidden; }
.ar-chart { width: 100%; font-family: system-ui, -apple-system, sans-serif; }
.ar-chart svg { width: 100%; height: auto; display: block; overflow: visible; }
.ar-bar { transform-box: fill-box; transform-origin: bottom; animation: ar-grow .8s cubic-bezier(.2,.8,.2,1) both; }
.ar-bar:hover { fill: #227d72; }
.ar-val { animation: ar-fade .5s ease-out both; }
.ar-seg { animation: ar-draw 1s ease-out both; transition: stroke-width .2s; }
.ar-seg:hover { stroke-width: 30; }
.ar-legend { display: flex; flex-wrap: wrap; gap: 8px 16px; justify-content: center; margin-top: 8px; font-size: 13px; color: #203b3a; }
.ar-legend span { display: inline-flex; align-items: center; gap: 6px; animation: ar-fade .5s ease-out both; }
.ar-legend i { width: 10px; height: 10px; border-radius: 50%; display: inline-block; }
.ar-hbar { display: grid; grid-template-columns: 90px 1fr 110px; align-items: center; gap: 10px; margin: 10px 0; font-size: 14px; color: #203b3a; }
.ar-track { background: #e4ece4; border-radius: 8px; height: 26px; overflow: hidden; }
.ar-fill { height: 100%; border-radius: 8px; transform-origin: left; animation: ar-grow-x 1s cubic-bezier(.2,.8,.2,1) both; }
.ar-hbar b { text-align: right; animation: ar-fade .6s ease-out both; }
</style>"""


def bar_chart_html(points):
    """Daily bookings: vertical bars that grow from the axis one after another."""
    w, h, left, bottom, top = 720, 260, 28, 34, 22
    peak = max([p["count"] for p in points] + [1])
    step = (w - left) / max(len(points), 1)
    bw = max(step * 0.62, 2)
    parts = []
    for v in range(peak + 1):
        y = top + (h - top - bottom) * (1 - v / peak)
        parts.append(f'<line x1="{left}" x2="{w}" y1="{y:.1f}" y2="{y:.1f}" stroke="#e4ece4"/>'
                     f'<text x="{left - 8}" y="{y + 4:.1f}" font-size="11" fill="#607872" text-anchor="end">{v}</text>')
    every = max(1, len(points) // 12)
    for i, p in enumerate(points):
        x = left + i * step + (step - bw) / 2
        bh = (h - top - bottom) * p["count"] / peak
        label = date.fromisoformat(p["date"]).strftime("%d.%m")
        delay = i * 0.035
        if p["count"]:
            parts.append(f'<rect class="ar-bar" x="{x:.1f}" y="{h - bottom - bh:.1f}" width="{bw:.1f}" height="{bh:.1f}" rx="4" '
                         f'fill="{GREEN}" style="animation-delay:{delay:.2f}s"><title>{label}: {p["count"]} бронь</title></rect>'
                         f'<text class="ar-val" x="{x + bw / 2:.1f}" y="{h - bottom - bh - 6:.1f}" font-size="11" fill="{DARK}" '
                         f'text-anchor="middle" style="animation-delay:{delay + .6:.2f}s">{p["count"]}</text>')
        if i % every == 0:
            parts.append(f'<text x="{x + bw / 2:.1f}" y="{h - bottom + 18}" font-size="11" fill="#607872" '
                         f'text-anchor="middle">{label}</text>')
    return f'{CHART_CSS}<div class="ar-chart"><svg viewBox="0 0 {w} {h}" role="img" aria-label="Күндер бойынша брондар">' \
           + "".join(parts) + "</svg></div>"


def donut_html(items, center_label="бронь"):
    """items = [(label, value, color)]; segments are drawn around the ring in turn."""
    items = [x for x in items if x[1]]
    total_v = sum(v for _, v, _ in items) or 1
    r, c = 80, 2 * 3.14159265 * 80
    gap = 2 if len(items) > 1 else 0
    segs, start = [], 0.0
    for label, v, color in items:
        length = c * v / total_v
        delay = 1.0 * start / c
        segs.append(f'<circle class="ar-seg" cx="110" cy="110" r="{r}" fill="none" stroke="{color}" stroke-width="26" '
                    f'stroke-dasharray="{max(length - gap, .1):.1f} {c:.1f}" stroke-dashoffset="{-start:.1f}" '
                    f'transform="rotate(-90 110 110)" style="animation-delay:{delay:.2f}s;animation-duration:{max(length / c, .15):.2f}s">'
                    f'<title>{label}: {v}</title></circle>')
        start += length
    legend = "".join(f'<span style="animation-delay:{.15 * i + .4:.2f}s"><i style="background:{color}"></i>{label} · <b>{v}</b></span>'
                     for i, (label, v, color) in enumerate(items))
    return (f'{CHART_CSS}<div class="ar-chart"><svg viewBox="0 0 220 220" style="max-width:260px;margin:auto" role="img" '
            f'aria-label="Брондар күйі"><circle cx="110" cy="110" r="{r}" fill="none" stroke="#eef1ee" stroke-width="26"/>'
            + "".join(segs)
            + f'<text class="ar-val" x="110" y="112" text-anchor="middle" font-size="34" font-weight="800" fill="{DARK}" '
              f'style="animation-delay:.5s">{sum(v for _, v, _ in items)}</text>'
              f'<text class="ar-val" x="110" y="134" text-anchor="middle" font-size="13" fill="#607872" style="animation-delay:.6s">'
              f'{center_label}</text></svg><div class="ar-legend">{legend}</div></div>')


def hbars_html(items, colors, fmt=None):
    """items = [(label, value)] -> horizontal bars sliding in from the left."""
    peak = max([v for _, v in items] + [1])
    rows = "".join(
        f'<div class="ar-hbar"><span>{html.escape(str(k))}</span><div class="ar-track"><div class="ar-fill" '
        f'style="width:{v / peak * 100:.1f}%;background:{colors[i % len(colors)]};animation-delay:{i * .15:.2f}s" '
        f'title="{(fmt or money)(v)}"></div></div><b style="animation-delay:{i * .15 + .6:.2f}s">{(fmt or money_short)(v)}</b></div>'
        for i, (k, v) in enumerate(items))
    return f'{CHART_CSS}<div class="ar-chart">{rows}</div>'


# ---------------------------------------------------------------- dashboard
def dashboard():
    header("Автопарк • шолу", "Басты бет")
    period = st.radio("Кезең", [7, 30], index=1, horizontal=True, format_func=lambda d: f"{d} күн")
    s = api("GET", f"/stats?days={period}")
    if not s:
        return
    a, b, c, d, e = st.columns(5)
    a.metric("Көліктер (жолда)", f"{s['cars_total']} ({s['cars_on_road']})")
    b.metric("Белсенді жалдау", s["statuses"]["active"] + s["statuses"]["overdue"],
             f"{s['statuses']['overdue']} мерзімі өткен" if s["statuses"]["overdue"] else None, delta_color="inverse")
    c.metric("Күтілетін брондар", s["statuses"]["booked"])
    d.metric("Клиенттер", s["clients_total"])
    e.metric("Табыс, млн ₸", f"{s['revenue_total'] / 1_000_000:.2f}".replace(".", ","), help=money(s["revenue_total"]))
    a2, b2, c2, d2, e2 = st.columns(5)
    a2.metric("Жөндеуде", s.get("cars_in_service", 0))
    b2.metric("Орташа рейтинг", f"{s['rating_avg']} ★" if s.get("rating_avg") else "—", help=f"{s.get('reviews_total', 0)} пікір")
    c2.metric("Айыппұлдар, ₸", f"{s.get('late_fees_total', 0):,}".replace(",", " "))
    d2.metric("Қосымша қызмет, ₸", f"{s.get('extras_total', 0):,}".replace(",", " "))
    e2.metric("Барлық брондар", s["rentals_total"])

    left, right = st.columns([3, 2])
    with left:
        st.subheader("Брондардың түсуі")
        st.caption("Жалға алудың басталу күні бойынша")
        components.html(bar_chart_html(s["rentals_per_day"]), height=290)
    with right:
        st.subheader("Брондардың күйі")
        items = [(STATUS[k][0], v, STATUS_COLORS[STATUS[k][0]]) for k, v in s["statuses"].items() if v]
        if items:
            components.html(donut_html(items), height=360)
        else:
            st.info("Бронь әлі жоқ")

    left, right = st.columns(2)
    with left:
        st.subheader("Санаттар бойынша табыс")
        rev = list(s["revenue_by_category"].items())
        if rev:
            components.html(hbars_html(rev, [GREEN, "#438cda", DARK, "#a18ccc"]), height=46 * len(rev) + 16)
        else:
            st.info("Табыс әлі жоқ")
    with right:
        st.subheader("Бүгін")
        cats, cars, clients, rentals = lookup()
        today = date.today()
        todo = [("Беру", r) for r in rentals if r["start_date"] == today.isoformat() and not r.get("picked_up_at")]
        todo += [("Қайтару", r) for r in rentals if status_of(r) in ("active", "overdue")
                 and date.fromisoformat(r["end_date"]) <= today]
        if not todo:
            st.success("Бүгінге беру немесе қайтару жоспарланбаған")
        for kind, r in todo:
            car = cars.get(r["car_id"], {})
            late = " · мерзімі өтті" if status_of(r) == "overdue" else ""
            st.write(f"**{kind}** · {car.get('brand', '')} {car.get('model', '')} ({car.get('plate', '')}) · "
                     f"{clients.get(r['client_id'], {}).get('full_name', '')} · бронь №{r['id']}{late}")


# ---------------------------------------------------------------- QR desk
def ticket_card(t, key):
    r = t["rental"]
    left, right = st.columns([1, 2])
    left.image(qr_png(r["qr_token"]), caption=QR_PREFIX + r["qr_token"], width=220)
    with right:
        st.subheader(f"Бронь №{r['id']} · {status_label(t['status'])}")
        car, client = t["car"], t["client"]
        st.write(f"**Көлік:** {car['brand']} {car['model']} · {car['plate']}")
        st.write(f"**Клиент:** {client['full_name']} · куәлік {client['license_number']}")
        st.write(f"**Кезең:** {day(r['start_date'])} — {day(r['end_date'])} ({t['days']} тәул.) · "
                 f"**{money(t['total'])}**")
        if t.get("extras"):
            st.write("**Қосымша қызметтер:** " + ", ".join(f"{e['name']} ({money(e['daily_price'])}/тәул.)" for e in t["extras"]))
        if r.get("late_fee"):
            st.write(f"**Кешіккені үшін айыппұл:** {money(r['late_fee'])} ({t.get('late_days', 0)} күн × 150 %)")
        elif t["status"] == "overdue":
            st.warning(f"Қайтару {t.get('late_days', 0)} күнге кешікті — қабылдағанда айыппұл есептеледі")
        st.write(f"**Берілді:** {moment(r.get('picked_up_at'))} · **Қайтарылды:** {moment(r.get('returned_at'))}")
        st.caption("Клиенттің куәлігін талондағы деректермен салыстырып, содан кейін растаңыз.")
        if is_admin():
            b1, b2, b3 = st.columns(3)
            if b1.button("Көлікті беру", icon=":material/key:", key=f"pick{key}", disabled=t["status"] != "booked", type="primary"):
                if api("POST", f"/rentals/{r['id']}/pickup"):
                    notice(f"Бронь №{r['id']}: көлік берілді")
            if b2.button("Қайтаруды қабылдау", icon=":material/assignment_return:", key=f"ret{key}", disabled=t["status"] not in ("active", "overdue")):
                if api("POST", f"/rentals/{r['id']}/return"):
                    notice(f"Бронь №{r['id']}: көлік қайтарылды")
            b3.download_button("Талон (басып шығару)", ticket_html(t), icon=":material/print:", file_name=f"autorent-bron-{r['id']}.html",
                               mime="text/html", key=f"tic{key}")


def qr_desk():
    header("Беру және қайтару", "QR-қабылдау")
    st.caption("Клиент мобильді қосымшадағы «Брондарым» бөлімінен броньның QR-талонын көрсетеді. "
               "Әр броньның QR-коды бірегей және тек кездейсоқ нөмірді сақтайды.")
    tab_file, tab_hand, tab_cam = st.tabs(["Сурет файлы", "Қолмен енгізу", "Камера"])
    code = None
    with tab_cam:
        if st.toggle("Камераны қосу", help="Браузер камераға рұқсат сұрайды"):
            shot = st.columns([2, 3])[0].camera_input("QR-кодты камераға көрсетіңіз")
            if shot:
                code = decode_qr(shot.getvalue()) or st.error("Суреттен QR-код оқылмады. Жақынырақ түсіріңіз.")
    with tab_file:
        up = st.file_uploader("QR-талонның скриншоты немесе суреті", type=["png", "jpg", "jpeg"])
        if up:
            code = decode_qr(up.getvalue()) or st.error("Суреттен QR-код оқылмады")
    with tab_hand:
        typed = st.text_input("Талондағы код", placeholder="AR1:…")
        if st.button("Іздеу") and typed:
            code = typed
    if isinstance(code, str):
        st.session_state["qr_code"] = code.strip()
    if st.session_state.get("qr_code"):
        t = api("GET", f"/rentals/qr/{st.session_state['qr_code']}")
        if t:
            st.divider()
            ticket_card(t, "desk")


# ---------------------------------------------------------------- bookings
def bookings():
    header("Жалға алу", "Брондар")
    cats, cars, clients, rentals = lookup()
    f1, f2, f3 = st.columns([2, 2, 3])
    chosen = f1.multiselect("Күйі", list(STATUS), default=["booked", "active", "overdue"],
                            format_func=lambda k: STATUS[k][0])
    q = f2.text_input("Іздеу", placeholder="көлік, нөмір, клиент")
    period = f3.date_input("Басталу күні аралығы", value=(), format="DD.MM.YYYY")
    rows = []
    for r in sorted(rentals, key=lambda x: x["start_date"], reverse=True):
        st_code = status_of(r)
        car, cl = cars.get(r["car_id"], {}), clients.get(r["client_id"], {})
        text = f"{car.get('brand', '')} {car.get('model', '')} {car.get('plate', '')} {cl.get('full_name', '')}".lower()
        if chosen and st_code not in chosen or q and q.lower() not in text:
            continue
        if len(period) == 2 and not (period[0] <= date.fromisoformat(r["start_date"]) <= period[1]):
            continue
        rows.append({"№": r["id"], "Күйі": status_label(st_code), "Көлік": f"{car.get('brand', '')} {car.get('model', '')}",
                     "Нөмір": car.get("plate", ""), "Клиент": cl.get("full_name", ""), "Басталуы": day(r["start_date"]),
                     "Аяқталуы": day(r["end_date"]), "Сома, ₸": total(r), "Берілді": moment(r.get("picked_up_at")),
                     "Қайтарылды": moment(r.get("returned_at"))})
    st.dataframe(pd.DataFrame(rows), hide_index=True, width="stretch")
    st.caption(f"{len(rows)} бронь · жиыны {money(sum(r['Сома, ₸'] for r in rows))}")

    st.subheader("Бронь талоны")
    ids = [r["№"] for r in rows]
    if ids:
        rid = st.selectbox("Броньды таңдаңыз", ids, format_func=lambda i: f"№{i} · " + next(
            f"{r['Көлік']} · {r['Клиент']} · {r['Басталуы']}" for r in rows if r["№"] == i))
        r = next(x for x in rentals if x["id"] == rid)
        t = api("GET", f"/rentals/qr/{r['qr_token']}")
        if t:
            ticket_card(t, "list")
            if is_admin():
                with st.expander("Броньды өшіру", icon=":material/delete:"):
                    if st.checkbox("Өшіруді растаймын (қайтару мүмкін емес)", key="del_r") and st.button("Өшіру"):
                        if api("DELETE", f"/rentals/{rid}"):
                            notice("Бронь өшірілді")
    if is_admin():
        st.subheader("Жаңа бронь")
        with st.form("new_rental", clear_on_submit=True):
            c1, c2 = st.columns(2)
            car_id = c1.selectbox("Көлік", list(cars), format_func=lambda i: f"{cars[i]['brand']} {cars[i]['model']} · "
                                  f"{cars[i]['plate']} · {money(cats[cars[i]['category_id']]['daily_rate'])}/тәул.")
            client_id = c2.selectbox("Клиент", list(clients), format_func=lambda i: clients[i]["full_name"])
            d1, d2 = st.columns(2)
            start = d1.date_input("Беру күні", date.today(), format="DD.MM.YYYY")
            end = d2.date_input("Қайтару күні", date.today() + timedelta(days=1), format="DD.MM.YYYY")
            if st.form_submit_button("Брондау", type="primary"):
                if not car_id or not client_id:
                    st.error("Көлік пен клиентті таңдаңыз")
                elif end <= start:
                    st.error("Қайтару күні беру күнінен кейін болуы керек")
                else:
                    rate = cats[cars[car_id]["category_id"]]["daily_rate"]
                    res = api("POST", "/rentals", json={"car_id": car_id, "client_id": client_id,
                                                        "start_date": start.isoformat(), "end_date": end.isoformat(),
                                                        "daily_rate": rate})
                    if res:
                        notice(f"Бронь №{res['id']} сақталды · {money((end - start).days * rate)}")


# ---------------------------------------------------------------- reference data: cards + dialogs
CAR_SVG = ('<svg viewBox="0 0 24 24" width="28" height="28" fill="white" aria-hidden="true"><path d="M5 11l1.5-4.5A2 2 0 0 1 '
           '8.4 5h7.2a2 2 0 0 1 1.9 1.5L19 11v6a1 1 0 0 1-1 1h-1a1 1 0 0 1-1-1v-1H8v1a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1zm2.2-1h9.6'
           'l-1-3H8.2zM7.5 14a1.25 1.25 0 1 0 0-2.5 1.25 1.25 0 0 0 0 2.5zm9 0a1.25 1.25 0 1 0 0-2.5 1.25 1.25 0 0 0 0 2.5z"/></svg>')
CAT_COLORS = ["#348b76", "#438cda", "#203b3a", "#a18ccc", "#e5a04b", "#607872"]
AVATAR_COLORS = ["#348b76", "#438cda", "#a18ccc", "#e5a04b", "#227d72", "#c2675a", "#4668b4"]
PILL = {"free": ("Бос", "#dcece3", "#227d72"), "booked": ("Брондалған", "#e1ecf9", "#2f6fb5"),
        "active": ("Жалда", "#348b76", "#ffffff"), "overdue": ("Мерзімі өтті", "#f6e1dc", "#a83922"),
        "returned": ("Қайтарылды", "#eef1ee", "#607872"), "expired": ("Алынбады", "#eef1ee", "#607872"),
        "regular": ("Тұрақты клиент", "#f5ecd9", "#94651c"), "new": ("Жаңа клиент", "#eef1ee", "#607872"),
        "service": ("Жөндеуде", "#f6e1dc", "#a83922")}


def rating_html(r):
    if not r:
        return ""
    return f' · <span style="color:#e5a04b">★</span> {r["avg"]} ({r["count"]})'


def esc(v):
    return html.escape(str(v if v is not None else ""))


def pill(code):
    text, bg, fg = PILL[code]
    return f'<span class="pill" style="background:{bg};color:{fg}">{text}</span>'


def stats_html(items):
    return '<div class="stats">' + "".join(f'<div><b>{esc(v)}</b><span>{esc(k)}</span></div>' for k, v in items) + "</div>"


def chips(items):
    """Summary chips above a card grid: [(label, value), ...]."""
    st.markdown('<div class="chips">' + "".join(f'<div class="chip"><b>{esc(v)}</b>{esc(k)}</div>' for k, v in items)
                + "</div>", unsafe_allow_html=True)


def card(key, body, actions=()):
    """White card with HTML body and a row of small buttons: actions = [(label, icon, callback), ...]."""
    with st.container(key=f"card_{key}"):
        st.markdown(body, unsafe_allow_html=True)
        if actions:
            compact = len(actions) > 2
            cols = st.columns([2] + [1] * (len(actions) - 1) if compact else len(actions))
            for i, (col, (label, icon, fn)) in enumerate(zip(cols, actions)):
                text = icon if compact and i else label
                if col.button(text, icon=None if compact and i else icon, key=f"{key}_{label}", help=label,
                              width="stretch"):
                    fn()


def grid(items, render, per_row=3):
    for i in range(0, len(items), per_row):
        cols = st.columns(per_row, gap="medium")
        for col, item in zip(cols, items[i:i + per_row]):
            with col:
                render(item)


def view_switch(kind):
    return st.segmented_control("Көрініс", ["Карточкалар", "Кесте"], default="Карточкалар", key=f"view_{kind}",
                                label_visibility="collapsed") or "Карточкалар"


def edit_dialog(kind, title, fields, current=None):
    """Add/edit form in a modal window; fields = {name: (caption, widget(caption, value))}."""
    def body():
        with st.form(f"dlg_{kind}"):
            payload = {name: widget(caption, (current or {}).get(name)) for name, (caption, widget) in fields.items()}
            if st.form_submit_button("Сақтау", type="primary", width="stretch"):
                if any(v in ("", None) for v in payload.values()):
                    st.error("Барлық өрістерді толтырыңыз")
                elif current:
                    if api("PATCH", f"/{kind}/{current['id']}", json=payload):
                        notice(f"{title}: өзгеріс сақталды")
                elif api("POST", f"/{kind}", json=payload):
                    notice(f"{title}: жаңа жазба қосылды")
    st.dialog(f"{title}: {'өңдеу' if current else 'қосу'}")(body)()


def delete_dialog(kind, title, item, label, warning=None):
    def body():
        st.write(f"**{esc(label)}** жазбасы біржола өшіріледі.")
        if warning:
            st.warning(warning)
        if st.button("Иә, өшіру", type="primary", width="stretch"):
            if api("DELETE", f"/{kind}/{item['id']}"):
                notice(f"{title} өшірілді")
    st.dialog(f"{title}: өшіру")(body)()


def admin_actions(edit, delete):
    if not is_admin():
        return ()
    return (("Өңдеу", ":material/edit:", edit), ("Өшіру", ":material/delete:", delete))


def plate_html(plate):
    return f'<span class="plate"><i>KZ</i>{esc(plate)}</span>'


def cars_page():
    header("Автопарк", "Көліктер")
    cats, cars, clients, rentals = lookup()
    today = date.today()
    cat_ids = list(cats)
    fields = {
        "brand": ("Марка", lambda c, v: st.text_input(c, v or "", max_chars=50)),
        "model": ("Модель", lambda c, v: st.text_input(c, v or "", max_chars=50)),
        "plate": ("Мемлекеттік нөмір", lambda c, v: st.text_input(c, v or "", max_chars=12).replace(" ", "").upper()),
        "category_id": ("Санат", lambda c, v: st.selectbox(c, cat_ids, index=cat_ids.index(v) if v in cat_ids else 0,
                                                            format_func=lambda i: cats[i]["name"])),
    }

    def state(car):
        mine = [r for r in rentals if r["car_id"] == car["id"]]
        live = next((r for r in mine if status_of(r) in ("active", "overdue")), None)
        upcoming = sorted((r for r in mine if status_of(r) == "booked"), key=lambda r: r["start_date"])
        code = status_of(live) if live else "booked" if upcoming and upcoming[0]["start_date"] <= (
            today + timedelta(days=3)).isoformat() else "free"
        return mine, live, upcoming, code

    info = {c["id"]: state(c) for c in cars.values()}
    service = {m["car_id"]: m for m in api("GET", "/maintenance", quiet=True) or []
               if date.fromisoformat(m["start_date"]) <= today < date.fromisoformat(m["end_date"])}
    ratings = api("GET", "/cars/ratings", quiet=True) or {}
    for car_id in service:
        if car_id in info:
            info[car_id] = (*info[car_id][:3], "service")
    top_l, top_v, top_r = st.columns([5, 2, 2])
    with top_v:
        view = view_switch("cars")
    with top_l:
        chips([("көлік", len(cars)), ("бос", sum(v[3] in ("free", "booked") for v in info.values())),
               ("жолда", sum(v[3] in ("active", "overdue") for v in info.values())),
               ("табыс", money_short(sum(total(r) for r in rentals)))])
    if is_admin() and top_r.button("Жаңа көлік", icon=":material/add:", type="primary", width="stretch"):
        edit_dialog("cars", "Көлік", fields)

    f1, f2, f3 = st.columns([3, 4, 2])
    q = f1.text_input("Іздеу", placeholder="Марка, модель немесе нөмір", label_visibility="collapsed")
    cat_filter = f2.segmented_control("Санат", ["Барлығы"] + [c["name"] for c in cats.values()], default="Барлығы",
                                      key="car_cat", label_visibility="collapsed")
    only = f3.selectbox("Күйі", ["Барлық күй", "Тек бос", "Тек жолда"], label_visibility="collapsed")

    shown = []
    for c in cars.values():
        cat = cats.get(c["category_id"], {})
        code = info[c["id"]][3]
        if q and q.lower() not in f"{c['brand']} {c['model']} {c['plate']}".lower():
            continue
        if cat_filter not in (None, "Барлығы") and cat.get("name") != cat_filter:
            continue
        if only == "Тек бос" and code not in ("free", "booked") or only == "Тек жолда" and code not in ("active", "overdue"):
            continue
        shown.append(c)
    if not shown:
        st.info("Сүзгіге сай көлік табылмады")
        return

    if view == "Кесте":
        st.dataframe(pd.DataFrame([{
            "№": c["id"], "Көлік": f"{c['brand']} {c['model']}", "Нөмір": c["plate"],
            "Санат": cats.get(c["category_id"], {}).get("name"), "Тариф, ₸": cats.get(c["category_id"], {}).get("daily_rate"),
            "Күйі": PILL[info[c["id"]][3]][0], "Бронь саны": len(info[c["id"]][0]),
            "Табыс, ₸": sum(total(r) for r in info[c["id"]][0])} for c in shown]), hide_index=True, width="stretch")
        return

    def render(c):
        cat = cats.get(c["category_id"], {})
        mine, live, upcoming, code = info[c["id"]]
        color = CAT_COLORS[cat_ids.index(c["category_id"]) % len(CAT_COLORS)] if c["category_id"] in cat_ids else MUTED
        if code == "service":
            m = service[c["id"]]
            note = f"Жөндеуде: {esc(m['reason'])} · {day(m['end_date'])} дейін"
        elif live:
            who = clients.get(live["client_id"], {}).get("full_name", "")
            note = f"Қазір: {esc(who)} · қайтару {day(live['end_date'])}"
        elif upcoming:
            nxt = upcoming[0]
            note = f"Келесі бронь: {day(nxt['start_date'])} — {day(nxt['end_date'])}"
        else:
            note = "Алдағы бронь жоқ"
        body = (f'<div class="card-head"><div class="avatar" style="background:{color}">{CAR_SVG}</div>'
                f'<div class="grow"><div class="card-title">{esc(c["brand"])} {esc(c["model"])}</div>'
                f'<div class="card-sub">№{c["id"]} · {esc(cat.get("name", "—"))} · {money(cat.get("daily_rate", 0))} / тәул.'
                f'{rating_html(ratings.get(str(c["id"])))}</div></div>'
                f'</div>'
                f'<div class="row">{plate_html(c["plate"])}{pill(code)}</div>'
                + stats_html([("бронь", len(mine)), ("табыс", money_short(sum(total(r) for r in mine))),
                              ("жалда күн", sum((date.fromisoformat(r["end_date"]) - date.fromisoformat(r["start_date"])).days
                                                for r in mine if status_of(r) != "expired"))])
                + f'<div class="note" title="{note}">{note}</div>')
        warn = "Бұл көліктің брондары бар — сервер өшіруге рұқсат бермеуі мүмкін." if mine else None
        card(f"car{c['id']}", body, admin_actions(lambda: edit_dialog("cars", "Көлік", fields, c),
                                                  lambda: delete_dialog("cars", "Көлік", c, f"{c['brand']} {c['model']} · {c['plate']}", warn)))

    grid(shown, render)


def initials(name):
    parts = [p for p in str(name).split() if p]
    return "".join(p[0] for p in parts[:2]).upper() or "?"


def history_dialog(client, rentals, cars):
    def body():
        mine = sorted((r for r in rentals if r["client_id"] == client["id"]), key=lambda r: r["start_date"], reverse=True)
        st.markdown(f'<div class="card-sub">Куәлік {esc(client["license_number"])} · {len(mine)} бронь · '
                    f'төлегені {money(sum(total(r) for r in mine))}</div>', unsafe_allow_html=True)
        if not mine:
            st.info("Бұл клиентте бронь жоқ")
        for r in mine:
            car = cars.get(r["car_id"], {})
            st.markdown(f'<div class="hist"><div><b>№{r["id"]} · {esc(car.get("brand", ""))} {esc(car.get("model", ""))}</b>'
                        f'<br><span class="muted">{day(r["start_date"])} — {day(r["end_date"])} · {money(total(r))}</span></div>'
                        f'{pill(status_of(r))}</div>', unsafe_allow_html=True)
    st.dialog(f"{client['full_name']} — брондар тарихы", width="large")(body)()


def clients_page():
    header("Жалға алушылар", "Клиенттер")
    cats, cars, clients, rentals = lookup()
    fields = {
        "full_name": ("Аты-жөні", lambda c, v: st.text_input(c, v or "", max_chars=120)),
        "license_number": ("Жүргізуші куәлігі", lambda c, v: st.text_input(c, v or "", max_chars=30).upper()),
    }
    by_client = {c: [r for r in rentals if r["client_id"] == c] for c in clients}
    renting = {c for c, rs in by_client.items() if any(status_of(r) in ("active", "overdue") for r in rs)}
    top_l, top_r = st.columns([3, 1])
    with top_l:
        chips([("клиент", len(clients)), ("қазір жалда", len(renting)),
               ("тұрақты (3+ бронь)", sum(len(v) >= 3 for v in by_client.values())),
               ("түсім", money_short(sum(total(r) for r in rentals)))])
    if is_admin() and top_r.button("Жаңа клиент", icon=":material/person_add:", type="primary", width="stretch"):
        edit_dialog("clients", "Клиент", fields)

    f1, f2, f3 = st.columns([4, 3, 2])
    q = f1.text_input("Іздеу", placeholder="Аты-жөні немесе куәлік нөмірі", label_visibility="collapsed")
    order = f2.selectbox("Сұрыптау", ["Аты бойынша", "Төлемі көп", "Броны көп", "Соңғы бронь"], label_visibility="collapsed")
    with f3:
        view = view_switch("clients")

    def paid(c):
        return sum(total(r) for r in by_client[c["id"]])

    shown = [c for c in clients.values() if not q or q.lower() in f"{c['full_name']} {c['license_number']}".lower()]
    key = {"Аты бойынша": lambda c: c["full_name"], "Төлемі көп": lambda c: -paid(c),
           "Броны көп": lambda c: -len(by_client[c["id"]]),
           "Соңғы бронь": lambda c: "" if not by_client[c["id"]] else max(r["start_date"] for r in by_client[c["id"]])}[order]
    shown.sort(key=key, reverse=order == "Соңғы бронь")
    if not shown:
        st.info("Клиент табылмады")
        return

    if view == "Кесте":
        st.dataframe(pd.DataFrame([{
            "№": c["id"], "Аты-жөні": c["full_name"], "Куәлік": c["license_number"], "Бронь саны": len(by_client[c["id"]]),
            "Төлеген, ₸": paid(c), "Соңғы бронь": day(max(r["start_date"] for r in by_client[c["id"]])) if by_client[c["id"]] else "—"}
            for c in shown]), hide_index=True, width="stretch")
        return

    def render(c):
        mine = by_client[c["id"]]
        color = AVATAR_COLORS[c["id"] % len(AVATAR_COLORS)]
        tag = "active" if c["id"] in renting else "regular" if len(mine) >= 3 else "new" if not mine else None
        live = next((r for r in mine if status_of(r) in ("active", "overdue")), None)
        if live:
            car = cars.get(live["car_id"], {})
            note = f"Қазір жалда: {esc(car.get('brand', ''))} {esc(car.get('model', ''))} · {day(live['end_date'])} дейін"
        elif mine:
            last = max(mine, key=lambda r: r["start_date"])
            car = cars.get(last["car_id"], {})
            note = f"Соңғы бронь: {esc(car.get('brand', ''))} {esc(car.get('model', ''))} · {day(last['start_date'])}"
        else:
            note = "Әлі бронь жасамаған"
        body = (f'<div class="card-head"><div class="avatar round" style="background:{color}">{esc(initials(c["full_name"]))}</div>'
                f'<div class="grow"><div class="card-title">{esc(c["full_name"])}</div>'
                f'<div class="card-sub">Куәлік {esc(c["license_number"])} {pill(tag) if tag else ""}</div></div></div>'
                + stats_html([("бронь", len(mine)), ("төлегені", money_short(sum(total(r) for r in mine))),
                              ("белсенді", sum(status_of(r) in ("booked", "active", "overdue") for r in mine))])
                + f'<div class="note" title="{note}">{note}</div>')
        actions = [("Тарихы", ":material/history:", lambda: history_dialog(c, rentals, cars))]
        actions += admin_actions(lambda: edit_dialog("clients", "Клиент", fields, c),
                                 lambda: delete_dialog("clients", "Клиент", c, c["full_name"],
                                                       "Клиенттің брондары бар — сервер өшіруге рұқсат бермеуі мүмкін." if mine else None))
        card(f"client{c['id']}", body, actions)

    grid(shown, render)


def categories_page():
    header("Анықтамалық", "Санаттар мен тарифтер")
    cats, cars, _, rentals = lookup()
    cat_ids = list(cats)
    fields = {
        "name": ("Атауы", lambda c, v: st.text_input(c, v or "", max_chars=50)),
        "daily_rate": ("Тәуліктік тариф, ₸", lambda c, v: st.number_input(c, min_value=1, value=int(v or 15000), step=1000)),
    }
    top_l, top_r = st.columns([3, 1])
    with top_l:
        chips([("санат", len(cats)), ("көлік", len(cars)),
               ("орташа тариф", money(sum(c["daily_rate"] for c in cats.values()) // max(len(cats), 1)))])
    if is_admin() and top_r.button("Жаңа санат", icon=":material/add:", type="primary", width="stretch"):
        edit_dialog("categories", "Санат", fields)

    all_income = sum(total(r) for r in rentals) or 1

    def render(c):
        own = [car for car in cars.values() if car["category_id"] == c["id"]]
        income = sum(total(r) for r in rentals if cars.get(r["car_id"], {}).get("category_id") == c["id"])
        color = CAT_COLORS[cat_ids.index(c["id"]) % len(CAT_COLORS)]
        share = income / all_income * 100
        car_rows = "".join(f'<li><span>{esc(x["brand"])} {esc(x["model"])}</span>{plate_html(x["plate"])}</li>' for x in own[:4])
        car_rows += "".join('<li class="empty"><span>—</span></li>' for _ in range(max(0, 3 - len(own))))
        if len(own) > 4:
            car_rows += f'<li class="more">тағы {len(own) - 4} көлік</li>'
        body = (f'<div class="tariff-top" style="background:{color}"><div><div class="tariff-name">{esc(c["name"])}</div>'
                f'<div class="tariff-sub">санат №{c["id"]} · {len(own)} көлік</div></div>{CAR_SVG}</div>'
                f'<div class="tariff-price">{money(c["daily_rate"])}<span> / тәулік</span></div>'
                f'<div class="tariff-calc"><span>3 тәулік<b>{money(c["daily_rate"] * 3)}</b></span>'
                f'<span>7 тәулік<b>{money(c["daily_rate"] * 7)}</b></span></div>'
                f'<ul class="tariff-cars">{car_rows}</ul>'
                f'<div class="tariff-foot"><div><span>Табыс</span><b>{money(income)}</b></div>'
                f'<div class="share"><i style="width:{share:.0f}%;background:{color}"></i></div>'
                f'<small>жалпы табыстың {share:.0f}%</small></div>')
        card(f"cat{c['id']}", body, admin_actions(
            lambda: edit_dialog("categories", "Санат", fields, c),
            lambda: delete_dialog("categories", "Санат", c, c["name"], "Санатта көліктер бар — алдымен оларды басқа санатқа ауыстырыңыз." if own else None)))

    grid(list(cats.values()), render)
    st.caption("Тарифті өзгерту бұрынғы брондардың сомасына әсер етпейді: әр бронь өз тарифін сақтайды.")


# ---------------------------------------------------------------- extras, workshop, reviews
def extras_page():
    header("Анықтамалық", "Қосымша қызметтер")
    extras = api("GET", "/extras") or []
    _, _, _, rentals = lookup()
    fields = {
        "name": ("Атауы", lambda c, v: st.text_input(c, v or "", max_chars=100)),
        "daily_price": ("Бағасы, ₸/тәул.", lambda c, v: st.number_input(c, min_value=1, value=int(v or 1000), step=500)),
        "description": ("Сипаттамасы", lambda c, v: st.text_input(c, v or "", max_chars=300)),
    }
    top_l, top_r = st.columns([3, 1])
    with top_l:
        with_extras = [r for r in rentals if r.get("extras_daily")]
        chips([("қызмет", len(extras)), ("қызметі бар бронь", len(with_extras)),
               ("қызмет табысы", money_short(sum((date.fromisoformat(r["end_date"]) - date.fromisoformat(r["start_date"])).days
                                                 * r["extras_daily"] for r in with_extras)))])
    if is_admin() and top_r.button("Жаңа қызмет", icon=":material/add:", type="primary", width="stretch"):
        edit_dialog("extras", "Қызмет", fields)
    st.caption("Клиент мобильді қосымшада брондау кезінде таңдайды. Баға брондау сәтінде бекітіледі — "
               "кейін өзгертсеңіз де, бұрынғы брондар өзгермейді.")
    icons = ["👶", "🧭", "🛡️", "⭐"]

    def render(e):
        body = (f'<div class="card-head"><div class="avatar" style="background:{GREEN};font-size:24px">'
                f'{icons[(e["id"] - 1) % len(icons)]}</div><div class="grow"><div class="card-title">{esc(e["name"])}</div>'
                f'<div class="card-sub">{esc(e.get("description") or "—")}</div></div></div>'
                f'<div class="price">{money(e["daily_price"])}<span> / тәулік</span></div>'
                + stats_html([("3 тәулік", money(e["daily_price"] * 3)), ("7 тәулік", money(e["daily_price"] * 7)),
                              ("№", e["id"])]))
        card(f"extra{e['id']}", body, admin_actions(
            lambda: edit_dialog("extras", "Қызмет", fields, e),
            lambda: delete_dialog("extras", "Қызмет", e, e["name"], "Қызмет брондарда қолданылса, сервер өшіруге рұқсат бермейді.")))

    grid(extras, render)


def maintenance_page():
    header("Автопарк", "Техникалық қызмет")
    cats, cars, _, rentals = lookup()
    items = sorted(api("GET", "/maintenance") or [], key=lambda m: m["start_date"], reverse=True)
    today = date.today()
    now = [m for m in items if date.fromisoformat(m["start_date"]) <= today < date.fromisoformat(m["end_date"])]
    top_l, top_r = st.columns([3, 1])
    with top_l:
        chips([("жазба", len(items)), ("қазір жөндеуде", len(now)),
               ("жоспарда", sum(date.fromisoformat(m["start_date"]) > today for m in items)),
               ("шығын", money_short(sum(m["cost"] for m in items)))])
    car_ids = list(cars)

    def form():
        with st.form("new_service"):
            car_id = st.selectbox("Көлік", car_ids, format_func=lambda i: f"{cars[i]['brand']} {cars[i]['model']} · {cars[i]['plate']}")
            d1, d2 = st.columns(2)
            start = d1.date_input("Басталуы", today, format="DD.MM.YYYY")
            end = d2.date_input("Аяқталуы", today + timedelta(days=2), format="DD.MM.YYYY")
            reason = st.text_input("Себебі", placeholder="Майды ауыстыру, тежегіш колодкалары…", max_chars=300)
            cost = st.number_input("Құны, ₸", min_value=0, value=0, step=5000)
            if st.form_submit_button("Сақтау", type="primary", width="stretch"):
                if not reason.strip():
                    st.error("Себебін жазыңыз")
                elif end <= start:
                    st.error("Аяқталу күні басталудан кейін болуы керек")
                elif api("POST", "/maintenance", json={"car_id": car_id, "start_date": start.isoformat(),
                                                       "end_date": end.isoformat(), "reason": reason.strip(), "cost": int(cost)}):
                    notice("Көлік жөндеуге жазылды — бұл күндері брондау жабық")
    if is_admin() and top_r.button("Жөндеуге жіберу", icon=":material/build:", type="primary", width="stretch"):
        st.dialog("Көлікті жөндеуге жіберу")(form)()
    st.caption("Жөндеу кезеңінде көлікті брондау мүмкін емес (сервер 409 қайтарады). "
               "Броны бар күндерге жөндеу жазуға да болмайды.")
    if not items:
        st.info("Жазба жоқ")
        return

    def render(m):
        car = cars.get(m["car_id"], {})
        start, end = date.fromisoformat(m["start_date"]), date.fromisoformat(m["end_date"])
        code = ("overdue", "Жөндеуде") if start <= today < end else (("booked", "Жоспарда") if start > today else ("returned", "Аяқталды"))
        text, bg, fg = PILL[code[0]]
        body = (f'<div class="card-head"><div class="avatar" style="background:{"#a83922" if code[1] == "Жөндеуде" else MUTED}">{CAR_SVG}</div>'
                f'<div class="grow"><div class="card-title">{esc(car.get("brand", ""))} {esc(car.get("model", ""))}</div>'
                f'<div class="card-sub">{esc(car.get("plate", ""))}</div></div>'
                f'<span class="pill" style="background:{bg};color:{fg}">{code[1]}</span></div>'
                + stats_html([("басталуы", start.strftime("%d.%m")), ("аяқталуы", end.strftime("%d.%m")), ("құны", money_short(m["cost"]))])
                + f'<div class="note" title="{esc(m["reason"])}">{esc(m["reason"])}</div>')
        card(f"svc{m['id']}", body, (("Өшіру", ":material/delete:",
                                       lambda: delete_dialog("maintenance", "Жазба", m, m["reason"])),) if is_admin() else ())

    grid(items, render)


def reviews_page():
    header("Талдау", "Клиент пікірлері")
    reviews = api("GET", "/reviews") or []
    if not reviews:
        st.info("Әлі пікір жоқ. Клиенттер көлікті қайтарғаннан кейін мобильді қосымшада пікір қалдырады.")
        return
    avg = sum(r["rating"] for r in reviews) / len(reviews)
    left, right = st.columns([1, 2])
    with left:
        st.markdown(f'<div class="price" style="font-size:56px">{avg:.1f}</div>'
                    f'<div style="color:#e5a04b;font-size:24px">{stars(avg)}</div>'
                    f'<div class="muted">{len(reviews)} пікір</div>', unsafe_allow_html=True)
    with right:
        rows = [(f"{n} ★", sum(r["rating"] == n for r in reviews)) for n in range(5, 0, -1)]
        components.html(hbars_html(rows, ["#348b76", "#5aa58e", "#e5a04b", "#d98b5f", "#a83922"], fmt=lambda v: f"{v} пікір"),
                        height=46 * 5 + 16)
    by_car = {}
    for r in reviews:
        by_car.setdefault(f"{r['car']} ({r['plate']})", []).append(r["rating"])
    st.subheader("Көліктер рейтингі")
    st.dataframe(pd.DataFrame(sorted(([k, round(sum(v) / len(v), 2), len(v)] for k, v in by_car.items()),
                                     key=lambda x: -x[1]), columns=["Көлік", "Орташа баға", "Пікір саны"]),
                 hide_index=True, width="stretch")
    st.subheader("Барлық пікірлер")
    f1, f2 = st.columns([2, 3])
    pick = f1.segmented_control("Баға", ["Барлығы", "5", "4", "3", "2", "1"], default="Барлығы", key="rev_stars")
    q = f2.text_input("Іздеу", placeholder="көлік, клиент немесе мәтін", label_visibility="collapsed")
    shown = [r for r in reviews if (pick in (None, "Барлығы") or r["rating"] == int(pick))
             and (not q or q.lower() in f"{r['car']} {r['client']} {r['comment']}".lower())]

    def render(r):
        body = (f'<div class="card-head"><div class="avatar round" style="background:{AVATAR_COLORS[r["client_id"] % len(AVATAR_COLORS)]}">'
                f'{esc(initials(r["client"]))}</div><div class="grow"><div class="card-title">{esc(r["client"])}</div>'
                f'<div class="card-sub">{esc(r["car"])} · {day(r["created_at"])}</div></div></div>'
                f'<div style="color:#e5a04b;font-size:20px;margin-top:10px">{stars(r["rating"])}</div>'
                f'<div class="note" style="white-space:normal">{esc(r["comment"]) or "—"}</div>')
        card(f"rev{r['id']}", body, (("Өшіру", ":material/delete:",
                                       lambda: delete_dialog("reviews", "Пікір", r, r["comment"] or f"№{r['id']}")),) if is_admin() else ())

    grid(shown, render)



# ---------------------------------------------------------------- reports
def reports():
    header("Талдау", "Есептер")
    cats, cars, clients, rentals = lookup()
    today = date.today()
    catalog = {
        "Жұмыс қорытындысы": "Брондар күйлер бойынша қалай бөлінген?",
        "Брондар тізілімі": "Таңдалған кезеңде қандай брондар болды?",
        "Қаржы есебі": "Қай санат пен айда қанша табыс түсті?",
        "Автопарк жүктемесі": "Әр көлік соңғы 30 күнде неше күн жалда болды?",
        "Клиенттер тізілімі": "Қай клиенттің қанша броны және төлемі бар?",
        "Бүгінгі беру мен қайтару": "Бүгін қандай көліктерді беру не қабылдау керек?",
        "Мерзімі өткен брондар": "Қай көлік уақытында қайтарылмады немесе алынбады?",
        "Беру-қайтару журналы": "Көлік нақты қашан берілді және қайтарылды?",
        "Айыппұлдар": "Кім көлікті кеш қайтарып, қанша айыппұл төледі?",
        "Қосымша қызметтер": "Қандай қызмет қанша рет таңдалды?",
        "Пікірлер мен рейтинг": "Қай көліктің бағасы жоғары, қайсысы төмен?",
        "Техникалық қызмет": "Қай көлік қашан жөндеуде болды және шығыны қанша?",
    }
    name = st.selectbox("Есеп", list(catalog))
    st.caption(catalog[name])
    car_name = lambda i: f"{cars[i]['brand']} {cars[i]['model']} ({cars[i]['plate']})" if i in cars else str(i)
    base = [{"№": r["id"], "Көлік": car_name(r["car_id"]), "Клиент": clients.get(r["client_id"], {}).get("full_name"),
             "Басталуы": r["start_date"], "Аяқталуы": r["end_date"], "Күйі": STATUS[status_of(r)][0],
             "Сома, ₸": total(r), "Берілді": moment(r.get("picked_up_at")), "Қайтарылды": moment(r.get("returned_at"))}
            for r in rentals]
    df = pd.DataFrame(base)
    if name == "Жұмыс қорытындысы":
        df = pd.DataFrame([{"Күйі": STATUS[k][0], "Саны": sum(status_of(r) == k for r in rentals),
                            "Сома, ₸": sum(total(r) for r in rentals if status_of(r) == k)} for k in STATUS])
    elif name == "Брондар тізілімі":
        a, b = st.columns(2)
        since = a.date_input("Бастап", today - timedelta(days=60), format="DD.MM.YYYY")
        until = b.date_input("Дейін", today + timedelta(days=60), format="DD.MM.YYYY")
        df = df[(df["Басталуы"] >= since.isoformat()) & (df["Басталуы"] <= until.isoformat())] if not df.empty else df
    elif name == "Қаржы есебі":
        fin = [{"Ай": r["start_date"][:7], "Санат": cats[cars[r["car_id"]]["category_id"]]["name"], "Сома, ₸": total(r)}
               for r in rentals if r["car_id"] in cars]
        df = pd.DataFrame(fin).groupby(["Ай", "Санат"], as_index=False).sum() if fin else pd.DataFrame()
    elif name == "Автопарк жүктемесі":
        since = today - timedelta(days=30)
        rows = []
        for c in cars.values():
            busy = 0
            for r in rentals:
                if r["car_id"] == c["id"]:
                    s, e = max(date.fromisoformat(r["start_date"]), since), min(date.fromisoformat(r["end_date"]), today)
                    busy += max(0, (e - s).days)
            rows.append({"Көлік": car_name(c["id"]), "Бронь": sum(r["car_id"] == c["id"] for r in rentals),
                         "30 күнде жалда, күн": busy, "Жүктеме, %": round(busy / 30 * 100),
                         "Табыс, ₸": sum(total(r) for r in rentals if r["car_id"] == c["id"])})
        df = pd.DataFrame(rows)
    elif name == "Клиенттер тізілімі":
        df = pd.DataFrame([{"Клиент": c["full_name"], "Куәлік": c["license_number"],
                            "Бронь": sum(r["client_id"] == c["id"] for r in rentals),
                            "Сома, ₸": sum(total(r) for r in rentals if r["client_id"] == c["id"])}
                           for c in clients.values()])
    elif name == "Бүгінгі беру мен қайтару":
        df = df[(df["Басталуы"] == today.isoformat()) | (df["Аяқталуы"] == today.isoformat())] if not df.empty else df
    elif name == "Мерзімі өткен брондар":
        df = df[df["Күйі"].isin([STATUS["overdue"][0], STATUS["expired"][0]])] if not df.empty else df
    elif name == "Беру-қайтару журналы":
        df = df[df["Берілді"] != "—"] if not df.empty else df
    elif name == "Айыппұлдар":
        df = pd.DataFrame([{"№": r["id"], "Көлік": car_name(r["car_id"]), "Клиент": clients.get(r["client_id"], {}).get("full_name"),
                            "Қайтару күні": r["end_date"], "Қайтарылды": moment(r.get("returned_at")),
                            "Айыппұл, ₸": r["late_fee"]} for r in rentals if r.get("late_fee")])
    elif name == "Қосымша қызметтер":
        rows = []
        for e in api("GET", "/extras") or []:
            used = []
            for r in rentals:
                if r.get("extras_daily"):
                    names = [x["name"] for x in api("GET", f"/rentals/{r['id']}/extras", quiet=True) or []]
                    if e["name"] in names:
                        used.append(r)
            rows.append({"Қызмет": e["name"], "Бағасы, ₸/тәул.": e["daily_price"], "Брондар": len(used),
                         "Табыс, ₸": sum((date.fromisoformat(r["end_date"]) - date.fromisoformat(r["start_date"])).days
                                         * e["daily_price"] for r in used)})
        df = pd.DataFrame(rows)
    elif name == "Пікірлер мен рейтинг":
        df = pd.DataFrame([{"Күні": day(r["created_at"]), "Көлік": r["car"], "Клиент": r["client"], "Баға": r["rating"],
                            "Пікір": r["comment"]} for r in api("GET", "/reviews") or []])
    elif name == "Техникалық қызмет":
        df = pd.DataFrame([{"Көлік": car_name(m["car_id"]), "Басталуы": m["start_date"], "Аяқталуы": m["end_date"],
                            "Себебі": m["reason"], "Құны, ₸": m["cost"]} for m in api("GET", "/maintenance") or []])
    if df.empty:
        st.info("Бұл есепке дерек жоқ")
        return
    st.dataframe(df, hide_index=True, width="stretch")
    if "Сома, ₸" in df.columns:
        st.write(f"**Жиыны:** {money(df['Сома, ₸'].sum())} · жол саны: {len(df)}")
    st.download_button("CSV жүктеу", df.to_csv(index=False).encode("utf-8-sig"), icon=":material/download:",
                       file_name=f"autorent-{name}.csv", mime="text/csv")


{"Басты бет": dashboard, "QR-қабылдау": qr_desk, "Брондар": bookings, "Көліктер": cars_page, "Клиенттер": clients_page,
 "Санаттар": categories_page, "Қызметтер": extras_page, "Техқызмет": maintenance_page, "Пікірлер": reviews_page,
 "Есептер": reports}[page]()
