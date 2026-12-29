# Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
# Mock chat server for tool_stream_test.qml (Claude Generated): the model name selects the case.
# The stream events follow the OpenAI format and what bmoe-server 0.60.0 writes according to its
# source (prompt_progress, reasoning_content, bmoe.reset, errors inside a 200 stream); no real server
# was recorded. POST /reset clears the log, GET /log returns the chat requests and "cancel" entries (POST /api/cancel, as bmoe-server).
import json, sys, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
LOG = []

def ev(delta, finish=None, **extra):
    return dict({"choices": [{"index": 0, "delta": delta, "finish_reason": finish}]}, **extra)
def call(index, cid=None, name=None, args=None):
    c, f = {}, {}
    if index is not None: c["index"] = index
    if cid: c["id"] = cid; c["type"] = "function"
    if name: f["name"] = name
    if args is not None: f["arguments"] = args
    c["function"] = f
    return ev({"tool_calls": [c]})

# First round of each case with tool calls; the second round (a tool result is there) is ANSWER
ANSWER = [ev({"content": "It "}), ev({"content": "is "}), ev({"content": "done."}), ev({}, "stop"), "[DONE]"]
FIRST = {
    "text": [ev({"role": "assistant", "content": None}, prompt_progress={"total": 100, "cache": 20, "processed": 40, "time_ms": 5}),
             ev({"content": "Grüße "}), ev({"content": "aus 東京"}), ev({}, "stop"), "[DONE]"],
    "tool": [ev({"content": "Let me look."}), call(0, "call_a", "todo_list", ""), call(0, args='{"sta'), call(0, args='tus":"op'),
             call(0, args='en"}'), ev({}, "tool_calls"), "[DONE]"],
    "two": [call(0, "a", "todo_list", '{"status":'), call(1, "b", "todo_list", '{"sta'), call(0, args='"open"}'), call(1, args='tus":"done"}'),
            ev({}, "tool_calls"), "[DONE]"],
    "nodone": [ev({"content": "No "}), ev({"content": "end mark"})],
    "broken": [call(0, "a", "todo_list", '{"sta')],
    "error": [ev({"content": ""}), {"error": {"message": "the conversation (17001 tokens) is longer than --ctx-size (16384 tokens): start a new conversation, or load the model with a larger --ctx-size", "code": "context_full"}}, "[DONE]"],
    "reset": [ev({"content": "<tool"}), ev({"content": "A clean "}, bmoe={"reset": True}), ev({"content": "answer"}), ev({}, "stop"), "[DONE]"],
    "think": [ev({"reasoning_content": "hm"}), ev({"reasoning_content": "m"}), ev({"content": "Yes"}), ev({}, "stop"), "[DONE]"],
}

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def _send(self, code, obj):
        b = json.dumps(obj, indent=1).encode()
        self.send_response(code); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def _start(self):   # no length: the end of the connection ends the body
        self.send_response(200); self.send_header("Content-Type", "text/event-stream"); self.send_header("Connection", "close"); self.end_headers()
        self.close_connection = True
    def _write(self, raw, pause=0.02):
        self.wfile.write(raw); self.wfile.flush(); time.sleep(pause)
    def _sse(self, events, cut=False):
        self._start()
        self._write(b": keep-alive\n\n")
        raw = b"".join(b"data: " + (e if isinstance(e, str) else json.dumps(e, ensure_ascii=False)).encode() + b"\n\n" for e in events)
        if cut:   # pieces that ignore line ends and UTF-8 characters
            for i in range(0, len(raw), 37): self._write(raw[i:i + 37], 0.004)
        else:
            for part in raw.split(b"\n\n")[:-1]: self._write(part + b"\n\n")
    def do_GET(self):
        self._send(200, LOG)
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode()
        if self.path == "/api/cancel":
            if not (self.headers.get("Content-Type") or "").startswith("application/json"): return self._send(415, {})
            LOG.append("cancel"); return self._send(200, {"ok": True})
        if self.path == "/reset":
            LOG.clear(); return self._send(200, {})
        req = json.loads(body)
        LOG.append({"path": self.path, "body": req})
        model, stream = req["model"], req.get("stream")
        answered = any(m["role"] == "tool" for m in req["messages"])
        if self.path == "/api/chat":   # Ollama: NDJSON, whole tool calls
            self._start()
            lines = [{"message": {"content": "Found "}, "done": False}, {"message": {"content": "it"}, "done": False}, {"message": {"content": ""}, "done": True, "done_reason": "stop"}] if answered else \
                    [{"message": {"content": "", "tool_calls": [{"function": {"name": "todo_list", "arguments": {"status": "open"}}}, {"function": {"name": "todo_list", "arguments": {"status": "done"}}}]}, "done": False},
                     {"message": {"content": ""}, "done": True, "done_reason": "stop"}]
            for l in lines: self._write(json.dumps(l).encode() + b"\n")
            return
        if model == "refuse" and stream:
            return self._send(500, {"error": {"message": "Cannot use tools with stream"}})
        if model == "plain" or not stream:
            if model == "refuse" or answered: return self._send(200, {"choices": [{"message": {"role": "assistant", "content": "Whole"}}]})
            return self._send(200, {"choices": [{"message": {"role": "assistant", "content": "One moment", "tool_calls": [
                {"id": "x", "type": "function", "function": {"name": "todo_list", "arguments": "{\"status\":\"open\"}"}}]}}]})
        if model == "stall":
            self._start()
            self._write(b"data: " + json.dumps(ev({"content": "Begin"})).encode() + b"\n\n")
            try:
                for _ in range(100):
                    if "cancel" in LOG: return
                    self._write(b": ping\n\n", 0.05)
            except OSError: pass
            return
        self._sse(ANSWER if answered else FIRST[model.replace("cut-", "")], cut=model.startswith("cut-"))
ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
