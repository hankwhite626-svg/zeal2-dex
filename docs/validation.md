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

The gas-report run returned 141 passes and 33 failures. The 33 reproduced under call isolation. A zero-price control reproduced 28 failure signatures. Four tests require transient state across calls. One test combines a priced preview and isolated execution. A separate context probe observed the changed price and lifetime. These diagnostics do not turn the instrumented failures into passes.

Static review remains open. Formal coverage is incomplete. Local tests and bounded assertions do not establish safety for every input, token or network. There is no independent audit, release authorization or network acceptance.

## Local equivalence checks

| Stream | Completed | Total gas | Paid iKAS | Final free iKAS |
|---|---:|---:|---:|---:|
| Continuous | 10,000 | 2,135,220,268 | 24.112168 | 299.022662 |
| Recurring | 10,000 | 2,145,512,094 | 34.177096 | 299.517194 |
| Mixed | 3,000 | 2,028,578,294 | 0.000321534 | 299.999678466 |
| Separate low-price control | 1,875 | 576,560,466 | 0.021420576 | 299.978579424 |

During the mixed sequence, 300 new IDs generated 30,000 native coins. Service payments totaled 7,500 and protocol income totaled 22,500. The manager ledger was reconciled after each operation.

The two long market streams showed 30 and 46 amount differences relative to R4. The 76 targeted records comprise 32 sales and 44 permanent mints. In paired local controls, matching each engine's post-receipt reserve path to the other engine's actual reimbursement schedule removed every observed amount difference. The same controls reproduced all 13 changes in refill or accounting work at the inclusive 299 boundary. These additional interventions are diagnostic only. No production parameter changed. All figures describe simulated local activity.
