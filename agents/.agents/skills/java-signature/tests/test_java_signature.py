"""Local JDK integration tests with a Maven substitute and no network access."""

import hashlib
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile


SCRIPT = Path(__file__).resolve().parents[1] / "bin/java-signature.py"
CLI = [sys.executable, "-B", str(Path(__file__).resolve()), "--stub-maven"]


def run_with_stub_maven():
    real_run = subprocess.run

    def run(args, **kwargs):
        if Path(args[0]).stem.lower() != "mvn":
            return real_run(args, **kwargs)
        assert Path(kwargs["cwd"]) == Path(os.environ["EXPECTED_PROJECT"])
        assert args[1:3] == ["-q", "dependency:build-classpath"]
        assert args[3].startswith("-Dmdep.outputFile=")
        assert args[4] == f"-Dmdep.pathSeparator={os.pathsep}"
        assert args[5] == "-DoutputEncoding=UTF-8"
        with open(os.environ["MAVEN_CALLS"], "a") as calls:
            calls.write("call\n")
        output = Path(args[3].split("=", 1)[1])
        output.write_text(os.environ["DEPENDENCY_JAR"], encoding="utf-8")
        return subprocess.CompletedProcess(args, int(os.environ.get("STUB_MVN_STATUS", "0")))

    sys.argv = [str(SCRIPT), *sys.argv[2:]]
    with patch.object(subprocess, "run", run):
        runpy.run_path(str(SCRIPT), run_name="__main__")


