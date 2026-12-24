# Draft 10 PoolManager function coverage

Present means the selector and full ABI match. Functional limits remain as recorded below.
The restricted payable receiver has no selector and is checked separately.

| Function | Selector | Status | Scope |
|---|---|---|---|
| activate | 0x0f15f4c0 | Present | Local launch, rollback and retry. Real peer and marker rehearsals. |
| addLiquidity | 0x9b166511 | Present | Single-pool caller-funded requests. |
| availableIncome | 0x45cf9022 | Present | Opening income excluding current swap fees. |
| claimUI | 0xfc712fa0 | Present | Pay whole units, retain UI ticks and attempt optional work. |
| commitIncome | 0x1364f1c3 | Present | One-use ticket, bound runtime and three independent opening caps. |
| custody | 0xe41e91ef | Present | Physical balance, assigned ticks, surplus and coverage. |
| fundPool | 0x33488a4e | Present | Bound sender, operation, amounts and one consumption. |
| gasReserve | 0xeea7570e | Present | Free and target native reserve. |
| neighbor | 0xd1d774ed | Present | Registered pool IDs or the non-core income asset index. |
| poolAddress | 0xf80cb132 | Present | One registered address per key. |
| poolId | 0xbca5d1a3 | Present | Canonical sorted assets and validated fee. |
| protocolConfig | 0xf5efbb4f | Present | 15 outputs. Local and Galleon profiles with shared conversion clock. |
| refill | 0x9ed0692b | Present | Direct native refills only. No payment or swap. |
| removeLiquidity | 0xebffa6a1 | Present | Single-pool caller-funded requests. |
| seedPool | 0xfaf0b8f4 | Present | Exact principal plus 100 iKAS for a new ID. Service=true pays 50 iKAS to the eligible sender on creation only. |
| settle | 0xca145293 | Present | Bound one-use callback. No payer or gas field. |
| startPublic | 0x4d86dcc5 | Present | Bound POLManager only. Fresh public snapshot. |
| swapExactIn | 0xf761e621 | Present | Single-pool caller-funded requests. |
| swapExactOut | 0x9bb3fba6 | Present | Single-pool caller-funded requests. |
| uiCredit | 0xa719c6d3 | Present | Per beneficiary and input asset. |
| unbatched | 0x09140974 | Present | Fee income less successful commitments and refills. |
