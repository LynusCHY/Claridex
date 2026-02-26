# Claridex

**A decentralized contract registry and event indexer for the Stacks blockchain.**

Claridex is an open, on-chain alternative to subgraph-style indexers. It allows developers to register their Clarity smart contracts, track on-chain events, and query indexed data — all anchored to Bitcoin through Stacks.

---

## Why Claridex?

Existing subgraph solutions (like The Graph) are EVM-centric and require off-chain infrastructure with centralized trust assumptions. Claridex brings the registry and event accountability layer **on-chain** using Clarity, giving you:

- **Verifiable indexing** — Event records are stored on-chain with payload hashes, making tampering detectable
- **Bitcoin finality** — All indexed data is secured by Bitcoin's PoW through Stacks
- **Permissioned indexers** — Only authorized nodes can write events, preventing spam
- **Predictable contracts** — Clarity's decidability means no reentrancy bugs or hidden surprises

---

## Architecture

```
Off-chain Indexer Node (Chainhook-based)
        │
        │  watches contract events
        ▼
  claridex.clar  ◄──── Developer registers contract
        │
        │  stores event hashes + metadata
        ▼
   Stacks Chain (anchored to Bitcoin)
```

### Core Components

| Component | Description |
|---|---|
| `contract-registry` | Map of registered contracts with owner, ABI hash, and metadata |
| `event-index` | Map of indexed events keyed by `{contract, event-id}` |
| `authorized-indexers` | Whitelist of indexer nodes permitted to write events |
| Admin functions | Pause switch, indexer management |

---

## Smart Contract

The core contract is written in **Clarity** and lives at `claridex.clar`.

### Key Functions

#### Registry
```clarity
;; Register your contract for indexing
(register-contract contract name description abi-hash)

;; Update metadata
(update-contract contract description abi-hash)

;; Deactivate a contract
(deactivate-contract contract)
```

#### Event Indexing
```clarity
;; Index an event (authorized indexers only)
(index-event contract event-name payload-hash)
```

#### Read-Only Queries
```clarity
;; Look up a contract
(get-contract contract)

;; Get a specific event
(get-event contract event-id)

;; Global stats
(get-total-contracts)
(get-total-events)
```

---

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) — Clarity development toolchain
- [Stacks Wallet](https://wallet.hiro.so/) — for testnet deployment

### Installation

```bash
git clone https://github.com/LynusCHY/claridex
cd claridex
clarinet check        # validate contract syntax
clarinet test         # run test suite
```

### Deploy to Testnet

```bash
clarinet deployments apply --testnet
```

### Deploy to Mainnet

```bash
clarinet deployments apply --mainnet
```

---

## Usage Example

**1. Register your contract:**
```clarity
(contract-call? .claridex register-contract
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM.my-defi-contract
  "My DeFi Protocol"
  "Lending and borrowing protocol on Stacks"
  0x...abihash...
)
```

**2. Run an indexer node** (using Chainhook):
```bash
chainhook predicates apply claridex-predicate.json --testnet
```

**3. Query indexed events:**
```clarity
(contract-call? .claridex get-event
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM.my-defi-contract
  u0
)
```

## Contributing

Pull requests are welcome! Please open an issue first to discuss major changes. 