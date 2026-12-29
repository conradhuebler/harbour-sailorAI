# Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
# Mock of bmoe-server for local_model_test.qml (Claude Generated). The 200 answers of /health and
# /v1/models are those read on the phone on Dec 29, 2026; /props is shortened, with n_ctx 8192
# instead of 16384. The 503 answer is a guess (llama.cpp style). POST /mode sets the /health answer
# ("ok" | "503" | "silent"), GET /requests returns the chat requests received.
import json, sys, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
STATE = {"mode": "ok"}
REQUESTS = []
MODEL = "Bienenelfe-Mini-Q6_K.gguf"
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def _send(self, code, obj, ctype="application/json"):
        b = obj if isinstance(obj, bytes) else json.dumps(obj).encode()
        self.send_response(code); self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(b))); self.end_headers()
        try: self.wfile.write(b)
        except OSError: pass
    def do_GET(self):
        if self.path == "/health":
            if STATE["mode"] == "503": return self._send(503, {"error": {"message": "Loading model", "code": 503}})
            if STATE["mode"] == "silent": time.sleep(2)
            return self._send(200, {"status": "ok"})
        if self.path == "/v1/models":
            return self._send(200, {"object": "list", "data": [{"id": MODEL, "object": "model", "owned_by": "local", "modalities": ["text"]}]})
        if self.path == "/props":
            return self._send(200, {"default_generation_settings": {"params": {"n_predict": 0}, "n_ctx": 8192}, "total_slots": 1})
        if self.path == "/requests": return self._send(200, REQUESTS)
        self._send(404, {"error": "no"})
    def do_POST(self):
        raw = self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode()
        if self.path == "/mode":
            STATE["mode"] = raw
            return self._send(200, {})
        if self.path == "/v1/chat/completions":
            REQUESTS.append({"auth": self.headers.get("Authorization"), "body": raw})
            if json.loads(raw).get("stream"):
                return self._send(200, b'data: {"choices":[{"delta":{"content":"Hello"}}]}\n\ndata: [DONE]\n\n', "text/event-stream")
            return self._send(200, {"choices": [{"message": {"role": "assistant", "content": "Hello"}}]})
        self._send(404, {"error": "no"})
ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
