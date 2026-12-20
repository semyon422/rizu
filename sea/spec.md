# Web And Server Architecture (`sea`)

## Goal
The `sea/` tree contains the website, server-side logic, and shared online infrastructure. It should provide clear patterns for HTTP resources, websocket communication, shared memory coordination, and typed remote APIs.

## User Experience
- Web pages should render correctly through the custom Lua stack and cooperate with HTMX navigation rules.
- Online features should deliver messages reliably across workers and websocket connections.
- Server-side code should expose explicit, documented remote contracts instead of ad hoc cross-context calls.

## Web Development Conventions

- Routing is handled by resource classes registered in `sea/app/Resources.lua`.
- New HTTP endpoints should typically be added by creating a resource class and registering it in the resources list.
- Frontend templates use `etlua`.
- Wiki pages in `sea/wiki/` use markdown processed through `etlua`, so embedded Lua is allowed where established by the codebase.
- For links that must do a full navigation rather than HTMX interception, set `hx-boost="false"`.

## Public leaderboard API

These read-only endpoints return JSON and accept anonymous requests.

- `GET /api/v2/leaderboards` returns a `leaderboards` array. Each object contains `id`, `name`, `mode` and `rating_calc`.
- `GET /api/v2/leaderboards/1` returns the board's description, mode, rating calculator, dates, rate, input mode filters, difficulty table IDs, timing and health settings, pass and judge requirements, nearest input policy and `allow_*` flags. Optional fields are omitted when unset.
- `GET /api/v2/rankings?type=play_time&page=2` ranks accounts by `play_count` (default), `charts` or `play_time`. The response contains `type`, `page`, `per_page` (50), `total_count`, `pages_count` and `entries`. Each entry has a `rank`, a `user` as described below and a numeric `value` in plays, charts or seconds. Higher values come first. Ties use ascending user ID.
- `GET /api/v2/leaderboards/{leaderboard_id}/rankings?skill=speed&page=2` returns one page of ranked players.

The leaderboard ID and page are positive decimal integers. The page defaults to 1 and is capped at the last page. An empty leaderboard returns page 1, zero pages and an empty entries array. The default skill is `overall`. Leaderboards with `rating_calc` set to `rizu` also support `speed`, `stamina`, `jacks` and `technical`.

The leaderboard rankings response contains `leaderboard_id`, `skill`, `page`, `per_page` (50), `total_count`, `pages_count` and `entries`. Each entry includes

- `rank` and `rating` for the selected skill
- `accuracy` as a normalized fraction, `ranked_plays` and `total_plays`
- `user` with `id`, `name`, `country_code`, `online`, `enable_gradient`, `color_left` and `color_right`
- For overall rankings only, `rank_change` and `rating_change` over 31 days. Positive numbers indicate improvement. Missing history produces zero changes.

Errors contain `error.code` and `error.message`. Invalid parameters produce HTTP 400 with `invalid_leaderboard_id`, `invalid_page`, `invalid_type` or `invalid_skill`. An unknown leaderboard produces HTTP 404 with `leaderboard_not_found`.

## Public user API

These read-only endpoints accept anonymous requests. User IDs and leaderboard IDs are positive decimal integers. Profiles, scores, history and stats default to leaderboard 1. Use `GET /api/v2/leaderboards` to discover other IDs.

