#!/usr/bin/env python3
"""Fetch synced (LRC) or plain lyrics from lrclib.net with smart title cleanup & local cache."""
import hashlib
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

CACHE_DIR = Path.home() / ".cache" / "lilzieus" / "lyrics"
UA = "hyprland-lilzieus/1.0 (https://github.com/lilzieusrye/hyprland-lilzieus)"

NOISE_PATTERNS = [
    r"\s*[\(\[\{][^)\]\}]*?(official|video|audio|lyric|lyrics|mv|m/v|visualizer|hd|4k|hq|live|remaster|explicit|prod\.|ft\.|feat\.|ver\.|version|topic|full|ost|karaoke|sped up|slowed)[^)\]\}]*?[\)\]\}]",
    r"\s*[-–—]\s*(official\s*(music\s*)?(video|audio|mv|lyric\s*video)|lyric\s*video|lyrics|audio|mv|m/v|topic).*$",
    r"\s+(ft\.?|feat\.?)\s+.*$",
    r"\s*#\S+",
]

PIPE_NOISE_RE = re.compile(
    r"^(official(\s+(music\s+)?(video|audio|mv|lyric\s*video|visualizer))?|mv|m/v|lyrics?(\s+video)?|audio|visualizer|hd|4k|full(\s+mv)?|topic)$",
    re.IGNORECASE,
)

LRC_TS_RE = re.compile(r"\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?\]")


def clean_text(s: str) -> str:
    s = (s or "").strip()
    s = re.sub(r"\s*-\s*Topic$", "", s, flags=re.IGNORECASE)
    if "|" in s:
        kept = [p.strip() for p in s.split("|") if p.strip() and not PIPE_NOISE_RE.match(p.strip())]
        s = " - ".join(kept)
    for pat in NOISE_PATTERNS:
        s = re.sub(pat, "", s, flags=re.IGNORECASE)
    s = re.sub(r"\s+", " ", s).strip(" -–—|")
    return s


def parse_lrc(lrc: str):
    lines = []
    for raw in (lrc or "").splitlines():
        matches = list(LRC_TS_RE.finditer(raw))
        if not matches:
            continue
        text = LRC_TS_RE.sub("", raw).strip()
        for m in matches:
            mins = int(m.group(1))
            secs = int(m.group(2))
            frac = m.group(3) or "0"
            if len(frac) == 1:
                ms = int(frac) * 100
            elif len(frac) == 2:
                ms = int(frac) * 10
            else:
                ms = int(frac[:3])
            t = round(mins * 60 + secs + ms / 1000.0, 3)
            lines.append({"t": t, "text": text if text else "♪"})
    lines.sort(key=lambda x: x["t"])
    # drop consecutive musical-note placeholders
    dedup = []
    for item in lines:
        if item["text"] == "♪" and dedup and dedup[-1]["text"] == "♪":
            continue
        dedup.append(item)
    return dedup


def parse_plain(plain: str):
    out = []
    for raw in (plain or "").splitlines():
        t = raw.strip()
        if t:
            out.append({"t": -1, "text": t})
    return out


def http_json(url: str):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=6) as resp:
        return json.loads(resp.read().decode("utf-8", errors="replace"))


def tokens(s: str):
    return set(re.findall(r"[\w\u00C0-\u024F\u1E00-\u1EFF]+", (s or "").lower()))


def score_candidate(item: dict, want_artist: str, want_title: str, dur: float) -> float:
    has_sync = bool((item.get("syncedLyrics") or "").strip())
    has_plain = bool((item.get("plainLyrics") or "").strip())
    is_inst = bool(item.get("instrumental"))
    if not (has_sync or has_plain or is_inst):
        return -100.0

    t_want = tokens(want_title)
    a_want = tokens(want_artist)
    t_got = tokens(item.get("trackName") or item.get("name") or "")
    a_got = tokens(item.get("artistName") or "")

    # Title overlap is critical
    t_overlap = len(t_want & t_got) / max(1, len(t_want)) if t_want else 0.0
    if t_want and t_overlap < 0.4:
        return -50.0

    a_overlap = len(a_want & (a_got | t_got)) / max(1, len(a_want)) if a_want else 0.5
    score = t_overlap * 40.0 + a_overlap * 25.0
    if has_sync:
        score += 45.0
    elif has_plain:
        score += 15.0

    cand_dur = item.get("duration")
    if dur > 10 and isinstance(cand_dur, (int, float)) and cand_dur > 0:
        diff = abs(float(cand_dur) - dur)
        if diff <= 3.0:
            score += 35.0
        elif diff <= 8.0:
            score += 20.0
        elif diff <= 16.0:
            score += 6.0
        elif diff > 45.0:
            score -= 25.0
    return score


