# SpidyHub test channel

Candidate 3.7.116, pinned to commit `f4a6fcc14fa0c25d4d072bd8567b728e21ab6692`.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Agawish24/spidyhub-loader/testing/loader.lua"))()
```

This testing branch does not update the production main loader. Gameplay acceptance
is still required before promotion. It uses the same account settings, receipts and
continuation cache as production; it is not a separate profile or game session.
Run only when ready to replace the current runtime. Restart using the production
loadstring to return to the released version. Do not merge this branch into main;
promote the original accepted candidate instead.

The original candidate distribution notice follows. Its main loadstring is the
production entrypoint, not this test entrypoint.

---

# SpidyHub loader

Keyless distribution of the generated SpidyHub runtime, version 3.7.116.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Agawish24/spidyhub-loader/main/loader.lua"))()
```

This repository contains the public loader, generated runtime releases, and release
metadata. Development source and history live in a separate private repository.
The generated runtime is locally obfuscated executable client code. Obfuscation
raises the cost of casual copying; it does not make client code or values secret.
Historical releases remain available and may contain readable code.
No account tokens, Discord setup, or license keys are required.

The loader uses an immutable runtime path so cached loaders can still load their
matching release. Old releases are retained. The SHA256 is a release identifier;
the client relies on HTTPS and does not independently verify it. The loader caches
each release separately on supported executors and checks its byte count and
compilability before reuse. Local cache files have the same trust as other local
executor scripts; these checks are not cryptographic integrity verification.
A progress panel appears before the runtime download begins.
Cache misses use jsDelivr first and fall back to GitHub on download failure or
an unexpected response size. No user or account data is sent to the CDN.

This release reports activity to the SpidyHub control service at startup and
approximately every five minutes: Roblox username/UserId, experience ID, runtime
version and random installation/launch IDs. Installation IDs are hashed on the
server. No hardware fingerprint is collected. Activity counts are estimates;
client-side bans can be bypassed and do not affect the Roblox account itself.
Only updated clients are counted. The service uses a Free plan and backs off
during outages; it does not upgrade billing automatically.

Distribution does not establish live gameplay verification. The current build is
classified as `game-client-unverified`.

Based on Prometheus by Elias Oelschner, https://github.com/prometheus-lua/Prometheus
