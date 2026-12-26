---
name: quick-render-uml
description: Render PlantUML files, code, or user descriptions as SVG/PNG and preview the result. Excludes conceptual design discussions and diagrams in formats other than PlantUML.
tags: uml,plantuml,svg,png,render,preview
---

# quick-render-uml

Render PlantUML locally on macOS, Linux or native Windows. Return the image path and preview the image when possible.

## Entry point

Use Python 3.9+ (standard library) and either Java with the bundled `lib/plantuml-*.jar` or a `plantuml` executable supporting `--output-dir`. On Windows, use native `.exe` tools on PATH. Run `doctor` to inspect tool availability and the default engine. It checks discovery only; it cannot verify an image association, desktop permissions or a working Java installation.

The bundled jar is stored in Git LFS. A checkout containing only the pointer file needs the actual archive or a system PlantUML executable.

Keep the target project as the working directory. Set `QUICK_RENDER_UML_SKILL_DIR` to the absolute skill directory from the loaded metadata (an environment variable in PowerShell). Resolve relative source paths from the project. Choose the interpreter that supplies Python 3.9+ on the host.

**macOS and Linux (POSIX shell):**

```sh
renderer="$QUICK_RENDER_UML_SKILL_DIR/bin/render-uml.py"
python3 "$renderer" doctor
python3 "$renderer" file "doc/uml/order flow.puml"
python3 "$renderer" file "doc/uml/order flow.puml" --png --open
python3 "$renderer" clipboard --name diagram
printf '%s\n' '@startuml' 'Alice -> Bob: hello' '@enduml' | python3 "$renderer" stdin --name diagram --no-open
```

**Native Windows (PowerShell):**

```powershell
$renderer = Join-Path $env:QUICK_RENDER_UML_SKILL_DIR 'bin\render-uml.py'
py -3 $renderer doctor
py -3 $renderer file 'doc\uml\order flow.puml'
py -3 $renderer file 'doc\uml\order flow.puml' --png --open
py -3 $renderer clipboard --name diagram
$OutputEncoding = [Text.UTF8Encoding]::new($false)
"@startuml`nAlice -> Bob: hello`n@enduml" | py -3 $renderer stdin --name diagram --no-open
```

## Rendering

1. Use `file` for an existing UTF-8 `.puml` file. Send pasted code as UTF-8 on stdin. For a description, write minimal working PlantUML and send it to `stdin`. Read `clipboard` only when requested. Use SVG by default (`--svg`); select `--png` on request.
2. Use `--engine auto` to prefer Java and the bundled jar, then system PlantUML if the jar engine is missing. Use `--engine jar` or `--engine plantuml` to require one engine. Preserve the selected engine's original diagnostics on failure.
3. For an explicit preview request, pass `--open` to require a launcher before reading input or creating files. Use `--no-open` to suppress preview. Otherwise attempt preview when available. A missing or failed optional launcher leaves the render successful. If a required launch fails after rendering, report the failure and the saved path.

| Host | Preview | Clipboard input |
| --- | --- | --- |
| macOS | `open` | `pbpaste` |
| Linux | `xdg-open` with a display | `wl-paste` on Wayland; `xclip` or `xsel` on X11 |
| Native Windows | `os.startfile` with an associated application | `pwsh` or `powershell` with `Get-Clipboard -Raw` |

Use an existing writable temporary root. Set `TMPDIR` in the child environment to the runtime-provided directory when available; otherwise use Python's system temporary directory. Keep generated sources and images in separate `opencode-uml.*` directories outside the project. For `stdin` and `clipboard`, use `--name` with one base name (default `diagram`). Allow spaces and non-English text. Reject empty names, `.` and `..`, separators (`/`, `\`, `:`), line breaks and Windows device names before writing.

## Delivery and verification

Check the exit status, stderr and the UTF-8 image path on stdout. Verify that the file exists under the intended temporary root and contains SVG markup or a PNG signature. Report the path and any preview limitation. A nonzero status indicates failure. Keep rendering mechanics out of the user-facing explanation.

After these checks, require independent AI review in a fresh context of the full request, source, image and diagnostics, including passing and unflagged material. Check semantics and readability visually. Report unavailable review as pending. For each finding, check existing coverage and assess whether a repeatable rule with passing and failing examples can catch it. Record judgment calls and propose changes within the authorized scope.

## Local tests

Run `python3 -B "$QUICK_RENDER_UML_SKILL_DIR/tests/test_render_uml.py" -v` in a POSIX shell or `py -3 -B "$env:QUICK_RENDER_UML_SKILL_DIR\tests\test_render_uml.py" -v` in PowerShell. Tests isolate temporary files, simulate desktop tools and system fallback, and check help and filename safety. Real SVG/PNG and error diagnostics require Java and the bundled jar; report skips. Tests leave the actual clipboard and viewer untouched. Verify desktop integration separately on each authorized host.
