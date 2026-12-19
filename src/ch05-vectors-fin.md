# 5. Vectors, Contracts, and `Fin n`

`Fin n` carries a statically checked in-bounds index for `Vec T n`, and
`requires` states preconditions checked at entry or discharged by Lean 4.15.0:

```ruchy
{{#include ../listings/ch05_vectors_fin.ruchy}}
```

Output: `14.0`. Inspect obligations with `ruchy prove listings/ch05_vectors_fin.ruchy`.
