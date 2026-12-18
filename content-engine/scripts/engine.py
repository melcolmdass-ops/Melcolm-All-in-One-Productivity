#!/usr/bin/env python3
"""Melcolm content engine.

Commands (run from anywhere):
  check    Check the files and say what is still blocking a live run.
  daily    Research competitors + viral examples, update the table, write a report.
  weekly   Read the last 7 days and write mega-viral ideas, keep the top 5.
  videos   Write the 5 video scripts and fill the 5-day schedule (status: Awaiting Approval).

This tool NEVER posts anywhere. It only reads and writes files in content-engine/.
Needs only Python 3.9+ and the standard library. Live runs need ANTHROPIC_API_KEY.
"""
import argparse
import csv
import datetime as dt
import json
import os
import re
import sys
import urllib.request

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CFG_DIR = os.path.join(ROOT, "config")
DATA = os.path.join(ROOT, "data")
PROMPTS = os.path.join(ROOT, "prompts")

DAILY_COLS = ["date", "type", "platform", "link", "what_happened", "numbers", "hook",
              "why_it_worked_guess", "mac_fit_1to5", "our_version"]
WATCH_COLS = ["name", "link", "kind", "added_date", "source"]
SCHED_COLS = ["week", "day_date", "time_local", "platform", "video_id", "title", "caption",
              "tracking_link", "status"]


# ---------- small helpers ----------

def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def load_cfg():
    return json.loads(read(os.path.join(CFG_DIR, "engine.json")))


