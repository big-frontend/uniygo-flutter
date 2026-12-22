"""Run the real WebGL stage test with the assets Flutter's web test server omits."""
import functools
import http.server
import os
import pathlib
import subprocess
import threading

module = pathlib.Path(__file__).resolve().parent.parent


class Assets(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header('Access-Control-Allow-Origin', '*')
        super().end_headers()

    def log_message(self, *_):
        pass


server = http.server.ThreadingHTTPServer(
    ('127.0.0.1', 0),
    functools.partial(Assets, directory=str(module / 'build/unit_test_assets')),
)
threading.Thread(target=server.serve_forever, daemon=True).start()
env = dict(os.environ)
chrome = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
if pathlib.Path(chrome).exists():
    env.setdefault('CHROME_EXECUTABLE', chrome)
try:
    result = subprocess.run([
        'flutter', 'test', '--no-pub', '--platform', 'chrome',
        f'--dart-define=CARDLIVE_ASSET_BASE=http://127.0.0.1:{server.server_port}/',
        'test/src/stage_web_initialization_test.dart',
        'test/src/stage_actor_size_test.dart',
        'test/src/model_bounds_test.dart',
        'test/src/stage_camera_geometry_test.dart',
        'test/src/stage_entrance_test.dart',
    ], cwd=module, env=env)
finally:
    server.shutdown()
    server.server_close()
raise SystemExit(result.returncode)
