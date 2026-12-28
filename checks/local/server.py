"""A stand-in for Resend's API, for checks/local.

python3 server.py PORT. Every request must carry Authorization: Bearer
re_test, or gets a 401 with Resend's error body (a 401 named
missing_api_key without a key, a 403 invalid_api_key with another).

  POST /emails              an email sent: its id. With an Idempotency-Key
                            seen before, the same id, and nothing sent;
                            A 500 the first time for a key, or else an
                            address, that starts with "flaky".
                            A from without "@" is a 422 validation_error.
  GET  /emails?limit&after  the emails sent, newest first, in pages of
                            limit (20 by default), after the id given,
                            with has_more
  GET  /domains             a 429 rate_limit_exceeded the first time, with
                            retry-after: 1 and ratelimit headers; then the
                            domains
  GET  /sent                how many emails were sent: for the checks
"""

import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

PORT = int(sys.argv[1])
emails = []
keys = {}
once = set()


def first(what):
    if what in once:
        return False
    once.add(what)
    return True


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        sys.stderr.write((a[0] % a[1:]) + "\n")

    def send(self, status, body, headers=()):
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        for k, v in headers:
            self.send_header(k, v)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def error(self, status, name, message, headers=()):
        self.send(status, {"statusCode": status, "message": message, "name": name}, headers)

    def authorised(self):
        auth = self.headers.get("Authorization")
        if auth is None:
            self.error(401, "missing_api_key", "Missing API key in the authorization header.")
            return False
        if auth != "Bearer re_test":
            self.error(403, "invalid_api_key", "API key is invalid")
            return False
        return True

    def do_GET(self):
        if not self.authorised():
            return
        u = urlparse(self.path)
        q = parse_qs(u.query)
        if u.path == "/emails":
            limit = int(q.get("limit", ["20"])[0])
            items = list(reversed(emails))
            if "after" in q:
                ids = [e["id"] for e in items]
                items = items[ids.index(q["after"][0]) + 1:]
            self.send(200, {"object": "list", "has_more": len(items) > limit, "data": items[:limit]})
        elif u.path == "/domains":
            if first("domains"):
                self.error(429, "rate_limit_exceeded",
                           "Too many requests. You can only make 2 requests per second. See rate limit response headers for more information. Or contact support to increase rate limit.",
                           [("ratelimit-limit", "2"), ("ratelimit-remaining", "0"), ("ratelimit-reset", "1"),
                            ("retry-after", "1")])
            else:
                self.send(200, {"object": "list", "has_more": False, "data": [
                    {"id": "d91cd9bd-1176-453e-8fc1-35364d380206", "name": "example.com", "status": "verified",
                     "created_at": "2026-12-01 10:00:00.000000+00", "region": "us-east-1", "capabilities": {"sending": "enabled", "receiving": "disabled"}}]})
        elif u.path == "/sent":
            self.send(200, {"sent": len(emails)})
        else:
            self.error(404, "not_found", "The requested endpoint does not exist.")

    def do_POST(self):
        if not self.authorised():
            return
        n = int(self.headers.get("Content-Length", "0"))
        body = json.loads(self.rfile.read(n) or b"{}")
        if urlparse(self.path).path != "/emails":
            return self.error(404, "not_found", "The requested endpoint does not exist.")
        key = self.headers.get("Idempotency-Key")
        tag = key or str(body.get("to"))
        if tag.startswith("flaky") and first(tag):
            return self.error(500, "internal_server_error", "An unexpected error occurred.")
        if key in keys:
            return self.send(200, {"id": keys[key]})
        if "@" not in body.get("from", ""):
            return self.error(422, "validation_error",
                              "Invalid `from` field. The email address needs to follow the `email@example.com` or `Name <email@example.com>` format.")
        i = "e%d" % (len(emails) + 1)
        to = body.get("to")
        emails.append({"id": i, "to": to if isinstance(to, list) else [to], "from": body["from"],
                       "created_at": "2026-12-01 10:00:00.000000+00", "subject": body.get("subject"),
                       "last_event": "delivered"})
        if key is not None:
            keys[key] = i
        self.send(200, {"id": i})


ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
