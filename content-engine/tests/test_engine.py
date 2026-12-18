import csv, datetime as dt, json, os, shutil, sys, tempfile, unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "scripts"))
import engine  # noqa: E402

DAILY = {"rows": [
    {"type": "Viral example", "platform": "TikTok", "link": f"https://x.test/{i}",
     "what_happened": "w", "numbers": "not visible", "hook": "h", "why_it_worked_guess": "g",
     "mac_fit_1to5": 4, "our_version": "o"} for i in range(6)] + [
    {"type": "Viral example", "platform": "X", "link": "", "mac_fit_1to5": 5}],
    "new_watchlist": [{"name": "A", "link": "https://a.test", "kind": "Creator", "source": "s"}],
    "report_md": "## Competitors today\nnothing"}


def idea(n, viral, fit):
    return {"title": f"t{n}", "hook": "h", "story_beats": ["a"] * 5, "why_it_should_work": "w",
            "inspired_by": [], "viral_power_1to5": viral, "mac_fit_1to5": fit}


IDEAS = {"patterns": ["p"], "ideas": [idea(1, 5, 5), idea(2, 4, 5), idea(3, 5, 2), idea(4, 3, 4),
                                      idea(5, 4, 4), idea(6, 2, 4), idea(7, 3, 5)]}
VIDEO = {"video_title": "V", "length_seconds": 30, "hook_first_3s": "h", "voiceover": "v",
         "on_screen_text": [], "shot_list": [], "cta": "Get Melcolm, link in bio",
         "captions": {"TikTok": "t", "Instagram": "i", "YouTube": "y", "X": "x"}}


class Engine(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        for d in ("config", "data", "prompts"):
            shutil.copytree(os.path.join(engine.ROOT, d), os.path.join(self.tmp, d))
        self.patches = [mock.patch.object(engine, "ROOT", self.tmp),
                        mock.patch.object(engine, "CFG_DIR", os.path.join(self.tmp, "config")),
                        mock.patch.object(engine, "DATA", os.path.join(self.tmp, "data")),
                        mock.patch.object(engine, "PROMPTS", os.path.join(self.tmp, "prompts")),
                        mock.patch.dict(os.environ, {"ANTHROPIC_API_KEY": "k"})]
        for p in self.patches:
            p.start()
        a = os.path.join(self.tmp, "config", "audience.md")
        open(a, "w").write("A confirmed audience.")

    def tearDown(self):
        for p in self.patches:
            p.stop()
        shutil.rmtree(self.tmp)

    def args(self, **kw):
        return type("A", (), dict(date="2026-12-18", dry_run=False, start=None, **kw))()

    def run_cmd(self, fn, reply):
        text = "```json\n" + json.dumps(reply) + "\n```"
        with mock.patch.object(engine, "call_model", return_value=text):
            return fn(self.args())

    def rows(self, name):
        return engine.read_csv(os.path.join(engine.DATA, name))

    def test_blocked_without_audience(self):
        open(os.path.join(engine.CFG_DIR, "audience.md"), "w").write("UNCONFIRMED")
        with mock.patch.object(engine, "call_model") as m:
            self.assertEqual(engine.cmd_daily(self.args()), 2)
            m.assert_not_called()

    def test_daily_dedupes_and_skips_rows_without_links(self):
        self.assertEqual(self.run_cmd(engine.cmd_daily, DAILY), 0)
        self.assertEqual(len(self.rows("daily_research.csv")), 6)
        self.assertEqual(len(self.rows("watchlist.csv")), 1)
        self.run_cmd(engine.cmd_daily, DAILY)  # second run adds nothing new
        self.assertEqual(len(self.rows("daily_research.csv")), 6)
        self.assertTrue(os.path.exists(os.path.join(engine.DATA, "reports", "2026-12-18.md")))

    def test_weekly_keeps_top_five_with_good_fit(self):
        self.assertEqual(self.run_cmd(engine.cmd_weekly, IDEAS), 0)
        res = json.load(open(os.path.join(engine.DATA, "ideas", "2026-W51.json")))
        self.assertEqual(len(res["top"]), 5)
        self.assertTrue(all(i["mac_fit_1to5"] >= 4 for i in res["top"]))
        self.assertNotIn("t3", [i["title"] for i in res["top"]])  # fit 2 is dropped

    def test_videos_fill_schedule_as_awaiting_approval(self):
        self.run_cmd(engine.cmd_weekly, IDEAS)
        self.assertEqual(self.run_cmd(engine.cmd_videos, VIDEO), 0)
        sched = self.rows("schedule.csv")
        self.assertEqual(len(sched), 20)  # 5 days x 4 platforms
        self.assertEqual({r["status"] for r in sched}, {"Awaiting Approval"})
        self.assertEqual({r["platform"] for r in sched}, {"TikTok", "Instagram", "YouTube", "X"})
        self.assertEqual(len({r["day_date"] for r in sched}), 5)
        self.run_cmd(engine.cmd_videos, VIDEO)  # no duplicates on a re-run
        self.assertEqual(len(self.rows("schedule.csv")), 20)
        self.assertEqual(engine.cmd_check(None), 0)

    def test_extract_json(self):
        self.assertEqual(engine.extract_json('hi ```json\n{"a":1}\n``` bye'), {"a": 1})
        with self.assertRaises(ValueError):
            engine.extract_json("no json here")


if __name__ == "__main__":
    unittest.main()
