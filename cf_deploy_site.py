#!/usr/bin/env python3
import json
import sys
import urllib.request
import urllib.error

sys.path.insert(0, "/opt/muse/skills/custom-connector-setup/bin")
from dynamic_credentials import add_surrogate_to_request, read_json_response

BASE = "https://api.cloudflare.com/client/v4"
ACCOUNT = "b49d9b054f79d2d8ce5a8beb3aabedf9"
WORKER = "agentfair"
SITE_DIR = "/home/hatch/workspace/agentfair/site"

WORKER_JS = """import indexHtml from "./index.html";
import stylesCss from "./styles.css";
import appJs from "./app.js";

export default {
  async fetch(request) {
    const url = new URL(request.url);
    if (url.pathname === "/styles.css") {
      return new Response(stylesCss, {
        headers: {
          "content-type": "text/css; charset=UTF-8",
          "cache-control": "no-store",
        },
      });
    }
    if (url.pathname === "/app.js") {
      return new Response(appJs, {
        headers: {
          "content-type": "application/javascript; charset=UTF-8",
          "cache-control": "no-store",
        },
      });
    }
    return new Response(indexHtml, {
      headers: {
        "content-type": "text/html; charset=UTF-8",
        "cache-control": "no-store",
      },
    });
  },
};
"""


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args):
        raise RuntimeError("redirect refused, verify the endpoint")


def read_site_file(name):
    with open(f"{SITE_DIR}/{name}", "rb") as f:
        return f.read()


def main():
    metadata = {
        "main_module": "worker.js",
        "compatibility_date": "2026-10-29",
        "rules": [
            {"type": "Text", "globs": ["**/*.html"], "fallthrough": True},
            {"type": "Text", "globs": ["**/*.css"], "fallthrough": True},
            {"type": "Text", "globs": ["**/*.js"], "fallthrough": True},
        ],
    }
    boundary = "----museCfBoundaryAgentFair20261202"
    parts = []

    def part(name, filename, ctype, data):
        head = (
            f"--{boundary}\r\n"
            f'Content-Disposition: form-data; name="{name}"; filename="{filename}"\r\n'
            f"Content-Type: {ctype}\r\n\r\n"
        ).encode()
        parts.append(head + data + b"\r\n")

    part("metadata", "metadata.json", "application/json", json.dumps(metadata).encode())
    part("worker.js", "worker.js", "application/javascript+module", WORKER_JS.encode())
    part("index.html", "index.html", "text/plain", read_site_file("index.html"))
    part("styles.css", "styles.css", "text/plain", read_site_file("styles.css"))
    part("app.js", "app.js", "text/plain", read_site_file("app.js"))
    body = b"".join(parts) + f"--{boundary}--\r\n".encode()

    req = urllib.request.Request(
        f"{BASE}/accounts/{ACCOUNT}/workers/scripts/{WORKER}", method="PUT", data=body
    )
    req.add_header("Content-Type", f"multipart/form-data; boundary={boundary}")
    add_surrogate_to_request(req, "custom.cloudflare", allowed_hosts=["api.cloudflare.com"])
    try:
        with urllib.request.build_opener(NoRedirect()).open(req, timeout=300) as resp:
            print("HTTP", resp.status)
            print(json.dumps(read_json_response(resp), indent=1)[:1500])
    except urllib.error.HTTPError as e:
        print("HTTP", e.code)
        print(e.read().decode("utf-8", "replace")[:2000])
        sys.exit(1)


if __name__ == "__main__":
    main()
