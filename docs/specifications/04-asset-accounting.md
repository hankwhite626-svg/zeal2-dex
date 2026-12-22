# ZEAL2 DEX — Draft 8 | Chapter 04

[Specification index](README.md) · [Source revision 1ee1650](https://github.com/hankwhite626-svg/zeal2-dex/tree/1ee1650a9e664343c71612ca35c6b95fa4245348)

## 04 Asset Accounting

### 04.01 Custody and authority

Follow one token at a time from receipt to delivery. The holder of the physical units must cover the recorded rights. A valuation, budget or permission to request work cannot increase anyone’s balance.

#### Who may change each account

| Contract | Accounting duty | Restriction |
| --- | --- | --- |
| IndependentPool | Holds local backing, pays exits and records shares and PLL by pool. | No cross-pool loan or transfer of permanent shares. |
| PoolManager | Collects and delivers funds. Holds shared rights, tag backing and gas funds. | Cannot draw on local exit backing to meet shared claims. |
| PoolCreationData | Supplies immutable creation code to PoolManager. | No payment or allocation rights. |
| POLManager | Records inventory by purpose and requests bounded settlement. | No custody or independent spending power. |
| PriceOracle | Validates price, direction and observation window. | No authority to transfer funds or create credit. |

#### Assign each fee once

Both the pool and manager recompute fees from actual input and the immutable tier. All ordinary and permanent shares earn 90% pro rata through active reserves. Every originating pool, including each core, retains pending PLL in the input asset.

Core POL receives 6% with equal net value targets for A and B. With Trade.ui set, credit 2% to the operator and 2% to PLL. Otherwise credit all 4% to PLL. Designers and donors have no automatic share. Apply 03.03 and 04.05.

#### Local exit boundary

> The pool holds whole units locally. Its tag identifies the fractional portion backed by the manager. Ordinary exits leave the tag unchanged. No administrator, emergency pause, upgrade or discretionary sweep can redirect these funds.

### 04.02 Seven balances per token

Identify native iKAS by the zero address and each ERC-20 by contract address. Never consolidate two addresses by symbol or assumed convertibility. One smallest transferable base unit equals D = 250,000 internal ticks, independent of display decimals.

#### Consolidated identity

W sums actual base units held by all custodians of the asset at a settled boundary. Each term on the right is in ticks, summed across the relevant pools or accounts.

```text
D × W = R + L + P + U + G_D + O + E
```

| Symbol | Balance | Permitted use |
| --- | --- | --- |
| R | Active reserves | Pricing and settled pool operations in the current epoch. |
| L | Pending PLL | Current plus isolated prior balances, including closing remainders, only for that pool. |
| P | Undeposited POL | Uncommitted, processing, ready and earmarked inventory by token. |
| U | Unclaimed UI fees | Whole-unit claims by the relevant recipient. |
| G_D | Free reserve | D × free. Native only. Funds eligible credits. |
| O | Confirmed payable | D × totalDue for native gas credits. Zero for other tokens here. |
| E | Unassigned surplus | D times the sum of separately determined local surpluses e. Exclude from income, pricing and withdrawals. |

#### Exclude representations of the same assets

Ordinary, POL and PLL shares describe interests in R. The two permanent classes cannot be redeemed, burned or transferred. Targets and price snapshots do not enter P. Refunds and intermediate proceeds must clear inside their operation. Tags cancel in consolidation as section 03 shows.

### 04.03 Two checks for each operation

#### First check each custodian and token

Here W is one custodian’s actual balance in base units. Write H for assigned ticks. For a pool compute B from active reserves and both pending PLL buckets. At the manager let T be the sum of this token’s tags across pools.

```text
B = R + L       t = B mod D       H_pool = B − t
H_manager = P + U + G_D + O + T
H mod D = 0      W ≥ H/D      e = W − H/D
```

Compare before scaling. Derive opening surplus e after excluding attached native value. Keep e unchanged through settlement. Verify actual receipts I and payments F in base units. Subscripts 0 and 1 mark opening and closing states. Reject unexplained differences.

```text
W1 − W0 = I − F       H1 − H0 = D × (I − F)
```

#### Then check entitlement and purpose

| Account | Required comparison |
| --- | --- |
| Active reserves | Add settled inputs and deposits. Deduct outputs, exits and exact closing assignments. |
| Pending PLL | Add fees and closing assignments. Deduct pairing costs. Current-to-prior moves cancel. |
| POL | Reconcile every token subtotal with its source and destination, including both ZEAL2 legs. |
| UI and gas | For each payee and token, closing due equals opening due plus verified credits less successful claims. Each paid job creates one credit. |
| LP supply | Ordinary balances plus permanent POL and PLL shares equal supply. |

> Update only affected entries and bounded totals on chain. Check source, destination, authorization and purpose even if totals match. Address-level reconstruction can run offline. Direct withdrawal requires no shared ledger.

### 04.04 Payments, price limits and single-pool settlement

#### Recognize only the actual input

Bind the canonical key, trade direction, live epoch, payer, recipient, UI address, amounts and deadline. Both reserves and requested trade quantities must be positive. Check capacity and available output before collection. Recheck the pool snapshot before exchange.

| Method | Attached native value | ERC-20 input |
| --- | --- | --- |
| Exact input | Exactly the specified input. | Attach zero native. Collect the specified amount. |
| Exact output | Exactly the maximum input. Refund the unused portion. | Attach zero native. Collect only the minimum sufficient input. |

Native entry balances include msg.value. Remove it to recover the opening balance before assigning it once. For tokens check authorization, call result and exact balance changes. Never infer a payment from excess custody over reserves.

#### Enforce the specified side

- Exact input uses the forward quote. Actual delivery must reach the user’s minimum. Exact output uses the inverse quote rounded up. Do not exceed the maximum or increase the requested output.
- Apply both product checks in Chapter 03. Settle input and output independently. Return excess native funds to the caller even if another address receives output.

> A failed required payment or refund reverses the user operation. External aggregators retain their own intermediate funds. Internal two-hop POL settlement accounts for each hop and cannot start another optional job.

### 04.05 Swap entries, UI claims and internal swaps

#### Post each fee component exactly once

Let a and b be actual input and output in base units. Fp, Fl and Fu denote POL, PLL and UI fee ticks. Before PLL pairing, reserves already include 90% of the fee for LPs. The remaining 10% totals J ticks.

```text
J = Fp + Fl + Fu
```

| Account | Input change | Output change |
| --- | --- | --- |
| Active reserves | D × a − J | −D × b |
| Originating pool PLL | Fl | 0 |
| Uncommitted POL | Fp | 0 |
| Named UI payable | Fu | 0 |
| Sum | D × a | −D × b |

#### Pay the named UI operator

For a balance u in ticks, claimUI(asset) pays floor(u/D) base units to the caller. Retain u mod D and deduct only paid ticks from uiTotal. Reject zero payment. Restore both accounts if delivery fails. A zero Trade.ui assigns the UI portion to local PLL. Trade.recipient only directs swap output.

#### Internal conversion example

Spend 1,000 X at 0.5% without a UI. Of the 5 X fee, 4.5 stays in active reserves for LPs, 0.2 goes to local PLL and 0.3 accrues to new POL income. The X entries balance exactly.

```text
−1,000 (POL) + 999.5 (R) + 0.2 (PLL) + 0.3 (income) = 0
```

For b base units of Y, deduct Db from reserves and credit Db to POL before any reserve refill. In a two-hop route the intermediate output funds the next hop once. New fee income waits for a later opening. Pairing then moves the exact local PLL costs into R.

### 04.06 LP shares, withdrawals and closure

#### Match deposits and ownership

Fresh ordinary seeds issue all initial shares to the named recipient. Activate both cores atomically with the precommitted donations. Their initial shares belong to permanent POL. Credit the separate 300 native iKAS donation to free. If any required receipt is missing, roll back activation.

| Deposit | Token posting | Shares issued |
| --- | --- | --- |
| Ordinary | Credit R only with required whole units. | Ordinary shares to recipient. |
| PLL pairing | Move both tick costs from local L to R. | Permanent PLL. |
| Core POL | Consume that core’s reserved P and settle through tags. | Permanent POL. |

Recompute both costs at the current ratio. Enforce both maxima, minimum shares and rounding tolerances. Refund unused native prepayment. A zero user mint fails. An infeasible protocol mint leaves the inventory untouched.

#### Debit a withdrawal once

Use the same opening supply S for both reserves r in ticks. Burn m authorized ordinary shares once after validating the payouts. Require both minima. A single zero needs explicit consent. Reject two zero amounts without burning.

```text
w = floor(m × r / (S × D))
```

- For m < S retain r − Dw in active reserves. Any permanent supply prevents closure.
- For m = S > 0 move r − Dw and current PLL into the same pool’s prior PLL. Clear active balances and close. The remainder generates no fee, gas credit, new share or external transfer.

### 04.07 Prior PLL after a pool reopens

The originating pool receives 2% of the input fee for PLL with a UI or 4% without one. After each swap, attempt one pairing at the new reserve ratio. PLL waits for both assets to accrue and never trades the missing leg. New shares earn from the next swap.

#### Keep the same pool identity across epochs

| Event | Required state transition |
| --- | --- |
| Closure | On each side add current PLL and the active remainder to prior once. Clear current and reserves. Stop pricing the closed epoch. |
| Reopening | Keep address, key and fee. Advance the epoch, record the change and reset the observation ring. Use only new seed receipts. Invalidate earlier orders, quotes, limits and observations. |
| Later swap | Accrue time at the old ratio before mutation. Use current PLL for pairing. Reject stale epoch orders. |

#### Prior amounts remain isolated

Opening a new epoch does not authorize using old balances. Any future rule for such use would need fresh evidence for the same epoch and direction over a positive interval. Recheck price consistency and available liquidity. Simulation and execution must use the same funds.

Let eligible prior ticks be oᵢ and actual cost cᵢ. For one mint on combined budgets nᵢ + oᵢ, charge dᵢ = min(oᵢ, cᵢ) to prior and cᵢ − dᵢ to current per asset. Transfer cᵢ to reserves. The tag stays fixed. A zero mint consumes nothing.

> Draft 8 sets allowPrior = false and oᵢ = 0 for user and internal trades. No operation releases prior amounts. They remain isolated and cannot block a valid local withdrawal.

### 04.08 POL inventory admission and resumption

#### One state for each tick

PoolManager holds the backing and records polTotal and income. POLManager records only the committed breakdown. Verify the following identity per token after settlement. Updates on both contracts commit or revert together.

```text
P = income + Processing + Ready + Σ locked
```

| State | Allowed movement |
| --- | --- |
| Income | Recognize new fees, admit eligible amounts or refill directly with native units. |
| Processing | Prepare for pairing, supply eligible conversions or directly refill from native stock. |
| Ready | Reserve jointly. A permitted conversion or direct refill consumes Processing first, then Ready as needed. |
| Locked | Deposit only into the named core. Retain residuals in that core’s own legs. |

#### Admission and continuation

Limit fresh inputs by the pre-swap or public-call snapshot and live amounts. Eligible residual stock can help qualify new income. Commit fresh amounts only. A direct three-asset match can enter Ready before valuation. It still needs joint admission to reserve funds.

Revalue Processing plus Ready before an ordinary conversion. Require at least 2,000 iKAS. A 900 iKAS remainder cannot qualify alone. The 300 iKAS threshold per non-core token confers no spending authority. No independent evidence source is bound, so non-core POL stays isolated indefinitely.

> Aggregate by asset and purpose. Record the source, destination and balance change of each movement. No FIFO or per-batch gas allocation applies. A skipped valuation leaves income untouched.

### 04.09 Core targets and token reservations

#### One snapshot and two reservations

Core A uses iKAS and ZEAL2. Core B uses IGRA and ZEAL2. Value only unreserved Ready inventory using the same valid price snapshot and both live reserve ratios. Actual balances already reflect trading fees, market impact and previous refills. Never subtract those costs twice.

Start with half of net value for each pool. Scale the common target to both non-ZEAL2 limits and combined ZEAL2 demand. Round down the proposed token legs in ticks. Verify both mints and their 1% cost limits before moving anything into locked balances.

#### Worked allocation at unit prices and 1:1 pool ratios

| State | iKAS | IGRA | ZEAL2 |
| --- | --- | --- | --- |
| Ready before | 600 | 600 | 800 |
| Locked for A | 400 | 0 | 400 |
| Locked for B | 0 | 400 | 400 |
| Ready after | 200 | 200 | 0 |

Each initial 1,000 target requires 500 ZEAL2. With 800 available, each reserves value 800. If IGRA later reaches 2 iKAS, the unreserved 200 plus 200 IGRA is worth 600. Do not add the previous 400 shortfall as a receivable.

#### Independent use after maturity

If both previous legs were empty, wait one second. Subsequent additions retain maturity. Recompute each cost and verify positive permanent shares before debit. A successful deposit to A stands if B later fails. Retain both B balances. Combine leftovers only for the same core and asset.

### 04.10 Gas reimbursements and native funding

#### Record a credit before its claim

The transaction initiator pays network gas. Only a verified successful paid job can create a reimbursement. Let q be a credit in native base units. Deduct q from free and add q to both gasDue[payee] and totalDue. No physical transfer occurs at credit time.

```text
ΔG_D = −Dq       ΔO = Dq       ΔW = 0
```

claimGas pays the caller’s outstanding amount. Success reduces that liability and actual native custody equally. Failure restores the claim without increasing free. Claiming, bookkeeping and direct reserve transfers earn nothing.

#### Replenishment order

At free ≤ 299 iKAS, refill to at most 300 using whole native base units in opening income. If unavailable, use Processing then Ready. Direct refill ends the turn. Below 150 only the market turn may buy up to the gap. Require prior funding, 1% cost compliance and the 3,600-second clock. Pairable stock that passes admission takes precedence over buying.

| Example in iKAS | Free | Due | Total |
| --- | --- | --- | --- |
| Before purchase | 80 | 0 | 80 |
| Receive 220 | 300 | 0 | 300 |
| Credit of 0.528 | 299.472 | 0.528 | 300 |
| Full claim | 299.472 | 0 | 299.472 |

> At 1,000 Gwei this illustration assumes a verified 0.528 iKAS credit under 07.11. Debit native POL once. The claim reduces both custody and debt. At 2,000 Gwei the same 220 deficit falls below the 280 minimum useful value, so the purchase waits.

### 04.11 Failure handling and supported assets

#### Roll back at the correct boundary

| Failure | Required outcome |
| --- | --- |
| Required user transfer | Restore the order’s receipts, refunds, fees, tags, reserves, shares and temporary entries. No optional credit survives. |
| Optional paid work | Restore its debit, reservation changes, mint, marks, credit and conversion clock. Preserve a settled user swap when the outer call succeeds. |
| Claim payment | Restore the failed UI or gas entitlement. Do not reassign it to POL or free. |
| Custody deficit | Reject affected settlement. Never cover a deficit from another pool or claim. Healthy independent exits remain available. |

#### Failure still costs gas

Limit the optional call after settlement and reserve parent cleanup gas. Rotation may advance outside a failed inner call. A full outer revert cancels all changes. Failed work receives no reimbursement. Subsequent opportunities may retry after conditions improve.

A successful balance query does not establish that a later transfer will succeed. A failed deposit leaves the committed amounts with the same core. Recompute using the next eligible snapshot and debit only the amount actually deposited.

#### Token boundary

> Verify actual payer and recipient deltas. Reject transfer taxes, rebases and unreliable balances. Use base units for pool operations. Require reliable denominations and prices for automated valuation. Never assume 18 decimals. Unsolicited transfers create no shares or recovery rights and may stay trapped.

### 04.12 Swap settlement without rounding fee rights

#### Seed, trade and exit

Start an ordinary pool with 1,000 X and 1,000 Y, no prior PLL and one ordinary holder. Use base units. A trader supplies 100 X at 0.5% with a designated UI. Net pricing input is 99.5. The integer output is floor(1,000 × 99.5 / 1,099.5) = 90 Y.

The 0.5 X fee gives 0.45 to LPs, 0.01 to pending PLL, 0.03 to POL and 0.01 to UI. The last two rights total 10,000 ticks. The manager retains one whole X to cover them and the 240,000-tick pool tag.

| X account | After swap | After final exit |
| --- | --- | --- |
| Active reserves | 1,099.95 | 0 |
| Pending PLL | 0.01 current | 0.96 prior |
| Included closing assignment | 0 | 0.95 |
| Pool wallet | 1,099 | 0 |
| Manager wallet | 1 | 1 |
| Pool tag in X | 0.96 | 0.96 |
| POL + UI | 0.04 | 0.04 |

The holder receives 1,099 X and 910 Y locally. The closing assignment is included in prior PLL. Never add it twice. No shared call is required.

#### Reopen with fresh funds and repeat

Reseed 1,000 / 1,000 and repeat, keeping prior PLL isolated. The manager retains no additional X. The tag falls to 0.92 and the pool holds 1,100 X. After another 1,099 X payout, prior PLL totals 1.92 X backed by one local X plus the tag. Shared fees total 0.08 X.

### 04.13 Shared fee rights and protected backing

#### One beneficiary, two pools

One UI operator serves two pools of the same input asset. A 6,000-unit input at 50 bps and a 3,000-unit input at 100 bps each earn 150,000 UI ticks. Claiming 300,000 ticks pays one unit and leaves 50,000 ticks. Never mix distinct assets or use closing fractions to fill a claim.

For each changed pool and token verify that its local tag agrees with the recorded old tag. Recompute the new tag, replace the individual entry, and update the aggregate. Reject two offsetting errors even when the total is unchanged.

```text
T_new = T_old − t_old + t_new
```

#### Settle a POL deposit through the tag

For an actual reservation debit d in ticks, transfer v whole units to the pool. The residual defines the new tag. The table uses D = 250,000.

```text
v = floor((t_old + d) / D)       t_new = t_old + d − Dv
```

| Old tag | Debit d | Units v | New tag |
| --- | --- | --- | --- |
| 240,000 | 127,498 | 1 | 117,498 |
| 0 | 125,000 | 0 | 125,000 |

The first transfer releases 122,502 ticks of old backing alongside the debit. In the second example custody remains at the manager. The economic debit still equals 125,000 ticks.

> Require a positive mint, both exact leg costs, correct permanent shares, tags and final balances. On any mismatch roll back the whole deposit and its credit. Neither leg can be finalized independently.
