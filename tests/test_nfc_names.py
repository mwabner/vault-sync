import os
import sys
import tempfile
import unicodedata
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from nfc_names import normalize  # noqa: E402

NFD = unicodedata.normalize("NFD", "Übersicht")
NFC = unicodedata.normalize("NFC", "Übersicht")


class NormalizeTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = self.tmp.name

    def tearDown(self):
        self.tmp.cleanup()

    def write(self, *parts, text="x"):
        path = os.path.join(self.root, *parts)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(text)

    def test_renames_nfd_file_and_folder(self):
        self.write(NFD, NFD + ".md", text="inhalt")
        self.assertEqual(normalize(self.root), [])
        with open(os.path.join(self.root, NFC, NFC + ".md")) as f:
            self.assertEqual(f.read(), "inhalt")
        self.assertEqual(os.listdir(self.root), [NFC])

    def test_twin_is_reported_and_not_overwritten(self):
        self.write(NFD + ".md", text="alt")
        self.write(NFC + ".md", text="neu")
        problems = normalize(self.root)
        self.assertEqual(len(problems), 1)
        self.assertEqual(sorted(os.listdir(self.root)), sorted([NFD + ".md", NFC + ".md"]))

    def test_twin_folders_are_merged(self):
        self.write(NFD, "a.md", text="a")
        self.write(NFC, "b.md", text="b")
        self.assertEqual(normalize(self.root), [])
        self.assertEqual(os.listdir(self.root), [NFC])
        self.assertEqual(sorted(os.listdir(os.path.join(self.root, NFC))), ["a.md", "b.md"])

    def test_twin_folders_with_same_file_keep_both(self):
        self.write(NFD, "a.md", text="alt")
        self.write(NFC, "a.md", text="neu")
        self.assertEqual(len(normalize(self.root)), 1)
        with open(os.path.join(self.root, NFC, "a.md")) as f:
            self.assertEqual(f.read(), "neu")
        with open(os.path.join(self.root, NFD, "a.md")) as f:
            self.assertEqual(f.read(), "alt")

    def test_git_folder_is_ignored(self):
        self.write(".git", NFD)
        self.assertEqual(normalize(self.root), [])
        self.assertEqual(os.listdir(os.path.join(self.root, ".git")), [NFD])


if __name__ == "__main__":
    unittest.main()
