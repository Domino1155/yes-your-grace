# Shared Network Contracts

This folder is the single source of truth for the browser-to-server WebSocket contract.

| File | Purpose |
| --- | --- |
| `v1.ts` | Implemented Phase 0 protocol v1: constants, message types, runtime client-message parser and server-message parser. No runtime dependencies. |
| `index.ts` | Barrel export for protocol v1. |

The Node server imports these contracts from `shared/protocol/` through the server build. The Godot client cannot import TypeScript, so its wire format is documented in [docs/NETWORK_PROTOCOL.md](../../docs/NETWORK_PROTOCOL.md). Any change to the wire format must update the contract, the server, the Godot client constants, the tests and that document together.

Protocol v1 is the small connection proof. Gameplay messages (lobby, input, snapshots, results) are planned for Phase 5 and are not part of this contract yet. A breaking protocol change needs a new version and subprotocol name.
