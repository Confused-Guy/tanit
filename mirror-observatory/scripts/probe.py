#!/usr/bin/env python3
"""Mirror Observatory data source.

  probe.py full   -> fetch archlinux.org mirror status (cached, max once per 10 min),
                     rank, score breakdown, what-if projections, Africa board, history
  probe.py local  -> hit the mirror directly: lastsync age, latency, TLS expiry

Prints a single JSON object on stdout. Never raises; errors go in "error".
"""
import json, os, socket, ssl, sys, time, urllib.request
from datetime import datetime

def _host():
    # Priority: $MO_HOST, then ~/.config/mirror-observatory/host, then the default mirror.
    if os.environ.get("MO_HOST"):
        return os.environ["MO_HOST"].strip()
    try:
        with open(os.path.expanduser("~/.config/mirror-observatory/host")) as f:
            return f.read().strip() or "mirror.safiabidi.com"
    except OSError:
        return "mirror.safiabidi.com"


HOST = _host()
STATUS_URL = "https://archlinux.org/mirrors/status/json/"
STATE = os.path.expanduser("~/.local/state/mirror-observatory")
CACHE = os.path.join(STATE, "status.json")
HIST = os.path.join(STATE, "history.jsonl")
AFRICA = set("TN MA DZ EG LY SD ZA KE NG GH ET TZ UG MU SN CI CM AO NA ZW ZM MZ RW BW MG RE".split())
UA = {"User-Agent": "mirror-observatory/1.0 (+https://%s)" % HOST}

os.makedirs(STATE, exist_ok=True)


def iso(s):
    return datetime.fromisoformat(s.replace("Z", "+00:00")).timestamp() if s else None


def get(url, timeout=15):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def score_of(delay_s, davg, dstd, comp):
    # archweb's formula: (delay hours + avg duration + duration stddev) / completion
    if not comp:
        return None
    return (delay_s / 3600 + (davg or 0) + (dstd or 0)) / comp


def full():
    fresh = os.path.exists(CACHE) and time.time() - os.path.getmtime(CACHE) < 600
    if not fresh:
        try:
            raw = get(STATUS_URL, 25)
            json.loads(raw)
            with open(CACHE, "wb") as f:
                f.write(raw)
        except Exception as e:  # fall back to stale cache
            if not os.path.exists(CACHE):
                return {"error": "status fetch failed: %s" % e}
    with open(CACHE) as f:
        d = json.load(f)

    urls = d["urls"]
    me = next((u for u in urls if HOST in u["url"] and u["protocol"] == "https"), None)
    if not me:
        return {"error": "%s not found in mirror status" % HOST}

    https = sorted((u for u in urls if u["protocol"] == "https" and u["score"] is not None),
                   key=lambda u: u["score"])
    others = [u["score"] for u in https if u is not me]
    rank = next((i + 1 for i, u in enumerate(https) if u is me), None)

    def rank_for(s):
        return 1 + sum(1 for x in others if x < s)

    delay = me["delay"] or 0
    davg, dstd, comp = me["duration_avg"] or 0, me["duration_stddev"] or 0, me["completion_pct"] or 0
    parts = {"delay": delay / 3600, "duration": davg, "jitter": dstd}

    whatif = []
    for mins in (60, 30, 15):
        s = score_of(mins * 60, davg, dstd, comp)
        whatif.append({"minutes": mins, "score": s, "rank": rank_for(s)})

    seen = {}
    for u in https:
        if u["country_code"] in AFRICA:
            h = u["url"].split("/")[2]
            if h not in seen:
                seen[h] = {"host": h, "cc": u["country_code"], "score": u["score"],
                           "me": HOST in h, "delay": u["delay"]}
    africa = list(seen.values())
    arank = next((i + 1 for i, a in enumerate(africa) if a["me"]), None)

    # history: one sample per archweb check
    hist = []
    if os.path.exists(HIST):
        with open(HIST) as f:
            hist = [json.loads(l) for l in f if l.strip()]
    if not hist or hist[-1]["check"] != d["last_check"]:
        hist.append({"check": d["last_check"], "t": iso(d["last_check"]),
                     "score": me["score"], "delay": delay, "rank": rank})
        hist = hist[-288:]
        with open(HIST, "w") as f:
            f.writelines(json.dumps(h) + "\n" for h in hist)

    return {
        "host": HOST, "country": me["country"], "cc": me["country_code"],
        "details": me["details"],
        "lastCheck": iso(d["last_check"]), "checkEvery": d["check_frequency"],
        "score": me["score"], "delay": delay, "completion": comp,
        "durationAvg": davg, "durationStd": dstd,
        "lastSync": iso(me["last_sync"]), "isos": me["isos"], "ipv6": me["ipv6"],
        "rank": rank, "total": len(https),
        "best": https[0]["score"], "median": https[len(https) // 2]["score"],
        "parts": parts, "whatif": whatif,
        "africa": africa, "africaRank": arank,
        "history": [{"t": h["t"], "score": h["score"], "delay": h["delay"]} for h in hist[-96:]],
    }


def local():
    out = {"host": HOST}
    try:
        t0 = time.monotonic()
        body = get("https://%s/lastsync" % HOST, 10)
        out["latencyMs"] = round((time.monotonic() - t0) * 1000)
        out["lastSyncLocal"] = int(body.strip())
        out["up"] = True
    except Exception as e:
        out["up"] = False
        out["error"] = str(e)
    try:
        ctx = ssl.create_default_context()
        with socket.create_connection((HOST, 443), timeout=8) as s:
            with ctx.wrap_socket(s, server_hostname=HOST) as t:
                na = t.getpeercert()["notAfter"]
        exp = ssl.cert_time_to_seconds(na)
        out["certExpires"] = exp
        out["certDays"] = (exp - time.time()) / 86400
    except Exception as e:
        out["certError"] = str(e)
        out["certDays"] = -1
    return out


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "full"
    try:
        res = full() if mode == "full" else local()
    except Exception as e:
        res = {"error": repr(e)}
    res["mode"], res["now"] = mode, time.time()
    print(json.dumps(res))
