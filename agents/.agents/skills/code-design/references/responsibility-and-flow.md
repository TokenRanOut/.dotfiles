# Responsibility and Flow

Read this reference when defining or changing methods, classes, contracts, or abstractions.

## Capabilities and contracts

- Organize contracts, workflows, state, and rules around business capabilities. Establish each capability's problem, responsibilities, and collaboration contract before choosing modules, classes, and methods.
- Keep the complete fulfillment workflow inside the owning capability: applicable validation, configuration decisions, execution, state updates, failure handling, and cleanup. Apply the current authorization and project rules when introducing any of those behaviors.
- Let callers submit business requests and observe results or snapshots. Keep required step ordering and state constraints within the capability rather than relying on callers to reconstruct them.
- Route multiple entry points for the same business action through the concrete operation that owns it. Reuse existing execution mechanisms.
- Define permitted requests, inputs, outputs, and effects. Expose the capabilities needed for collaboration and encapsulate their implementation details.
- Keep dependency direction clear. Use composition for collaboration and public business operations for state changes.

## State and class boundaries

- Keep data and behavior that serve the same responsibility and normally change together in one unit.
- Split classes when separate method groups, dependency sets, or complex responsibilities represent distinct reasons for change. Retain a simple cohesive class even when it has several methods or only one caller.
- Let the state owner maintain its invariants, transition rules, and lifecycle. Orchestration coordinates business steps; owners enforce the rules within their contract.
- Produce configuration decisions, availability, and runtime status in the capabilities that own those facts. Presentation layers display them and initiate operations through capability contracts.
- Retain thin layers with a stable entry point, distinct responsibility, dependency boundary, or framework behavior. Add forwarding layers only when they provide a concrete contract or boundary value.

## Business flows and methods

- Keep the main flow focused on business steps, execution order, and key branches. Move specific processing into clearly named cohesive methods.
- Extract independently nameable responsibilities even when the extracted body is one line or has one caller. Keep tightly related logic together when understanding it requires a joint expression.
- Give methods clear responsibilities, inputs, outputs, and side effects. Preserve behavior, evaluation order, conditional execution, state dependencies, shared finalization, and resource cleanup during extraction.
- Use guard clauses for established preconditions and cases requiring no further processing. Select return values and exceptions from the business contract. Introduce checks only within the applicable authorization.
- Use clear `if/else` branches for equally valid, mutually exclusive paths, and nesting that reflects meaningful local relationships.
- Simplify nesting while preserving shared logic and every required subsequent step.
- Keep complex argument expressions and nested calls understandable with meaningfully named locals when they obscure side effects or evaluation order. Keep simple getters and clear expressions inline. Introduce parameter objects only for a concrete responsibility or contract.
- Separate meaningful logical phases with blank lines and keep tightly related statements together. Follow surrounding formatting and focus formatting changes on the affected logic.
