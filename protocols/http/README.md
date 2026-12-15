# HTTP helpers

Pure functions exported through `Http.Form`, `Http.Links` and `Http.Retry`.
No transport, files, clocks, sleeping or random effects.

- `Form.encode` and `decode` preserve ordered/repeated form fields, decode `+`
  and percent escapes, and reject malformed escapes or invalid UTF-8
- `Links.parse` reads Link fields with quoted parameters, comma-containing URIs,
  and multiple relations, with a 64 KiB input bound
- `Retry.method` protects unsafe methods unless explicitly enabled
- `Retry.status` recognises 408, 429, 500, 502, 503 and 504
- `Retry.delay` accepts zero-based attempt, maximum milliseconds and caller-supplied
  randomness, honours integer Retry-After/X-Retry-In values, and caps jittered backoff

HTTP-date Retry-After values are not interpreted yet. The caller owns elapsed-time
budgets, cancellation, replayable request bodies and redirect credential policy.

```sh
roc check main.roc
roc test main.roc
```
