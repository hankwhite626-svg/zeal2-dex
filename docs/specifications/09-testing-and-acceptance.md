# ZEAL2 DEX — Draft 8 | Chapter 09

[Specification index](README.md) · [Source revision 1ee1650](https://github.com/hankwhite626-svg/zeal2-dex/tree/1ee1650a9e664343c71612ca35c6b95fa4245348)

## 09 Tests and Acceptance

### 09.01 What counts as a pass

Stage 09 defines what the complete Stage 11 build must demonstrate. Stage 12 repeats applicable checks on IGRA testnet. Stage 13 independently reviews the exact candidate and fixes. Keep model results, isolated fixtures, integrated receipts and target-network results in separate evidence sets.

| Group | Chapters | Minimum evidence |
| --- | --- | --- |
| T01 · Trading | 01, 03, 04 | Independent integer quotes, allocations and physical transfers |
| T02 · LP and PLL | 02–05, 08 | Payouts, local backing, closure and fresh epochs |
| T03 · POL | 04, 05, 07 | Income, stock, four reservations, deferrals and progress |
| T04 · Gas | 03–08 | Paired receipts, payer, reserve, limits and claims |
| T05 · Integration | 02, 05, 06, 08 | Authority, faults, rollback and independent replay |
| T06 · Launch | 01, 02, 06, 10 | Rehearsal, activation, late failure and repeat refusal |

#### Reproducible case record

Save the revision, build settings, network and block or local setup, caller, inputs, opening balances, expected and observed state, logs and receipt location. Keep the random seed and shortest failing sequence. Report the denominator and separate passed, failed, deferred, skipped and unrun cases.

A rejection passes only for the intended reason with no prohibited effects. Expected deferral allows specified scheduling changes while preserving funds and claims. Any unexplained balance, unauthorized success or missing mandatory evidence blocks release. After a fix rerun affected cases and full regression.

> Every applicable mandatory case must pass on the same candidate. Verify the required state, actual funds and events together. An unrun test stays open. A model, interface build or test substitute cannot qualify a deployed payment path.

### 09.02 T01 · Quotes, fees and custody

Use an independent integer implementation of Chapter 03. Compare unformatted amounts with exact equality after specified rounding. One external base unit corresponds to 250,000 ticks. Always use the pool’s immutable fee, including when another pool serves the same tokens. Repeat the matrix from matched snapshots with optional work completed, skipped and reverted. Preserve the user’s settlement in each valid case.

#### Required trade matrix

```text
3 fee tiers × 2 directions × 2 UI cases × 2 exact sides = 24 cases
```

| Input or condition | Expected result |
| --- | --- |
| Fee choice | Accept 20, 50 and 100 bps. Reject 1, 5 and all other values. |
| 10,000 iKAS at 0.5% | Fee 50. LP, POL, PLL and UI get 45, 3, 1 and 1. With no UI they get 45, 3, 2 and 0. Verify the same swap output. |
| One base unit at 0.2% | If output is positive, split 500 ticks as 450/30/10/10 with UI or 450/30/20/0 without UI. Reject zero output. |
| Exact output | Accept the least sufficient maximum. Reject one unit less. Return unused native prepayment to the payer. |

#### Settlement and composition

Check the exact-input minimum at equality and one unit above. Reject expired terms, stale epochs, invalid keys, wrong directions and multi-hop user calldata. Compose direct calls to different pools from an external test contract. Check each payer, refund and fee. If the outer transaction reverts on a missed aggregate minimum, every earlier call and its descendant credits must revert.

> Match both custodians per token. Test zero physical fee retention, a tag crossing a whole unit, an opening surplus and a deficit. Require unchanged unexplained surplus, no duplicate fee and no subsidy from another pool. Check balances independently of emitted events.

### 09.03 T02 · Withdrawal, closure and reopening

Start with separate ordinary, donated and permanent positions. Compare mediated withdrawal and exitSelf from identical snapshots. Both assets must use the same opening supply. Match quoted amounts, actual receipts, burned shares, remaining reserves and tags. Direct withdrawal pays only the calling owner.

| Fixture | Pass condition |
| --- | --- |
| Shared services unavailable | Disable all three services. With working tokens, account, quoteExit and exitSelf work locally. Repeat across three pools sharing a token. |
| Partial exit | Pay whole units and leave rounding in reserves. Preserve other owners and permanent shares. |
| Last ordinary owner | Any remaining POL or PLL share keeps the pool active. Both donated cores remain open. |
| True closure | With 1,099.95 active and 0.01 pending, pay 1,099. Add 237,500 + 2,500 ticks to prior PLL exactly once. Preserve the tag. |
| Invalid payout | Revert on either failed transfer, missed minimum, two zeros or one zero without consent. Separately pass an allowed single zero. |

#### Reopen and pair

Reopen the same key at a fresh epoch using only new deposits for the opening ratio. Reject stale claims and samples. Accumulate current PLL in one direction and then the other. Pair at the post-trade ratio. A zero mint or capacity-only refusal leaves both pending amounts intact. Repeat closure without an intervening permanent mint. No former owner receives a personal claim. Withdrawals remain independent of oracle approval.

> Test prior PLL isolation on both user and internal swaps. Elapsed time, a new seed and stable prices alone cannot release it. Any specification enabling release must first define fresh-epoch evidence, prove its boundary cases and verify prior-first deductions per asset with one mint.

### 09.04 T03 · POL inventory and progress

Compare identical opening balances, prices, clock and turn across both swap methods and both public calls. Require the same rights and execution checks. Hints cannot set prices or unlock quarantined assets.

| Fixture | Required observation |
| --- | --- |
| Income cutoff | At 1,997 iKAS, a 10,000 iKAS swap at 0.5% earning 3 more for POL cannot meet the 2,000 gate in its own opening snapshot. A later call may include it. |
| Eligibility | Test 2,000 combined and the 300 per-token screen just below, at and above each boundary. Exclude non-core assets even above 300 in this build. |
| Direct pairing | At parity with 600 iKAS, 400 IGRA and 1,000 ZEAL2, reserve 400 per leg. Retain 200 iKAS and 200 ZEAL2 in Ready. |
| Shared ZEAL2 | At parity, 600 iKAS, 600 IGRA and 800 ZEAL2 reduce both targets proportionally. Recheck all conditions. If eligible, reserve 400 per leg and leave 200, 200 and 0. |
| Joint admission | Test each forecast at the cost limit and one unit beyond. If either mint is zero or either useful value falls short, keep Ready and all four prior balances unchanged. |
| Settlement | Repeat 05.13. Test maturity, repricing and partial use. A later B failure preserves A’s mint. Debit only B on retry. Merge additions by assigned leg. |

#### Load and recovery

Repeat with shallow and deep pools. Test direct pairing without a minimum depth, then one and two hops with both price directions, sample age, impact and output limits. Verify each internal hop credits 4% to its own PLL. Test missing B evidence for A deposits, ZEAL2 purchases with zero or positive IGRA stock, and joint reservations. Cover all six turns, failure and recovery.

> Rebuild POL by asset from new income, Processing, Ready and each reserved leg exactly once. With POLManager offline, test ordinary swaps, adds and both exit paths without a credit. With PoolManager offline, verify independent local exits under T02. Progress requires new calls.

### 09.05 T04 · Gas and payment limits

For swapExactIn and swapExactOut, compare the same signed transaction with a control omitting the snapshot and all optional work. Restore balances, nonce, envelope, effective price and access state. Verify identical fills, native refunds and fee rights. Compare final bills after gas refunds and any charging floor. A control that only defers inner work includes scheduling costs.

#### Individual payment test

Use native base units for verified positive cost C and approved credit q. Test the gross band for each job. Public requests use the full dedicated receipt, automatic jobs use the paired difference. Track claim costs separately. The 55% meter estimates a credit. Check actual costs against receipts.

```text
30 × C ≤ 100 × q ≤ 90 × C
```

| Scenario | Required evidence |
| --- | --- |
| Payer | Require the direct code-free origin. Test a positive price up to 1,100 Gwei on 31337 or 2,000 on 38836. Deny paid work on 38833 and unknown chains. |
| Cumulative caps | Probe 700,000 gas units plus 0.7 iKAS locally or 1.4 on Galleon. Vary actor, route and intervening claims. Reject duplicate purposes across entries. |
| Failure | No failed-job debit, credit or clock reset. Record user burden and parent gas left. Reconcile surviving state. |
| Claims | Credit 0.10 from 300. Verify 299.90 free and 0.10 due. Failed payment retains due. Success clears it once. |

> Require at least one eligible success for every enabled class on each applicable entry. Deferrals alone cannot qualify a class. Test both core deposits, one and two hops, reserve purchases, cold and warm access, new and existing claims, competing limits and low parent gas. Repeat on the target network.

### 09.05A T04 · Scheme E boundary tests

Test equality and a one-base-unit change on either side. Control the clock and opening balances. Exercise all four triggers. Report credits, unpaid actions and deferrals separately.

| Condition | Expected result |
| --- | --- |
| Direct refill | At 299 transfer up to 1 iKAS from eligible native funds. Immediately above 299 transfer nothing. Rebuild the next opening cap. No credit or clock change. |
| Priority | At 149 use 15 native first. At 164 no purchase qualifies. Without a direct source, only balances strictly below 150 pass the purchase trigger. Other checks still apply. |
| Cost gate | At 1,000 Gwei the forecast is 1.4 iKAS. Require at least 140 useful value. Test one unit below and recheck realized progress. |
| Purchase | At 149 free, a maximum purchase of 151 misses the 154 floor at 1,100 Gwei. At 1,000 Gwei, test a safe receipt of 151 with one credit q. Expect 300 − q free and q added to claims. |
| Cooldown | Allow first eligible conversion. At 3,599 seconds block another market trade. At 3,600 reevaluate. Direct refills and deposits remain independent. |

#### Recovery and repetition

At 2,000 Gwei the forecast is 2.8 iKAS. With a target of 300 and useful value of at least 280, test purchases at 2.8 and 20 free and just outside those values. Start from zero and compare one versus two native inflows as in A5. A lack of qualifying income can defer work indefinitely.

> Replay Refilled, Converted, Reserved, Debited and GasCredit in receipt order. Identify purchases by the operation and conversion records. A Refilled flag alone cannot distinguish them from direct stock transfers. Verify that only successful market operations advance the clock.

### 09.06 T05–T06 · Integration and release evidence

Match the ABI and bytecode against the manifest. Test 42 methods on PoolManager, IndependentPool, POLManager and PriceOracle (20, 11, 7, 4), plus restricted native receipt. Check selectors, roles, invalid states, read units, epochs and empty or malformed results. PoolCreationData exposes no method.

| Boundary | Acceptance evidence |
| --- | --- |
| Authority | Reject stale epochs, wrong actors, reused tickets, invalid callbacks and idle settlement. Claims pay only the caller’s entitlement. |
| Transfers | Test false and malformed responses, failed reads, taxes, refusal and a failed second leg. Unrelated pools remain usable. |
| Callback | Reject wrong phases, missing, repeated or extra funding. Recheck reserves even if prices stay constant. Ignore busy-pool quotes. |
| Rollback | A required failure undoes the action and its descendants. Isolate optional failure only after the parent reconciles. |
| Replay | Rebuild balances, claims, operation order, emitter identity and outcomes. Remove orphaned logs and reconcile at one canonical block. |
| Launch | Complete Chapter 10 with late failure, successful activation and second activation refusal. |

#### Service isolation and sustained activity

In an isolated, fully integrated fixture, remove the creation data permanently. New keys must fail without registration or fund movement. Require existing swaps, withdrawals, reopening and actual permanent deposits into both cores to succeed under otherwise valid conditions.

> Run continuous sequences with changing prices, limited funding and repeated faults. Reconcile after each step. Separate independent runs. Retain build hashes, runtime and complete initcode sizes, deployment and swap gas, receipts, fault traces and balance checks.