def format_result(item: dict):
    synced = (item.get("syncedLyrics") or "").strip()
    plain = (item.get("plainLyrics") or "").strip()
    lrc_dur = float(item.get("duration") or 0.0)
    if synced:
        lines = parse_lrc(synced)
        if lines:
            return {
                "found": True,
                "synced": True,
                "instrumental": False,
                "artist": item.get("artistName") or "",
                "title": item.get("trackName") or "",
                "duration": lrc_dur,
                "autoOffset": 0.0,
                "lines": lines,
            }
    if item.get("instrumental"):
        return {
            "found": True,
            "synced": False,
            "instrumental": True,
            "artist": item.get("artistName") or "",
            "title": item.get("trackName") or "",
            "duration": lrc_dur,
            "autoOffset": 0.0,
            "lines": [],
        }
    if plain:
        lines = parse_plain(plain)
        if lines:
            return {
                "found": True,
                "synced": False,
                "instrumental": False,
                "artist": item.get("artistName") or "",
                "title": item.get("trackName") or "",
                "duration": lrc_dur,
                "autoOffset": 0.0,
                "lines": lines,
            }
    return None


def find_youtube_video_id(raw_artist: str, raw_title: str, dur: float):
    """Find the matching YouTube videoId by title/artist and duration (±4s)."""
    q = f"{raw_title} {raw_artist}".strip()
    if not q:
        return None
    try:
        url = "https://www.youtube.com/results?search_query=" + urllib.parse.quote(q)
        req = urllib.request.Request(
            url,
            headers={
                "User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/130.0.0.0 Safari/537.36",
                "Accept-Language": "en-US,en;q=0.9",
            },
        )
        html = urllib.request.urlopen(req, timeout=6).read().decode("utf-8", errors="replace")
        m = re.search(r"var ytInitialData\s*=\s*(\{.*?\});</script>", html)
        if not m:
            return None
        data = json.loads(m.group(1))
        cands = []

        def walk(obj):
            if isinstance(obj, dict):
                if "videoRenderer" in obj:
                    vr = obj["videoRenderer"]
                    vid = vr.get("videoId")
                    lt = (vr.get("lengthText") or {}).get("simpleText", "")
                    if vid and lt and re.match(r"^\d+:\d+(:\d+)?$", lt):
                        parts = [int(x) for x in lt.split(":")]
                        sec = parts[0] * 60 + parts[1] if len(parts) == 2 else parts[0] * 3600 + parts[1] * 60 + parts[2]
                        cands.append((vid, sec))
                for v in obj.values():
                    walk(v)
            elif isinstance(obj, list):
                for v in obj:
                    walk(v)

        walk(data)
        if not cands:
            return None
        best_vid, best_sec = min(cands[:10], key=lambda x: abs(x[1] - dur))
        if abs(best_sec - dur) <= 4.5:
            return best_vid
    except Exception:
        return None
    return None


def detect_mv_intro_offset(raw_artist: str, raw_title: str, dur: float, lrc_dur: float) -> float:
    """When YouTube MV is longer than the audio track, query SponsorBlock music_offtopic intro."""
    if dur <= 20 or lrc_dur <= 20 or (dur - lrc_dur) < 3.5:
        return 0.0
    vid = find_youtube_video_id(raw_artist, raw_title, dur)
    if not vid:
        return 0.0
    try:
        cats = urllib.parse.quote(json.dumps(["music_offtopic", "intro"]))
        sb_url = f"https://sponsor.ajay.app/api/skipSegments?videoID={vid}&categories={cats}"
        segs = http_json(sb_url)
        if not isinstance(segs, list):
            return 0.0
        # Prefer leading music_offtopic starting near 0s; fallback to leading intro
        offtopic_ends = [
            float(s["segment"][1])
            for s in segs
            if s.get("category") == "music_offtopic"
            and isinstance(s.get("segment"), list)
            and len(s["segment"]) == 2
            and float(s["segment"][0]) <= 2.5
            and 1.0 <= float(s["segment"][1]) <= dur * 0.45
        ]
        if offtopic_ends:
            return round(max(offtopic_ends), 3)
        intro_ends = [
            float(s["segment"][1])
            for s in segs
            if s.get("category") == "intro"
            and isinstance(s.get("segment"), list)
            and len(s["segment"]) == 2
            and float(s["segment"][0]) <= 2.5
            and 1.0 <= float(s["segment"][1]) <= dur * 0.45
        ]
        if intro_ends:
            return round(max(intro_ends), 3)
    except Exception:
        return 0.0
    return 0.0


