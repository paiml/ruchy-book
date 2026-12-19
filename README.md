# The Ruchy 5.0 Programming Language Book

The official book for **Ruchy 5.0.0** (`paiml/ruchy`). Every code listing in
`src/` is included from `listings/` via `{{#include ...}}` and verified against
the `ruchy 5.0.0` binary.

> **4.x Edition:** The pre-5.0 edition of this book is archived at tag
> `v4.x-archive`.

## Build and Verify

```bash
RUCHY=/path/to/ruchy ./scripts/verify-book.sh --self-test
RUCHY=/path/to/ruchy ./scripts/verify-book.sh
mdbook build
```
