# Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
# Mock provider server for the context-window test (Claude Generated). Logs each request.
import json, sys, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
LOG = sys.argv[2]
SHOW = {
    "local-numctx": (200, {"parameters": "temperature 0.7\nnum_ctx                        8192\nstop \"<|end|>\"",
                            "model_info": {"gptoss.context_length": 131072}}),
    "local-nonumctx": (200, {"model_info": {"qwen35.context_length": 65536}}),
    "err500": (500, {"error": "boom"}),
}
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def _send(self, code, obj):
        b = json.dumps(obj).encode()
        self.send_response(code); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def _log(self, extra=""):
        with open(LOG, "a") as f:
            f.write("%s %s auth=%s xapikey=%s goog=%s %s\n" % (self.command, self.path,
                    self.headers.get("Authorization"), self.headers.get("x-api-key"),
                    self.headers.get("x-goog-api-key"), extra))
    def do_POST(self):
        n = int(self.headers.get("Content-Length") or 0)
        body = json.loads(self.rfile.read(n) or b"{}")
        model = body.get("model", "")
        self._log("model=" + model)
        if self.path == "/api/show":
            if model == "slowq":
                time.sleep(1.5); return self._send(200, {"parameters": "num_ctx 8192"})
            if model == "slow":
                time.sleep(3); return self._send(200, {"parameters": "num_ctx 4096"})
            code, obj = SHOW.get(model, (404, {"error": "model not found"}))
            return self._send(code, obj)
        self._send(404, {"error": "no"})
    def do_GET(self):
        self._log()
        if self.path == "/v1/models":
            return self._send(200, {"object": "list", "data": [
                {"id": "with-ctx", "object": "model", "context_length": 32768},
                {"id": "gwdg-like", "object": "model", "created": 1, "demand": 0, "input": ["text"], "name": "x",
                 "output": ["text"], "owned_by": "x", "status": "ready"}]})
        if self.path.startswith("/gm/models/gemini-x"):
            return self._send(200, {"name": "models/gemini-x", "inputTokenLimit": 1048576, "outputTokenLimit": 65536})
        if self.path == "/an/v1/models/claude-x":
            return self._send(200, {"id": "claude-x", "type": "model", "max_input_tokens": 200000})
        self._send(404, {"error": "no"})
ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
