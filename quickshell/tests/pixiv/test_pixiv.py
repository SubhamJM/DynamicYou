"""Offline regression tests for the Pixiv worker."""

import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
import pixiv as px


class GalleryTest(unittest.TestCase):
    def setUp(self):
        self.work = {"id": "13", "width": 1920, "height": 1200, "ai": False}
        self.directory = TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.folder = Path(self.directory.name)

    def test_display_filter(self):
        opts = {"shape": "Desktop", "minWidth": 1920, "minHeight": 1200}
        self.assertTrue(px.matches(self.work, opts))
        self.assertFalse(px.matches({**self.work, "height": 1080}, opts))
        self.assertFalse(px.matches(self.work, {"shape": "Tall"}))
        self.assertFalse(px.matches({**self.work, "ai": True}, {"hideAI": True}))

    def test_requires_general_audience(self):
        for row in [
            None,
            {},
            {"xRestrict": 1},
            {"xRestrict": 0, "sl": 6},
            {"xRestrict": 0, "sl": 2, "illustType": 0, "isMasked": True},
        ]:
            self.assertIsNone(px.normalize(row))

    def test_recover_transient_failure_but_respect_rate_limit(self):
        limited = Mock(status_code=429)
        with patch.object(px.time, "sleep"), patch.object(
            px.requests, "get", side_effect=[px.requests.Timeout(), limited, limited]
        ) as get:
            self.assertIs(px.get("test"), limited)
            self.assertIs(px.get("test"), limited)
            self.assertEqual(get.call_count, 3)

    def test_one_bad_thumbnail_does_not_abort_batch(self):
        def load(row):
            if row["id"] == "1":
                raise ValueError()
            return "ok"

        with patch.object(px, "thumb", side_effect=load), patch.object(px, "emit") as emit:
            px.stream_thumbs([{"id": "1"}, {"id": "2"}])
            self.assertEqual({a.kwargs["id"]: a.kwargs["thumb"] for a in emit.call_args_list},
                             {"1": "", "2": "ok"})

    def test_numeric_ids(self):
        for value in ("../works", "-8", "1/2", "1;false"):
            with self.assertRaises(px.Notice):
                px.number(value)

    def test_image_origin(self):
        with self.assertRaises(px.Notice):
            px.image("https://i.pximg.net.example.org/file.png", self.folder / "test")

    def test_local_favorite(self):
        with (
            patch.object(px, "STATE", self.folder),
            patch.object(px, "detail", return_value=self.work),
            patch.object(px, "emit"),
        ):
            px.run({"id": 13, "action": "favorite"})
            self.assertEqual(px.favorites(), [self.work])
            px.run({"id": 13, "action": "favorite"})
            self.assertEqual(px.favorites(), [])

    def test_apply_selected_part(self):
        pages = [
            {"urls": {"original": f"https://i.pximg.net/{i}.png"}} for i in range(2)
        ]
        with (
            patch.object(px, "LIBRARY", self.folder),
            patch.object(px, "detail"),
            patch.object(px, "fetch", return_value=pages),
            patch.object(px, "image", side_effect=lambda url, path: path) as image,
            patch.object(px.subprocess, "run") as apply,
            patch.object(px, "emit"),
        ):
            apply.return_value.returncode = 0
            px.run({"id": 13, "index": 1, "action": "download"})
            apply.assert_not_called()
            path = self.folder / "pixiv-13_p1.png"
            image.assert_called_once_with(pages[1]["urls"]["original"], path)
            px.run({"id": 13, "index": 1, "action": "apply"})
            self.assertEqual(apply.call_args.args[0][2], path)

    def test_invalid_page(self):
        with (
            patch.object(px, "detail"),
            patch.object(px, "fetch", return_value=[]),
            patch.object(px, "favorites", return_value=[]),
            patch.object(px, "emit"),
            self.assertRaises(px.Notice),
        ):
            px.run({"id": 13, "index": 1, "action": "preview"})

    def test_recommendations_are_filtered_and_unique(self):
        row = dict(id="14", userId="18", userName="Artist", title="Sky",
                   width=2048, height=1280, pageCount=1, xRestrict=0,
                   sl=1, illustType=0, tags=["空"])
        rows = [dict(row, id="13"), row, row, dict(row, id="15", sl=5),
                dict(row, id="16", width=400), dict(row, id="17", aiType=2),
                dict(row, id="19", xRestrict=1), dict(row, id="20", isMasked=True)]
        with (
            patch.object(px, "fetch", return_value={"illusts": rows}) as fetch,
            patch.object(px, "emit") as result,
            patch.object(px, "detail", return_value={"tags": []}),
        ):
            px.run(dict(action="related", id="13", shape="Wide", hideAI=True))
            self.assertEqual(fetch.call_args.args[0], "ajax/illust/13/recommend/init")
            self.assertEqual([w["id"] for w in result.call_args.kwargs["works"]], ["14"])

    def test_related_supplements_sparse_results_without_duplicates(self):
        row = dict(id="14", userId="18", userName="Artist", title="Sky",
                   width=2048, height=1280, pageCount=1, xRestrict=0,
                   sl=1, illustType=0, tags=["空"])
        batch = [dict(row, id=str(i)) for i in range(13, 83)]
        batch.insert(2, dict(row, id="1000", xRestrict=1))
        with (
            patch.object(px, "detail", return_value={"tags": ["空"]}),
            patch.object(px, "fetch", side_effect=[
                {"illusts": [row]}, {"illustManga": {"data": batch}}
            ]) as fetch,
            patch.object(px, "emit") as result,
        ):
            px.related(dict(id="13", shape="Wide", hideAI=True))
            ids = [item["id"] for item in result.call_args.kwargs["works"]]
            self.assertEqual(ids[0], "14")
            self.assertEqual(len(set(ids)), 60)
            self.assertNotIn("13", ids)
            self.assertNotIn("1000", ids)
            self.assertEqual(fetch.call_args.args[1]["mode"], "safe")

    def test_resume_keeps_public_page_until_refresh(self):
        opts = dict(mode="Search", query="空", page=8, shape="Wide", resume=True)
        with (
            patch.object(px, "CACHE", self.folder),
            patch.object(px, "favorites", return_value=[]),
            patch.object(px, "stream_works") as stream,
            patch.object(px, "fetch", return_value={"illustManga": {"data": [], "total": 0}}) as fetch,
        ):
            px.atomic(px.page_file(opts), px.json.dumps({"works": [self.work], "more": True}).encode())
            px.browse(opts)
            fetch.assert_not_called()
            stream.assert_called_once_with([self.work], True, [])
            px.browse(dict(opts, resume=False, refresh=True))
            self.assertTrue(fetch.call_args.kwargs["refresh"])
            self.assertNotEqual(px.page_file(opts), px.page_file(dict(opts, shape="Tall")))

    def test_personal_feeds_never_use_public_snapshots(self):
        for mode in ["Bookmarks", "Following", "For you", "Saved", "Artists"]:
            self.assertIsNone(px.page_file({"mode": mode}))
