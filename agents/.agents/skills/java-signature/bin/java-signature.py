"""Inspect public signatures in Maven dependency jars (Python 3.9+)."""

import argparse
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys


def tool(name):
    home = "MAVEN_HOME" if name == "mvn" else "JAVA_HOME"
    names = [name]
    if os.name == "nt":
        names = ["mvn.cmd", "mvn.bat", "mvn.exe"] if name == "mvn" else [name + ".exe"]
    if os.environ.get(home):
        for filename in names:
            candidate = Path(os.environ[home]) / "bin" / filename
            if candidate.is_file() and os.access(candidate, os.X_OK):
                return str(candidate.absolute())
    for filename in names:
        found = shutil.which(filename)
        if found:
            return os.path.abspath(found)
    raise RuntimeError(f"{name} not found; set {home} or add {name} to PATH")


def digest(path):
    result = hashlib.md5(usedforsecurity=False)
    with path.open("rb") as source:
        for block in iter(lambda: source.read(1024 * 1024), b""):
            result.update(block)
    return result.hexdigest()


def resolve_classpath(project, root, refresh):
    pom = project / "pom.xml"
    if not pom.is_file():
        raise RuntimeError(f"pom.xml not found: {pom}; point --project to a Maven project")
    identity = hashlib.md5(os.fsencode(project), usedforsecurity=False).hexdigest()
    cache = root / "projects" / identity / digest(pom) / "classpath.txt"
    if refresh or not cache.is_file() or pom.stat().st_mtime_ns > cache.stat().st_mtime_ns:
        mvn = tool("mvn")
        cache.parent.mkdir(parents=True, exist_ok=True)
        cache.unlink(missing_ok=True)
        print("info: Resolving dependency classpath with Maven...", file=sys.stderr)
        result = subprocess.run(
            [mvn, "-q", "dependency:build-classpath", f"-Dmdep.outputFile={cache}",
             f"-Dmdep.pathSeparator={os.pathsep}", "-DoutputEncoding=UTF-8"],
            cwd=project, stdin=subprocess.DEVNULL, stdout=sys.stderr,
        )
        if result.returncode or not cache.is_file():
            cache.unlink(missing_ok=True)
            raise RuntimeError(f"mvn dependency:build-classpath failed: {project}")
    return cache.read_text(encoding="utf-8").rstrip("\r\n")


def dependency_jars(classpath, separator):
    return [entry for entry in classpath.split(separator) if entry.endswith(".jar")]


def listings(jars, root):
    for jar in jars:
        try:
            jar_hash = digest(Path(jar))
        except OSError as error:
            print(f"warning: skipping {jar}: {error}", file=sys.stderr)
            continue
        directory = root / "jars" / jar_hash
        listing = directory / "listing.txt"
        if not listing.is_file():
            result = subprocess.run([tool("jar"), "-J-Dfile.encoding=UTF-8", "tf", jar],
                                    capture_output=True)
            if result.returncode:
                print(f"warning: cannot list {jar}; skipping", file=sys.stderr)
                continue
            directory.mkdir(parents=True, exist_ok=True)
            listing.write_bytes(result.stdout)
        yield Path(jar).name, directory, listing.read_text(encoding="utf-8").splitlines()


def public_signature(name, directory, classpath):
    cache = directory / "signatures-public-v2" / f"{name}.javap"
    if not cache.is_file():
        result = subprocess.run(
            [tool("javap"), "-J-Dfile.encoding=UTF-8", "-public", "-s", "-classpath", classpath, name],
            stdout=subprocess.PIPE,
        )
        if result.returncode:
            raise RuntimeError(f"javap failed; check the class name with find: {name}")
        cache.parent.mkdir(parents=True, exist_ok=True)
        cache.write_bytes(result.stdout)
    sys.stdout.buffer.write(cache.read_bytes())


def main():
    parser = argparse.ArgumentParser(
        prog="java-signature", description=__doc__, allow_abbrev=False,
        epilog="Results go to stdout, diagnostics to stderr. Failures return a nonzero status.",
    )
    parser.add_argument("command", nargs="?", choices=["list", "find", "class"], default="list",
                        help="list dependency jars (default), find classes, or print public signatures")
    parser.add_argument("query", nargs="?", help="case-insensitive regex for find or class name for class")
    parser.add_argument("-p", "--project", type=Path, default=Path.cwd(),
                        help="Maven project directory (default: working directory)")
    parser.add_argument("--refresh", action="store_true", help="rebuild the dependency classpath")
    args = parser.parse_intermixed_args()
    if args.command == "list" and args.query is not None:
        parser.error("list takes no query")
    if args.command != "list" and not args.query:
        parser.error(f"{args.command} requires a query")
    if args.command == "find":
        pattern = re.compile(args.query, re.IGNORECASE)
    if args.command == "class":
        name = args.query.removesuffix(".class")
        if not name or name.startswith(("-", "@")) or re.search(r"[/\\:\x00]", name):
            parser.error("use a fully qualified class name, e.g. com.example.Api")

    base = os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache"
    root = Path(base).absolute() / "java-signature"
    classpath = resolve_classpath(args.project.resolve(), root, args.refresh)
    jars = dependency_jars(classpath, os.pathsep)
    if args.command == "list":
        print("\n".join(jars))
        return
    for jar, directory, entries in listings(jars, root):
        if args.command == "find":
            for entry in entries:
                if entry.endswith(".class"):
                    candidate = entry.removesuffix(".class").replace("/", ".")
                    if pattern.search(candidate):
                        print(f"{jar}: {candidate}")
        elif name.replace(".", "/") + ".class" in entries:
            # Use the same ordered jars for ownership and javap; exclude class directories.
            public_signature(name, directory, os.pathsep.join(jars))
            return
    if args.command == "class":
        raise RuntimeError(f"Class not found in Maven dependencies (use find to search): {name}")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
    try:
        main()
    except (OSError, RuntimeError, UnicodeError, re.error) as error:
        sys.exit(f"error: {error}")
