# ZEAL2 DEX — Draft 8 | Chapter 07

[Specification index](README.md) · [Source revision 1ee1650](https://github.com/hankwhite626-svg/zeal2-dex/tree/1ee1650a9e664343c71612ca35c6b95fa4245348)

## 07 POL Automation

### 07.01 What one trigger can do

POL turns earmarked trading fees into permanent positions in the iKAS/ZEAL2 and IGRA/ZEAL2 cores. Both cores receive the same target value at reservation. Actual mint dates, token quantities and subsequent returns can differ. A local pool’s PLL stays with that pool.

Core POL always earns 6% of each swap fee. All LP shares earn 90% pro rata. The originating pool’s PLL and UI operator receive 2% each. With a zero UI address, the pool’s PLL receives 4% and the UI receives zero. Use only eligible POL inventory after reserve funding.

#### One opportunity, one completed job

| Work | Effect | Gas credit |
| --- | --- | --- |
| Direct refill | Move available whole native balance into free funding first. | None |
| Commit or prepare | Admit new income or move existing stock to Ready. | None |
| Reserve | Check both mints and lock four legs together. | None |
| Deposit A or B | Mint one core’s irrevocable position using its own budget. | Conditional |
| Convert or buy | Exchange a surplus for a shortage or acquire native funding. | Conditional |

#### What the hour controls

Only a successful market conversion or market refill starts the common 3,600-second interval. Bookkeeping, direct refills and deposits can complete during that interval. Several transactions may be needed for one set of income to reach both pools. No timer generates a transaction.

#### Who performs the work

PoolManager settles the user’s trade, delivery and native refund first. It holds shared funds. POLManager schedules the next step and tracks quantities. PriceOracle supplies the prices for that step. Each IndependentPool checks its own receipts and share change.

> After settlement, a qualifying swap may dispatch one job. Anyone can also submit a public request. A caller cannot choose the destination, relax checks or redirect a payment. A POL conversion never triggers nested automation.

### 07.02 Opening amount and eligibility

Snapshot the uncommitted balances of native iKAS, IGRA and ZEAL2 before the user trade. For a public request take a fresh snapshot on entry. Recheck the remaining balances at use. Income generated inside the operation can only enter through a later opening.

```text
fresh[i] = min(snapshot[i], liveIncome[i])
```

Count each token address once. Native iKAS, IGRA and ZEAL2 have no individual 300 iKAS minimum. Keep unselected rights in uncommitted income. Revaluing existing stock does not create fee income a second time.

| Situation | Permitted action |
| --- | --- |
| Three assets present | With some fresh stock and all three present across fresh, processing and Ready, move the selected opening and processing to Ready. No price or 2,000 threshold is needed for this posting. |
| Value path | Select only price-supported fresh amounts. When below 2,000 iKAS with fresh stock, revalue those amounts together with eligible processing and Ready. Commit only the selected fresh amounts. |
| Low reserve | If free is strictly below 150 iKAS, a positive eligible value can enter for replenishment. Market work has separate checks. |

#### Avoid counting a balance twice

Carry fractional value across terms before rounding the combined amount down. Exclude locked legs, permanent shares, PLL, UI claims and gas payables. Opening by presence grants no permission to trade or mint.

A direct match moves inventory to Ready without selling it. The same-core PLL balance stays local even when the token matches a POL leg. Joint reservation and each deposit are distinct decisions under 07.08 and 07.09.

> With normal funding and only native income, 1,994 iKAS plus 6 earned on this swap misses this opening. In a later opening, 2,000 qualifies. Existing reservations need no new 2,000 threshold.

### 07.03 Prices that can authorize a job

Core A pairs iKAS with ZEAL2. Core B pairs IGRA with ZEAL2. With Q = 2^128, A denotes the Q128 iKAS price of ZEAL2 and B the Q128 ZEAL2 price of IGRA in base units. Sum n, i, z in ticks with fractional carry. D = 250,000 ticks per base unit.

```text
V_tick = n + z × A / Q + i × B × A / Q²      V_base = floor(V_tick / D)
```

#### Core price requirements

| Check | Acceptance rule |
| --- | --- |
| History | Store up to 32 samples at least 60 seconds apart. Use the latest sample at or before now − 1,800 seconds. Require a window of 1,800–2,700 seconds. |
| Continuity | Require two stored samples strictly inside the window. The most recent prior sample must be at most 900 seconds old. Check epoch and time order. |
| Reserves | Require positive reserves and live core pools in epoch 1. There is no fixed minimum depth before or after a trade. |
| Deviation | Each direction passes independently when absolute spot deviation is at most 1% of its own average. |

Accrue the old price to the change time. Divide each accumulator change by elapsed seconds and round down. Reject incomplete history and zero prices. A deposit into core A only needs the price of A. A ZEAL2 reserve purchase below 150 iKAS also needs only A if IGRA Processing and Ready are both zero. B deposits, joint reservations and ordinary conversions require both prices.

#### Other assets

The 300 iKAS per-token test is indicative. No independent source or noncore settlement route is bound. Such income remains assigned by token and could stay isolated indefinitely. Hints cannot enable conversion.

#### Direction check with equal decimals

At A = Q/4 and B = 2Q, one IGRA is worth 0.5 iKAS. The following basket qualifies exactly at the opening threshold. Use a fresh quote to trade.

```text
1,500 + 600 × 2 × 0.25 + 800 × 0.25 = 2,000 iKAS
```

### 07.04 Public requests and optional hints

processPOL uses empty suggestions. processPOLWithHints verifies the supplied shape before opening. Both requests bind the immediate sender and the encoded hints to a transient context. Only the fixed manager may return with a matching witness. A preview makes no commitment.

#### Admission checks on hints

| Field | Reject when |
| --- | --- |
| Encoded request | Total calldata exceeds 4,096 bytes, more than 10 suggested assets or more than two routes. |
| Assets | Addresses are not strictly increasing, include zero, IGRA or ZEAL2, or repeat an asset. |
| Paths | Empty, over two hops, circular endpoints, a self-hop, zero epoch, discontinuity or a missing registered key. |

#### Authenticate and release

The manager verifies idle state, activation and peer code identity. Advance the sequence, bind chain and both modules, purpose, witness and domain. Before any custody change consume the one-use ticket. Pure stock preparation can finish without a custody call. Clear the unused commitment and all opening caps before returning to idle.

#### Asset discovery

An indexer can follow Income and StockState by token, then compare unbatched, stock and reserved at the same block. The public request cannot replace the snapshot, import a prior authorization or name a payer. Recheck each proposed hop when selecting a trade.

> The protocol selects the core route. Preview reason 9 means inactive and 8 means no eligible opening. A zero reason says only that the opening conditions passed. It reserves no assets and promises no payment.

### 07.05 Size one useful conversion

#### Establish the deficit before trading

Use Processing + Ready by token, excluding reservations. If a joint reservation already passes on the available mix, skip market work. For ordinary conversion require at least 2,000 iKAS of eligible value. Freeze the two theoretical half budgets at validated prices and live ratios, before reducing them for inventory shortages. Combine both ZEAL2 demands.

Measure progress against the opening deficit. A lower target caused by trading losses cannot count as progress. Recompute requirements for the next opportunity.

Sell only whole units above that demand to fill a positive deficit in another token. A reserve purchase instead targets at most 300 iKAS less free funds and may use available IGRA or ZEAL2. Use one 50 bps core pool or both via ZEAL2. No caller-selected venue or circular path is eligible.

#### Work backwards from the needed output

x and y are directional reserves in ticks, D = 250,000 and M = 2^128−1. Let c be the output ceiling in base units. Use j = 50 for one hop or 25 per hop for two. At 50 bps the input reserve gains D − 125 ticks per base unit before PLL pairing. Use the third bound only if y > D(c+1).

```text
depth = floor(10,000 × x × j / (D × 9,950 × (10,000 − j)))
capacity = floor((M − x) / (D − 125))
outputBound = floor((10,000 × x × (c+1) − 1) / (9,950 × (y − D × (c+1))))
```

Take the minimum applicable bound. Pass the downstream input limit back as c. Cap initial input by available surplus. Try the result, half, quarter and eighth rounded down, stopping at zero or the first safe size. If input value fails the 1% cost check, smaller amounts cannot help at those prices.

> Rank by the lesser native value of input and quoted output, then fewer hops. For remaining ties use the lower hash of the 50 bps key pairing ZEAL2 with the non-ZEAL2 input, or with the output if selling ZEAL2. No fixed principal cap applies.

### 07.06 Price protection and conversion settlement

#### Quote the actual size

Let T be final gross output in base units using directional Q128 time-weighted prices and h the hop count. Preserve exact fractions through multiplication. Apply the following ceilings only at the final output. The larger value protects against both fee-adjusted and gross reference losses.

```text
F = (9,950 / 10,000)^h      floorOut = max(ceil(0.99 × T × F), ceil(0.98 × T))
```

Require a valid oracle response for the requested amount with safe size covering it and floorOut > 0. Project integer output, reserve capacity and current PLL mint on each hop. Apply the 90/6/4/0 split because internal trades have no UI. Recheck both directional deviations after projection. Requote any smaller input.

Start and finish with different assets. Verify continuity, the registered pool, epoch and fixed fee at each hop. Preserve whole base units on the intermediate transfer. Never debit a rounded-up fraction of inventory.

#### Numerical check in base units

With 100,000 base units on each side, equal reference prices, one hop and input 200, the curve returns 198. The floors are ceil(197.01) = 198 and 196. A deficit of 198 fits. A deficit of 197 requires resizing. A paid job must separately pass the 1% cost check.

With a 50 bps impact limit and a 0.5% fee, an input reserve of 10,000 tokens gives an initial bound of about 50.50 tokens. Ten times the reserve raises it to about 505.04. A thin market can still defer conversion while direct pairing remains possible.

#### Atomic settlement

- Require floorOut ≤ quote ≤ need. Bind the exact quote as the requested receipt. In each active core at epoch one, verify committed funds, settle the normal no-UI fee and reconcile both assets. Use the first actual receipt for the second hop.
- Require the final receipt to equal the selected quote. Debit Processing first and Ready only for the remaining input. Ordinary proceeds enter Processing. Purchased iKAS goes to free funding. Newly earned fees wait outside the job.

> A discrepancy or late metering failure rolls back both hops, inventory changes, clock, credits and fee entries. The completed user swap survives only if its enclosing transaction can close.

### 07.07 Six scheduling turns and bounded retries

#### One surviving attempt, one turn

Read rotation and store (rotation + 1) mod 6 before the inner call. A caught inner failure can leave the new rotation in place. Reverting the enclosing callback restores it. A skipped dispatch never reaches rotation. On every turn check direct native replenishment first. Stop after one completed step.

| Turn | First task | Condition |
| --- | --- | --- |
| 0 | Commit income | Use opening caps. A complete asset mix may go straight to Ready. |
| 1 | Prepare | All three balances exist and some Processing can move to Ready. |
| 2 | Reserve | Four legs pass a single joint proposal. |
| 3 | Deposit A | Both A legs are positive and mature. |
| 4 | Deposit B | Both B legs are positive and mature. |
| 5 | Market work | Unreserved stock exists and the shared hour has elapsed, or no earlier trade exists. |

Dispatch requires more than 1,310,000 gas left at the parent check. A skip preserves the turn. After rotation advances, call advance only above 24,000 gas and withhold 20,000 for return. A later call can retry.

#### Fallback and termination

If no paid task is dispatched, start at turn mod 3. Inspect at most three accounting classes cyclically. On an automatic market turn with a ready job but no qualifying payer or funding, omit secondary price-based admission. Direct pairing, preparation and allocation remain available. Public requests retain normal fallback.

A funded attempt owns its turn. If the maximum purchase gap fails the 1% test, return Deferred. A dispatched failure ends the attempt. Never run another paid job on the same ticket. A failed A deposit leaves B eligible on its turn.

> Six callbacks provide six starting positions. They promise no completion deadline. Repeated refills, missing prices, insufficient funds or absent callers can still delay progress.

### 07.08 Pair both core budgets atomically

#### Propose one equal target

Use only Ready balances after funding decisions. In token ticks let n,i,z be iKAS, IGRA and ZEAL2. Exclude Processing, previous earmarks, free reserve and claims. Read both current core ratios and one validated price vector. Fees and market impact are already reflected in receipts.

For core k let xk be its non-ZEAL2 reserve, zk its ZEAL2 reserve and uk the available non-ZEAL2 balance. Round each pair value Wk up in native ticks. Round the available total V_tick from 03.09 down to a tick. T is also in ticks.

```text
T = min(floor(V_tick / 2), floor(u1 × W1 / x1), floor(u2 × W2 / x2))
J = ceil(T × z1 / W1) + ceil(T × z2 / W2)
```

If J exceeds z, reduce both targets to floor(T × z / J). Use final T in each leg below. Require each pair’s value rounded down to be no greater than T. The gap may not exceed the rounded-up combined value of one tick of each asset.

```text
left_k = floor(T × xk / Wk)      zeal_k = floor(T × zk / Wk)
```

#### Example at reference parity

| Value in iKAS | Native | IGRA | ZEAL2 |
| --- | --- | --- | --- |
| Ideal 2,000 | 500 | 500 | 1,000 |
| Available | 600 | 400 | 1,000 |
| Assigned to A | 400 | 0 | 400 |
| Assigned to B | 0 | 400 | 400 |
| Still Ready | 200 | 0 | 200 |

IGRA limits both targets to 800 each. Commit four positive amounts together only after both forecasts in 07.09 pass. Otherwise leave all balances Ready. Subtract the combined ZEAL2 amount once, then preserve its two destinations.

> If 600, 600 and 800 are available instead, ZEAL2 limits the allocation. Reserve 400 on each of the four legs after both checks pass. Leave 200 native and 200 IGRA in Ready.

### 07.09 Small balances, admission and separate deposits

#### Retain every right with bounded records

For each supported asset merge like-purpose amounts in Processing or Ready. Reserved amounts have four fixed legs in order, A native, A ZEAL2, B IGRA and B ZEAL2. Add later commitments to the same legs. No FIFO head, batch lifetime allowance, minimum second row or expiry applies. A pool’s closing fraction remains local PLL.

#### Independently forecast both deposits

For each pair use only the newly proposed legs and current reserves and supply. Apply 03.06 with one-tick rounding. Require positive shares, positive forecast liability H and the following condition. Vk values only the actual proposed mint debits, combined and rounded down to native base units. Unused amounts and older reservations cannot help pass the test.

```text
H ≤ floor(VA / 100)      H ≤ floor(VB / 100)
```

At 1,000 Gwei the forecast H is 1.4 iKAS. If either deposit uses only 139 iKAS, its cost allowance is 1.39. Leave both sides in Ready. At 2,000 Gwei each mint requires at least 280 iKAS of useful value. Reservation itself earns no credit.

#### Maturity and final debit

If both locked legs of a core were empty, set maturity to block time plus one second, rejecting timestamp overflow. Otherwise keep the original time. Reprice each core separately. Recompute shares and exact costs with all its own locked balances. Require the physical mint and both debits to match before subtraction.

A reserved leg is a restriction on use. It becomes active liquidity only after the matching mint succeeds. If one core cannot settle, preserve its unspent legs and retry that core on an eligible turn. A later joint reservation must qualify on its own.

> Any unspent leg remains assigned to that core. A failed B deposit cannot spend A’s balance or reverse an earlier committed A deposit. Small one-sided balances may persist indefinitely.

### 07.10 Which work earns compensation?

The transaction initiator pays network gas. Credit only verified incremental work that advances POL. For automatic work compare the full user receipt to an otherwise identical swap without optional work. For a public trigger measure the necessary standalone cost separately. Exclude unrelated calls and any unverified base allowance.

#### Payer eligibility

POLManager and PoolManager both check that the bound caller equals tx.origin, carries no code and pays a positive effective price within the chain cap. The caps are 1,100 Gwei on local chain 31337 and 2,000 Gwei on Galleon 38836. Mainnet 38833 and all other chains disable paid work. A recipient, UI operator or hint cannot redirect the credit.

These tests assume direct sender billing. Verify that assumption against live receipts. Origin alone cannot prove the final cost under sponsorship, delegation or private rebates. Skip ineligible paid actions while preserving valid swaps, ordinary withdrawals and separate accounting.

#### Useful value V in native base units

| Work | Count only verified progress |
| --- | --- |
| Permanent deposit | Value the two actual debits for a positive permanent mint. Exclude unused reservations. |
| Market conversion | Use the lower of spent input value and output value applied to the frozen deficit. |
| Reserve purchase | Use the lower of input value and native receipts applied to the reserve gap. Count no other deficit. |

> Round V down. Polling, preparation, reservation, direct refills, PLL pairing, ordinary exits, cleanup, claims and failed or empty attempts earn zero. A successful retry can earn one credit for its own progress.

### 07.11 G2 metering for both triggers

#### First measurement at PoolManager

Let p be tx.gasprice in native base units per gas. Read remaining gas r after the work at the settlement meter. Deduct the return and forwarding allowances from the child budget before calculating credited units g and native credit q. Both enabled profiles use this calculation.

```text
M = 1,250,000 − 20,000 − floor(1,250,000 / 64) = 1,210,469
g = floor((M − r) × 55 / 100)       q = g × p
```

#### Independent check at POLManager

Let S be gas spent inside advance from its entry reading through work, credit and inventory settlement. Require S ≥ 120,000. Apply both inequalities to the following bounds. Rejection rolls back work and credit together.

```text
L = min(floor(4S / 5), S − 120,000)       U = S + 150,000
30U ≤ 100g ≤ 90L
```

#### Worked example at 1,000 Gwei

Assume r = 250,469 and S = 1,000,000. Then M − r = 960,000 and g = 528,000. The bounds are L = 800,000 and U = 1,150,000. The minimum permitted credit is 345,000 units and the maximum is 720,000 before applying the transaction limits.

On chain 31337 with no earlier credits, 528,000 units fit the 700,000-unit cap and 0.528 iKAS fits the 0.7 iKAS cap. If eligible cost is 1.10 iKAS, gross coverage is 48%. See A4 for claim and payment entries.

> For an actual eligible cost C between Lp and Up, the two inequalities imply 30C ≤ 100q ≤ 90C. Establish this interval separately under the fee rules for each enabled network and entry type.

### 07.12 Reserve priority and the conversion clock

Use free native iKAS after deducting approved claims. The target is 300. A qualifying direct transfer consumes the opportunity and leaves the conversion clock unchanged. Reassess at the next trigger. No extra safety floor applies.

#### Select a source once

| Free balance F | Rule |
| --- | --- |
| F ≤ 299 | First use whole native units within authenticated opening income. If none, draw unreserved Processing first, then Ready. Cap the transfer at 300 − F. |
| F < 150 | If no direct refill is possible, on turn 5 prioritize purchases up to the gap over ordinary conversion. Waive the 2,000 threshold for purchases. Preserve eligible direct matches and the other turns. |
| F = 150 | The purchase exception is off. Direct replenishment remains eligible. Normal conversion must pass the ordinary value test. |

Direct funding uses whole native base units from the chosen source. Never use pending claims, PLL, earmarked amounts, local reserves or unattributed excess. If a purchase cannot proceed below 150, defer the market job without forcing an ordinary trade.

#### Protect the reserve before purchase

Require free funds to cover H before counting any proceeds. Verify the unreserved input, price and output. Credit the native receipt once. With F = 149 the gap is 151. The minimum is 154 at 1,100 Gwei and 140 at 1,000 Gwei. At 2,000 Gwei, H = 2.8 and the gap must reach 280. Only 2.8 ≤ F ≤ 20 iKAS can pass both funding tests. A quote can still fail.

#### One clock across all market routes

The first successful conversion may run immediately at a positive uint64 timestamp. Thereafter require block time at least lastConversionAt + 3,600 seconds. Both triggers and purchases share the clock. Deposits, direct refills and failures leave it unchanged. A reverted credit restores the old time.

> Starting at zero, a 3,125 iKAS swap at 1% produces 1.875 iKAS for POL. After direct refill this is below 2.8. A second identical inflow can lift free funds to 3.75. Without new income or changed conditions the wait can be indefinite.

### 07.13 Funding, credit approval and claims

#### Gas and payment limits by chain

| Limit | Value | Purpose |
| --- | --- | --- |
| Child gas | 1,250,000 | Bound optional execution. |
| Parent reserve | 60,000 | Allow outer completion. |
| Forecast units | 1,400,000 | Check funding and 1% before spending. |
| Price p | 1,100 / 2,000 Gwei | Local 31337 / Galleon 38836, respectively. |
| Transaction units | 700,000 | Cumulative credited units. |
| Transaction credit | 0.7 / 1.4 iKAS | Local 31337 / Galleon 38836, respectively. |

For positive p, forecast H in native base units. Require both conditions before funding a job. A zero price uses a one-unit sentinel for forecasts only. It cannot earn a credit.

```text
H = 1,400,000 × p       H ≤ free       H ≤ floor(V / 100)
```

#### Approve once or roll back

Consume one bound authorization. Mark each paid purpose once per transaction, using distinct A and B deposit kinds and the input token for conversions. Direct and public calls share these marks and cumulative limits. Reject any overlap or excess. Never trim the approved amount to fit the balance.

Commit inventory, asset transfers, any clock update, gas totals and one GasCredit together. Move q from free to gasDue for the payer and add it to totalDue. If free opens at 80 iKAS, a purchase of 220 followed by a 0.528 credit leaves 299.472 available.

> Only the beneficiary calls claimGas to receive the full payable. Failure restores the debt. Success reduces totalDue and native custody equally. Claiming neither earns another credit nor resets transaction limits.

### 07.14 How to measure eligible costs and progress

#### Measure what the payer actually spends

Run signed pairs from identical state and nonce. Verify the payer’s balance change, effective price, refund counter, applied refund, calldata floor, final receipt and later claim cost. Confirm identical user fills, refunds and fee rights. Classify attempted, deferred, reverted and credited work separately.

| Comparison | What it can establish |
| --- | --- |
| No optional work | Omit the snapshot and dispatch too. The receipt difference measures the full automatic increment on that fixture. |
| Inner deferral | Keep dispatch and rotation to isolate inner execution. This comparison excludes shared overhead and cannot determine the full cost of an automatic attempt. |
| Public trigger | Exercise both selectors. Measure the necessary standalone bill and entire receipt separately across cold and warm states. |

#### Coverage and progress by entry point

Separate swapExactIn and swapExactOut from processPOL and processPOLWithHints. For each supported class record verified cost C, recognized credit q, claim cost and amount received. For C > 0, gross coverage is q / C. A later claim may cover several credits. Attribute its cost only once and explain any allocation.

Test sparse triggers, depleted reserves, repeated failures, thin markets, stale prices and mature deposits competing with purchases. Record stock growth, delay, drawdown and recovery by job. Verify exact ownership and transaction caps after every rollback.

> Each enabled job class needs a successful example as well as rejection cases. Verify final balances, rights, operation outcomes and emitted events against the same starting state. Use chapter 09 for the acceptance conditions.
