import unittest

from PIL import Image

from build_ui_atlas import Images, WHITE, extrude, strip_images, validate_size


class AtlasTests(unittest.TestCase):
    def test_padding_copies_all_edges_and_corners(self):
        im = Image.new("RGBA", (2, 2))
        colors = [(i, 0, 0, 255) for i in (10, 20, 30, 40)]
        im.putdata(colors)
        out = Image.new("RGBA", (4, 4))
        extrude(out, im, 1, 1)
        for y in range(4):
            for x in range(4):
                self.assertEqual(out.getpixel((x, y)), colors[(y >= 2)*2 + (x >= 2)])

    def test_flat_strip_has_two_caps_and_uses_pixel(self):
        images = Images()
        images.add("pixel", Image.new("RGBA", (1, 1), WHITE))
        im = Image.new("RGBA", (5, 5), WHITE)
        im.putpixel((0, 0), (255, 255, 255, 0))
        left, body, right = strip_images(images, "test", im, 2, 16, 2)
        self.assertEqual(body, "pixel")
        self.assertEqual(images.images[left].size, (2, 16))
        self.assertNotEqual(left, right)
        self.assertEqual(images.images[left].getpixel((0, 0))[3], 0)
        im.putpixel((2, 0), (0, 255, 255, 255))
        self.assertNotEqual(strip_images(images, "stroke", im, 2, 16, 2)[1], "pixel")

    def test_dedup_and_order_independent_packing(self):
        def pack(names):
            images = Images()
            for n in names:
                images.add(n, Image.new("RGBA", (len(n), 3), WHITE))
            self.assertEqual(images.add("same", Image.new("RGBA", (2, 3), WHITE)), "bb")
            atlas, coords = images.pack()
            return atlas.tobytes(), coords
        self.assertEqual(pack(["a", "bb", "ccc"]), pack(["ccc", "a", "bb"]))

    def test_invalid_dimensions_and_caps(self):
        for v in (0, -1, 10.5, 2047):
            with self.assertRaises(ValueError):
                validate_size("x", v, 4)
        with self.assertRaises(ValueError):
            strip_images(Images(), "x", Image.new("RGBA", (4, 4)), 2, 4, None)


if __name__ == "__main__":
    unittest.main()
