# Embedded LM, Self-Play, Hugging Face & vs-Rust Benchmarks

## Embedded Deterministic LM, Two-Binary Self-Play, Hugging Face Publishing & Faster/Safer Generated Rust (Ruchy 5.x)

### 1. Embedded Causal Transformer LM & Two-Binary Self-Play (`ruchy lm`)
The `ruchy` binary embeds a compact, zero-dependency causal Transformer (`src/lm/`, `Cargo.lock == 6` unchanged) trained with zero-FMA `det_math` (`exp_f64`, `ln_f64`, `sqrt_f64`, `tanh_f64`):

```bash
ruchy lm --init student.apr --seed 42
ruchy lm --pretrain student.apr corpus --steps 16 --out teacher.apr
# Verified x86-64 (intel) == ARM64 (gx10) SHA-256:
# 87debb3371b057d0da1b9fb21f31434c6db6d34f172fb97ca3b0c0fea6417c2f
ruchy lm --self-play teacher.apr teacher.apr --rounds 8 --out promoted.apr
```

### 2. Periodic Hugging Face Model & Dataset Publishing, Pre-Release Learning & Fable52 Audit
- `scripts/export-hf-bundle.sh --self-test` packages deterministic, SHA-256-sealed Hugging Face bundles (`dataset/ruchy-verified-corpus.jsonl`, `model/ruchy-lm.apr`, `model/ruchy-policy.apr`, `README.md` model & dataset cards, and `MANIFEST.sha256`), uploading automatically after a successful non-dry-run publish when `HF_TOKEN` and `HF_REPO` are set.
- Every crates.io release enforces **AT MOST once/day** cadence (`scripts/deploy-cadence-gate.sh`), mandatory pre-release teaching/learning (`ruchy lm --self-play` + `ruchy policy --train`), and a mandatory **Fable52 adversarial review**.

### 3. Zero-Framework Pure-YAML Games (`ruchy bake --html`) & RL Policy v2 (`dim=4`)
- `ruchy bake --strict --html paddle.html examples/yaml/sovereign_paddle_game.yaml` emits an offline-playable HTML5 Canvas host embedding the `< 4 KiB` Direct WASM module, deterministic `REPLAY_LOG` replay, and SHA-256 verification badge.
- `ruchy policy --train` uses `dim=4` static module features (`[log_ops, log_fns, log_static_trip_count, fp_vec_density]`) with pre-allocation hardened `.apr` deserialization (`dim in 1..=16`, `arms in 1..=16`, finite weights).

### 4. Faster, Smaller, Safer Generated Rust (`ruchy build` & `examples/vs_rust/`)
# Ruchy Generated Rust vs Hand-Written Rust (`examples/vs_rust/`)

- **Host:** `Linux x86_64` | **Compiler:** `rustc 1.100.0 (0ef1bc386 2026-11-09)`
- **Pairs:** `36` | **Distinct Mechanisms Verified:** `12` (12/12 closed taxonomy)
- **Anti-Clone Gate:** Jaccard token similarity `< 0.85` (verified by `tests/vs_rust_gate.rs`)

