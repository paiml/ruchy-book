# The Ruchy 5.0 Programming Language Book

The official book for **Ruchy 5.11.0** (`paiml/ruchy`). Every code listing in
`src/` is included from `listings/` via `{{#include ...}}` and verified against
the `ruchy 5.11.0` binary.

> **4.x Edition:** The pre-5.0 edition of this book is archived at tag
> `v4.x-archive`.

## Build and Verify

```bash
RUCHY=/path/to/ruchy ./scripts/verify-book.sh --self-test
RUCHY=/path/to/ruchy ./scripts/verify-book.sh
mdbook build
```

## Ruchy 5.11.0 CLI Highlights

- `ruchy run --engine vm|jit <file>` (or `RUCHY_ENGINE=vm|jit`) lets you verify interpreter-vs-JIT parity by hand.
- Every subcommand supports `--help` / `-h` (e.g., `ruchy run --help`).
- English `.en` and spoken-style `.voice` (plain text, not audio) use a controlled English grammar with nearest-keyword typo suggestions.
