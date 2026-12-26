"""Render PlantUML into a persistent temporary directory."""

import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile


LIB = Path(__file__).resolve().parents[1] / "lib"


def base_name(value):
    # A Windows drive or alternate data stream can bypass a separator-only check.
    device = value.split(".", 1)[0].rstrip().upper()
    if (value in ("", ".", "..") or any(c in value for c in "/\\:\r\n")
            or re.fullmatch(r"CON|PRN|AUX|NUL|CONIN\$|CONOUT\$|(?:COM|LPT)[0-9¹²³]", device)):
        raise argparse.ArgumentTypeError(
            f"Invalid --name: {value!r}; use a single non-reserved file name "
            "without /, \\ or : separators, other than . or ..")
    return value


def parse_args(argv):
    parser = argparse.ArgumentParser(
        allow_abbrev=False,
        description="Render PlantUML or inspect local capabilities with doctor.",
        epilog="TMPDIR selects an existing temporary root. Print the image path "
               "on success; return a nonzero status on failure.")
    parser.add_argument("command", choices=("doctor", "file", "stdin", "clipboard"))
    parser.add_argument("source", nargs="?", help="Input diagram.puml for file")
    parser.add_argument("--engine", choices=("auto", "jar", "plantuml"), default="auto")
    parser.add_argument("--name", type=base_name, default="diagram",
                        help="Single file name for stdin/clipboard (default: diagram)")
    parser.add_argument("--svg", dest="format", action="store_const", const="svg",
                        default="svg", help="Render SVG (default)")
    parser.add_argument("--png", dest="format", action="store_const", const="png",
                        help="Render PNG")
    parser.add_argument("--open", dest="preview", action="store_true", default=None,
                        help="Require preview (default: preview if available)")
    parser.add_argument("--no-open", dest="preview", action="store_false",
                        help="Skip preview")
    args = parser.parse_args(argv)
    if (args.command == "file") != bool(args.source):
        parser.error("Only file requires a diagram.puml argument")
    return args


def executable(name):
    if sys.platform != "win32":
        return shutil.which(name)
    # Avoid implicit current-directory searches and cmd.exe batch interpretation.
    for directory in os.get_exec_path():
        if os.path.isabs(directory):
            path = Path(directory) / (name + ".exe")
            if path.is_file():
                return str(path)
    return None


def desktop_tools():
    if sys.platform == "darwin":
        paste = executable("pbpaste")
        return executable("open"), [paste] if paste else None
    if sys.platform == "win32":
        shell = executable("pwsh") or executable("powershell")
        paste = [shell, "-NoProfile", "-NonInteractive", "-Command",
                 "[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false); "
                 "[Console]::Write((Get-Clipboard -Raw -ErrorAction Stop))"]
        return getattr(os, "startfile", None), paste if shell else None
    wayland = os.environ.get("WAYLAND_DISPLAY")
    x11 = os.environ.get("DISPLAY")
    viewer = executable("xdg-open") if wayland or x11 else None
    if wayland and (tool := executable("wl-paste")):
        return viewer, [tool, "--no-newline"]
    if x11 and (tool := executable("xclip")):
        return viewer, [tool, "-selection", "clipboard", "-out"]
    if x11 and (tool := executable("xsel")):
        return viewer, [tool, "--clipboard", "--output"]
    return viewer, None


def temp_directory():
    configured = os.environ.get("TMPDIR")
    root = Path(configured or tempfile.gettempdir()).absolute()
    if not root.is_dir() or root.resolve().is_relative_to(Path.cwd().resolve()):
        raise ValueError(f"Temporary directory must exist outside the project: {root}")
    return Path(tempfile.mkdtemp(prefix="opencode-uml.", dir=root))


def render(args, engine, paste):
    if args.command == "file":
        source = Path(args.source).absolute()
        if not source.is_file():
            raise ValueError(f"Input file not found: {source}")
    else:
        if args.command == "clipboard":
            if not paste:
                raise ValueError("Clipboard reader unavailable; use file or stdin")
            data = subprocess.run(paste, stdout=subprocess.PIPE, check=True).stdout
            if not data:
                raise ValueError("Clipboard does not contain PlantUML content")
        else:
            data = sys.stdin.buffer.read()
            if not data:
                raise ValueError("No PlantUML content provided on stdin")
        source = temp_directory() / (args.name + ".puml")
        source.write_bytes(data)

    directory = temp_directory()
    subprocess.run([*engine, "-t" + args.format, "-charset", "UTF-8",
                    "--output-dir", directory, source], stdout=sys.stderr, check=True)
    output = directory / f"{source.stem}.{args.format}"
    if not output.is_file():
        raise ValueError(f"Render succeeded but output file not found: {output}")
    return output


def main(argv=None):
    args = parse_args(argv)
    java = executable("java")
    # A checkout without Git LFS may contain only a text pointer.
    jar = max((p for p in LIB.glob("plantuml-*.jar") if zipfile.is_zipfile(p)), default=None)
    plantuml = executable("plantuml")
    auto = "jar" if java and jar else "plantuml" if plantuml else "unavailable"
    viewer, paste = desktop_tools()
    if args.command == "doctor":
        for name, tool in (("java", java), ("open", viewer),
                           ("pbpaste", sys.platform == "darwin" and paste),
                           ("clipboard", paste), ("plantuml", plantuml)):
            print(f"{name}: {'yes' if tool else 'no'}")
        print(f"jar: {jar or 'missing'}")
        print(f"auto-engine: {auto}")
        return int(auto == "unavailable" or (args.preview is True and not viewer))

    if args.preview and not viewer:
        raise ValueError("Preview unavailable; use --no-open to render without preview")
    engine = auto if args.engine == "auto" else args.engine
    if engine == "jar":
        if not java:
            raise ValueError("java not found in PATH")
        if not jar:
            raise ValueError("No PlantUML archive under lib/; check the Git LFS checkout")
        command = [java, "-jar", jar]
    elif engine == "plantuml":
        if not plantuml:
            raise ValueError("plantuml not found in PATH")
        command = [plantuml]
    else:
        raise ValueError("No available PlantUML engine found. Install java with "
                         "lib/plantuml-*.jar or install plantuml.")

    output = render(args, command, paste)
    print(output, flush=True)
    if args.preview is not False:
        if not viewer:
            print("Preview unavailable; image saved.", file=sys.stderr)
        else:
            try:
                if callable(viewer):
                    viewer(str(output))
                else:
                    subprocess.run([viewer, output], stdout=sys.stderr, check=True)
            except (OSError, subprocess.CalledProcessError) as error:
                print(f"Preview failed: {error}", file=sys.stderr)
                return int(args.preview is True)
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    try:
        sys.exit(main())
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
