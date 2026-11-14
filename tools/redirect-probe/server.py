#!/usr/bin/env python3
"""Redirect probe for the Roku transport measurement (docs/spikes/device-checklist.md, "Redirects").

Two HTTP listeners on one host: origin A (the port given) and origin B (A + 1), so a redirect from A to B changes origin
(the port is part of the origin). The Roku spike (spike/redirects) sends GET and POST requests to A that redirect.

  A /redirect/<301|302|303|307|308>       -> <code>, Location http://<same host>:<B>/echo   (cross-origin)
  A /redirect-same/<301|302|303|307|308>  -> <code>, Location /echo on A                  (same origin)
  A or B /echo                            -> 200, JSON of what arrived

/echo reports FACTS ONLY: which listener answered, the method, whether an Authorization header and the probe's marker
header arrived (never their values), the body's length, and whether the body held the spike's synthetic marker. Nothing
real is ever sent: the spike's token and secret are fixed synthetic strings. Each request is also printed as one line.

Run on a machine on the Roku's network, on a spare port, only while measuring:
    python3 tools/redirect-probe/server.py 18080
"""
import json
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

SYNTHETIC_MARKER = "synthetic-probe-secret"
CODES = {"301", "302", "303", "307", "308"}


def make_handler(origin, other_port):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass  # one summary line per request instead (below); no URL, no header values

        def _host(self):
            host = self.headers.get("Host", "")
            return host.rsplit(":", 1)[0] if ":" in host else host

        def _body(self):
            length = int(self.headers.get("Content-Length") or 0)
            return self.rfile.read(length) if length > 0 else b""

        def _handle(self):
            body = self._body()
            parts = [p for p in self.path.split("?")[0].split("/") if p]
            if len(parts) == 2 and parts[0] in ("redirect", "redirect-same") and parts[1] in CODES and origin == "A":
                if parts[0] == "redirect":
                    location = f"http://{self._host()}:{other_port}/echo"
                else:
                    location = "/echo"
                self.send_response(int(parts[1]))
                self.send_header("Location", location)
                self.send_header("Content-Length", "0")
                self.end_headers()
                print(f"{origin} {self.command} {parts[0]}/{parts[1]} -> {parts[1]}", flush=True)
                return
            if parts == ["echo"]:
                seen = {
                    "origin": origin,
                    "method": self.command,
                    "authorization": self.headers.get("Authorization") is not None,
                    "probeHeader": self.headers.get("X-Probe") is not None,
                    "bodyLength": len(body),
                    "bodyHasMarker": SYNTHETIC_MARKER.encode() in body,
                }
                text = json.dumps(seen).encode()
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(text)))
                self.end_headers()
                self.wfile.write(text)
                print(f"{origin} echo {json.dumps(seen)}", flush=True)
                return
            self.send_response(404)
            self.send_header("Content-Length", "0")
            self.end_headers()

        do_GET = _handle
        do_POST = _handle
        do_DELETE = _handle

    return Handler


def main():
    port_a = int(sys.argv[1]) if len(sys.argv) > 1 else 18080
    port_b = port_a + 1
    servers = [
        ThreadingHTTPServer(("0.0.0.0", port_a), make_handler("A", port_b)),
        ThreadingHTTPServer(("0.0.0.0", port_b), make_handler("B", port_b)),
    ]
    for server in servers[1:]:
        threading.Thread(target=server.serve_forever, daemon=True).start()
    print(f"redirect probe: origin A on {port_a}, origin B on {port_b}", flush=True)
    servers[0].serve_forever()


if __name__ == "__main__":
    main()