class JavaSignatureTest(unittest.TestCase):
    def setUp(self):
        for tool in ("javac", "jar", "javap"):
            if not shutil.which(tool):
                self.skipTest(f"Local JDK tool required: {tool}")
        self.temp = tempfile.TemporaryDirectory(prefix="java-signature-test.")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.project = self.root / "project with spaces"
        self.project.mkdir()
        (self.project / "pom.xml").write_text("<project/>")
        self.jar = self.root / "dependency one's.jar"
        self.compile_class(
            "Api", "public void dependencyMethod() {} private void secret() {} "
            "protected void protectedMethod() {} void packageMethod() {}",
            self.root / "dependency-classes",
        )
        subprocess.run(
            ["jar", "cf", str(self.jar), "-C", str(self.root / "dependency-classes"), "."],
            check=True, capture_output=True,
        )
        self.compile_class("Api", "public void projectMethod() {}", self.project / "target/classes")
        self.compile_class("ProjectOnly", "public void localMethod() {}", self.project / "target/classes")
        maven_bin = self.root / "maven/bin"
        maven_bin.mkdir(parents=True)
        mvn = maven_bin / ("mvn.cmd" if os.name == "nt" else "mvn")
        mvn.touch()
        mvn.chmod(0o755)
        self.env = dict(os.environ, XDG_CACHE_HOME=str(self.root / "cache"), STUB_MVN_STATUS="0",
                        PYTHONIOENCODING="ascii",
                        MAVEN_HOME=str(maven_bin.parent), DEPENDENCY_JAR=str(self.jar),
                        MAVEN_CALLS=str(self.root / "maven-calls"),
                        EXPECTED_PROJECT=str(self.project.resolve()))

    def compile_class(self, name, members, destination):
        source = self.root / f"{name}.java"
        source.write_text(f"package example; public class {name} {{ {members} }}")
        destination.mkdir(parents=True, exist_ok=True)
        subprocess.run(["javac", "-d", str(destination), str(source)],
                       check=True, capture_output=True)

    def run_class(self, name):
        return subprocess.run(
            [*CLI, "class", name, "--project", str(self.project)],
            cwd=self.project, env=self.env, encoding="utf-8", capture_output=True,
        )

    def jar_cache(self):
        digest = hashlib.md5(self.jar.read_bytes()).hexdigest()
        return self.root / "cache/java-signature/jars" / digest

    def test_public_signatures_cache_and_project_shadowing(self):
        old_cache = self.jar_cache() / "signatures/example.Api.javap"
        old_cache.parent.mkdir(parents=True)
        old_cache.write_text("private void oldPrivateCache();")

        result = self.run_class("example.Api.class")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("public void dependencyMethod();", result.stdout)
        self.assertIn("descriptor: ()V", result.stdout)
        for hidden in ("secret", "protectedMethod", "packageMethod", "projectMethod", "oldPrivateCache"):
            self.assertNotIn(hidden, result.stdout)

        cache = self.jar_cache() / "signatures-public-v2/example.Api.javap"
        self.assertEqual(cache.read_text(), result.stdout)
        timestamp = cache.stat().st_mtime_ns
        repeated = self.run_class("example.Api")
        self.assertEqual(repeated.returncode, 0, repeated.stderr)
        self.assertEqual(repeated.stdout, result.stdout)
        self.assertEqual(cache.stat().st_mtime_ns, timestamp)
        self.assertEqual((self.root / "maven-calls").read_text(), "call\n")

        # Changed jar contents must use a new signature cache.
        with zipfile.ZipFile(self.jar, "a") as archive:
            archive.writestr("cache-version.txt", "changed")
        changed = self.run_class("example.Api")
        self.assertEqual(changed.returncode, 0, changed.stderr)
        new_cache = self.jar_cache() / "signatures-public-v2/example.Api.javap"
        self.assertNotEqual(cache, new_cache)
        self.assertEqual(new_cache.read_text(), changed.stdout)

    def test_project_directory_cannot_shadow_dependency_in_cache(self):
        stale = self.jar_cache() / "signatures-public-v1/example.Api.javap"
        stale.parent.mkdir(parents=True)
        stale.write_text("public void projectMethod();")
        self.env["DEPENDENCY_JAR"] = os.pathsep.join([str(self.project / "target/classes"), str(self.jar)])
        result = self.run_class("example.Api")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("dependencyMethod", result.stdout)
        self.assertNotIn("projectMethod", result.stdout)
        cache = self.jar_cache() / "signatures-public-v2/example.Api.javap"
        self.assertEqual(cache.read_text(), result.stdout)

    def test_project_only_class_is_rejected(self):
        result = self.run_class("example.ProjectOnly")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Class not found in Maven dependencies", result.stderr)
        self.assertEqual(result.stdout, "")
        self.assertFalse((self.root / "cache/java-signature/classes").exists())

    def run_list(self, project=None, refresh=False):
        args = [*CLI, "list", "--project", str(project or self.project)]
        if refresh:
            args.append("--refresh")
        result = subprocess.run(args, env=self.env, encoding="utf-8", capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout.strip()

    def test_identical_poms_in_different_directories_are_isolated(self):
        self.assertEqual(self.run_list(), str(self.jar))
        other_project = self.root / "other project"
        other_project.mkdir()
        shutil.copyfile(self.project / "pom.xml", other_project / "pom.xml")
        other_jar = self.root / "other 库.jar"
        shutil.copyfile(self.jar, other_jar)
        self.env.update(EXPECTED_PROJECT=str(other_project.resolve()), DEPENDENCY_JAR=str(other_jar))
        self.assertEqual(self.run_list(other_project), str(other_jar))
        self.assertEqual(self.run_list(), str(self.jar))
        self.assertEqual((self.root / "maven-calls").read_text(), "call\ncall\n")

    def test_alias_reuses_cache(self):
        self.assertEqual(self.run_list(), str(self.jar))
        alias = self.root / "project alias"
        try:
            alias.symlink_to(self.project, target_is_directory=True)
        except OSError as error:
            self.skipTest(f"Directory symlink unavailable: {error}")
        self.assertEqual(self.run_list(alias / ".." / alias.name), str(self.jar))
        self.assertEqual((self.root / "maven-calls").read_text(), "call\n")

    def test_refresh_rebuilds_classpath(self):
        self.assertEqual(self.run_list(), str(self.jar))
        changed_jar = self.root / "updated.jar"
        shutil.copyfile(self.jar, changed_jar)
        self.env["DEPENDENCY_JAR"] = str(changed_jar)
        self.assertEqual(self.run_list(), str(self.jar))
        self.assertEqual((self.root / "maven-calls").read_text(), "call\n")
        self.assertEqual(self.run_list(refresh=True), str(changed_jar))
        self.assertEqual(self.run_list(), str(changed_jar))
        self.assertEqual((self.root / "maven-calls").read_text(), "call\ncall\n")

    def test_selected_pom_change_rebuilds_classpath(self):
        self.assertEqual(self.run_list(), str(self.jar))
        cache = next(self.root.rglob("classpath.txt"))
        os.utime(cache, (1_000_000_000, 1_000_000_000))
        self.assertEqual(self.run_list(), str(self.jar))
        (self.project / "pom.xml").write_text("<project><!-- changed --></project>")
        self.assertEqual(self.run_list(), str(self.jar))
        self.assertEqual((self.root / "maven-calls").read_text(), "call\n" * 3)

    def test_failed_refresh_discards_partial_output(self):
        self.run_list()
        self.env["STUB_MVN_STATUS"] = "1"
        result = subprocess.run([*CLI, "--refresh"], env=self.env, cwd=self.project,
                                capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("dependency:build-classpath failed", result.stderr)
        self.assertEqual(result.stdout, "")
        self.assertFalse(list(self.root.rglob("classpath.txt")))

    def test_missing_jar_preserves_later_matches(self):
        self.env["DEPENDENCY_JAR"] = os.pathsep.join([str(self.root / "缺失.jar"), str(self.jar)])
        result = self.run_class("example.Api")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("缺失.jar", result.stderr)
        self.assertIn("dependencyMethod", result.stdout)

    def test_find_and_class_follow_dependency_order(self):
        second = self.root / "another.jar"
        subprocess.run(["jar", "cf", str(second), "-C", str(self.project / "target/classes"),
                        "example/Api.class"], check=True)
        self.env["DEPENDENCY_JAR"] = os.pathsep.join(map(str, [self.jar, second]))
        self.assertEqual(self.run_list().splitlines(), [str(self.jar), str(second)])
        result = subprocess.run([*CLI, "find", "-p", str(self.project), r"^EXAMPLE\.ap[i]$"],
                                env=self.env, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), [f"{self.jar.name}: example.Api",
                                                     "another.jar: example.Api"])
        self.assertIn("dependencyMethod", self.run_class("example.Api").stdout)
        self.env["DEPENDENCY_JAR"] = os.pathsep.join(map(str, [second, self.jar]))
        self.run_list(refresh=True)
        self.assertIn("projectMethod", self.run_class("example.Api").stdout)


class SyntaxTest(unittest.TestCase):
    def test_help(self):
        result = subprocess.run([sys.executable, str(SCRIPT), "--help"], text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("--refresh", result.stdout)

    def test_invalid_arguments(self):
        for args in (["find"], ["find", "["], ["class", "../Api"], ["unknown"]):
            result = subprocess.run([sys.executable, str(SCRIPT), *args], text=True, capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(result.stdout, "")
            self.assertIn("error:", result.stderr)

    def test_path_lists(self):
        jars = runpy.run_path(str(SCRIPT))["dependency_jars"]
        self.assertEqual(jars(r"C:\Work Files\库.jar;D:\lib\b.jar;D:\classes", ";"),
                         [r"C:\Work Files\库.jar", r"D:\lib\b.jar"])
        self.assertEqual(jars("/x/a.jar:/y/b.jar:/classes", ":"), ["/x/a.jar", "/y/b.jar"])

    def test_windows_tools_and_missing_tool(self):
        tool = runpy.run_path(str(SCRIPT))["tool"]
        with patch.dict(os.environ, JAVA_HOME="", MAVEN_HOME=""), patch.object(os, "name", "nt"):
            with patch.object(shutil, "which", side_effect=lambda name: name):
                for name, expected in (("mvn", "mvn.cmd"), ("jar", "jar.exe"), ("javap", "javap.exe")):
                    self.assertEqual(os.path.basename(tool(name)), expected)
            with patch.object(shutil, "which", return_value=None):
                with self.assertRaisesRegex(RuntimeError, "JAVA_HOME"):
                    tool("javap")


if __name__ == "__main__":
    if sys.argv[1:2] == ["--stub-maven"]:
        run_with_stub_maven()
    else:
        unittest.main()