| Pair ID | Mechanism | Safety | Ruchy `--size` ELF | Naive `rustc -O` | Idiomatic `rustc -O` | Expert `rustc -O` | Direct WASM | Ruchy `panic_bounds_check` |
|---|---|---|---|---|---|---|---|---|
| `gather_sum` | `indirect_gather_bounds` | `PROVED-ELIDED` | 280.8 KiB | 4387.7 KiB | 4387.7 KiB | 4387.7 KiB | 877 B | 0 |
| `stencil_2d_row` | `runtime_stride_2d_stencil` | `PROVED-ELIDED` | 297.8 KiB | 4413.6 KiB | 4413.6 KiB | 4413.6 KiB | 1054 B | 0 |
| `safe_ratio_sum` | `checked_div_nonzero` | `PROVED-ELIDED` | 280.2 KiB | 4387.7 KiB | 4387.7 KiB | 4387.7 KiB | 598 B | 0 |
| `total_triangular` | `total_termination` | `PROVED-ELIDED` | 301.5 KiB | 4387.2 KiB | 4387.2 KiB | 4387.2 KiB | 431 B | 0 |
| `secret_constant_mask` | `secret_taint_nonleak` | `PROVED-ELIDED` | 276.4 KiB | 4387.8 KiB | 4387.8 KiB | 4387.8 KiB | N/A (native) | 0 |
| `ballistic_sim_size` | `zero_wasi_direct_wasm_size` | `PROVED-ELIDED` | 297.4 KiB | 4413.6 KiB | 4413.7 KiB | 4413.7 KiB | 582 B | 0 |
| `det_gelu_silu_parity` | `det_math_libm_parity` | `PROVED-ELIDED` | 297.3 KiB | 4413.8 KiB | 4413.8 KiB | 4413.8 KiB | 1024 B | 0 |
| `cholesky_spd_2x2` | `aprender_cholesky_builtin` | `CHECKED-FAULT` | 303.1 KiB | 4413.6 KiB | 4413.7 KiB | 4413.6 KiB | N/A (native) | 0 |
| `yaml_swiglu_gate` | `pure_yaml_provable_kernel` | `PROVED-ELIDED` | 297.3 KiB | 4413.6 KiB | 4413.7 KiB | 4413.6 KiB | 752 B | 0 |
| `yaml_paddle_bounce` | `pure_yaml_provable_game` | `PROVED-ELIDED` | 297.3 KiB | 4413.6 KiB | 4413.7 KiB | 4413.7 KiB | 429 B | 0 |
| `threefry_monte_carlo` | `aprender_threefry_prng` | `PROVED-ELIDED` | 303.7 KiB | 4413.7 KiB | 4413.7 KiB | 4413.7 KiB | N/A (native) | 0 |
| `fft_dc_energy` | `aprender_fft_builtin` | `CHECKED-FAULT` | 302.9 KiB | 4413.6 KiB | 4413.6 KiB | 4413.6 KiB | N/A (native) | 0 |
| `det_rmsnorm_pair` | `det_math_libm_parity` | `PROVED-ELIDED` | 297.4 KiB | 4413.6 KiB | 4413.7 KiB | 4413.6 KiB | 768 B | 0 |
| `yaml_lander_touchdown` | `pure_yaml_provable_game` | `PROVED-ELIDED` | 300.9 KiB | 4413.7 KiB | 4413.7 KiB | 4413.7 KiB | 910 B | 0 |
| `pid_antiwindup_wasm` | `zero_wasi_direct_wasm_size` | `PROVED-ELIDED` | 301.1 KiB | 4413.7 KiB | 4413.7 KiB | 4413.7 KiB | 913 B | 0 |
| `yaml_lora_rank1_residual` | `pure_yaml_provable_kernel` | `PROVED-ELIDED` | 297.4 KiB | 4413.9 KiB | 4413.9 KiB | 4413.9 KiB | 1344 B | 0 |
| `harmonic_div_safe` | `checked_div_nonzero` | `PROVED-ELIDED` | 276.6 KiB | 4387.7 KiB | 4387.8 KiB | 4387.7 KiB | 771 B | 0 |
| `total_fib_iter` | `total_termination` | `PROVED-ELIDED` | 301.8 KiB | 4387.9 KiB | 4387.7 KiB | 4387.7 KiB | 587 B | 0 |
| `bezier_cubic_wasm` | `zero_wasi_direct_wasm_size` | `PROVED-ELIDED` | 297.4 KiB | 4413.6 KiB | 4413.7 KiB | 4413.6 KiB | 580 B | 0 |
| `det_logsumexp_pair` | `det_math_libm_parity` | `PROVED-ELIDED` | 302.2 KiB | 4413.6 KiB | 4413.7 KiB | 4413.7 KiB | 1478 B | 0 |
| `yaml_orbit_symplectic` | `pure_yaml_provable_game` | `PROVED-ELIDED` | 297.4 KiB | 4413.9 KiB | 4413.9 KiB | 4413.9 KiB | 1062 B | 0 |
| `yaml_dpo_preference_loss` | `pure_yaml_provable_kernel` | `PROVED-ELIDED` | 302.1 KiB | 4413.7 KiB | 4413.7 KiB | 4413.7 KiB | 1705 B | 0 |
| `proven_dot4_bounds` | `indirect_gather_bounds` | `PROVED-ELIDED` | 281.7 KiB | 4387.7 KiB | 4387.8 KiB | 4387.8 KiB | N/A (native) | 0 |
| `bilinear_2x2_patch` | `runtime_stride_2d_stencil` | `PROVED-ELIDED` | 281.1 KiB | 4387.7 KiB | 4387.8 KiB | 4387.8 KiB | N/A (native) | 0 |
| `secret_hmac_length_guard` | `secret_taint_nonleak` | `PROVED-ELIDED` | 276.4 KiB | 4387.8 KiB | 4387.2 KiB | 4387.8 KiB | N/A (native) | 0 |
| `cholesky_spd_3x3` | `aprender_cholesky_builtin` | `CHECKED-FAULT` | 303.4 KiB | 4413.6 KiB | 4413.7 KiB | 4413.6 KiB | N/A (native) | 0 |
| `fft_impulse_8pt` | `aprender_fft_builtin` | `CHECKED-FAULT` | 303.2 KiB | 4413.6 KiB | 4413.7 KiB | 4413.6 KiB | N/A (native) | 0 |
| `threefry_uniform_mean` | `aprender_threefry_prng` | `PROVED-ELIDED` | 302.9 KiB | 4413.7 KiB | 4413.7 KiB | 4413.7 KiB | N/A (native) | 0 |
| `weighted_avg_nonzero` | `checked_div_nonzero` | `PROVED-ELIDED` | 276.6 KiB | 4387.8 KiB | 4387.8 KiB | 4387.8 KiB | 763 B | 0 |
| `total_jacobsthal` | `total_termination` | `PROVED-ELIDED` | 301.9 KiB | 4387.9 KiB | 4387.8 KiB | 4387.7 KiB | 587 B | 0 |
| `proven_fir5_tap` | `indirect_gather_bounds` | `PROVED-ELIDED` | 281.2 KiB | 4387.7 KiB | 4387.8 KiB | 4387.7 KiB | N/A (native) | 0 |
| `laplacian_3x3_center` | `runtime_stride_2d_stencil` | `PROVED-ELIDED` | 281.2 KiB | 4387.8 KiB | 4387.8 KiB | 4387.8 KiB | N/A (native) | 0 |
| `smoothstep_shader_wasm` | `zero_wasi_direct_wasm_size` | `PROVED-ELIDED` | 297.4 KiB | 4414.0 KiB | 4414.1 KiB | 4439.2 KiB | 590 B | 0 |
| `det_normal_cdf_erf` | `det_math_libm_parity` | `PROVED-ELIDED` | 297.4 KiB | 4413.6 KiB | 4413.7 KiB | 4413.9 KiB | 1174 B | 0 |
| `yaml_rope_rotary_2d` | `pure_yaml_provable_kernel` | `PROVED-ELIDED` | 301.5 KiB | 4413.7 KiB | 4413.7 KiB | 4413.7 KiB | 1706 B | 0 |
| `yaml_spring_damper_step` | `pure_yaml_provable_game` | `PROVED-ELIDED` | 297.4 KiB | 4413.7 KiB | 4413.7 KiB | 4413.7 KiB | 936 B | 0 |
| `secret_nonce_bucket` | `secret_taint_nonleak` | `PROVED-ELIDED` | 276.6 KiB | 4387.8 KiB | 4387.2 KiB | 4387.2 KiB | N/A (native) | 0 |
| `cholesky_diag_scaled` | `aprender_cholesky_builtin` | `CHECKED-FAULT` | 303.3 KiB | 4412.4 KiB | 4412.4 KiB | 4412.3 KiB | N/A (native) | 0 |
| `fft_nyquist_4pt` | `aprender_fft_builtin` | `CHECKED-FAULT` | 302.9 KiB | 4413.6 KiB | 4413.7 KiB | 4413.6 KiB | N/A (native) | 0 |
| `threefry_variance_4` | `aprender_threefry_prng` | `PROVED-ELIDED` | 302.2 KiB | 4413.7 KiB | 4413.7 KiB | 4413.7 KiB | N/A (native) | 0 |
| `ceil_div_positive` | `checked_div_nonzero` | `PROVED-ELIDED` | 276.5 KiB | 4387.7 KiB | 4387.2 KiB | 4387.2 KiB | 649 B | 0 |
| `total_lucas_seq` | `total_termination` | `PROVED-ELIDED` | 301.8 KiB | 4387.9 KiB | 4387.7 KiB | 4387.7 KiB | 498 B | 0 |
| `cholesky_tridiag_4x4` | `aprender_cholesky_builtin` | `CHECKED-FAULT` | 303.5 KiB | 4412.4 KiB | 4412.4 KiB | 4412.3 KiB | N/A (native) | 0 |
| `fft_dc_8pt` | `aprender_fft_builtin` | `CHECKED-FAULT` | 303.2 KiB | 4412.3 KiB | 4412.3 KiB | 4412.3 KiB | N/A (native) | 0 |
| `threefry_moment_6` | `aprender_threefry_prng` | `PROVED-ELIDED` | 302.4 KiB | 4412.3 KiB | 4412.3 KiB | 4412.3 KiB | N/A (native) | 0 |
| `proven_crc_lut8` | `indirect_gather_bounds` | `PROVED-ELIDED` | 280.6 KiB | 4387.7 KiB | 4387.8 KiB | 4387.7 KiB | N/A (native) | 0 |
| `sobel_3x3_gx` | `runtime_stride_2d_stencil` | `PROVED-ELIDED` | 280.7 KiB | 4387.7 KiB | 4387.7 KiB | 4387.7 KiB | N/A (native) | 0 |
| `secret_hmac_epoch` | `secret_taint_nonleak` | `PROVED-ELIDED` | 276.4 KiB | 4387.7 KiB | 4387.8 KiB | 4387.7 KiB | N/A (native) | 0 |
| `avg_window_stride` | `checked_div_nonzero` | `PROVED-ELIDED` | 276.6 KiB | 4387.7 KiB | 4387.8 KiB | 4387.7 KiB | 580 B | 0 |
| `det_swish_beta_eval` | `det_math_libm_parity` | `PROVED-ELIDED` | 297.4 KiB | 4412.3 KiB | 4412.4 KiB | 4412.3 KiB | 1044 B | 0 |
| `total_pell_number` | `total_termination` | `PROVED-ELIDED` | 301.7 KiB | 4387.7 KiB | 4387.8 KiB | 4387.7 KiB | 495 B | 0 |
| `hsv_luma_wasm` | `zero_wasi_direct_wasm_size` | `PROVED-ELIDED` | 297.4 KiB | 4412.3 KiB | 4412.3 KiB | 4412.3 KiB | 650 B | 0 |
| `yaml_rms_norm_2d` | `pure_yaml_provable_kernel` | `PROVED-ELIDED` | 297.4 KiB | 4412.3 KiB | 4412.3 KiB | 4412.3 KiB | 886 B | 0 |
| `yaml_asteroid_thrust_step` | `pure_yaml_provable_game` | `PROVED-ELIDED` | 301.1 KiB | 4412.4 KiB | 4412.6 KiB | 4412.4 KiB | 1024 B | 0 |
| `cholesky_spd_cond_3x3` | `aprender_cholesky_builtin` | `CHECKED-FAULT` | 303.4 KiB | 4412.4 KiB | 4412.4 KiB | 4412.3 KiB | N/A (native) | 0 |
| `fft_sine_quad_8pt` | `aprender_fft_builtin` | `CHECKED-FAULT` | 303.3 KiB | 4412.3 KiB | 4412.3 KiB | 4412.3 KiB | N/A (native) | 0 |
| `threefry_range_8` | `aprender_threefry_prng` | `PROVED-ELIDED` | 302.4 KiB | 4412.3 KiB | 4412.4 KiB | 4412.3 KiB | N/A (native) | 0 |
| `proven_sbox_sub16` | `indirect_gather_bounds` | `PROVED-ELIDED` | 280.6 KiB | 4387.7 KiB | 4387.8 KiB | 4387.7 KiB | N/A (native) | 0 |
| `blur_box_3x3_sum` | `runtime_stride_2d_stencil` | `PROVED-ELIDED` | 280.7 KiB | 4387.7 KiB | 4387.8 KiB | 4387.7 KiB | N/A (native) | 0 |
| `secret_audit_partition` | `secret_taint_nonleak` | `PROVED-ELIDED` | 276.5 KiB | 4387.8 KiB | 4387.8 KiB | 4387.8 KiB | N/A (native) | 0 |

