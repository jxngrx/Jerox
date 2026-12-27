# NOTES — JX-1 Jerox Cloudflare Worker AI Proxy

- Baseline commit: `6291a5d` (`project/` already copied and committed).
- Environment check: `node v24.15.0`, `npm 11.13.0`, `swift 6.3.3`, `/` has `3.7Gi` free (tight — above 3 GB build floor, clean up build artifacts immediately).
- Sandbox has no network access:
  - Worker will have zero runtime dependencies and be tested via `node --test` (Node 24 native TS execution) against an in-process fake HTTP upstream.
  - Official Cloudflare doc URLs and pricing formulas will be included in `project/worker/README.md`, with live published prices marked `TODO(user)` where they cannot be fetched offline.
- Xcode project uses `PBXFileSystemSynchronizedRootGroup`, so adding `project/Jerox/Rephrase/JeroxProxy.swift` requires zero edits to `project.pbxproj`.
- Steps completed:
  - `GRILL.md` and `SPEC.md` written before any code.
  - `project/worker/` implemented (zero-dependency TS Worker, `validation.ts`, `quota.ts` with `MemoryQuotaStore` + `DailyQuotaDO`, `index.ts`, `wrangler.toml`, `package.json`, `tsconfig.json`, `README.md` with deploy steps + Cloudflare doc URLs + 100/1k/10k DAU cost formulas with `TODO(user)` live rates).
  - Worker tests: `node --test project/worker/test/worker.test.ts` → **13/13 pass**.
  - Swift client `project/Jerox/Rephrase/JeroxProxy.swift` and minimal hooks in `AIRequest.swift`, `NotchCircleAskController.swift`, `SettingsView.swift`, `Makefile`, `ClipboardHistory.swift`.
  - `make -C project test` → **passed** (`self-check passed`).
  - `xcodebuild` → exit 65 due to sandbox blocking `swift-plugin-server` for `@Observable` macros; **zero errors in changed files**; `project/build/` deleted.
  - Secret scan → `NO_SECRETS_FOUND`.
  - `CHANGES.patch` (87,385 bytes) and `DONE.md` written.
- Open note: `.git/index.lock` is read-only in this sandbox, so changes remain uncommitted in the working tree and captured in `CHANGES.patch`.
