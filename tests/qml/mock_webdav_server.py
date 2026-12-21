# Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
# Mock WebDAV server for folder_write_test.qml (Claude Generated). Usage: mock_webdav_server.py PORT
import http.server, sys, json
files = {"/remote.php/dav/files/u/Notes/exists.md": b"old"}
log = []
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_HEAD(self):
        log.append(("HEAD", self.path, None))
        self.send_response(200 if self.path in files else 404); self.send_header("Content-Length","0"); self.end_headers()
    def do_PUT(self):
        n = int(self.headers.get("Content-Length", 0)); body = self.rfile.read(n)
        log.append(("PUT", self.path, self.headers.get("If-None-Match")))
        existed = self.path in files
        files[self.path] = body   # deliberately IGNORES If-None-Match (worst-case server)
        self.send_response(204 if existed else 201); self.send_header("Content-Length","0"); self.end_headers()
    def do_GET(self):
        body = json.dumps(log).encode()
        self.send_response(200); self.send_header("Content-Type","application/json"); self.send_header("Content-Length",str(len(body))); self.end_headers(); self.wfile.write(body)
http.server.HTTPServer(("127.0.0.1", int(sys.argv[1]) if len(sys.argv) > 1 else 18765), H).serve_forever()
