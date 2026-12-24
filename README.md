# ZEAL2 DEX

**Draft 10 — Pre-Mainnet Development Candidate**

ZEAL2 is a permissionless exchange for independent two-asset pools on IGRA. Each pool holds its own reserves and keeps ordinary withdrawals local. PoolManager handles shared settlement. POLManager and PriceOracle support bounded protocol liquidity operations. There is no administrative upgrade or pause function.

Start with the [complete English specification](docs/Draft-10.md). New ordinary pools cost 100 native iKAS above principal. Reopening an existing closed key is exempt. Clients migrating from the old seed interface must append a service flag and verify the registry first.

| Resource | Purpose |
|---|---|
| [Architecture](docs/architecture.md) | Custody, immutable bindings and calls |
| [ABI and event guide](docs/abi/README.md) | Selectors, payloads and receipt reconciliation |
| [Developer guide](docs/development.md) | Reproducible local build, Python SDK and tests |
| [Local validation](docs/validation.md) | Results, exclusions and open review |
| [Initialization](docs/deployment.md) | Constructor inputs and acceptance checks |
| [Reporting](SECURITY.md) | Responsible disclosure |
| [License](LICENSE) | Existing MIT terms |

## Specification index

[01 Basic Specification](docs/Draft-10.md#01-basic-specification) · [02 Smart Contract Architecture](docs/Draft-10.md#02-smart-contract-architecture) · [03 Mathematical Model](docs/Draft-10.md#03-mathematical-model) · [04 Asset Accounting Model](docs/Draft-10.md#04-asset-accounting-model) · [05 Data Structures](docs/Draft-10.md#05-data-structures) · [06 Contract Interfaces](docs/Draft-10.md#06-contract-interfaces) · [07 POL Automation](docs/Draft-10.md#07-pol-automation) · [08 Security Architecture](docs/Draft-10.md#08-security-architecture) · [09 Testing and Acceptance](docs/Draft-10.md#09-testing-and-acceptance) · [10 Deployment and Initialization](docs/Draft-10.md#10-deployment-and-initialization)

## Version history

Draft 8 established the 90/6/2/2 and 90/6/4/0 splits. Draft 9 introduced bounded market work and direct reimbursement. Its revisions separated non-core inventory and output tests, capped actual payments, retained per-call valuation and added creation fee settlement. Draft 10 consolidates the optimized R4 implementation with those rules unchanged. Historical names in tests identify regression scenarios.

This development candidate is unaudited. No deployment or public-network acceptance is asserted.
