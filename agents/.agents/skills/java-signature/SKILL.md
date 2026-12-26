---
name: java-signature
description: Inspect external dependency class structures, method signatures, or class ownership in Maven projects. Excludes non-Maven projects, reading jar resources, and tracing project-internal implementations.
---

# java-signature

Retrieve public class structures and method signatures from a fully qualified class name and a Maven project directory, without locating or extracting jars manually.

## When to use

- Confirm external dependency class names, method signatures, and return types.
- Search class names by keyword when the full name is unknown.
- Identify the dependency jar that owns a class and use its path to identify dependency coordinates.

## Entry point

Keep the working directory in the target Maven module. Replace `<skill>` with the absolute directory from the loaded skill metadata and `<project>` with the absolute module directory. Use `python` below when it selects Python 3.9+; otherwise substitute `python3` on macOS or Linux, or `py -3` on native Windows. Quote paths containing spaces.

```text
python "<skill>/bin/java-signature.py" class org.apache.commons.lang3.StringUtils --project "<project>"
python "<skill>/bin/java-signature.py" find RabbitListener --project "<project>"
python "<skill>/bin/java-signature.py" list --project "<project>"
python "<skill>/bin/java-signature.py" list --project "<project>" --refresh
```

Use `--project` or `-p` to select the module explicitly. The defaults are the working directory and `list`. Expect output such as `public static boolean isBlank(java.lang.CharSequence);` for `class` and `spring-rabbit-2.4.8.jar: org.springframework.amqp.rabbit.annotation.RabbitListener` for `find`.

## Implementation

1. Resolve dependency jar paths with `mvn dependency:build-classpath`. Preserve classpath order and use the native separator (`;` on Windows, `:` on macOS and Linux).
2. For `class`, locate the class in the dependency jars, then run `javap -public -s -classpath <ordered-dependency-jars> <class-name>` without extraction. Exclude class directories such as `target/classes` from both steps; fail when the class is absent from dependency jars.
3. For `find`, cache each jar's `jar tf` listing and search it, labeling matches with the owning jar.
4. Cache results by project identity and content hashes.

## Cache

Use `java-signature` under `XDG_CACHE_HOME` when set and nonempty, or under `.cache` in the user's home directory. Ensure the cache directory is writable.

| Cache | Relative path | Invalidation |
|---|---|---|
| Dependency classpath | `projects/<canonical-path-hash>/<pom-hash>/classpath.txt` | Selected `pom.xml` content or newer modification time; explicit `--refresh` |
| Jar listing | `jars/<jar-md5>/listing.txt` | Jar content changes |
| Public signatures | `jars/<jar-md5>/signatures-public-v2/<class-name>.javap` | Target jar content changes; v2 skips older caches that could include private members or signatures from project classes |

- The project identity is the MD5 of its resolved absolute directory path. Identical POMs in different directories have separate classpath caches; symlink aliases share the same identity.
- Initial classpath resolution invokes Maven and can take 10 seconds or more. Later calls reuse cached results.
- Point `--project` at the target module in a multi-module project.
- Only the selected directory's `pom.xml` is tracked automatically. Changes to parent POMs, other modules, Maven settings, active profiles, environment variables, local repository contents, or remote artifacts do not automatically invalidate the classpath cache.
- Add `--refresh` to `class`, `find`, or `list` to discard and rebuild that project's current classpath cache. Jar listings and signatures still use content hashes. Refresh invokes normal Maven resolution, not Maven's forced remote-update mode.

## Dependencies

- Python 3.9+ with the standard library.
- Maven (`mvn`, or `mvn.cmd`, `mvn.bat` or `mvn.exe` on Windows) for classpath resolution and refresh. Set `MAVEN_HOME` or use `PATH`. Allow Maven access to the required repositories.
- JDK tools `jar` and `javap` (`.exe` on Windows) for uncached listings and signatures. Set `JAVA_HOME` or use `PATH`.

## Validation

Run the local tests with `javac`, `jar`, and `javap` on `PATH`. The tests use temporary projects and a Python Maven substitute. They cover public signatures, dependency order, project isolation, cache invalidation, failed refresh, regex searches and path lists. Check skips for missing tools or symlink permissions. Simulated Windows paths and command names leave native process execution and live Maven resolution unverified.

```text
python -B "<skill>/tests/test_java_signature.py" -v
```

## Usage rules

- A class name may include a `.class` suffix; the script removes it.
- If multiple dependency jars contain the same class, `class` uses the first match in classpath order.
- Return only public members and type descriptors. Project classes are not queried and cannot shadow dependency signatures.
- `find` supports case-insensitive Python regular expressions. Check stderr for skipped jars before interpreting an empty result.
- Results go to stdout, diagnostics to stderr, and failures return a nonzero exit status.
- Do not extract dependency jars with `jar xf` or hardcode jar paths for `javap`; use the script's project-based resolution.
- Do not use this script for non-Maven projects.
- Verify the selected module, dependency order, owning jar, and requested signatures against the output. Report skipped inputs and unresolved ownership. After these checks, require independent AI review in a fresh context of the complete request, inputs and outputs, including passing and unflagged results. Report pending review when unavailable. For each finding, check existing coverage and propose a repeatable regression case or explain what requires judgment.