def fetch_lyrics(raw_artist: str, raw_title: str, dur: float):
    # Build ordered (artist, title) guesses — handles YouTube "Channel" + "Artist - Title"
    guesses = []
    c_artist = clean_text(raw_artist)
    c_title = clean_text(raw_title)

    # Check if raw_title itself contains "Real Artist - Real Title"
    parts = re.split(r"\s+[-–—]\s+", c_title, maxsplit=1)
    if len(parts) == 2 and len(parts[0]) >= 2 and len(parts[1]) >= 2:
        guesses.append((parts[0].strip(), parts[1].strip()))
        guesses.append((parts[1].strip(), parts[0].strip()))

    if c_title:
        guesses.append((c_artist, c_title))
    if c_title and c_artist:
        guesses.append(("", c_title))

    # Deduplicate guesses
    seen = set()
    uniq_guesses = []
    for g in guesses:
        k = (g[0].lower(), g[1].lower())
        if k not in seen and g[1]:
            seen.add(k)
            uniq_guesses.append(g)

    # 1) Try /api/search for best scored synced match across guesses
    best_item = None
    best_score = -999.0

    for g_artist, g_title in uniq_guesses:
        q = f"{g_artist} {g_title}".strip() if g_artist else g_title
        try:
            url = "https://lrclib.net/api/search?q=" + urllib.parse.quote(q)
            data = http_json(url)
            if isinstance(data, list):
                for item in data[:12]:
                    sc = score_candidate(item, g_artist, g_title, dur)
                    if sc > best_score:
                        best_score = sc
                        best_item = item
            if best_score >= 95.0:
                break
        except Exception:
            continue

    if best_item and best_score >= 25.0:
        res = format_result(best_item)
        if res:
            if res.get("synced") and res.get("lines"):
                shift = detect_mv_intro_offset(raw_artist, raw_title, dur, float(res.get("duration") or 0.0))
                if shift > 0.0:
                    for ln in res["lines"]:
                        if ln.get("t", -1) >= 0:
                            ln["t"] = round(ln["t"] + shift, 3)
                    res["autoOffset"] = round(shift, 2)
            return res

    return {"found": False, "synced": False, "instrumental": False, "artist": c_artist, "title": c_title, "autoOffset": 0.0, "lines": []}


def main():
    raw_artist = sys.argv[1] if len(sys.argv) > 1 else ""
    raw_title = sys.argv[2] if len(sys.argv) > 2 else ""
    try:
        dur = float(sys.argv[3]) if len(sys.argv) > 3 else 0.0
    except ValueError:
        dur = 0.0

    if not raw_title.strip():
        print(json.dumps({"found": False, "synced": False, "instrumental": False, "artist": "", "title": "", "lines": []}))
        return

    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    cache_key = hashlib.sha1(f"v3|{raw_artist.strip().lower()}|{raw_title.strip().lower()}|{int(round(dur / 5.0))}".encode("utf-8")).hexdigest()
    cache_file = CACHE_DIR / f"{cache_key}.json"

    if cache_file.exists():
        try:
            cached = json.loads(cache_file.read_text(encoding="utf-8"))
            age = time.time() - cache_file.stat().st_mtime
            if cached.get("found") or age < 600:
                print(json.dumps(cached, ensure_ascii=False))
                return
        except Exception:
            pass

    res = fetch_lyrics(raw_artist, raw_title, dur)
    try:
        cache_file.write_text(json.dumps(res, ensure_ascii=False), encoding="utf-8")
    except Exception:
        pass
    print(json.dumps(res, ensure_ascii=False))


if __name__ == "__main__":
    main()
