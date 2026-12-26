"""Render with the bundled jar without preview, installation, or network access."""

import importlib.util
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
import zipfile
from unittest.mock import patch


SKILL_DIR = Path(__file__).resolve().parents[1]
SCRIPT = SKILL_DIR / "bin/render-uml.py"
CLI = [sys.executable, "-B", str(SCRIPT)]
spec = importlib.util.spec_from_file_location("renderer", SCRIPT)
renderer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(renderer)
DIAGRAM = "@startuml\nAlice -> Bob: hello\n@enduml\n"


class RenderUmlTest(unittest.TestCase):
    def test_lfs_pointer_does_not_override_system_engine(self):
        with tempfile.TemporaryDirectory() as directory:
            lib = Path(directory)
            (lib / "plantuml-test.jar").write_text("version https://git-lfs.github.com/spec/v1\n")
            with patch.object(renderer, "LIB", lib), \
                    patch.object(renderer, "executable", side_effect=lambda name: name), \
                    patch("builtins.print") as log:
                self.assertEqual(renderer.main(["doctor"]), 0)
                log.assert_any_call("auto-engine: plantuml")

    def test_clipboard_with_system_fallback(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)

            def run(command, **kwargs):
                if command == ["reader"]:
                    return subprocess.CompletedProcess(command, 0, DIAGRAM.encode())
                self.assertEqual(command[0], "plantuml")
                self.assertEqual(command[-1].read_bytes(), DIAGRAM.encode())
                (command[-2] / "diagram.svg").write_bytes(b"<svg/>")

            with patch.dict(os.environ, TMPDIR=directory), \
                    patch.object(renderer, "executable", side_effect={"java": None, "plantuml": "plantuml"}.get), \
                    patch.object(renderer, "desktop_tools", return_value=(None, ["reader"])), \
                    patch.object(subprocess, "run", side_effect=run), patch("builtins.print"):
                self.assertEqual(renderer.main(["clipboard", "--no-open"]), 0)
                self.assertEqual(len(list(root.glob("opencode-uml.*/diagram.svg"))), 1)

    def test_desktop_tools(self):
        cases = [
            ("darwin", {}, "open", "pbpaste"),
            ("linux", {"WAYLAND_DISPLAY": "wayland-0"}, "xdg-open", "wl-paste"),
            ("linux", {"DISPLAY": ":0"}, "xdg-open", "xclip"),
            ("linux", {}, None, None),
            ("win32", {}, "startfile", "pwsh"),
        ]
        for platform, env, viewer, paste in cases:
            with self.subTest(platform=platform, env=env), patch.object(sys, "platform", platform), \
                    patch.dict(os.environ, env, clear=True), \
                    patch.object(os, "startfile", "startfile", create=True), \
                    patch.object(renderer, "executable", side_effect=lambda name: name):
                opener, command = renderer.desktop_tools()
                self.assertEqual(opener, viewer)
                self.assertEqual(command and command[0], paste)

    @patch.object(renderer, "executable", return_value="tool")
    @patch.object(renderer, "render", return_value=Path("diagram.svg"))
    @patch("builtins.print")
    def test_preview(self, log, render, tool):
        with patch.object(renderer, "desktop_tools", return_value=(None, None)):
            with self.assertRaisesRegex(ValueError, "Preview unavailable"):
                renderer.main(["stdin", "--open"])
            render.assert_not_called()
            self.assertEqual(renderer.main(["stdin"]), 0)
            log.assert_any_call(render.return_value, flush=True)
        with patch.object(renderer, "desktop_tools", return_value=("viewer", None)), \
                patch.object(subprocess, "run") as run:
            self.assertEqual(renderer.main(["stdin", "--no-open"]), 0)
            run.assert_not_called()
            self.assertEqual(renderer.main(["stdin", "--open"]), 0)
            run.assert_called_once_with(["viewer", render.return_value], stdout=sys.stderr, check=True)
            run.side_effect = OSError("viewer failed")
            self.assertEqual(renderer.main(["stdin"]), 0)
            self.assertNotEqual(renderer.main(["stdin", "--open"]), 0)

    def test_missing_clipboard_and_temp_root(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / "missing"
            with patch.dict(os.environ, TMPDIR=str(root)), \
                    patch.object(renderer, "desktop_tools", return_value=(None, None)), \
                    patch.object(renderer, "executable", return_value="tool"):
                with self.assertRaisesRegex(ValueError, "Clipboard reader unavailable"):
                    renderer.main(["clipboard"])
                with self.assertRaisesRegex(ValueError, "Temporary directory"):
                    renderer.temp_directory()
                self.assertFalse(root.exists())

    def test_project_temp_root_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            project = Path(directory)
            (project / "nested").mkdir()
            for root in (project, project / "nested"):
                with patch.object(Path, "cwd", return_value=project), patch.dict(os.environ, TMPDIR=str(root)):
                    with self.assertRaisesRegex(ValueError, "outside the project"):
                        renderer.temp_directory()
                self.assertFalse(list(project.rglob("opencode-uml.*")))

    def test_render_in_caller_temp_root_without_preview(self):
        if not shutil.which("java") or not any(map(zipfile.is_zipfile, (SKILL_DIR / "lib").glob("plantuml-*.jar"))):
            self.skipTest("Java and the bundled PlantUML jar are required")
        with tempfile.TemporaryDirectory(prefix="render-uml-test.") as directory:
            root = Path(directory)
            project = root / "project with spaces"
            project.mkdir()
            temp_root = root / "runtime temp"
            temp_root.mkdir()
            env = dict(os.environ, TMPDIR=str(temp_root))
            source = project / "sequence.puml"
            source.write_text(DIAGRAM, encoding="utf-8")
            for mode, extension in (("file", "svg"), ("stdin", "png")):
                with self.subTest(mode=mode, extension=extension):
                    args = CLI + [mode]
                    args += [source.name] if mode == "file" else ["--name", "流程 diagram"]
                    result = subprocess.run(
                        args + [f"--{extension}", "--no-open", "--engine", "jar"],
                        input=DIAGRAM if mode == "stdin" else None,
                        cwd=project, env=env, encoding="utf-8", errors="replace",
                        capture_output=True, timeout=60,
                    )
                    self.assertEqual(result.returncode, 0, result.stderr)
                    output = Path(result.stdout.strip())
                    self.assertTrue(output.is_relative_to(temp_root), output)
                    content = output.read_bytes()
                    if extension == "svg":
                        self.assertIn(b"<svg", content)
                    else:
                        self.assertTrue(content.startswith(b"\x89PNG\r\n\x1a\n"))
            bad = subprocess.run(CLI + ["stdin", "--no-open", "--engine", "jar"],
                                 input=b"@startuml\ninvalid syntax !!!\n@enduml\n",
                                 cwd=project, env=env, capture_output=True, timeout=60)
            self.assertNotEqual(bad.returncode, 0)
            self.assertIn(b"diagram.puml", bad.stderr)
            self.assertEqual(bad.stdout, b"")
            self.assertEqual(list(project.iterdir()), [source])
            self.assertTrue(list(temp_root.glob("opencode-uml.*/流程 diagram.puml")))

    def test_invalid_names_are_rejected_before_writing(self):
        with tempfile.TemporaryDirectory(prefix="render-uml-names.") as directory:
            root = Path(directory)
            temp_root = root / "runtime"
            temp_root.mkdir()
            sentinel = root / "outside.puml"
            sentinel.write_text("preserve existing content")
            env = dict(os.environ, TMPDIR=str(temp_root))
            names = ("", ".", "..", "../escape", "../../outside", "nested/name",
                     r"..\escape", r"nested\name", str(root / "absolute"),
                     "C:outside", "NUL", "com1.txt", "name:stream")
            for mode in ("stdin", "clipboard"):
                for name in names:
                    with self.subTest(mode=mode, name=name):
                        result = subprocess.run(
                            CLI + [mode, "--name", name, "--no-open"],
                            input=DIAGRAM, env=env, encoding="utf-8", errors="replace",
                            capture_output=True, timeout=10,
                        )
                        self.assertNotEqual(result.returncode, 0)
                        self.assertIn("Invalid --name", result.stderr)
                        self.assertEqual(result.stdout, "")
                        self.assertEqual(list(temp_root.iterdir()), [])
                        self.assertEqual(sentinel.read_text(), "preserve existing content")
                        self.assertEqual(set(root.iterdir()), {temp_root, sentinel})

    def test_help(self):
        result = subprocess.run(CLI + ["--help"], encoding="utf-8", capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Single file name", result.stdout)


if __name__ == "__main__":
    unittest.main()
