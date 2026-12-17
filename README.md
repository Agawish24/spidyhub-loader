# SpidyHub loader

Keyless distribution of the generated SpidyHub runtime, version 3.7.16.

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
the client relies on HTTPS and does not independently verify it.

Distribution does not establish live gameplay verification. The current build is
classified as `game-client-unverified`.
