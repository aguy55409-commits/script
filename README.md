# Game Security Tools (Potassium)

For **your** Roblox game. Run in-game with Potassium.

## Banana Client — UI shell + dumper (`banana-piston-bootstrap.luau`)

**Banana Client** uses the **guilibrary** menu only (local `pistonware/guilibrary.lua` + `assets/`). It does **not** load upstream `main.lua`, Luarmor, or key flows. Profile writes and upstream GitHub/Luarmor HTTP are blocked; watermark/notifications show **BANANA**.

**Inject (public repo):**

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/aguy55409-commits/script/main/banana-piston-bootstrap.luau", true))()
```

**Potassium workspace:** keep `guilibrary.lua`, `assets/`, and optional empty `profiles/` under `workspace/pistonware/`. Run `script/banana-piston-bootstrap.luau` or the alias `banana-bootstrap.luau`. Dumps go to `pistonware/dumps/<PlaceId>/`.

Legacy filename `banana-piston-bootstrap.luau` is kept for pinned GitHub URLs; `banana-bootstrap.luau` is the short workspace alias.

---

## Pistonware UI — custom bootstrap (`pistonware-custom-bootstrap.luau`)

Reuses **Pistonware's** `guilibrary.lua` + `main.lua` (their look and module loader) without the broken monolithic `pistonware-loader-dev.luau`. Skips the Luarmor key gate, prefetches GitHub essentials, and loads BedWars from GitLab.

**One-liner (public script repo):**

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/aguy55409-commits/script/main/pistonware-custom-bootstrap.luau", true))()
```

**Potassium workspace:** copy upstream `pistonware/` from `AppData/Local/Potassium/workspace/pistonware` (at least `guilibrary.lua`, `assets/`, profiles) so the UI does not re-download ~2MB on every inject. Bootstrap can still fetch `main.lua`, `universal.lua`, and place adapters from GitHub when missing.

**Still upstream:** `guilibrary.lua`, game adapters, `universal.lua`, GitLab `bedwars.lua` payload (LuaArmor inside the payload; bypassed via hooks).

## Cobalt Redux — combat module (`cobalt-redux.luau`)

Legit aimbot, rage orbit, ESP, triggerbot. Menu: **RightShift** / **Insert**.

**Private repo (recommended)** — `game:HttpGet` cannot read private GitHub files. Use a PAT:

```lua
local T = "YOUR_GITHUB_TOKEN" -- repo Contents: Read
local U = "https://api.github.com/repos/aguy55409-commits/script/contents/cobalt-redux.luau?ref=main"
local R = (syn and syn.request or http and http.request or request)({
	Url = U,
	Headers = { Authorization = "Bearer " .. T, Accept = "application/vnd.github.raw", ["User-Agent"] = "CobaltRedux" },
})
loadstring(R.Body)()
```

**Public repo one-liner:**

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/aguy55409-commits/script/main/cobalt-redux.luau", true))()
```

**Loader file** — open `cobalt-redux-loadstring.luau`, paste your token into `GITHUB_TOKEN`, then execute that file in your executor (do not HttpGet the loader from a private repo).

**No token?** Load `cobalt-redux.luau` directly from your executor file browser.

---

## 1. Full security audit (`script.luau`)

Remotes + client script scan + per-remote security checks.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/aguy55409-commits/script/main/script.luau", true))()
```

## 2. Speed exploit test (`speed-test.luau`)

**Fake treadmill simulation** (no RakNet). **Record** on treadmill saves which `FireServer` payloads raised `leaderstats.Speed`. **START** replays that profile constantly anywhere.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/aguy55409-commits/script/main/speed-test.luau", true))()
```

**Controls:** Start speed, add per tick, interval. **Start** / **Stop**.

If speed only changes briefly or only on your screen → server validation is working. If speed sticks or goes crazy → patch `SetCustomSpeed` / `UpdateSpeed` handlers in Studio.

## Notes

- Repo is **private** — use a GitHub PAT or load the `.luau` file locally. Public repos can use plain `HttpGet`.
- `[VULN]` on the probe = client *can send* — server must reject in the handler.
