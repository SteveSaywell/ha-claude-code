"""Minimal stand-in for the Supervisor: app options, and API/MCP status codes."""
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/addons/self/options/config":
            with open("/data/options.json", encoding="utf-8") as file:
                self.reply(200, {"result": "ok", "data": json.load(file)})
        elif self.path == "/core/api/":
            self.reply(200, {"message": "API running."})
        elif self.path == "/core/api/mcp":
            self.reply(405, {})
        else:
            self.reply(404, {"result": "error", "message": "not in stub"})

    def reply(self, status, body):
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


ThreadingHTTPServer(("", 80), Handler).serve_forever()
