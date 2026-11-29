# Model Benchmarks

One report per release that was measured, produced by
`cli-bot --models-benchmark <file>`, kept as evidence of what the models on
the maintainer's hardware did at that point.

| Report | Ollama | Notes |
|---|---|---|
| [v0.2.1](v0.2.1.md) | 0.20.0 | The first benchmark run |
| [v0.2.2](v0.2.2.md) | 0.20.0 | Same models, re-run |
| [v0.3.2](v0.3.2.md) | 0.32.13 | The basis for choosing `ornith-1.5:9b`. Eleven of its 35 calls failed on the fixed 30-second timeout that v0.4.1 made configurable, so its ranking partly measured speed rather than answer quality |
| [v0.4.1](v0.4.1.md) | 0.32.13 | Re-run with configurable timeouts: seven of eight models reach 100% |

These measure speed and whether an answer came back at all. They do **not**
measure whether the command was correct, so they are not on their own a
reason to change the default model.
