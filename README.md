# ZEAL2 DEX

An immutable, permissionless decentralized exchange designed for IGRA with independent liquidity pools, permanent liquidity, and automated protocol-owned liquidity.

- **Development status:** Active development
- **Security status:** Unaudited
- **Network status:** Testnet preparation
- **Mainnet status:** Not deployed

This repository contains the current smart-contract candidate, public interfaces, SDK, regression tests, and reproducible build configuration. It is not a production release. Do not use these contracts to custody real assets.

## Project status

| Milestone | Status |
| --- | --- |
| Protocol specification | [Draft 8](docs/specifications/README.md) |
| Smart contract development | In development |
| Local regression tests | 141 passed, 0 failed, 0 skipped (source revision [1ee1650](https://github.com/hankwhite626-svg/zeal2-dex/commit/1ee1650a9e664343c71612ca35c6b95fa4245348)) |
| Testnet validation | Preparation; live validation not yet completed |
| Independent security audit | Pending |
| Mainnet deployment | Not deployed |

The English Markdown specification is maintained in ten chapters. It describes the pinned source revision and acceptance criteria; it is not a completed network validation or audit report.

## Protocol

- Independent constant-product liquidity pools; each swap is a single directed hop through PoolManager.
- Fee tiers: 1%, 0.5%, and 0.2%; core pools use 0.5%. No pool creation fee.
- Core POL targets native iKAS/ZEAL2 and IGRA/ZEAL2. Optional, bounded automation preserves user swap and independent exit rights.
- No protocol Router, upgrade administrator, or privileged emergency manager is provided by the candidate.
- Market execution protections remain in effect. Non-core inventory conversion is not implemented; isolated balances may remain unprocessed indefinitely.

### Architecture

```mermaid
flowchart TD
    User["Trader or liquidity provider"] --> PM["PoolManager"]
    PM --> Pool["IndependentPool (one per pool key)"]
    PM --> POL["POLManager"]
    POL --> Inventory["Inventory and paid work"]
    POL --> Oracle["PriceOracle (core pool observations)"]
    Oracle -. reads .-> Pool
    POL -. optional settlement .-> PM
    Inventory --> Core["Core permanent liquidity"]
    Pool --> LP["Liquidity-share accounting and exits"]
```

The diagram is a conceptual overview, not an execution call graph. Optional POL work is bounded and does not replace ordinary user swaps or LP exits.

### Trading fee distribution

The percentages below are shares of collected trading fees, not additional swap fees.

| Recipient | UI beneficiary selected | No UI beneficiary |
| --- | ---: | ---: |
| All existing liquidity shares, including permanent shares | 90% | 90% |
| Core protocol-owned liquidity (POL) | 6% | 6% |
| Pool permanent liquidity (PLL) | 2% | 4% |
| Selected UI beneficiary | 2% | 0% |
| **Total** | **100%** | **100%** |

All existing LP shares earn the 90% allocation proportionally. When the UI address is zero, its 2% goes to permanent liquidity in the originating pool. Core POL receives 6% in both cases and targets equal value in the two core pools.

See the [full Draft 8 protocol specification](docs/specifications/README.md), [protocol details](docs/protocol.md), [interfaces](docs/integration-11.8/abi/), and [manager function coverage](docs/testnet-prep/manager-abi.md).

## Build and test

On Linux x86-64 with Bash, curl, Node.js/npm and Python 3, run:

```sh
./scripts/bootstrap
./scripts/check
```

The bootstrap installs pinned tools, verifies their SHA-256 digests, and sets up the Solidity 0.8.30 compiler and Foundry 1.7.1. The check verifies fixtures, ABI, SDK calculations, runtime sizes, and the complete local Solidity regression suite. Foundry uses Cancun, via IR, one optimizer run, and no metadata hash.

The fixture files contain integer arithmetic cases, including historical arithmetic inputs: there are no transaction hashes, sender or recipient fields in the published fixtures. These are local test vectors, not a market-data archive.

Local tests and simulated Galleon profile behavior are not evidence of deployed contracts or real network acceptance. Actual sender billing, refunds, gas, code and initcode limits, deployment, and independent security review remain outstanding.
