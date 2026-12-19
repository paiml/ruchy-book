# 10. Provable Rust Transpilation and WASM

`ruchy transpile` emits std-only Rust (plus Lean 4.15.0 obligations and `pv`
contracts with `--out`), and `ruchy wasm` compiles `pure` programs to
WebAssembly:

```ruchy
{{#include ../listings/ch10_transpile.ruchy}}
```

Output: `1.9990234375`.
