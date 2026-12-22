# ZEAL2 DEX

An immutable, permissionless decentralized exchange designed for IGRA with independent liquidity pools, permanent liquidity, and automated protocol-owned liquidity.

- **Development status:** Active development
- **Security status:** Unaudited
- **Network status:** Testnet preparation
- **Mainnet status:** Not deployed

This repository contains the current smart-contract candidate, public interfaces, SDK, regression tests, and reproducible build configuration. It is not a production release. Do not use these contracts to custody real assets.

## Protocol

- Independent constant-product liquidity pools; each swap is a single directed hop through PoolManager.
- Fee tiers: 1%, 0.5%, and 0.2%; core pools use 0.5%. No pool creation fee.
- When a UI beneficiary is designated, trading fees are distributed 80% to LPs, 12% to core protocol-owned liquidity, 4% to pool permanent liquidity, and 4% to the UI beneficiary. Without one, the UI portion accrues to core POL.
- Core POL targets native iKAS/ZEAL2 and IGRA/ZEAL2. Optional, bounded automation preserves user swap and independent exit rights.
- No protocol Router, upgrade administrator, or privileged emergency manager is provided by the candidate.
- Market execution protections remain in effect. Non-core inventory conversion is not implemented; isolated balances may remain unprocessed indefinitely.

See [protocol details](docs/protocol.md), [interfaces](docs/integration-11.8/abi/), and [manager function coverage](docs/testnet-prep/manager-abi.md).

## Build and test

On Linux x86-64 with Bash, curl, Node.js/npm and Python 3, run:

```sh
./scripts/bootstrap
./scripts/check
```

The bootstrap installs pinned tools, verifies their SHA-256 digests, and sets up the Solidity 0.8.30 compiler and Foundry 1.7.1. The check verifies fixtures, ABI, SDK calculations, runtime sizes, and the complete local Solidity regression suite. Foundry uses Cancun, via IR, one optimizer run, and no metadata hash.

The fixture files contain integer arithmetic cases, including historical arithmetic inputs: there are no transaction hashes, sender or recipient fields in the published fixtures. These are local test vectors, not a market-data archive.

Local tests and simulated Galleon profile behavior are not evidence of deployed contracts or real network acceptance. Actual sender billing, refunds, gas, code and initcode limits, deployment, and independent security review remain outstanding.
