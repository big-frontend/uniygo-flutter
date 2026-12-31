import json
import tempfile
import threading
import unittest
from http.client import HTTPConnection
from unittest.mock import patch

import server as s


class TestInvite(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        s.DB = tmp.name + "/test.db"
        s.ORIGIN = "https://invite.example.com"
        s.init()
        srv = s.ThreadingHTTPServer(("127.0.0.1", 0), s.Handler)
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        self.addCleanup(srv.server_close)
        self.addCleanup(srv.shutdown)
        self.port = srv.server_port

    def req(self, path, status, data=None):
        conn = HTTPConnection("127.0.0.1", self.port)
        self.addCleanup(conn.close)
        conn.request("POST" if data else "GET", path, json.dumps(data) if data else None,
                     {"Content-Type": "application/json"})
        response = conn.getresponse()
        self.assertEqual(response.status, status)
        return response.read().decode()

    @patch.dict(s.os.environ, dict(WX_OFFICIAL_APP_ID="oa", WX_OFFICIAL_SECRET="secret",
                                  WX_MOBILE_APP_ID="app", IOS_TEAM_ID="test", ANDROID_SHA256="abc"))
    @patch.object(s, "ticket", return_value="testticket")
    def test_flow(self, _):
        data = dict(room="MR2#room", h="koishi.momobako.com", p=7211)
        api = "/api/invites"
        self.req(api, 400, dict(data, h="unknown"))
        self.req(api, 400, dict(data, room=""))
        token = json.loads(self.req(api, 201, data))["id"]
        self.assertRegex(token, "^[A-Za-z0-9_-]{22}$")
        self.assertEqual(json.loads(self.req(api + "/" + token, 200)), data)
        page = self.req("/i/" + token + "?from=wechat", 200)
        self.assertIn('extinfo="' + s.ORIGIN + "/i/" + token + '"', page)
        self.assertIn("/?invite=" + token, page)
        for key in ["secret", "testticket", data["room"]]:
            self.assertNotIn(key, page)
        self.assertIn("/wechat/*", self.req("/.well-known/apple-app-site-association", 200))
        self.assertIn("abc", self.req("/.well-known/assetlinks.json", 200))
        with patch("time.time", return_value=9999999999):
            self.req(api + "/" + token, 404)
            s.prune()
        self.req("/i/" + token, 404)
