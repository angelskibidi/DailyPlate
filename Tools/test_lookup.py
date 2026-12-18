"""Run Swift tests against an isolated loopback barcode service."""
import argparse
import json
import os
import subprocess
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.error import HTTPError
from urllib.parse import parse_qs, urlsplit
from urllib.request import Request, urlopen


PRODUCT = {"status": 1, "product": {"product_name": "Cereal", "serving_size": "40 g",
           "nutriments": {"energy-kcal_serving": 160, "proteins_serving": 4,
                          "fat_serving": 2, "carbohydrates_serving": 28}}}
RESPONSES = {
    "012345678905": (200, json.dumps(PRODUCT).encode()),
    "12345670": (404, b'{"status":0}'),
    "12345671": (429, b"quota exceeded"),
    "12345672": (200, b"broken json"),
    "12345673": (503, b"service unavailable"),
}


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        url = urlsplit(self.path)
        code = url.path.removeprefix("/api/v2/product/").removesuffix(".json")
        if (url.path != f"/api/v2/product/{code}.json"
                or parse_qs(url.query) != {"fields": ["product_name,serving_size,nutriments"]}
                or not self.headers.get("User-Agent", "").startswith("DailyPlate/")):
            status, body = 400, b"unexpected request"
        else:
            status, body = RESPONSES.get(code, (404, b'{"status":0}'))
        self.send_response(status)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def check_fixture(endpoint):
    for code, expected in RESPONSES.items():
        url = f"{endpoint}{code}.json?fields=product_name,serving_size,nutriments"
        request = Request(url, headers={"User-Agent": "DailyPlate/fixture-check"})
        try:
            response = urlopen(request, timeout=5)
        except HTTPError as error:
            response = error
        with response:
            actual = (response.status, response.read())
        if actual != expected:
            raise RuntimeError(f"{code}: {actual!r}")
    print(f"Verified {len(RESPONSES)} HTTP fixture responses on {endpoint}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check-fixture", action="store_true")
    args = parser.parse_args()
    with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
        thread = threading.Thread(target=server.serve_forever)
        thread.start()
        try:
            endpoint = f"http://127.0.0.1:{server.server_port}/api/v2/product/"
            check_fixture(endpoint)
            if not args.check_fixture:
                subprocess.run(["swift", "test"], check=True, cwd=Path(__file__).resolve().parents[1],
                               env={**os.environ, "DAILYPLATE_FIXTURE_URL": endpoint})
        finally:
            server.shutdown()
            thread.join()


if __name__ == "__main__":
    main()
