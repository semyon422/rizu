import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "design/ui_atlas"))
from acrylic_fixtures import fixtures
from bake_css import bake_pages, extract_sprite, load_fixture, local_fixture, source_fingerprint, validate_cache, write_cache_stamp


class CssSpriteTests(unittest.TestCase):
    def test_acrylic_crops_fit_their_sheets(self):
        names = set()
        for page in fixtures():
            width, height = page["viewport"]
            for name, spec in page["sprites"].items():
                with self.subTest(sprite=name):
                    self.assertNotIn(name, names)
                    names.add(name)
                    x, y, w, h = spec["crop"]
                    self.assertTrue(0 <= x < x + w <= width)
                    self.assertTrue(0 <= y < y + h <= height)
        self.assertIn("button_icon_play", names)

    def test_scaled_crop_mask_and_compact_caps(self):
        source = Image.new("RGBA", (16, 8))
        for y in range(2, 6):
            for x in range(2, 14):
                source.putpixel((x, y), (100, 50, 20, x + y))
        art, caps = extract_sprite(source, "strip", {
            "crop": [1, 1, 6, 2], "caps": 1, "mask": True, "compact": True,
        }, 2)
        self.assertEqual((art.size, caps), ((6, 4), 2))
        self.assertEqual(art.getextrema()[:3], ((255, 255),) * 3)
        self.assertEqual([art.getpixel((x, 0))[3] for x in range(6)], [4, 5, 10, 11, 14, 15])

    def test_symmetric_trim_and_invalid_specs(self):
        source = Image.new("RGBA", (9, 7))
        source.paste((50, 60, 70, 255), (2, 2, 7, 5))
        art, caps = extract_sprite(source, "glow", {"crop": [0, 0, 9, 7], "trim": True}, 1)
        self.assertEqual((art.size, caps), ((7, 5), None))
        self.assertEqual(art.getpixel((3, 2)), source.getpixel((4, 3)))
        for spec in [
            {"crop": [-1, 0, 9, 7]}, {"crop": [0, 0, 1, 1]},
            {"crop": [0, 0, 10, 7]}, {"crop": [0, 0, 9, 7], "caps": 5},
            {"crop": [0, 0, 9, 7], "compact": True},
            {"crop": [0, 0, 9, 7], "caps": 2, "trim": True},
        ]:
            with self.subTest(spec=spec), self.assertRaises(ValueError):
                extract_sprite(source, "invalid", spec, 1)

    def test_fixture_local_html_and_policy(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "fixture.html").write_text("<html><head><title>Fixture</title></head><body></body></html>")
            manifest = root / "fixture.json"
            definition = {"html": "fixture.html", "viewport": [640, 200], "sprites": {"one": {"crop": [1, 1, 5, 5]}}}
            manifest.write_text(json.dumps(definition))
            page = load_fixture(manifest)
            self.assertEqual(page["scale"], 2)
            self.assertEqual(page["base"], root)
            html = local_fixture(page["html"], page["base"])
            self.assertIn("connect-src 'none'", html)
            self.assertIn(root.as_uri() + "/", html)
            self.assertLess(html.index("Content-Security-Policy"), html.index("<title>"))
            for bad in ("https://example.com/fixture.html", "../other.html", "/tmp/file.html"):
                definition["html"] = bad
                manifest.write_text(json.dumps(definition))
                with self.assertRaises(ValueError):
                    load_fixture(manifest)

    def test_duplicate_names_do_not_replace_output(self):
        source = Image.new("RGBA", (8, 8), (255, 255, 255, 255))
        page = {"html": "", "base": Path("."), "viewport": [8, 8], "scale": 1,
                "sprites": {"first": {"crop": [0, 0, 8, 8]}}}
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory)
            path = output / "first.png"
            path.write_bytes(b"unchanged")
            with patch("bake_css.capture_page", return_value=source), self.assertRaises(ValueError):
                bake_pages("chrome", [page, page], {}, output)
            self.assertEqual(path.read_bytes(), b"unchanged")
            self.assertFalse((output / "strips.json").exists())

    def test_cache_rejects_missing_stale_and_modified_art(self):
        source = Image.new("RGBA", (8, 8), (255, 255, 255, 255))
        page = {"html": "", "base": Path("."), "viewport": [8, 8], "scale": 1,
                "sprites": {"face": {"crop": [0, 0, 8, 8], "caps": 2}}}
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory)
            with self.assertRaisesRegex(ValueError, "--bake-css"):
                validate_cache(output)
            (output / "obsolete.png").write_bytes(b"old")
            (output / "strips.json").write_text('{"obsolete": 1}')
            with patch("bake_css.capture_page", return_value=source):
                bake_pages("chrome", [page], {}, output)
            self.assertFalse((output / "obsolete.png").exists())
            self.assertEqual(json.loads((output / "strips.json").read_text()), {"face": 2})
            write_cache_stamp(output, "revision1")
            with patch("bake_css.source_fingerprint", return_value="revision1"):
                self.assertEqual(validate_cache(output), output)
                (output / "face.png").write_bytes(b"modified")
                with self.assertRaisesRegex(ValueError, "generated files changed"):
                    validate_cache(output)
            with patch("bake_css.source_fingerprint", return_value="revision2"):
                with self.assertRaisesRegex(ValueError, "authoring inputs changed"):
                    validate_cache(output)

    def test_source_fingerprint_tracks_fixture_inputs_not_unrelated_art(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            here = root / "design/ui_atlas"
            css = here / "css"
            css.mkdir(parents=True)
            for path in (here / "bake_css.py", here / "acrylic_fixtures.py", here / "acrylic_fixtures.css",
                         root / "design/acrylic-controls.css", root / "design/acrylic-controls.html", root / "design/acrylic-dropdown.css", css / "fixture.html"):
                path.write_text("source")
            extra = root / "design/extra.css"
            extra.write_text("red")
            unrelated = root / "design/draft.html"
            unrelated.write_text("draft")
            (css / "fixture.json").write_text(json.dumps({
                "html": "fixture.html", "viewport": [640, 200], "sprites": {},
                "inputs": ["../../extra.css"],
            }))
            with patch("bake_css.ROOT", root), patch("bake_css.HERE", here):
                before = source_fingerprint()
                unrelated.write_text("new draft")
                self.assertEqual(source_fingerprint(), before)
                extra.write_text("blue")
                self.assertNotEqual(source_fingerprint(), before)


if __name__ == "__main__":
    unittest.main()