<!-- table_sha256: 6016bab5e3c3a468106d5a80a90aff3473cfd59fc541bd37cc099aceb9be1ab7 -->

### 5-Artifact Teacher/Student Self-Play & Dual-Host Runtime Speedup (`#616`, `#621`)

- **`ruchy lm --self-play <student.apr> <teacher.apr> --rounds <N> --out <out.apr> --emit-dir <dir> [--strict]`** emits all 5 artifacts per round (`round_<k>.ruchy`, `round_<k>.rs`, `round_<k>.lean`, `round_<k>.rt`, `round_<k>.contract.yaml`) plus SHA-256-sealed `triples.jsonl` with explicit per-artifact trust levels (`vm-jit-parity`, `proved-elided`/`emitted-checked`, `proved`/`emitted-unchecked`, `schema-checked`, `emitted-unchecked`).
- **`scripts/export-hf-bundle.sh --out <dir> --lm <lm.apr> --policy <policy.apr> --triples <dir>`** re-verifies every file's on-disk SHA-256 and seals the full 1,071-file verified corpus + 5-tuple self-play dataset for Hugging Face.
- **Dual-host median-of-11 hot-loop speedup (`docs/benchmarks/vs-rust-speedup.json`):** `x86_64` `gather_hot` **1.96x vs Naive / 2.25x vs Idiomatic**, `stencil_hot` **1.99x vs Naive / 1.02x vs Idiomatic / 1.05x vs Expert unsafe**; `aarch64` `div_hot` **2.69x vs Naive / 2.67x vs Idiomatic / 3.04x vs Expert**.

