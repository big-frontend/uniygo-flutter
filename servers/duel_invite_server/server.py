"""UniYGOPro invite service. Run behind a TLS reverse proxy."""
import hashlib
import html
import json
import os
import re
import secrets
import sqlite3
import threading
import time
from contextlib import closing
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlencode, urlsplit
from urllib.request import urlopen

env = os.environ.get
DB = env("INVITE_DB", "invites.sqlite3")
TTL = int(env("INVITE_TTL", "1800"))
ORIGIN = env("INVITE_ORIGIN", "").rstrip("/")
SERVERS = {
    ("koishi.momobako.com", 7211): "Koishi",
    ("koishi.momobako.com", 1408): "408",
    ("121.4.34.71", 7911): "1103",
    ("ws.ocg1103nexus.com", 443): "1103",
    ("s1.ygo233.com", 233): "233",
    ("tiramisu.moenext.com", 7912): "MyCard",
}


def init():
    with closing(sqlite3.connect(DB)) as db:
        db.executescript("""
        CREATE TABLE IF NOT EXISTS invites(id TEXT PRIMARY KEY, data TEXT, expires INTEGER);
        CREATE INDEX IF NOT EXISTS expiration ON invites(expires);
        """)


def prune():
    with closing(sqlite3.connect(DB)) as db, db:
        db.execute("DELETE FROM invites WHERE expires <= ?", (time.time(),))


