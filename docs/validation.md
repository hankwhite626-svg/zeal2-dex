# Draft 10 local validation

The unchanged optimized Solidity source tree is `cb36a175360581367b3c21c90fce034a75058bb4`. All results here concern local Cancun execution. The reviewed network profile enables paid work only on chain IDs 31337 and 38836.

| Contract | Observed runtime | Runtime free | Full initcode | Initcode free |
|---|---:|---:|---:|---:|
| PoolManager | 23464 | 1112 | 45312 | 3840 |
| POLManager | 23569 | 1007 | 23830 | 25322 |
| PriceOracle | 23561 | 1015 | 23808 | 25344 |
| IndependentPool | 18407 | 6169 | 19214 | 29938 |
| PoolCreationData | 19087 | 5489 | 19230 | 29922 |

The ordinary Forge suite passed 174 tests with no failures or skips. It includes 13 fuzz tests and two invariants with 8,192 calls each. The SDK passed 40 quote vectors and 2,193 cumulative postings. Both interface and implementation layouts were checked, including 48 selectors and 29 event topics.

The extended local suite includes 240 price and route comparisons, nine extreme cases, 12 fee combinations, 58 rollback cases, ten threshold checks, 40 fault cases, eight receipt reconstructions, seven entry boundaries and 756 creation gas observations. Of the gas observations, 252 use a separate simulation-only profile. A registration first supplies direct native refill when eligible. A market purchase during that same registration has no separate positive acceptance claim.

## Review limits

The gas-report run returned 141 passes and 33 failures. The same 33 reproduced under call isolation. A zero-price control reproduced 28 failure signatures; four tests require transient state across calls, and one combines a priced preview with isolated execution. A separate context probe observed the changed gas price and transient-state lifetime. All 33 passed in ordinary execution with full traces. The engineering review accepted the per-test attribution to the differing test contexts, using ordinary execution as the primary functional acceptance mode. The original instrumented failures remain recorded; they are not reported as passes.

## Engineering review status

The final local Slither scan contained 263 detector records. All records received a detector-specific local engineering disposition, including 41 prioritized high and medium records reviewed with additional source and test evidence. These are scanner records, not 263 confirmed vulnerabilities or fixes. Nine additional review-only defensive and arithmetic tests passed in an isolated local harness, including two fuzz tests of 1,024 cases each. Six detailed review traces also passed. The review harnesses and private evidence are separate from the published candidate and its ordinary 174-test suite.

The previously timed-out native Halmos assertions for `check_cost` and `check_rate` passed using cvc5-int with their original input domains and no added loop bounds. `check_rate` also passed with Bitwuzla. These are results for the stated assertions, not complete formal verification of the protocol.

An independent review of the archived local engineering evidence accepted the classifications, context attribution, and original assertion results for an unaudited development candidate. It did not independently rerun the toolchain or establish every cross-contract path. Full formal coverage, independent professional security audit, arbitrary external token behavior, target-network acceptance, and deployment approval remain outstanding. Publication of source code does not authorize funding, initialization, testnet deployment, or mainnet deployment.

## Local equivalence checks

| Stream | Completed | Total gas | Paid iKAS | Final free iKAS |
|---|---:|---:|---:|---:|
| Continuous | 10,000 | 2,135,220,268 | 24.112168 | 299.022662 |
| Recurring | 10,000 | 2,145,512,094 | 34.177096 | 299.517194 |
| Mixed | 3,000 | 2,028,578,294 | 0.000321534 | 299.999678466 |
| Separate low-price control | 1,875 | 576,560,466 | 0.021420576 | 299.978579424 |

During the mixed sequence, 300 new IDs generated 30,000 native coins. Service payments totaled 7,500 and protocol income totaled 22,500. The manager ledger was reconciled after each operation.

The two long market streams showed 30 and 46 amount differences relative to R4. The 76 targeted records comprise 32 sales and 44 permanent mints. In paired local controls, matching each engine's post-receipt reserve path to the other engine's actual reimbursement schedule removed every observed amount difference. The same controls reproduced all 13 changes in refill or accounting work at the inclusive 299 boundary. These additional interventions are diagnostic only. No production parameter changed. All figures describe simulated local activity.
