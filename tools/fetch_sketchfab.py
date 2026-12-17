#!/usr/bin/env python3
"""Download the Sketchfab models this project uses (GLB), with license checks.

Run from the repository root:  python3 tools/fetch_sketchfab.py
Auth: either SKETCHFAB_TOKEN in the environment, or a network secret that adds
"Authorization: Token ..." for api.sketchfab.com. Only CC0 and CC-BY models are
accepted. Credits are written to assets/sketchfab/CREDITS.md; CC-BY requires
showing them in the game's credits screen.
"""
import json
import os
import pathlib
import sys
import time
import urllib.error
import urllib.request

API = "https://api.sketchfab.com/v3"
ROOT = pathlib.Path(__file__).resolve().parent.parent / "assets" / "sketchfab"
ALLOWED = {"cc0", "by"}  # license slugs we accept

# folder name -> Sketchfab model uid
MODELS = json.loads((pathlib.Path(__file__).parent / "sketchfab_models.json").read_text())


def request(url, auth=True, tries=6):
    """GET with a project User-Agent; waits and retries when Sketchfab rate-limits (429)."""
    for attempt in range(tries):
        try:
            return _open(url, auth)
        except urllib.error.HTTPError as e:
            if e.code != 429 or attempt == tries - 1:
                raise
            wait = int(e.headers.get("Retry-After") or 30 * (attempt + 1))
            print(f"rate limited, waiting {wait}s", file=sys.stderr)
            time.sleep(wait)


def _open(url, auth):
    headers = {"User-Agent": "ww2-campaign-demo-asset-fetch/1.0"}
    token = os.environ.get("SKETCHFAB_TOKEN")
    if auth and token:
        headers["Authorization"] = f"Token {token}"
    return urllib.request.urlopen(urllib.request.Request(url, headers=headers))


def main():
    credits = ["# Sketchfab assets", "", "Licensed CC-BY 4.0 unless marked CC0.", ""]
    for name, uid in MODELS.items():
        info = json.load(request(f"{API}/models/{uid}"))
        lic = (info.get("license") or {}).get("slug", "?")
        if lic not in ALLOWED:
            print(f"SKIP {name}: license {lic}", file=sys.stderr)
            continue
        dest = ROOT / name / f"{name}.glb"
        if not dest.exists():
            dl = json.load(request(f"{API}/models/{uid}/download"))
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(request(dl["glb"]["url"], auth=False).read())
        author = info["user"]["displayName"]
        credits.append(
            f"- \"{info['name']}\" by {author} ({info['user']['profileUrl']}), "
            f"{'CC0' if lic == 'cc0' else 'CC-BY 4.0'}: {info['viewerUrl']}"
        )
        print("ok", name, lic, info.get("faceCount"), "faces")
    ROOT.mkdir(parents=True, exist_ok=True)
    (ROOT / "CREDITS.md").write_text("\n".join(credits) + "\n")


if __name__ == "__main__":
    main()