- `GET /api/v2/users?search=nimue&page=1` finds a literal substring of a username, ignoring ASCII case. Omit `search` to browse all users. The response includes `page`, `per_page` (50), `total_count`, `pages_count` and `users` ordered by name then ID. Each user has `id`, `name`, `avatar` and `country_code`. Pages follow the same limits as rankings.
- `GET /api/v2/users/42/history?leaderboard_id=1` returns `user_id`, `leaderboard_id` and `days` in chronological order. Each day has a UTC `date`, `rank`, `rating` and normalized `accuracy`. The 90 days end on the last stored update. Users without history have an empty array.
- `GET /api/v2/users/42/stats?leaderboard_id=1` returns `user_id`, `leaderboard_id`, `total_plays`, `play_time` in seconds and `ranked_plays` when a leaderboard entry exists.
- `GET /api/v2/users/42/badges` returns `user_id` and a `badges` array of badge names.
- `GET /api/v2/users/42/dans` returns `user_id` and the profile's highest clear in each category, sorted by descending level. The `dans` array contains `dan_id`, `category`, `name`, `level`, `rate` and `time`.
- `GET /api/v2/users/42?leaderboard_id=1` returns the public profile with `id`, `name`, `avatar`, `country_code`, `online`, `created_at` (Unix time), `play_time` (seconds across all leaderboards), `leaderboard_id` and `rating`. Players with a leaderboard entry also have `rank`, `accuracy` (a fraction from 0 to 1) and numeric `skills` for speed, stamina, jacks and technical.
- `GET /api/v2/users/42/scores?leaderboard_id=1&category=recent` returns `user_id`, `leaderboard_id`, `category` and a `scores` array of up to 100 valid plays. Categories match the profile tabs. Use `top` (default) for best ratings, `first` for first places or `recent` for recent submissions. Each score has an `id`, numeric `rating`, `rating_calc`, raw `accuracy`, normalized `norm_accuracy` (0 to 1), `created_at` (Unix time), `grade` and `mods`. The `chartmeta` and `chartdiff` objects are included when available.
- `GET /api/v2/users/42/activity` returns `user_id` and a chronological `days` array from the profile's one-year activity graph. Each recorded day has a local `date` in YYYY-MM-DD format and a `count`. Missing days count as zero.

Errors contain `error.code` and `error.message`. Invalid inputs return HTTP 400 with `invalid_user_id`, `invalid_leaderboard_id`, `invalid_search` (invalid UTF-8, NUL or over 32 characters), `invalid_page` or `invalid_category`. Missing records return HTTP 404 with `user_not_found` or `leaderboard_not_found`.

## Resource Annotation Convention

- Web resources should use EmmyLua class annotations in the form:

```lua
---@class sea.MyResource: web.IResource
```

## Shared Memory And Repositories

- Use `web.SharedMemory` from `aqua/web/nginx/SharedMemory.lua` to access OpenResty shared dictionaries.
- Shared dictionaries must be declared in `nginx_config.lua` under `shared_dicts`.
- Wrap shared dictionary access in dedicated repo classes instead of scattering raw key usage.
- Initialize those repos from the shared-memory instance passed through the app setup.

## ICC And Remote Patterns

- ICC means inter-context communication between server and client, worker and worker, or thread and thread.
- Remote-facing APIs typically consist of:
  - a real implementation object such as `ServerRemote`,
  - a proxy `icc.Remote` on the caller side,
  - a validation wrapper for type safety and tooling,
  - a whitelist entry in `sea/app/remotes/whitelist.lua`.

## Architecture Decisions

### ADR: Single-host container deployment
- The baseline container deployment is one Docker Compose project containing OpenResty and NATS. Atomic release layout and operational details are defined in `deploy/spec.md`.
- Docker Compose mounts the selected application release into the official OpenResty image and mounts persistent configuration/state separately; it does not build an application image.
- OpenResty and NATS use host networking on Linux to preserve the existing loopback-only reverse-proxy and NATS contracts.
- NATS binds its client and monitoring ports to loopback and is not exposed publicly.
- Configuration, SQLite (including WAL/SHM sidecars), and content-addressed chart and replay storage live under the single `server-state/` directory, which is mounted separately from immutable application releases.
- Docker does not compile or download application dependencies. The checkout must contain compatible prebuilt `tree/` Lua modules and `bin/linux64/` native libraries, including the repository-pinned SQLite build. Compose may pull the pinned OpenResty and NATS images when they are missing locally.
- The container exposes only Rizu's server-specific 7z, iconv, and SQLite libraries through `LD_LIBRARY_PATH`. OpenResty and Lua SSL modules use the container image's OpenSSL instead of the game runtime's bundled OpenSSL.
- The OpenResty container runs as the invoking host UID and GID so its worker can update the mounted SQLite database, create WAL files, and write runtime logs without changing checkout ownership. `make` exports these IDs; direct Compose usage defaults both to `1000`.
- Server replay computation uses the fake audio provider. The server module graph must not load BASS or require game audio libraries; the BASS provider is loaded lazily only when audio is explicitly enabled.

