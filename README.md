# The Ruchy 5.0 Programming Language Book

The official book for **Ruchy 5.17.0** (`paiml/ruchy`). Every code listing in
`src/` is included from `listings/` via `{{#include ...}}` and verified against
the `ruchy 5.17.0` binary.

> **4.x Edition:** The pre-5.0 edition of this book is archived at tag
> `v4.x-archive`.

## Build and Verify

```bash
RUCHY=/path/to/ruchy ./scripts/verify-book.sh --self-test
RUCHY=/path/to/ruchy ./scripts/verify-book.sh
mdbook build
```

## Ruchy 5.17.0 CLI Highlights

- `ruchy run --engine vm|jit <file>` (or `RUCHY_ENGINE=vm|jit`) lets you verify interpreter-vs-JIT parity by hand.
- Every subcommand supports `--help` / `-h` (e.g., `ruchy run --help`).
- English `.en` and spoken-style `.voice` (plain text, not audio) use a controlled English grammar with nearest-keyword typo suggestions.

## Embedded Deterministic LM, Two-Binary Self-Play, Hugging Face Publishing & Faster/Safer Generated Rust (Ruchy 5.x)

### 1. Embedded Causal Transformer LM & Two-Binary Self-Play (`ruchy lm`)
The `ruchy` binary embeds a compact, zero-dependency causal Transformer (`src/lm/`, `Cargo.lock == 6` unchanged) trained with zero-FMA `det_math` (`exp_f64`, `ln_f64`, `sqrt_f64`, `tanh_f64`):

```bash
ruchy lm --init student.apr --seed 42
ruchy lm --pretrain student.apr corpus --steps 16 --out teacher.apr
# Verified x86-64 (intel) == ARM64 (gx10) SHA-256:
# 87debb3371b057d0da1b9fb21f31434c6db6d34f172fb97ca3b0c0fea6417c2f
ruchy lm --self-play student.apr teacher.apr --rounds 8 --out promoted.apr
```

### 2. Periodic Hugging Face Model & Dataset Publishing + Mandatory Pre-Release Learning
- `scripts/export-hf-bundle.sh --self-test` packages deterministic, SHA-256-sealed Hugging Face bundles (`dataset/ruchy-verified-corpus.jsonl`, `model/ruchy-lm.apr`, `model/ruchy-policy.apr`, `README.md` model & dataset cards, and `MANIFEST.sha256`), uploading automatically when `HF_TOKEN` and `HF_REPO` are set.
- `scripts/publish-crates.sh` enforces **AT MOST once/day** deploys (`scripts/deploy-cadence-gate.sh`) and **always executes pre-release teaching/learning (`ruchy lm --self-play`, `ruchy policy --train`, and `scripts/export-hf-bundle.sh`) before any crates.io release**.

### 3. Zero-Framework Pure-YAML Games (`ruchy bake --html`) & RL Policy v2 (`dim=4`)
- `ruchy bake --strict --html paddle.html examples/yaml/sovereign_paddle_game.yaml` emits an offline-playable HTML5 Canvas host embedding the `< 4 KiB` Direct WASM module, deterministic `REPLAY_LOG` replay, and SHA-256 verification badge.
- `ruchy policy --train` uses `dim=4` static module features (`[log_ops, log_fns, log_static_trip_count, fp_vec_density]`) with hardened `.apr` deserialization (`dim in 1..=16`, `arms in 1..=16`, finite weights).

### 4. Faster, Smaller, Safer Generated Rust (`ruchy build` & `examples/vs_rust/`)
# Ruchy vs Generic Rust — Verified Single-Source-of-Truth Table

- **Distinct Mechanisms Verified:** `10` (`10` curated pairs, token-similarity anti-clone gated `< 0.85`)
- **Toolchain:** `rustc 1.100.0 (0ef1bc386 2026-11-09)`
- **Matched `--size` Flags:** `-C opt-level=z -C panic=abort -C lto=fat -C codegen-units=1 -C strip=symbols`
- **Out-of-Box Naive Flags:** `-C opt-level=3`

| Pair | Mechanism | Safety Tag | Ruchy Direct WASM | Ruchy `--size` ELF | Naive Rust (`-O`) | Idiomatic Rust (`--size`) | Expert `unsafe` (`--size`) | Ruchy `panic_bounds_check` |
|---|---|---|---:|---:|---:|---:|---:|---:|
| `gather_sum` | `indirect_gather_bounds` | `PROVED-ELIDED` | 877 B | 287,488 B | 4,493,008 B | 283,328 B | 283,328 B | 0 |
| `stencil_2d_row` | `runtime_stride_2d_stencil` | `PROVED-ELIDED` | 1054 B | 304,896 B | 4,519,552 B | 303,440 B | 303,424 B | 0 |
| `safe_ratio_sum` | `checked_div_nonzero` | `PROVED-ELIDED` | 598 B | 286,912 B | 4,493,032 B | 283,120 B | 283,120 B | 0 |
| `total_triangular` | `total_termination` | `PROVED-ELIDED` | 431 B | 308,760 B | 4,492,488 B | 282,784 B | 282,784 B | 0 |
| `secret_constant_mask` | `secret_taint_nonleak` | `PROVED-ELIDED` | N/A | 283,048 B | 4,493,056 B | 283,120 B | 283,120 B | 0 |
| `ballistic_sim_size` | `zero_wasi_direct_wasm_size` | `PROVED-ELIDED` | 582 B | 304,496 B | 4,519,576 B | 303,232 B | 303,232 B | 0 |
| `det_gelu_silu_parity` | `det_math_libm_parity` | `PROVED-ELIDED` | 1024 B | 304,448 B | 4,519,752 B | 303,400 B | 303,400 B | 0 |
| `cholesky_spd_2x2` | `aprender_cholesky_builtin` | `CHECKED-FAULT` | N/A | 310,416 B | 4,519,568 B | 303,232 B | 303,232 B | 2 |
| `yaml_swiglu_gate` | `pure_yaml_provable_kernel` | `PROVED-ELIDED` | 752 B | 304,448 B | 4,519,568 B | 303,232 B | 303,232 B | 0 |
| `yaml_paddle_bounce` | `pure_yaml_provable_game` | `PROVED-ELIDED` | 429 B | 304,448 B | 4,519,576 B | 303,232 B | 303,232 B | 0 |

<!-- table_sha256: e7ef71f3515fe5c447c83800ac725f126bd16b6f86e8936f1d2c4f804287ac04 -->
