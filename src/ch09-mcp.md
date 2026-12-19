# 9. MCP Tools and Secret Taint

Functions marked `tool def` are served over MCP (`ruchy serve`, stdio or
loopback HTTP with bearer token checked via `secret.matches`) and can be called
directly:

```ruchy
{{#include ../listings/ch09_mcp.ruchy}}
```

Output: `42`. Values of type `secret T` cannot flow to output, branches, or
tool arguments.