### ADR: NATS Broadcast Transport
- Cross-worker and cross-connection fan-out uses NATS pub/sub via `icc.BroadcastingPeer`.
- `UserConnections:broadcastAll()`, `:broadcastRoom(room_id)`, and `:broadcastUser(user_id)` return no-return remotes backed by `BroadcastingPeer`.
- Broadcasts are best-effort: `BroadcastingPeer:send()` returns `0` on publish failure (prints warning, doesn't crash the caller).
- NATS subjects follow the pattern `icc.broadcast.{scope}.{id}` where scope is `all`, `room`, or `user`.
- `sea.Peer:subscribe(subject)` and `:unsubscribe(subject)` manage NATS subscriptions with SID tracking. Idempotent, silently no-ops if NATS is unavailable.
- `Peer:setup_dispatch(client_task_handler)` installs the NATS→WebSocket dispatcher on the peer.
- `sea.NatsScope` lazily stores the connection in the current `ngx.ctx`; the application handle and both compute/effect timer callbacks finalize their captured scope on success or exception. Finalization drops the context reference and closes the receiver/socket without creating an unused connection. Each request/timer has independent ownership. Nested invocation of the scope wrapper within the same context is not supported; wrap only the outer lifecycle boundary.
- Each OpenResty request owns its `RestyNats` connection through `ngx.ctx`. Lua cosockets are request-bound and must not be cached in worker-global application state or reused by another WebSocket request. `RestyNats` handles connection failure gracefully: returns `(nil, err)` instead of crashing. Caches initial connect failure to avoid retry storms. On receive loop death (socket error, parse error), resets state so subsequent calls reconnect automatically.

### ADR: Connection Tracking
- `UserConnectionsRepo` tracks connections using `c:{peer_id}` keys in shared memory with TTL.
- Online status is derived from active connections — no separate `u:` key. `isUserOnline()` checks `getPeerIdsByUserId()`.
- `getPeerIdsByUserId()` returns all peer IDs for a user (supports multi-socket users).
- `UserConnections:getOnlineUsers()` collects unique user IDs from connections and fetches in a single batch query via `UsersRepo:getUsersByIds(ids)`.
- `EMPTY_USER` is used for both anonymous and deleted users — both behave identically (`isAnon()` returns true).

### ADR: Context-Injection Remote Dispatch
- `icc.RemoteHandler` dispatches incoming paths against the real remote object and injects connection context into `self`.
- `IClientRemoteContext` and `IServerRemoteContext` exist for shared field annotations only and should not grow behavior methods.

### ADR: Subscription Lifecycle
- NATS subscriptions are managed by domain objects, not by `AuthServerRemote` or `MultiplayerServerRemote`.
- `Domain:onAuth()` subscribes to `icc.broadcast.user.{user_id}`.
- `Multiplayer:joinRoom()` subscribes to `icc.broadcast.room.{room_id}`; `leaveRoom()` unsubscribes.
- `WebsocketResource` subscribes to `icc.peer.{peer_id}` and `icc.broadcast.all` before `onConnect`.
- All subscription SIDs are cleaned up in `peer.broadcast_sids` on disconnect, including an exception from `onConnect` or the receive loop. Domain disconnect cleanup follows unsubscription; the enclosing application scope then physically closes NATS even if domain cleanup fails. Failed handshakes never register a domain connection, but still release any initial inbox subscription by closing NATS.
- Application lifecycle ownership does not change queue encoding, remote whitelists, or peer/context injection. See `aqua/icc/nats/spec.md` for receiver cancellation and no-pooling constraints.

## Verification

- For remote-contract changes, verify:
  - remote wrapper and real implementation stay aligned,
  - whitelist entries are updated,
  - queue encoding and decoding still match,
  - tests cover message payloads where practical.
- For broadcast changes, verify:
  - `BroadcastingPeer` subjects match `Peer:subscribe()` subjects,
  - subscription/unsubscription pairs are balanced,
  - NATS failure doesn't crash the connection.