def valid(data):
    if not isinstance(data, dict) or set(data) != {"room", "h", "p"}:
        return False
    room = data["room"]
    return (type(data["p"]) is int and isinstance(data["h"], str)
            and (data["h"], data["p"]) in SERVERS
            and isinstance(room, str) and room.isprintable()
            and room == room.strip() and 0 < len(room) <= 64)


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass  # URLs contain bearer tokens.

    def send(self, status, obj):
        page = isinstance(obj, str)
        body = (obj if page else json.dumps(obj)).encode()
        self.send_response(status)
        self.send_header("Content-Type", "text/html; charset=utf-8" if page else "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        if self.path != "/api/invites":
            return self.send(404, {})
        if self.headers.get_content_type() != "application/json":
            return self.send(415, {})
        try:
            n = int(self.headers.get("Content-Length", "0"))
            if not 0 < n <= 2048:
                return self.send(413, {})
            data = json.loads(self.rfile.read(n))
            if not valid(data):
                return self.send(400, {})
        except (ValueError, RecursionError):
            return self.send(400, {})
        token = secrets.token_urlsafe(16)
        with closing(sqlite3.connect(DB)) as db, db:
            db.execute("INSERT INTO invites VALUES (?,?,?)",
                       (token, json.dumps(data), int(time.time()) + TTL))
        self.send(201, {"id": token})

    def do_GET(self):
        path = urlsplit(self.path).path
        if path == "/.well-known/assetlinks.json" and env("ANDROID_SHA256"):
            return self.send(200, [{"relation": ["delegate_permission/common.handle_all_urls"],
                                    "target": {"namespace": "android_app",
                                               "package_name": "com.e.uniygopro",
                                               "sha256_cert_fingerprints": env("ANDROID_SHA256").split(",")}}])
        if path == "/.well-known/apple-app-site-association" and env("IOS_TEAM_ID"):
            return self.send(200, {"applinks": {"apps": [], "details": [
                {"appID": env("IOS_TEAM_ID") + ".com.e.uniygopro", "paths": ["/i/*", "/wechat/*"]}]}})
        match = re.fullmatch(r"/(api/invites|i)/([a-zA-Z0-9_-]{22})", path)
        if not match:
            return self.send(404, {})
        kind, token = match.groups()
        with closing(sqlite3.connect(DB)) as db:
            row = db.execute("SELECT data FROM invites WHERE id=? AND expires>?",
                             (token, time.time())).fetchone()
        if not row:
            return self.send(404, {} if kind != "i" else
                             '<meta charset="utf-8"><h2>邀请已失效，请房主重新分享。</h2>')
        data = json.loads(row[0])
        if kind != "i":
            return self.send(200, data)
        self.send(200, landing(token, data, self.path))

_lock = threading.Lock()
_ticket = None
_until = 0


def wechat_api(path, **params):
    url = "https://api.weixin.qq.com/cgi-bin/" + path + "?" + urlencode(params)
    with urlopen(url, timeout=3) as response:
        return json.load(response)


def ticket(appid, secret):
    global _until, _ticket
    with _lock:
        if _until <= time.time():
            access = wechat_api("token", grant_type="client_credential", appid=appid, secret=secret)
            data = wechat_api("ticket/getticket", access_token=access["access_token"], type="jsapi")
            _ticket = data["ticket"]
            _until = time.time() + min(access["expires_in"], data["expires_in"]) - 300
        return _ticket


def wx_config(url):
    appid, secret = env("WX_OFFICIAL_APP_ID"), env("WX_OFFICIAL_SECRET")
    if not (appid and secret and env("WX_MOBILE_APP_ID")):
        return None
    nonce, stamp = secrets.token_hex(16), int(time.time())
    try:
        value = ticket(appid, secret)
    except (OSError, KeyError, ValueError, TypeError):
        return None
    raw = f"jsapi_ticket={value}&noncestr={nonce}&timestamp={stamp}&url={url}"
    return dict(appId=appid, timestamp=stamp, nonceStr=nonce,
                signature=hashlib.sha1(raw.encode()).hexdigest(),
                jsApiList=["checkJsApi"], openTagList=["wx-open-launch-app"])


def landing(token, data, path):
    label = SERVERS[data["h"], data["p"]]
    link = ORIGIN + "/i/" + token
    options = wx_config(ORIGIN + path)
    launch = ""
    if options:
        app = html.escape(env("WX_MOBILE_APP_ID"))
        launch = f"""
        <wx-open-launch-app id="open" appid="{app}" extinfo="{html.escape(link)}">
          <script type="text/wxtag-template">
          <button style="width:100%;height:52px;border:0;border-radius:14px;background:#53eada;color:#062532;font:bold 17px sans-serif">打开 UniYGOPro 加入房间</button>
          </script>
        </wx-open-launch-app>
        <script src="https://res.wx.qq.com/open/js/jweixin-1.6.0.js"></script>
        <script>
        const launch = document.getElementById('open');
        launch.addEventListener('error',()=>launch.hidden=true);
        if(window.wx && /MicroMessenger/i.test(navigator.userAgent)){{
          wx.error(()=>launch.hidden=true);
          wx.config({json.dumps(options).replace('<', '&lt;')});
        }}else launch.hidden=true;
        </script>"""
    web = (f'<a href="/?invite={token}">通过网页版加入</a>' if label != "233"
           else '<p>233 服仅支持客户端，请在系统浏览器打开本邀请。</p>')
    download = env("APP_DOWNLOAD_URL", "")
    install = f'<a href="{html.escape(download)}">下载客户端</a>' if download.startswith("https://") else ""
    return f"""<!doctype html><html lang="zh-CN"><meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <title>UniYGOPro · {label} 好友对战邀请</title>
    <style>
    body{{background:radial-gradient(ellipse at top,#113c50,#06121e 70%);margin:0;
    display:grid;place-items:center;min-height:100svh;font:16px system-ui;color:#edf7ff;text-align:center}}
    main{{width:min(80vw,360px);padding:36px 6vw;border:1px solid #235267;border-radius:26px;background:#091c2baa}}
    strong{{letter-spacing:3px;color:#53eada}}h1{{margin:28px 0 6px}}p{{color:#adc7d7;line-height:1.6}}
    a{{display:block;color:#65ecdf;border:1px solid #388083;text-decoration:none;padding:14px;border-radius:14px;margin:14px 0}}
    small{{color:#97afc1}}wx-open-launch-app:not([hidden]){{display:block}}
    </style><main><strong>UniYGOPro</strong><h1>好友邀请你决斗</h1>
    <p>{label} · 好友房间</p>{launch}{web}{install}
    <small>若无法打开客户端，请在系统浏览器打开此链接。</small></main></html>"""


if __name__ == "__main__":
    if not re.fullmatch(r"https://[a-zA-Z0-9.-]+(:[0-9]+)?", ORIGIN) or TTL <= 0:
        raise SystemExit("Set INVITE_ORIGIN to your HTTPS origin and a positive INVITE_TTL")
    init()

    def cleanup():
        while True:
            prune()
            time.sleep(60)

    threading.Thread(target=cleanup, daemon=True).start()
    ThreadingHTTPServer(("127.0.0.1", int(env("PORT", "8090"))), Handler).serve_forever()
