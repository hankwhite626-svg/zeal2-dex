# Local validation

The standalone publication candidate was compiled with the pinned compiler and optimizer settings without access to historical archives, original development scripts, or experimental overlays.

| Check | Result |
|---|---|
| Solidity regression tests | 139 passed, 0 failed, 0 skipped (24 suites) |
| Interface selectors | 42 |
| Event topics | 28 |
| SDK quote vectors | 40, plus LP rounding checks |
| Fixture SHA-256 checks | 5 of 5 |
| Runtime bytecode | Identical to the development candidate |
| Creation bytecode | Identical to the development candidate |
| Public ABI | Identical to the development candidate |

Compiler settings: Solidity 0.8.30, Cancun, via IR, one optimizer run, no metadata hash. Build artifacts exclude constructor arguments and some dynamically generated child payloads.

| Contract | Runtime bytes | Complete local initcode bytes including arguments |
|---|---:|---:|
| PoolManager | 24,130 | 45,963 |
| POLManager | 23,989 | 24,264 |
| IndependentPool | 17,908 | 18,858 |
| PriceOracle | 12,939 | 13,130 |
| PoolCreationData (nested child) | 18,731 | 18,874 |

Complete initcode and nested child sizes are from the development candidate's local simulation; matching creation bytecode was confirmed. No real Galleon limits, actual deployment, sender billing or independent audit have been verified. This is not certification of mainnet readiness.
