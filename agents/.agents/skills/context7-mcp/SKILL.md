---
name: context7-mcp
description: >
  Use this skill when a task requires current third-party library, framework, SDK, API, CLI, or cloud-service documentation for API usage, configuration, or version-specific behavior. Do NOT use for business-logic debugging, ordinary refactoring, code review, general programming, or merely mentioning a framework.
---

# context7-mcp

Follow the active Context7 server instructions for required lookups, reuse, limits, and errors. Isolate the documentation question and send only public technical details.

1. Resolve the library with `resolve-library-id` unless its exact ID is already supplied. Prefer official sources matching the requested package and version.
2. Use `query-docs` for one concept at a time, combining related concepts only when their interaction is the question.
3. Apply the documented behavior to the task. Cite the relevant version and examples where useful. Identify missing evidence or version mismatches explicitly.
