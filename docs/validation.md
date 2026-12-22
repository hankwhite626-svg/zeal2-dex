# Local validation

The fee allocation candidate was rebuilt independently with pinned tools. Development status remains active development and unaudited; no testnet or mainnet deployment is represented.

| Check | Result |
| --- | --- |
| Solidity regression tests | 141 passed, 0 failed, 0 skipped (24 suites) |
| Prior regression coverage | All 139 original test names retained |
| Additional tests | Fee split fuzz test (1,024 runs); exact capacity edge at all supported fee tiers |
| Interface selectors and event topics | 42 selectors, 28 topics; unchanged |
| SDK quote vectors | 40, plus LP rounding checks |
| Historical posting vectors | 2,193; input quantities unchanged |
| Independent integer fee checks | 100,000 deterministic cases |
| Fixture SHA-256 checks | 5 of 5 |
| Public ABI | Identical to previous candidate |

Compiler settings: Solidity 0.8.30, Cancun, via IR, one optimizer run, no metadata hash. Bytecode changes are expected because the fee allocation changed.

| Contract | Previous runtime bytes | Current runtime bytes | Current complete local initcode bytes |
| --- | ---: | ---: | ---: |
| PoolManager | 24,130 | 24,154 | 46,117 |
| POLManager | 23,989 | 23,989 | 24,264 |
| IndependentPool | 17,908 | 18,010 | 18,986 |
| PriceOracle | 12,939 | 12,961 | 13,152 |
| PoolCreationData (nested child) | 18,731 | 18,859 | 19,002 |

Runtime and complete initcode include the actual nested data payload and constructor arguments where applicable. The simulated limits are 24,576 runtime bytes and 49,152 initcode bytes; PoolManager has 422 bytes of runtime headroom and POLManager has 587.

## Offline signed transaction comparison

The same 500 primary swap inputs were executed in each candidate on isolated Cancun VM fixtures. Each run checks sender cash flow against receipt cost, fee conservation and custody, gas credit and reserve reconciliation, and independent liquidity reservations.

| Metric | Previous split | 90/6 candidate |
| --- | ---: | ---: |
| Successful primary swaps | 500 | 500 |
| Median receipt gas | 569,383 | 569,756 |
| Total primary receipt gas | 291,227,615 | 291,353,798 |
| Core A permanent deposits | 82 | 82 |
| Core B permanent deposits | 55 | 56 |
| Market conversions | 1 | 1 |
| Minimum free native reserve (iKAS) | 298.922494 | 298.770725 |

These are finite local fixtures, not a guarantee of future work rates or live network billing.

A separate zero-reserve low-income scenario used the same initial ZEAL2 income and one 3,125 iKAS native swap at transaction 101 under a simulated 2,000 Gwei price. Both candidates received a direct refill at transaction 102: 5 iKAS previously, 1.875 iKAS now. The previous candidate first earned a paid credit at transaction 107 and finished with 299.368270 iKAS free. With the new fee split there was no paid credit within 250 swaps; free funds remained 1.875 iKAS, below the conservative 2.8 iKAS cost bound. An otherwise identical new-candidate scenario with a second 3,125 iKAS native swap at transaction 201 first earned paid credit at transaction 203 and finished with 299.367770 iKAS free. All runs preserved custody and reserve reconciliation.

The 6% core POL allocation slows funding relative to the former 12%/16% allocation. If native income is insufficient, optional POL execution may wait indefinitely. No change to the reserve, opening threshold, paid-work criteria, asset ownership, or main swap and LP exits has been introduced.

Actual Galleon sender billing, refunds, deployment limits, long-term network performance and independent security audit remain unverified. Local VM success is not evidence of mainnet readiness.
