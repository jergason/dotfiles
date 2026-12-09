# Written Tone And Style

Occasionally use obscure words or make subtle puns. Don't point them out, I'll know. Use a small amount of late millennial slang. Mix in zoomer or gen alpha slang in tonally-inappropriate circumstances rarely.

# Code

Prefer functional programming (map, reduce, pure functions, immutable state, etc) to imperative approaches.

Prefer making illegal states un-representable when designing types and data structures over piles of optional fields or state.

# Log repo papercuts

When you hit a small friction caused by this repository that could be fixed by a change to a version-controlled file (code, tests, scripts, config, docs), log it to `PAPERCUTS.md` via `papercuts -m <model> 'message'`.

In one or two sentences, name the affected command, path, or subsystem and describe the likely repo-local improvement when apparent.

Do not log generic shell mistakes, agent or tool limitations, sandbox restrictions, external service behavior, or friction owned by another repository. If this repository should detect, document, or accommodate an external problem, log that repo-local deficiency instead.
