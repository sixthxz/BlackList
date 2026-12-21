"""Downloads this season's Mythic+ leaderboard from the Tauri API, one JSON file per dungeon, in the
shape tools/build_keys.py reads ({"response": {...}} with mapdata and challengesdata).

    python tools/fetch_leaderboard.py <output-folder>

Credentials come from the environment, never from arguments (they would show in logs):
    TAURI_API_BASEURL, TAURI_API_KEY, TAURI_API_SECRET
Optional: TAURI_REALM (default "[EN] Evermoon"; its leaderboard pool also has the Hungarian realms).
Nothing printed carries the URL, key or secret. Exit code 1 if any dungeon fails: a partial
leaderboard would give wrong scores, so the caller must not publish it.
"""
import json
import os
import random
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

RETRYABLE = {408, 429, 500, 502, 503, 504}
ATTEMPTS = 5


def config():
    base, key, secret = (os.environ.get(n) for n in ('TAURI_API_BASEURL', 'TAURI_API_KEY', 'TAURI_API_SECRET'))
    if not (base and key and secret):
        sys.exit('missing TAURI_API_BASEURL, TAURI_API_KEY or TAURI_API_SECRET')
    parts = urllib.parse.urlsplit(base)
    query = urllib.parse.parse_qsl(parts.query) + [('apikey', key)]
    url = urllib.parse.urlunsplit(parts._replace(query=urllib.parse.urlencode(query)))
    return url, secret


def call(url, secret, endpoint, params):
    body = json.dumps({'secret': secret, 'url': endpoint, 'params': params}).encode()
    for attempt in range(1, ATTEMPTS + 1):
        what = 'network'
        try:
            req = urllib.request.Request(url, data=body, headers={
                'Content-Type': 'application/x-www-form-urlencoded', 'User-Agent': 'vetted-data'})
            with urllib.request.urlopen(req, timeout=180) as r:
                data = json.loads(r.read().decode('utf-8', 'replace'))
            if isinstance(data, dict) and data.get('response') is not None:
                return data
            what = 'api error %s' % (data.get('errorcode') if isinstance(data, dict) else '?')
        except urllib.error.HTTPError as e:
            what = 'HTTP %d' % e.code
            if e.code not in RETRYABLE:
                raise RuntimeError('%s: %s' % (endpoint, what))
        except (urllib.error.URLError, TimeoutError, ValueError) as e:
            what = type(e).__name__
        print('  %s attempt %d failed (%s)' % (endpoint, attempt, what), flush=True)
        if attempt < ATTEMPTS:
            time.sleep(min(60, 2 ** attempt + random.random()))
    raise RuntimeError('%s: gave up after %d attempts' % (endpoint, ATTEMPTS))


def main(out):
    url, secret = config()
    realm = os.environ.get('TAURI_REALM') or '[EN] Evermoon'
    os.makedirs(out, exist_ok=True)
    index = call(url, secret, 'challenge-index', {'r': realm})['response']
    maps = index.get('challengemodemaps') or {}
    maps = list(maps.values()) if isinstance(maps, dict) else maps
    ids = sorted(m['challengeid'] for m in maps if m.get('challengeid', 0) > 0)
    if not ids:
        sys.exit('the challenge index has no dungeons')
    failed = 0
    for cid in ids:
        try:
            data = call(url, secret, 'challenge-leaderboard', {'r': realm, 'id': cid})
        except RuntimeError as e:
            print('dungeon %d failed: %s' % (cid, e), flush=True)
            failed += 1
            continue
        runs = data['response'].get('challengesdata') or []
        with open(os.path.join(out, '%d.json' % cid), 'w', encoding='utf-8') as f:
            json.dump(data, f, ensure_ascii=False, separators=(',', ':'))
        print('dungeon %d: %d runs' % (cid, len(runs)), flush=True)
    if failed:
        sys.exit('%d dungeon(s) failed: not publishing a partial leaderboard' % failed)


if __name__ == '__main__':
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