### Pure-YAML `< 2 KiB` ML Kernels, HTML5 Canvas Bake & 8-Kernel Dual-Host Speedup Receipt (Refs #638, #639)

- **8 Dual-Host Hot-Loop Kernels (32 SHA-256-sealed sources, median-of-11):** `docs/benchmarks/vs-rust-speedup.json` adds `lut_mix_hot` (`x86_64 --prove`: **2.07x vs Naive / 1.33x vs Idiomatic**; `aarch64`: **1.38x vs Naive**) and `conv3_hot` (`x86_64 --prove`: **1.17x vs Naive / 2.83x vs Idiomatic**; `aarch64`: **1.20x vs Naive**) alongside `gather_hot`, `stencil_hot`, `sbox_hot`, `fir5_hot`, `div_hot`, and `dot_hot` (`scripts/verify-vs-rust-speedup.sh`).
- **Cross-Arch Bit-Exact 5-Artifact Self-Play CI Gate (`phase6f`):** `docs/benchmarks/cross-arch-self-play-receipt.json` proves `x86_64 == aarch64` byte-identical `out.apr` and 30-file `triples.jsonl` SHA-256 on every CI commit.
- **Pure-YAML `< 2 KiB` Direct WASM ML Kernels & Offline HTML5 Canvas Sims (Tutorial 11):** Verified byte-identical across `x86_64` and `aarch64`: `sovereign_adamw_finetune_step.yaml` (1,245 B), `sovereign_flash_online_softmax.yaml` (1,835 B), `sovereign_grpo_rlvr_loss.yaml` (1,600 B), `sovereign_q4k_dot_kernel.yaml` (1,327 B), `sovereign_swiglu_ffn_layer.yaml` (1,668 B), `sovereign_rope_kv_cache_dot.yaml` (2,047 B), `sovereign_sampling_temp_logit.yaml` (1,243 B), plus HTML5 Canvas games/shaders `sovereign_breakout_game.yaml` (1,500 B), `sovereign_nbody_leapfrog_sim.yaml` (1,726 B), and `sovereign_raymarch_sdf_shader.yaml` (1,800 B).