def read_csv(path):
    with open(path, newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def append_csv(path, cols, rows):
    with open(path, "a", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=cols, extrasaction="ignore")
        for r in rows:
            w.writerow({c: r.get(c, "") for c in cols})


def fill(template, **values):
    for k, v in values.items():
        template = template.replace("{" + k + "}", str(v))
    return template


def extract_json(text):
    """Take the last ```json block (or the widest {...}) from model text."""
    blocks = re.findall(r"```json\s*(.*?)```", text, flags=re.S)
    candidates = blocks[::-1] if blocks else []
    start, end = text.find("{"), text.rfind("}")
    if start != -1 and end > start:
        candidates.append(text[start:end + 1])
    for c in candidates:
        try:
            return json.loads(c)
        except json.JSONDecodeError:
            continue
    raise ValueError("The model did not return valid JSON.")


def audience_confirmed():
    return "UNCONFIRMED" not in read(os.path.join(CFG_DIR, "audience.md"))


def blockers():
    out = []
    if not audience_confirmed():
        out.append("config/audience.md still says UNCONFIRMED (core Mac user not described).")
    if not os.environ.get("ANTHROPIC_API_KEY"):
        out.append("ANTHROPIC_API_KEY is not set (needed for live runs).")
    return out


# ---------- the model call (the only network call; tests replace it) ----------

def call_model(prompt, cfg, use_search=True):
    key = os.environ["ANTHROPIC_API_KEY"]
    messages = [{"role": "user", "content": prompt}]
    body = {"model": cfg["model"], "max_tokens": cfg["max_tokens"], "messages": messages}
    if use_search:
        body["tools"] = [{"type": cfg["web_search_tool_type"], "name": "web_search",
                          "max_uses": cfg["max_web_searches"]}]
    text = ""
    for _ in range(5):  # a long search turn can pause; continue it a few times
        req = urllib.request.Request(
            "https://api.anthropic.com/v1/messages", data=json.dumps(body).encode(),
            headers={"x-api-key": key, "anthropic-version": "2023-06-01",
                     "content-type": "application/json"})
        with urllib.request.urlopen(req, timeout=600) as r:
            resp = json.loads(r.read())
        text += "".join(b.get("text", "") for b in resp["content"] if b["type"] == "text")
        if resp.get("stop_reason") != "pause_turn":
            return text
        messages.append({"role": "assistant", "content": resp["content"]})
    return text


def ask(prompt, cfg, use_search=True):
    return extract_json(call_model(prompt, cfg, use_search))


# ---------- commands ----------

def cmd_check(args):
    ok = True
    for name, cols in (("daily_research.csv", DAILY_COLS), ("watchlist.csv", WATCH_COLS),
                       ("schedule.csv", SCHED_COLS)):
        with open(os.path.join(DATA, name), newline="", encoding="utf-8") as f:
            header = next(csv.reader(f), [])
        if header != cols:
            ok = False
            print(f"FAIL  data/{name}: columns are wrong.\n      expected {cols}\n      found    {header}")
        else:
            print(f"ok    data/{name}")
    for r in read_csv(os.path.join(DATA, "schedule.csv")):
        if r["status"] not in ("Awaiting Approval", "Approved", "Posted", "Skipped"):
            ok = False
            print(f"FAIL  schedule row {r['video_id']}/{r['platform']}: bad status {r['status']!r}")
    for b in blockers():
        print("BLOCKED  " + b)
    print("Files OK." if ok else "Files have problems.")
    return 0 if ok else 1


def cmd_daily(args):
    cfg = load_cfg()
    today = args.date or dt.date.today().isoformat()
    if not args.dry_run and blockers():
        print("Cannot run live:\n  " + "\n  ".join(blockers()))
        return 2
    table = read_csv(os.path.join(DATA, "daily_research.csv"))
    seen = {r["link"] for r in table}
    lo, hi = cfg["viral_examples_per_day"]
    prompt = fill(read(os.path.join(PROMPTS, "daily.md")),
                  min_rows=lo, max_rows=hi,
                  audience=read(os.path.join(CFG_DIR, "audience.md")),
                  competitors=read(os.path.join(CFG_DIR, "competitors.csv")),
                  watchlist=read(os.path.join(DATA, "watchlist.csv")),
                  seen="\n".join(sorted(seen)[-300:]) or "(none yet)")
    if args.dry_run:
        print(prompt)
        return 0
    out = ask(prompt, cfg)
    rows = [r for r in out.get("rows", []) if r.get("link") and r["link"] not in seen]
    for r in rows:
        r["date"] = today
    append_csv(os.path.join(DATA, "daily_research.csv"), DAILY_COLS, rows)
    known = {w["link"] for w in read_csv(os.path.join(DATA, "watchlist.csv"))}
    new_w = [dict(w, added_date=today) for w in out.get("new_watchlist", [])
             if w.get("link") and w["link"] not in known]
    append_csv(os.path.join(DATA, "watchlist.csv"), WATCH_COLS, new_w)
    viral = sum(1 for r in rows if r.get("type") == "Viral example")
    note = ""
    if not lo <= viral <= hi:
        note = f"\n\n> Note: found {viral} viral examples (goal is {lo} to {hi}). Not padded with guesses.\n"
    write(os.path.join(DATA, "reports", f"{today}.md"),
          f"# Daily report {today}\n\n{out.get('report_md', '')}{note}\n")
    print(f"Added {len(rows)} rows, {len(new_w)} watch-list entries. Report: data/reports/{today}.md")
    return 0


def iso_week(d):
    y, w, _ = d.isocalendar()
    return f"{y}-W{w:02d}"


def cmd_weekly(args):
    cfg = load_cfg()
    today = dt.date.fromisoformat(args.date) if args.date else dt.date.today()
    week = iso_week(today)
    if not args.dry_run and blockers():
        print("Cannot run live:\n  " + "\n  ".join(blockers()))
        return 2
    since = (today - dt.timedelta(days=7)).isoformat()
    rows = [r for r in read_csv(os.path.join(DATA, "daily_research.csv")) if r["date"] >= since]
    reports = []
    rdir = os.path.join(DATA, "reports")
    for name in sorted(os.listdir(rdir))[-7:]:
        if name.endswith(".md"):
            reports.append(read(os.path.join(rdir, name)))
    prompt = fill(read(os.path.join(PROMPTS, "weekly_ideas.md")),
                  audience=read(os.path.join(CFG_DIR, "audience.md")),
                  research=json.dumps(rows, indent=0),
                  reports="\n\n".join(reports) or "(no reports yet)")
    if args.dry_run:
        print(prompt)
        return 0
    out = ask(prompt, cfg, use_search=False)
    ideas = out.get("ideas", [])
    for i in ideas:
        i["total"] = int(i.get("viral_power_1to5", 0)) + int(i.get("mac_fit_1to5", 0))
    keep = [i for i in ideas if int(i.get("mac_fit_1to5", 0)) >= cfg["min_mac_fit_for_video"]]
    keep.sort(key=lambda i: i["total"], reverse=True)
    keep = keep[:cfg["videos_per_week"]]
    for n, i in enumerate(keep, 1):
        i["video_id"] = f"{week}-v{n}"
    result = {"week": week, "patterns": out.get("patterns", []), "top": keep, "all": ideas}
    write(os.path.join(DATA, "ideas", f"{week}.json"), json.dumps(result, indent=2))
    md = [f"# Weekly ideas {week}", "", "## Patterns"] + [f"- {p}" for p in result["patterns"]]
    md += ["", f"## Top {len(keep)} (need your approval)"]
    for i in keep:
        md += ["", f"### {i['video_id']}: {i['title']}", f"- Hook: {i['hook']}",
               f"- Why it should work: {i['why_it_should_work']}",
               f"- Scores: viral {i['viral_power_1to5']}, Mac fit {i['mac_fit_1to5']}"]
    if len(keep) < cfg["videos_per_week"]:
        md += ["", f"> Only {len(keep)} ideas passed the Mac-fit bar of {cfg['min_mac_fit_for_video']}. Not padded."]
    write(os.path.join(DATA, "ideas", f"{week}.md"), "\n".join(md) + "\n")
    print(f"Kept {len(keep)} ideas. See data/ideas/{week}.md")
    return 0


def build_schedule(week, start, videos, cfg):
    """One video per day, same video on every platform. Always 'Awaiting Approval'."""
    rows = []
    for n, v in enumerate(videos):
        day = (start + dt.timedelta(days=n)).isoformat()
        for p in cfg["platforms"]:
            link = ""
            if cfg["tracking_link_base"]:
                link = f"{cfg['tracking_link_base']}?utm_source={p.lower()}&utm_campaign={v['video_id']}"
            rows.append({"week": week, "day_date": day, "time_local": cfg["post_times_local"][p],
                         "platform": p, "video_id": v["video_id"], "title": v["video_title"],
                         "caption": v["captions"].get(p, ""), "tracking_link": link,
                         "status": "Awaiting Approval"})
    return rows


def cmd_videos(args):
    cfg = load_cfg()
    today = dt.date.fromisoformat(args.date) if args.date else dt.date.today()
    week = iso_week(today)
    ideas_path = os.path.join(DATA, "ideas", f"{week}.json")
    if not os.path.exists(ideas_path):
        print(f"No ideas file for {week}. Run: engine.py weekly")
        return 2
    if not args.dry_run and blockers():
        print("Cannot run live:\n  " + "\n  ".join(blockers()))
        return 2
    top = json.load(open(ideas_path, encoding="utf-8"))["top"]
    audience = read(os.path.join(CFG_DIR, "audience.md"))
    if args.dry_run:
        for i in top:
            print(fill(read(os.path.join(PROMPTS, "video_plan.md")), audience=audience,
                       idea=json.dumps(i, indent=2)))
        return 0
    videos = []
    for i in top:
        v = ask(fill(read(os.path.join(PROMPTS, "video_plan.md")), audience=audience,
                     idea=json.dumps(i, indent=2)), cfg, use_search=False)
        v["video_id"] = i["video_id"]
        videos.append(v)
        write(os.path.join(DATA, "videos", week, f"{i['video_id']}.json"), json.dumps(v, indent=2))
    start = dt.date.fromisoformat(args.start) if args.start else today + dt.timedelta(days=1)
    existing = {(r["video_id"], r["platform"]) for r in read_csv(os.path.join(DATA, "schedule.csv"))}
    new = [r for r in build_schedule(week, start, videos, cfg)
           if (r["video_id"], r["platform"]) not in existing]
    append_csv(os.path.join(DATA, "schedule.csv"), SCHED_COLS, new)
    print(f"Wrote {len(videos)} scripts and {len(new)} schedule rows (all Awaiting Approval).")
    return 0


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    for name, fn in (("check", cmd_check), ("daily", cmd_daily), ("weekly", cmd_weekly),
                     ("videos", cmd_videos)):
        s = sub.add_parser(name)
        s.set_defaults(fn=fn)
        if name != "check":
            s.add_argument("--date", help="YYYY-MM-DD, default today")
            s.add_argument("--dry-run", action="store_true", help="print the prompt, call nothing")
        if name == "videos":
            s.add_argument("--start", help="first posting day YYYY-MM-DD, default tomorrow")
    args = p.parse_args()
    sys.exit(args.fn(args))


if __name__ == "__main__":
    main()
