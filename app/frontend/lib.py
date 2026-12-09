"""Helpers for the AutoRent Streamlit admin panel: API calls, QR images, labels."""
import io
import os
from datetime import date, datetime

import requests
import streamlit as st

BASE_URL = os.getenv("BACKEND_URL", "http://127.0.0.1:8000")
SHOWROOM_URL = os.getenv("SHOWROOM_URL", "http://127.0.0.1:8000/showroom/")
QR_PREFIX = "AR1:"

STATUS = {
    "booked": ("Күтілуде", "◷"),
    "active": ("Жалда", "●"),
    "overdue": ("Мерзімі өтті", "▲"),
    "returned": ("Қайтарылды", "✓"),
    "expired": ("Алынбады", "–"),
}

ERRORS = {
    401: "Логин немесе құпия сөз қате",
    403: "Бұл әрекет тек әкімшіге рұқсат етілген",
    404: "Жазба табылмады",
    409: "Қақтығыс",
    422: "Деректер дұрыс емес",
}


def auth():
    creds = st.session_state.get("creds")
    return (creds["login"], creds["password"]) if creds else None


def api(method, path, quiet=False, **kwargs):
    """Calls the FastAPI backend; shows a readable error and returns None on failure."""
    try:
        r = requests.request(method, BASE_URL + path, timeout=10, auth=auth(), **kwargs)
    except requests.RequestException:
        st.error("Сервер қолжетімсіз. FastAPI іске қосылғанын тексеріп, қайталаңыз.")
        return None
    if r.ok:
        return r.json() if r.content else True
    if not quiet:
        detail = ""
        try:
            body = r.json().get("detail", "")
            detail = body if isinstance(body, str) else ""
        except ValueError:
            pass
        st.error(f"{ERRORS.get(r.status_code, 'Сервер қатесі')} ({r.status_code}){': ' + detail if detail else ''}")
    return None


def is_admin():
    return st.session_state.get("user", {}).get("role") == "admin"


def money(v):
    return f"{int(v):,}".replace(",", " ") + " ₸"


def money_short(v):
    """Compact amount for metric cards: 1 659 000 -> "1,66 млн ₸"."""
    v = int(v)
    if v >= 1_000_000:
        return f"{v / 1_000_000:.2f}".replace(".", ",") + " млн ₸"
    return money(v)


def day(v):
    d = v if isinstance(v, date) else date.fromisoformat(str(v)[:10])
    return d.strftime("%d.%m.%Y")


def moment(v):
    if not v:
        return "—"
    t = datetime.fromisoformat(str(v).replace("Z", "+00:00")).astimezone()
    return t.strftime("%d.%m.%Y %H:%M")


def status_of(r, today=None):
    """Same rule as app/routers/qr.py: booked -> active -> returned (overdue/expired by date)."""
    today = today or date.today()
    end = date.fromisoformat(r["end_date"])
    if r.get("returned_at"):
        return "returned"
    if r.get("picked_up_at"):
        return "overdue" if today > end else "active"
    return "expired" if today >= end else "booked"


def status_label(code):
    text, icon = STATUS[code]
    return f"{icon} {text}"


def total(r):
    """Same as Rental.total: days x (tariff + extras) + late fee."""
    days = (date.fromisoformat(r["end_date"]) - date.fromisoformat(r["start_date"])).days
    return days * (r["daily_rate"] + r.get("extras_daily", 0)) + r.get("late_fee", 0)


def stars(n):
    n = int(round(n or 0))
    return "★" * n + "☆" * (5 - n)


def qr_png(token, box=8):
    """PNG bytes of the booking QR; it carries only "AR1:<random token>"."""
    import qrcode
    img = qrcode.make(QR_PREFIX + token, box_size=box, border=2)
    buf = io.BytesIO()
    img.save(buf, format="PNG")
    return buf.getvalue()


def decode_qr(image_bytes):
    """Reads a QR code from a photo/screenshot with OpenCV; returns its text or None."""
    try:
        import cv2
        import numpy as np
    except ImportError:
        st.warning("Суреттен оқу үшін opencv-python-headless керек. Кодты қолмен енгізуге болады.")
        return None
    img = cv2.imdecode(np.frombuffer(image_bytes, np.uint8), cv2.IMREAD_COLOR)
    if img is None:
        return None
    text, _, _ = cv2.QRCodeDetector().detectAndDecode(img)
    return text or None


def lookup():
    """All reference data in one go, as dicts by id."""
    cats = api("GET", "/categories") or []
    cars = api("GET", "/cars") or []
    clients = api("GET", "/clients") or []
    rentals = api("GET", "/rentals") or []
    return ({c["id"]: c for c in cats}, {c["id"]: c for c in cars}, {c["id"]: c for c in clients}, rentals)


def ticket_html(t):
    """Printable A5-like booking ticket (opens in the browser, Ctrl+P to print)."""
    import base64
    r, car, client = t["rental"], t["car"], t["client"]
    img = base64.b64encode(qr_png(r["qr_token"], box=6)).decode()
    return f"""<!DOCTYPE html><html><head><meta charset="utf-8"><title>Бронь №{r['id']}</title>
<style>body{{font-family:system-ui,sans-serif;max-width:560px;margin:24px auto;color:#203b3a;background:#f4f4ee}}
h1{{font-size:22px;margin:0}}h1 b{{color:#348b76}}table{{width:100%;border-collapse:collapse;margin-top:12px}}
td{{padding:6px 4px;border-bottom:1px solid #ddd}}td:first-child{{color:#555;width:45%}}
.qr{{text-align:center;margin-top:16px}}small{{color:#666}}</style></head><body>
<h1>AutoRent <b>бронь</b> №{r['id']}</h1><small>QR-код тек кездейсоқ нөмірді сақтайды</small>
<table><tr><td>Көлік</td><td>{car['brand']} {car['model']} · {car['plate']}</td></tr>
<tr><td>Клиент</td><td>{client['full_name']}</td></tr>
<tr><td>Кезең</td><td>{day(r['start_date'])} — {day(r['end_date'])} ({t['days']} тәул.)</td></tr>
<tr><td>Тариф</td><td>{money(r['daily_rate'])} / тәул.</td></tr>
<tr><td>Қосымша қызметтер</td><td>{", ".join(e["name"] for e in t.get("extras", [])) or "—"}</td></tr>
<tr><td>Айыппұл</td><td>{money(r.get('late_fee', 0))}</td></tr>
<tr><td>Жиыны</td><td><b>{money(t['total'])}</b></td></tr>
<tr><td>Берілді</td><td>{moment(r.get('picked_up_at'))}</td></tr>
<tr><td>Қайтарылды</td><td>{moment(r.get('returned_at'))}</td></tr></table>
<div class="qr"><img src="data:image/png;base64,{img}" width="220"><br><code>{QR_PREFIX}{r['qr_token']}</code></div>
</body></html>"""