### Ruchy `v5.19.0` Live on crates.io (`cargo install ruchy --version 5.19.0`, Refs #649)

- **Published & Verified (2026-12-21):** `ruchy v5.19.0` is live on [crates.io](https://crates.io/crates/ruchy) and [GitHub Releases](https://github.com/paiml/ruchy/releases/tag/v5.19.0) (`Cargo.lock == 6`, `aprender 0.82.0`, `src/ < 46,000` LOC, Fable52 adversarial audit `CONDITIONAL-GO` 5/5 PASS + all 4 residuals closed, mandatory pre-release 5-artifact self-play + `1,116`-file HF bundle export).
- **10 Dual-Host Hot-Loop Kernels (40 sealed sources):** `docs/benchmarks/vs-rust-speedup.json` + reproducible `scripts/bench-vs-rust-hot.sh` + layout-independent `scripts/verify-vs-rust-speedup.sh` (6/6 self-tests).
- **Complete Pure-YAML `< 2 KiB` Direct WASM ML & Sim Stack:** Added `sovereign_rmsnorm_kernel.yaml` (1,148 B), `sovereign_wave_sim_shader.yaml` (1,690 B), and `sovereign_boids_flocking_sim.yaml` (1,588 B), all verified byte-identical across `x86_64` and `aarch64`.
