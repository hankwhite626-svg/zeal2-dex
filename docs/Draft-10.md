# ZEAL2 DEX Draft 10

**Draft 10 — Pre-Mainnet Development Candidate**

This specification consolidates the implemented rules through Draft 9 R4 Optimization. Chapters 01–08 describe protocol requirements and implementation behavior. Chapter 09 distinguishes local evidence from open acceptance work. Chapter 10 describes a fresh initialization procedure. No deployment or audit approval is implied.

## 01. Basic Specification

### 01.01 Protocol scope and access

ZEAL2 DEX is a permissionless exchange for IGRA. Each two-asset market has an independent, immutable pool with a full-range constant-product curve. The pool tracks reserves, liquidity provider (LP) shares and its fixed fee. PoolManager settles shared fee rights.

#### Who may act

| Participant | Rights after activation |
| --- | --- |
| Trader | Submit an exact-input or exact-output trade against one live pool. A UI is optional. |
| Liquidity provider | Create an ordinary market or fund a live pool. Redeem ordinary shares through PoolManager or directly at the pool. |
| UI operator | Host an interface and propose a fee recipient in each trade. No registration or team approval is required. |
| Public caller | Request one bounded round of protocol-owned liquidity (POL) work. Payment requires separate eligibility. |

#### Permanent liquidity and control

Net POL resources target two core pools equally by value. Each pool also builds its own permanently locked liquidity (PLL) from its own trading fees. Both types of permanent share participate in fee income. No holder may redeem or transfer them.

No owner, administrator, proxy, upgrade, discretionary withdrawal or emergency pause is provided. UI design and ZEAL migration are separate projects. This release excludes three-asset pools, concentrated liquidity, single-sided ZAPs, farming, an insurance fund and a team treasury.

> A healthy pool can still pay ordinary shares through exitSelf if shared settlement stops. Optional automation may pause while swaps continue. The public repository provides the contracts, English documentation and reproducible local tests.

### 01.02 Launch donations and permanent shares

Fix the chain, contract identities, token addresses, funding addresses and four seed amounts before opening any market. Reserve both 50 basis point keys for the joint activation. Use already issued tokens. The exchange has no authority to mint IGRA or ZEAL2.

#### Funding commitments

| Destination | Exact donation | Result |
| --- | --- | --- |
| Core A · 0.5% | a0 native iKAS and a1 ZEAL2 | Permanent POL in A |
| Core B · 0.5% | b0 IGRA and b1 ZEAL2 | Permanent POL in B |
| Gas reserve | 300 native iKAS separately | Free funds at PoolManager |

#### Activate exactly once

- The bound native donor sends a0 plus 300 iKAS to activate. Collect a1 plus b1 from the ZEAL2 donor and b0 from the IGRA donor. Verify both ends of each transfer and map B to canonical asset order.
- Require positive amounts for both sides of each pool. Opening prices and shares depend only on each pair’s own receipts. All initial shares are permanent. Donors acquire no redemption right.
- Verify both registrations, opening reserves, supplies and separate gas funds. Any failure reverses the entire activation. The gas donation contributes nothing to prices, shares or POL inventory.

#### Later funding

A later deposit into either core receives ordinary shares at the current reserve ratio. The permanent seed keeps its proportional LP income. Ordinary markets issue all seed shares to the named recipient. A direct transfer outside these procedures creates unassigned surplus only. It cannot set a price, mint shares or replenish gas funds.

### 01.03 Market identity and trading

Native iKAS uses address zero in asset fields. ERC-20 tokens use their contract addresses. A wrapped iKAS token, if admitted, keeps a separate balance and market. Two symbols that look the same do not establish token identity.

#### A pool key lasts for the life of the market

| Creation term | Rule |
| --- | --- |
| Pair | Sort two distinct identifiers in ascending order. Both trade directions resolve to this pair. |
| Fee | Select 1%, 0.5% or 0.2% at creation. Reopening preserves the original rate. |
| Access and cost | Anyone may seed an ordinary pool after activation. Each new ordinary ID costs exactly 100 native iKAS. The caller pays network gas. |
| Price and epoch | Use the ratio of actual new funding. A closed key reopens at the same address with a new epoch. |

The two core keys are reserved at 0.5%. A 0.2% iKAS/ZEAL2 pool is a separate ordinary market with its own holdings, price history and PLL. It cannot replace the core price source.

#### One user order, one live pool

Specify direction, fee, epoch, output recipient, UI beneficiary and deadline. Exact input sets a minimum output. Exact output sets a maximum input. Recompute against live reserves. Verify payments, fees, delivery and native change before optional POL. A required failure reverses the order and all its fee entries.

> External aggregators may compose calls atomically with funds they control. They handle intermediate assets, final limits and refunds. Reverting the outer transaction cancels every call. The DEX has no Router or multi-pool user order. Internal POL conversions have separate limits.

### 01.04 Trading fees and recipient rights

Charge the fixed pool rate on actual input. Deduct the full fee in the quote. Trade.recipient receives the swap output. Trade.ui names the UI beneficiary and affects only the fee split. Its zero address means no UI share. The percentages below apply to the fee.

#### Distribution per trade

| Beneficiary | UI specified | No UI specified |
| --- | --- | --- |
| All existing LP shares | 90% | 90% |
| Core POL | 6% | 6% |
| Originating pool’s PLL | 2% | 4% |
| UI operator | 2% | 0% |
| Total | 100% | 100% |

The 90% stays in active reserves. Ordinary, POL and PLL shares earn pro rata from the supply outstanding during the swap. New shares participate in later trades. The 6% core income targets equal net value in A and B after eligible costs. A zero UI address redirects the full UI share to this pool’s PLL.

#### Worked example

A 10,000 iKAS swap at 0.5% generates 50 iKAS in fees. Existing LP shares retain 45 and core POL receives 3. With a UI beneficiary, local PLL and the operator receive 1 each. Without one, local PLL receives 2 and the UI receives zero.

#### Recipient accounting

Record exact fractions in internal ticks. PoolManager credits each UI beneficiary separately by asset. The beneficiary calls claimUI(asset) to collect whole base units at their own address. The balance retains any fraction. There is no separate designer share.

> Internal POL trades use the no-UI split on every hop. Newly earned POL fees remain uncommitted until a later opportunity. A trigger cannot use fees created by its own swap.

### 01.05 LP shares and permanent pool liquidity

#### Ordinary positions

The seed recipient of an ordinary pool receives all initial shares. There is no compulsory permanent deduction. Later deposits follow the current reserve ratio. Check the proposed minimum shares, both maximum costs and each leg’s permitted rounding excess in parts per million.

Only holders redeem their own ordinary shares. Require the correct epoch, an unexpired deadline and both minimum payouts. One zero leg requires express consent even on closure. Two zero payouts always fail. Ordinary shares are recorded in the pool and have no transfer entry point.

#### How PLL grows in every pool

| Step | Effect |
| --- | --- |
| Accrue | Each pool, including each core, books 2% of the input fee for its own PLL with a UI beneficiary and 4% without one. |
| Match | Attempt once after each swap at the updated ratio. Wait for both assets, even indefinitely if trading is one-way. Do not swap or borrow across pools. |
| Mint | Move exact costs into reserves and issue permanent shares when at least one share unit is possible. No additional economic minimum applies. |

A swap beyond capacity fails. If capacity prevents only the subsequent mint, retain both pending amounts and preserve the valid swap. An accounting inconsistency still requires rollback.

#### Closing and reopening

Close only at zero total supply. Stop quoting and isolate current pending PLL and reserve fractions under the original key. Reopening invalidates old orders and observations. Use only fresh deposits for pricing. Prior PLL stays isolated under 03.08 and Chapter 04. A new opening price alone cannot release it.

### 01.06 Registration and funding

The sole seedPool entry takes Seed and a trailing service boolean. The ordered key includes the immutable fee tier of 20, 50 or 100 bps. Core IDs remain excluded. Only a missing registry address admits a new key with previousEpoch zero. Reopening requires the existing closed status, matching nonterminal epoch and zero supply. It advances the epoch, ignores service and charges principal only. Activation donations and all non-seed payments retain their previous rules.

For a new key supply exactly the native principal plus 100 ether in base units. With two tokens supply exactly 100 ether. Any mismatch reverts atomically even if CREATE has already run. ERC20 collection always uses msg.sender. No other account can be selected as payer. The same caller provides the fee and principal. The specified recipient owns the minted shares. The caller must arrange independent funding outside the protocol if needed.

Direct mode credits 100 iKAS to protocol inventory. Service mode requires msg.sender equal to tx.origin, zero caller code length and positive transaction gas price. It sends 50 iKAS to this submitting payer and credits 50 to inventory. The POL gas price ceiling does not restrict this mandatory service transfer. The protocol cannot identify an independent operator. Self-service is possible at a net 50 iKAS plus gas before any optional reimbursement. A website used by a user does not receive funds. A separate user-funded and UI-sponsored transaction would need additional authorization outside this scope.

Only native principal enters seedLocal. Check minted shares and the epoch before crediting inventory. Pay the service amount under the existing lock and reconcile before optional dispatch. A mandatory failure rolls back registration, shares and transfers. Network gas remains spent. No new withdrawal right arises.

For a fresh ID take one witness after settlement, including the newly credited native income. Use the existing claim dispatch path with sender and calldata context. No new turn for reopening, add, removal or activation. Other witnesses retain their original timing. A child failure preserves the required operation. Inadequate gas for mandatory processing can still revert the transaction.

For 10,000 iKAS of native principal pay 10,100 iKAS on creation or 10,000 on reopening. An ERC-20 pair requires 100 or zero respectively. Neither creation mode can redirect service income to a different address. Service revenue before any outside payment arrangement is 50 less receipt gas cost plus actual optional reimbursement. The same sender also supplies the gross 100. Its effective fee expense before gas is therefore 50 in service mode and 100 in direct mode. Liquidity principal is a separate investment.

### 01.07 Automation scope

A successful trade, first registration or nonzero UI payout may initiate one bounded turn. Anyone may also request work directly. The protocol does not guarantee conversion or payment. Purchases, economic gates, direct matching, reserve use and limits are defined in Chapter 07. A primary operation must have sufficient gas to finish its own required work.

## 02. Smart Contract Architecture

| Runtime type | Authority and responsibility |
|---|---|
| PoolManager | Canonical registry, native gas funds, aggregate backing, token collection, route settlement, fee credits and witness verification |
| IndependentPool | One immutable market per instance, physical reserves, shares, PLL, history and local redemption |
| POLManager | Bounded scheduler, inventory, allocation and execution requests to its manager |
| PriceOracle | Pool-based observations, valuation, route checks and bounded discovery state |
| PoolCreationData | Inert code holding a leading STOP byte and the IndependentPool creation template |

PoolManager constructs the data container. The manager instantiates each pool with the ordered key and core flag. The constructor binds the creator as manager. Registration verifies the returned account and stores a single address per ID. The manager itself cannot be a market asset. Protocol peers and tokens are bound by the initial plan and code identities. No runtime setter can redirect a peer. The pool does not consult other markets to pay its own ordinary LPs.

The manager opens a group for the caller, validates key and live epoch, reads the affected accounts and measures balances. It authorizes a specific local operation. Each pool independently verifies the instruction and checks backing. Transfers, changes of share ownership and the closing accounts must agree before completion. An optional turn follows mandatory settlement under a separate bounded call. A later revert of the outer transaction reverses both. External applications must arrange their own atomicity for multiple user orders.

## 03. Mathematical Model

### 03.01 Market rules and settlement order

Each independent two-token pool uses a full-range constant-product curve. Only its active reserves enter the marginal price. Exclude the registration fee from reserves. The chosen fee remains fixed through every epoch.

#### How to apply the model

| Decision | Governing calculation |
| --- | --- |
| Quote | Apply 03.03 to the actual input of each hop. Use 03.04 in the requested direction. |
| Issue shares | Use 03.06 for the seed and all later deposits. The funding source fixes the rounding increment and ownership. |
| Pay an exit | Use 03.07 for both assets at the same opening supply. Section 03.15 proves local sufficiency. |
| Reconcile | Use 03.16 to move whole units while retaining exact fee and core deposit rights. |

#### Order of effects

- Pin the key, epoch, active reserves and outstanding supply. Snapshot eligible income before the trade. Verify the quote and user limits before settlement.
- Collect and exchange. Credit core POL, local PLL and the UI if specified. Keep the LP share of fees in active reserves. Pair local PLL at the post-swap ratio. Newly issued shares earn from the next swap.
- Deliver output, refund native change and reconcile. Then allow one bounded POL attempt. Failure inside that attempt may leave the completed swap intact. An outer revert restores all affected balances.

#### Pool identity and scope

Sort distinct asset addresses and include the fee in the key. Both directions use one pool. A different fee has separate reserves and positions. Reopening increments the epoch at the same address. Pending PLL stays under its original key. Record POL and UI independently by asset.

> Reserve both 50 bps core keys before public creation. Donated seed shares belong to permanent POL. Each core also accrues its own PLL. Chapter 04 assigns custody to each balance.

### 03.02 Units, precision and direction

A base unit is the smallest transferable amount of a token. Swaps and exits use whole base units. A tick is an accounting subdivision. It conveys an exact fractional right and cannot be sent by a token transfer.

| Symbol | Unit | Meaning |
| --- | --- | --- |
| a, b | Base units | Actual input and output in their respective assets |
| D | Ticks per base unit | 250,000 for every asset |
| x, y | Ticks | Opening active reserves, input first |
| x', y' | Ticks | After fee accounting and before PLL pairing |
| f | Basis points | 20, 50 or 100 |
| S, m | Share units | Opening supply and shares issued or burned |
| dX, dY | Decimal places | Asset display precision |
| K | Tick product | x × y, excluding inactive balances |

#### Whole transfers and carry

```text
pay = floor(r / D)      carry = r − D × pay      0 ≤ carry < D
tokens = r / (D × 10^d)
```

At r = 625,001 ticks, two base units can move and 125,001 ticks remain. Classify the remainder by the operation. The final withdrawal rule in 03.07 differs from the UI claim rule in Chapter 04.

#### Spot price before fees and impact

```text
P(Y/X) = (y / x) × 10^(dX − dY)
```

Require positive reserves. For reverse trades exchange both reserves, decimal counts and the fee asset. Put a negative power of ten in the denominator. Validate decimals and arithmetic capacity. Preserve rational values until the specified rounding step.

> Exclude unpaired funds, gas reserves and outstanding claims from x and y. Use raw ratios in settlement. Here floor rounds down and ceil rounds up to an integer. Never round a displayed price back into the ledger.

### 03.03 Fee tiers and exact allocation

A creator selects one of three immutable fees. The table measures each recipient’s allocation against the gross swap input when a UI beneficiary is specified. Each internal POL hop uses the no-UI rule, even when a UI initiated the outer transaction.

| Fee and f | All LP | Core POL | Local PLL and UI, each |
| --- | --- | --- | --- |
| 1% · 100 | 0.90% | 0.06% | 0.02% |
| 0.5% · 50 | 0.45% | 0.03% | 0.01% |
| 0.2% · 20 | 0.18% | 0.012% | 0.004% |

#### Allocation for one hop

Set u = 1 for a specified UI recipient and u = 0 for none. Use the actual input a in base units of the token spent on this hop. All fee entries below are in ticks of that token.

```text
Z = a × (f / 2)      T = D × a × f / 10,000 = 25af = 50Z
LP = 45Z      POL = 3Z      PLL = (2 − u)Z      UI = uZ
```

All three tiers have even f, so Z is exactly 2% of the fee T in ticks. The four entries total T. Active reserves retain 45Z. Each existing stake Si has an implied interest of 45Z × Si / S. The originating pool and UI share 2Z, and core POL always earns 3Z.

#### A 10,000 iKAS order at 0.5%

| Fee = 50 iKAS | LP | POL | PLL / UI |
| --- | --- | --- | --- |
| With UI | 45 | 3 | 1 / 1 |
| Without UI | 45 | 3 | 2 / 0 |

If ordinary holders, POL and PLL own 70%, 20% and 10% of outstanding shares, their respective interests in the 45 iKAS reserve gain are 31.5, 9 and 4.5 iKAS. These earnings accrue through the shares once.

> With a zero UI address, 90/6/2/2 becomes 90/6/4/0. The originating PLL receives the extra 2%. The quote, LP earnings and core POL allocation stay the same.

### 03.04 Swap quotes and product checks

Before either calculation require x,y > 0 and f in {20,50,100}. Quantities a,b are positive whole base units. Reject any request that violates the active key, epoch, deadline, user limit or capacity checks in 03.12.

#### Exact input

```text
N = a × (D − 25f)
b = floor(y × N / ((x + N) × D))
```

N prices the trade after deducting the entire fee. Return the largest feasible integer b. Reject zero or an amount below the minimum. Safe evaluation may divide first by x + N and then by D, flooring both quotients.

#### Exact output

```text
0 < bD < y      a = ceil(x × bD / ((y − bD) × (D − 25f)))
```

Collect the smallest sufficient a within the maximum input. For a positive numerator n and denominator d compute ceil(n/d) as 1 + floor((n−1)/d). With 99 and 2 base units in reserve, f=100 and b=1, the exact answer is 100. Collecting 101 would overcharge.

#### Two independent constraints before PLL pairing

```text
(x + N) × (y − bD) ≥ x × y
x' = x + a × (D − 5 × (f / 2))      y' = y − bD      x'y' ≥ xy
```

The first condition enforces the quote. The second includes LP income and protects the settled reserves. Compute closing capacity before multiplying. The manager and pool must agree on all amounts, including internal POL trades.

> At exact input, b+1 must breach pricing or reserve limits. At exact output, a−1 must be insufficient. These boundary tests catch an incorrect rounding direction even when both products pass.

### 03.05 Worked swaps and single-pool settlement

#### Two quotes from identical opening reserves

Both tokens have 18 decimals. The pool starts with 100,000 iKAS and 1,000,000 ZEAL2 at 50 bps. Reset the pool between the two quotes. Amounts below are displayed tokens, with all calculations performed in integer base units.

| Request | Result |
| --- | --- |
| Spend 10,000 iKAS | Receive 90,495.679854479308776716 ZEAL2 |
| Receive 100,000 ZEAL2 | Spend 11,166.945840312674483529 iKAS |

The first trade prices 9,950 iKAS. The LP fee adds 45 iKAS to the active side. Before PLL pairing the active reserves are 109,995 iKAS and 909,504.320145520691223284 ZEAL2.

#### Why both checks matter

In a separate pool each reserve holds 1,000 base units. At f=100 and input 1,000, the effective input is 990 and the correct output is 497. Test an incorrect payout of 499 against the initial product 1,000,000.

| Test | Product | Result |
| --- | --- | --- |
| Full fee deducted | 1,990 × 501 = 996,990 | Reject |
| LP income included | 1,999 × 501 = 1,001,499 | Passes alone |

#### Settlement and change

For a native exact-output order, prepay the maximum. With an 11,200 iKAS maximum in the second quote, refund 33.054159687325516471 iKAS to the caller, regardless of the output recipient. If the output payment or refund fails, roll back the trade.

> The user instruction covers one pool only. An external aggregator enforces any combined limits. Internal POL routing follows 03.10.

### 03.06 Seeding and adding liquidity

#### Initial liquidity

Count only newly received positive amounts a0 and b0 in base units. Exclude existing earmarks, old PLL, other pools and unsolicited transfers. An ordinary seed issues all initial shares to the named recipient without a minimum lock.

```text
x0 = D × a0      y0 = D × b0      S0 = floor(sqrt(a0 × b0)) > 0
```

Activate both cores atomically. Their donated seeds mint permanent POL. The separate 300 iKAS gas donation buys no shares. Ordinary liquidity added later remains redeemable.

#### Common mint formula

Require positive x, y and S. Fund budgets p, q in ticks. Round them down to multiples of t. Use t = D for ordinary deposits and t = 1 for PLL and core POL. Internal POL moves whole units using the tag in 03.16.

```text
P = p − (p mod t)      Q = q − (q mod t)
m = min(floor(P × S / x), floor(Q × S / y))
cX = t × ceil(m × x / (S × t))      cY = t × ceil(m × y / (S × t))
```

Require cX ≤ P, cY ≤ Q and cR × S ≥ m × R for each side R. Post (x+cX, y+cY, S+m). Debit only the required amounts. Refund excess native funding. Internal unused budgets retain their ownership. At zero shares reject user deposits and defer internal mints without debiting.

#### User rounding protection

```text
excessPpm = ceil((cR × S − m × R) × 1,000,000 / (cR × S))
```

Enforce both ppm limits and minimum shares using full precision. With reserves of 1 and 10,000 base units, S = 100 and budgets 1 and 100 units, mint one share. Rounding 0.01 up to 1 on the first side costs 990,000 ppm in excess. A lower limit rejects the deposit even when the share minimum is met.

### 03.07 LP withdrawals and pool closure

Require the caller to own m ordinary shares, 0 < m ≤ S_user. Only ordinary positions may be burned. Use the same opening supply S for both token payouts. Calculate both sides before paying either, then reduce supply once.

#### Shares remain after the exit

```text
w = floor(m × r / (S × D))      r' = r − D × w      S' = S − m
```

Here r is one active reserve in ticks and w is the whole base-unit payout. Apply this rule whenever m < S, including the last ordinary exit if any POL or PLL shares remain. Rounding fractions stay in the reserve. For r = 101D, S = 10 and m = 3, pay 30 and leave 71D backing seven shares.

#### Full burn and zero supply

When m = S > 0, both permanent share counts must be zero. Let n be current pending PLL and L prior isolated PLL for the same pool and asset. Move the remainder and current PLL once, without another fee or credit.

```text
w = floor(r / D)      z = r − D × w      0 ≤ z < D
L' = L + n + z      n' = 0      r' = 0      S' = 0
```

#### One-way trading example

Start with 1,000 base units per side, input 100 X at 50 bps with UI and receive 90 Y. The only holder then exits.

| Quantity | X | Y |
| --- | --- | --- |
| Active / payout | 1,099.95 / 1,099 | 910 / 910 |
| New prior PLL | 0.95 + 0.01 = 0.96 | 0 |
| Manager backing | 0.96 + 0.03 POL + 0.01 UI = 1 | 0 |

> Enforce both minima. One zero leg requires explicit consent. Two zero legs prohibit burning. Any failed required payment restores shares and balances.

### 03.08 Permanent liquidity in the originating pool

#### Which balances may pair

Every pool, including both cores, credits PLL in the input asset with 2% of the fee when a UI is named and 4% otherwise. In pool order, nX,nY include the new credit. LX,LY are isolated prior balances. Waiting never changes their owner.

For user swaps and internal POL swaps set allowPrior = false. Only current pending PLL may pair. Keep prior balances at the same address under the same key and asset across reopenings. Use fresh receipts alone for the new price and opening supply.

#### One mint after the swap

Use 03.06 with the positive post-swap reserves RX, RY, pre-mint supply S, budgets nX, nY and t = 1. For a positive feasible mint, update both sides atomically. For each side i, the reserve and PLL changes cancel in total local backing.

```text
nᵢ' = nᵢ − cᵢ      Rᵢ' = Rᵢ + cᵢ      Lᵢ' = Lᵢ
S' = S + m      S_PLL' = S_PLL + m
```

If either budget is insufficient or the automatic mint alone exceeds capacity, retain pending credits and defer the whole mint. No market exchange, cross-pool transfer or gas-value threshold applies to local PLL pairing.

#### Example with isolated prior PLL

With reserves of 1,000 iKAS and 10,000 ZEAL2 and S = 1,000, current amounts of 80 and 800 mint 80 permanent PLL shares. Both current legs are exhausted. Prior PLL of 20 iKAS stays intact. The reserves become 1,080 and 10,800. With no earlier PLL shares, PLL now holds 80/1,080 ≈ 7.4074% of supply.

> A one-sided balance can wait indefinitely. The opening ratio, elapsed time and later deposits cannot release prior PLL. Chapter 04 distinguishes the protected balance from any conditional use.

### 03.09 POL valuation, admission and reserve

Use a directional ratio floor(output reserve × 2^128 / input reserve) on raw units. Time-weight each direction independently. Compose valid path and core factors with full-width integer arithmetic before taking the final floor. Chapter 07 defines admissible windows, endpoints and exceptions. For free native reserve G ≤ 299 iKAS use whole units of eligible opening income first, otherwise unreserved native stock. Credit at most 300 iKAS − G.

### 03.10 POL conversion size and remaining inventory

For a core rebalance compute half the current combined processing and ready value in native ticks. For each core divide that half between its two assets in proportion to the reserves using the rounded-up combined reserve value as divisor. Sum ZEAL2 demand across cores. Only whole units above a source target may cover a destination deficit. A reserve purchase uses the remaining native gap instead. Use the 50 bps core route through ZEAL2 when two legs are needed.

Work.limit applies reserve capacity and the exact-in output ceiling backwards from the last leg. For output ceiling c, if y exceeds D(c+1), bound input by floor((10000x(c+1)−1)/((10000−f)(y−D(c+1)))). Apply the reserve headroom floor((M−x)/(D−5(f/2))) and available whole input. Requote forward and require positive output within demand. Rank by useful value, then prefer one leg and the lower tie-break pool key. Non-core routes use the separate inventory, output and selection rules in Chapter 07. There is no fixed impact or tranche cap.

### 03.11 Equal core budgets and permanent POL

#### Compute one common target

Value only Ready inventory using 03.09. Exclude top-ups, reserved legs and unavailable income. Actual receipts already include fees and impact. Let n,i,z be available ticks. For each core k, xk is its non-ZEAL2 reserve, zk its ZEAL2 reserve and uk the applicable inventory n or i. Wk is the combined reserve value rounded up to native ticks.

```text
T = min(floor(V_tick / 2), floor(u1 × W1 / x1), floor(u2 × W2 / x2))
J = ceil(T × z1 / W1) + ceil(T × z2 / W2)
```

If J > z, replace T by floor(T × z / J) for both pools. Round each proposed leg down. Its two-leg value rounded down must be at most T. Allow a shortfall only up to the rounded-up value of one tick from each side together.

```text
Xk = floor(T × xk / Wk)      Zk = floor(T × zk / Wk)
```

#### Reserve together and spend separately

Test each proposed deposit alone for a positive mint and the 10% work-cost limit. At zero gas price, admission uses a one-wei forecast but paid work stays disabled. Reserve all four legs together or leave all in Ready. If both old legs of one core are empty, set maturity to now + 1 second. Otherwise retain its maturity.

At execution, apply 03.06 with t=1 to current reserves and that core’s locked legs. Recompute the mint and costs before debit. Increase total and permanent POL supply equally. Keep leftovers with the same core. No historical FIFO search is required.

> With 2,000 iKAS of balanced stock at aligned prices, each core targets 1,000. Native, IGRA and ZEAL2 represent 25%, 25% and 50% by value. For arithmetic only, a 1 to 1.02 reserve ratio at equal reference prices splits 1,000 into 495.0495 and 504.9505. With 500 each, only 990.1961 fits. That ratio fails the local 1% price check.

### 03.12 Conservation and numeric limits

#### Conditions after settlement

| Account | Required relationship |
| --- | --- |
| Fees | The four rights sum to 50Z. The LP portion stays in reserves. Verify both product inequalities in 03.04. |
| Shares | S equals all user shares plus POL and PLL. Permanent counts never decrease. Each existing share keeps its backing across a mint. |
| Closure | Pay transferable units once. Move only the residual reserve and current PLL to the same pool’s prior PLL. |

#### One asset across custodians

For pool i, let Bi = Ri + ni + Li, the active reserve plus current and prior PLL in ticks. Its tag ti = Bi mod D. Let Wi and WM be actual pool and manager balances in base units, ei and eM their respective unsolicited surpluses.

```text
Wi − ei = floor(Bi / D)
H = polTotal + uiTotal + Σti + G      H mod D = 0      WM − eM = H / D
```

G = D × (free) only for native currency and zero otherwise. Consolidated obligations equal ΣBi + polTotal + uiTotal + G. Tags already back fractions of Bi. Check each change locally using maintained totals. Direct exits need only the pool’s balance.

#### Integer bounds and share backing

```text
M = 2^128 − 1      x × y ≥ (D × S)²      S ≤ floor(M / D)
```

Seed shares round down, swaps preserve the product, deposit costs round up and withdrawals round down. Cap each active reserve at M and swap input at floor(M/D). Two M values need 129 bits to add and at most 256 to multiply. Scaling a 256-bit balance by D may require 274 bits. Widen first or compare before scaling. Before accepting funds check B ≤ 2^256−1. Bound shared totals, prices and accumulators separately. Reject overflow or truncation.

### 03.13 Exact fee precision and closure bounds

#### Exactness under the three fee tiers

With a UI recipient, the smallest fee allocations are 2% each for the originating PLL and UI. Per input base unit this is f / 500,000 of one base unit, or f / 2 ticks. Without a UI recipient the originating PLL takes both amounts.

| Fee in bps | 2% right, reduced | Right in ticks | Full fee in ticks |
| --- | --- | --- | --- |
| 20 | 1 / 25,000 | 10 | 500 |
| 50 | 1 / 10,000 | 25 | 1,250 |
| 100 | 1 / 5,000 | 50 | 2,500 |

All three cases can execute. At reserves of 1,000,000 and 4,000,000 base units a one-unit input gives three output units at each fee. Rounding the fee to a whole unit first would erase every right.

```text
lcm(25,000, 10,000, 5,000) = 50,000
```

Every allocation is an integer multiple of the 2% unit. Fee splitting alone needs a scale of at least 50,000. Storage, quotes, minting and settlement retain D = 250,000. Changing D would alter ledger units and internal rounding.

#### Accumulated closing amounts

Across N genuine closures of one pool, let zj be that token’s reserve remainder at closure j. The total excludes other pending PLL.

```text
0 ≤ Σzj ≤ N × (D − 1)
```

> Closing fractions of 0.4 and 0.6 base units together add one whole unit to that pool’s isolated PLL. No personal or cross-pool claim arises. Permanent shares prevent any further zero-supply closure.

### 03.14 Timing and gas

Use the pre-trade prices, the shared clock, the conservative forecast and the exact integer meter in Chapter 07. No pending gas credit exists.

### 03.15 Proof of full local withdrawal

Fix one asset of a reconciled pool. Let R be active reserve ticks, n current pending PLL and L isolated prior PLL. Of B = R + n + L ticks, the pool physically holds floor(B/D) assigned base units. Manager backing for the tag t = B mod D is separate. Exclude unsolicited surplus from both sides.

#### If shares remain

For 0 < m < S, the payout w = floor(mR/(SD)) is at most floor(R/D). Reduce R by Dw. Both PLL balances stay unchanged. The post-exit total B' equals B − Dw. This includes the exit of the last ordinary LP when permanent shares remain.

#### If the entire supply is burned

For m = S, write R = Dw + z, with 0 ≤ z < D. Move z and n into prior PLL, then clear both active reserve and current pending PLL. No extra whole unit leaves the pool.

```text
B' = 0 + 0 + (L + n + z) = B − Dw
```

#### Common conclusion

```text
w ≤ floor(R / D) ≤ floor(B / D)
floor(B' / D) = floor(B / D) − w      B' mod D = t
```

Each asset covers its own payout. Use the same opening supply for both. No tag changes, manager call or cross-pool transfer is necessary. Restore both payouts and the burn on any required transfer failure.

Inflows must already satisfy B ≤ 2^256−1. Since L+n+z ≤ B, adding the isolated amounts at closure fits when evaluated at full width. Lack of future minting capacity cannot block this valid exit.

> The proof guarantees whole-unit coverage from reconciled balances. It assumes a working transfer mechanism and cannot replace missing assets.

### 03.16 Whole transfers and exact fee rights

Fix one pool and one token. The opening tag t lies in [0,D). Amounts g and d are ticks, while n counts transferable base units. The output reserve of a swap falls by a whole multiple of D, leaving that side’s tag unchanged.

#### Swap input

For input a, the shared fee g = POL + UI = (3 + u)Z under 03.03. At 50 bps this is 100 ticks per unit with UI and 75 without. Write g = hD + s with 0 ≤ s < D. Set j to one if s > t and zero otherwise.

```text
n = h + j      t' = t + jD − s      Dn = g + t' − t
```

The manager retains n ≤ a and delivers a−n to the pool. Local backing B rises by Da−g. Record both beneficiaries and the new tag even when n is zero.

#### Permanent core deposit

For actual locked debit d = hD+s, let j be one if t+s ≥ D, otherwise zero. The manager sends n units. The pool adds exactly d ticks to reserves. A zero-share result cancels the change.

```text
n = h + j      t' = t + s − jD      Dn = d + t − t'
```

#### Example with a UI recipient and D = 250,000

| Operation | Opening tag | Whole units | Closing tag |
| --- | --- | --- | --- |
| 50 bps, a=1, g=100 | 0 | Retain 1 | 249,900 |
| Repeat g=100 | 249,900 | Retain 0 | 249,800 |
| Deposit d=200 | 249,800 | Send 1 | 0 |

> The last row illustrates the tag formula alone. Mint, funding and cost checks still apply. Split quotient and remainder before adding full-width values. Never scale an unbounded wallet balance by D.

## 04. Asset Accounting Model

One base unit equals 250,000 ticks. PoolManager reconciles unassigned surplus before and after transfers. Native liabilities include free reserve. There is no outstanding reimbursement debt. An internal hop charges the no-UI trading fee once. The resulting inventory belongs to the protocol. Unsolicited funds, LP principal, UI credits, PLL, pending refunds, permanent shares and reserved amounts cannot fund a new job.

For every token maintain separate obligations at the following boundaries.

| Operation | Pool | Manager and POL |
|---|---|---|
| Fresh seed | Principal only and new ordinary supply | Post 100 or 50 native coins in ticks. Pay service immediately if selected. |
| Swap | Update both reserves, current PLL and tags | Post POL once and any UI credit in input ticks. Reconcile whole-unit transfers. |
| UI claim | No pool debit | Debit D times the whole payout from the caller and aggregate credit. Keep fractional ticks. |
| Admission | No change | Move opening income to processing, or directly to ready for pairing, without increasing polTotal. |
| Preparation and allocation | No change | Move processing to ready, then jointly earmark four costs. No new revenue. |
| Market work | Apply normal no-UI swap math for each leg | Spend inventory, credit the final asset or free reserve and post actual fees. |
| Permanent deposit | Increase both reserves and permanent POL supply | Decrease corresponding locked legs and POL obligations by verified costs. |
| Direct refill | No change | Exchange native POL rights for equal free reserve backing. |
| Reimbursement | No change | Debit free only for delivered payment. Retain no debt. |
| Ordinary exit | Burn caller shares and pay both whole withdrawals locally | Tags remain equal. No shared subsidy. |

For each asset, polTotal equals unbatched income plus processing, ready and the sum of locked legs for that asset. Committed principal cannot be spent as unbatched funds again. Both ZEAL2 legs are included. Processing is spent before ready when consuming stock for exchange or direct refill. Isolated prior PLL remains with the pool through all subsequent epochs. Current swap matching excludes it. Measure unassigned surplus independently for every custodian. An extra transfer does not authorize any balance change or withdrawal. A failed required payment, wrong tag or incorrect balance delta reverts the entire required operation.

## 05. Data Structures

Use the following Solidity field order and widths. Arrays in a pool follow canonical order unless the operation specifies a directed hop. Native is address zero. The pool ID is keccak256 of the ABI-encoded ordered Key. The full definitions are in [ZEAL2Interfaces.sol](../src/interfaces/ZEAL2Interfaces.sol).

```solidity
struct Key {
    address asset0;
    address asset1;
    uint16 feeBps;
}

struct Hop {
    address assetIn;
    address assetOut;
    uint16 feeBps;
    uint64 epoch;
}

struct Trade {
    Hop hop;
    uint256 specified;
    uint256 limit;
    address recipient;
    address ui;
    uint64 deadline;
}

struct Fill {
    uint256 input;
    uint256 output;
    uint256 refund;
}

struct Seed {
    Key key;
    uint64 previousEpoch;
    uint256[2] amounts;
    uint128 minShares;
    address recipient;
    uint64 deadline;
}

struct Add {
    bytes32 pool;
    uint64 epoch;
    uint256[2] maxima;
    uint128 minShares;
    uint32[2] maxExcessPpm;
    address recipient;
    uint64 deadline;
}

struct Exit {
    bytes32 pool;
    uint64 epoch;
    uint128 shares;
    uint256[2] minima;
    bool allowOneZero;
    address recipient;
    uint64 deadline;
}

struct Pool {
    Key key;
    uint64 epoch;
    uint8 status;
    uint128[2] reserves;
    uint128 supply;
    uint128 pol;
    uint128 pll;
}

struct Sample {
    uint64 epoch;
    uint64 time;
    uint64[2] high;
    uint256[2] low;
}

struct Hints {
    address[] assets;
    Hop[][] routes;
}

struct Witness {
    uint256 routeSeq;
    bytes32 context;
    address actor;
    address[3] candidates;
    uint256[3] opening;
}

struct ObservationResult {
    bool valid;
    uint8 reason;
    uint64 start;
    uint64 end;
    uint256 rawRatioX128;
}

enum Outcome {
    Skipped,
    Deferred,
    Partial,
    Complete
}

    struct Request {
        uint8 kind;
        address input;
        address output;
        uint256 amount;
        uint256 minimum;
        uint256[2] budget;
        uint256 useful;
    }

    struct Receipt {
        uint256 output;
        uint256 top;
        uint256 units;
        uint256[2] costs;
    }

struct Leg { Hop hop; uint256 price; uint256 x; uint256 y; }

struct LocalAccount {
    Pool state;
    uint128 ordinary;
    uint256[2] current;
    uint256[2] prior;
    uint32[2] tags;
}

struct HopOrder {
    Hop hop;
    uint256 amountIn;
    uint256 amountOut;
    bool exactOut;
    address payer;
    address ui;
    bool allowPrior;
    uint32 oldTag;
}
```

Status 0 precedes opening, 1 is active and 2 is closed. Epoch zero denotes no previous seed. Epochs advance without wrapping. Each holder has an ordinary balance by pool. Each pool tracks permanent POL and PLL separately, two current and two prior PLL balances and tags below D. Opening a new epoch resets price history. Manager mappings aggregate UI liabilities, POL balances and the sum of tags by asset. UI rights are indexed by beneficiary and token.

Stock cells hold processing and ready ticks. The ordered lock vector is native A, ZEAL2 A, IGRA B, ZEAL2 B. The rotation index, maturities, conversion timestamp, registration lists and discovery cursors persist. Context, phase, funding authorization, opening exclusions and paid-purpose marks are transaction-scoped. No total valuation persists across calls. A packed hop uses fee in bits 0–15, epoch in 16–79 and output address in 80–239.

## 06. Contract Interfaces

The [ABI directory](abi/) defines parameter and return types, errors, indexed event fields and mutability. [Selectors](abi/selectors.tsv) and [topics](abi/events.tsv) are the integration indexes. Pin related reads to the same canonical block. Do not send value to a read function. A restricted native receiver has no selector.


### IPoolManager

| Selector | Canonical signature |
|---|---|
| 0x0f15f4c0 | `activate()` |
| 0x9b166511 | `addLiquidity((bytes32,uint64,uint256[2],uint128,uint32[2],address,uint64))` |
| 0x45cf9022 | `availableIncome(address)` |
| 0xfc712fa0 | `claimUI(address)` |
| 0x1364f1c3 | `commitIncome(bytes32,uint256[3])` |
| 0xe41e91ef | `custody(address)` |
| 0x33488a4e | `fundPool(bytes32)` |
| 0xeea7570e | `gasReserve()` |
| 0xd1d774ed | `neighbor(address,uint256)` |
| 0xf80cb132 | `poolAddress(bytes32)` |
| 0xbca5d1a3 | `poolId(address,address,uint16)` |
| 0xf5efbb4f | `protocolConfig()` |
| 0x9ed0692b | `refill(bytes32,uint256)` |
| 0xebffa6a1 | `removeLiquidity((bytes32,uint64,uint128,uint256[2],bool,address,uint64))` |
| 0xfaf0b8f4 | `seedPool(((address,address,uint16),uint64,uint256[2],uint128,address,uint64),bool)` |
| 0xca145293 | `settle(bytes32,bytes32,(uint8,address,address,uint256,uint256,uint256[2],uint256))` |
| 0x4d86dcc5 | `startPublic(address,bytes32)` |
| 0xf761e621 | `swapExactIn(((address,address,uint16,uint64),uint256,uint256,address,address,uint64))` |
| 0x9bb3fba6 | `swapExactOut(((address,address,uint16,uint64),uint256,uint256,address,address,uint64))` |
| 0xa719c6d3 | `uiCredit(address,address)` |
| 0x09140974 | `unbatched(address)` |

### IIndependentPool

| Selector | Canonical signature |
|---|---|
| 0x73b9aa91 | `account(address)` |
| 0x76a2e23d | `addLocal(bytes32,(bytes32,uint64,uint256[2],uint128,uint32[2],address,uint64))` |
| 0x7e991091 | `coreWindow(bytes32)` |
| 0x0d46dbc4 | `depositLocal(bytes32,uint64,uint256[2],uint32[2])` |
| 0x12e43b4a | `exitFor(bytes32,address,(bytes32,uint64,uint128,uint256[2],bool,address,uint64))` |
| 0xe06b69e3 | `exitSelf((bytes32,uint64,uint128,uint256[2],bool,address,uint64))` |
| 0xb14b6c22 | `legWindow(bytes32,address)` |
| 0xf7daa2ee | `priceHead()` |
| 0x5af61b50 | `quoteExit(address,uint64,uint128)` |
| 0xef7aacea | `samplePage(uint64,uint32,uint32)` |
| 0x35a5e034 | `seedLocal(bytes32,((address,address,uint16),uint64,uint256[2],uint128,address,uint64),bool)` |
| 0x44192469 | `swapLocal(bytes32,((address,address,uint16,uint64),uint256,uint256,bool,address,address,bool,uint32))` |

### IPOLManager

| Selector | Canonical signature |
|---|---|
| 0x16961a0b | `advance((uint256,bytes32,address,address[3],uint256[3]),bytes32,uint8,uint8)` |
| 0xb26c8e7c | `preview((address[],(address,address,uint16,uint64)[][]))` |
| 0x32baa195 | `processPOL()` |
| 0x4b6167eb | `processPOLWithHints((address[],(address,address,uint16,uint64)[][]))` |
| 0xfe60d12c | `reserved()` |
| 0x788ba577 | `runBounded((uint256,bytes32,address,address[3],uint256[3]))` |
| 0xca88552d | `stock(address)` |

### IPriceOracle

| Selector | Canonical signature |
|---|---|
| 0x88a17bde | `allocation()` |
| 0x78e46535 | `checkRoute((address,address,uint16,uint64)[],uint256)` |
| 0xf847f43a | `consult(bytes32,uint64,bool,uint32)` |
| 0x77600891 | `discover(uint256)` |
| 0x13cf2c87 | `readLeg(bytes32,address)` |
| 0xd169672c | `reprice(uint256)` |
| 0x24aa2c09 | `validate((address[],(address,address,uint16,uint64)[][]))` |
| 0xb2f9c03f | `valueInIKAS(address,uint256,(address,address,uint16,uint64)[])` |

### Integration rules

Submit a Trade with a positive specified side, opposite limit, directed live hop, recipient, optional UI and Unix deadline. Use native prepayment equal to exact input or maximum input. Token-funded trades use zero native value. Only used ERC-20 units are collected. Read Fill for actual input, output and native refund. For Add use the native maximum and both per-leg excess limits. Seed takes the exact payment in Chapter 01. Exit requires the owner's shares and current epoch. quoteExit cannot reserve the quoted payout.

Use protocolConfig for peer addresses, assets, activation, core IDs, four donation amounts, initial reserve, network profile, gas budgets, caps and last conversion. neighbor enumerates a pool list or the special manager-key asset index. The manager and pool settlement methods, funding callbacks, runBounded and advance are restricted protocol calls. A user invokes processPOL or processPOLWithHints. Preview is an indication and never commits funds. Check the actual receipt for Skipped, Deferred, Partial or Complete. Completion concerns one bounded request.

Use authenticated emitters and receipt order. Within manager GroupOpen kind 3, Registered identifies a new ID and pool. An existing key has no registration. Ignore core activation registrations. Match Liquidity by ID and epoch for the holder and minted amount. JobResult for required settlement and AssetFlow identify the actor and funds. Subtract the native principal sent to the pool from the native value received by the manager. The remainder is 100 iKAS. A native manager payment to the actor for 50 in this operation identifies service. Without it the UI allocation is zero. Assign the remainder to POL. Income for address zero reports absolute unbatched ticks before the optional turn. Compare its change with the expected credit. Do not add that event again or double count pool-side flow mirrors.

After required completion associate the subsequent OptionalResult with this seed in execution order. The child uses the existing post-claim dispatch kind 2. The outer group supplies its origin. Check child JobResult and the job-specific sale, refill or deposit logs. Reimbursed identifies payer, measured gas, units, calculated and actual amounts, success and remaining reserve. Use actual for payments. A missing payment emits no new liability. A skipped or reverted child may require a trace to distinguish its cause. No event signature or new bookkeeping field was necessary.



## 07. POL Automation

### Schedule and rollback



New ordinary registrations snapshot available income after mandatory fee settlement and reconciliation. They share the post-claim optional path once. Reopening and activation skip this path.

Exact-in and exact-out swaps retain recipient, epoch, deadline, limit, transfer and refund checks. A successful nonzero UI claim settles whole units first and retains fractional ticks. The phase remains locked while transitioning to the optional child. A UI transfer cannot create fee income during this phase. Its snapshot is taken after reconciliation. The two public requests bind the direct caller and a context digest.

Core opening caps are read before a swap. For a non-core sale the manager records the initiating asset and its new POL ticks transiently. Both the oracle and settlement use availableIncome, which subtracts that increment. Only the bound peer with the expected runtime and one-use ticket may settle. A two-hop route is one job. A late peer failure rolls back all child effects including payment and timestamp. The parent copies at most one return word, reserves 60,000 gas and skips dispatch without sufficient headroom. The peer holds 20,000 for return inside the 2,500,000 child budget. The outer turn counter can advance when the nested job fails. An unsuccessful reverted discovery cannot advance its page.

Native direct refill has first priority through 299 iKAS inclusive, to a target of 300. The eight turns service admission, preparation, joint assignment, deposit A, deposit B, core exchange, discovery and non-core repricing. Unused core turns may fall back to accounting. Only committed exchanges set the shared timestamp. Initial market work has no delay. Both scheduling and settlement require at least 14,400 seconds since a previous success. Direct refill, bookkeeping, reservations and deposits do not consume this interval. A core-funded reserve purchase is available below 150 with the existing aggregate exception. A zero reserve cannot borrow against future proceeds.

### Search and value

Pool registration appends one ID to each asset's adjacency list. First fee income adds a non-core token once to the rotation. Core tokens are marked at activation. Closed and inactive records remain enumerable. A round snapshots its upper index, so new entries join on wrap. Discovery can run during the market cooldown. A turn scans at most ten token pages, stopping on a selected inventory, a wrap, low gas or the shared probe cap. All Page counts in a receipt must be summed. A packed cursor tracks the first and second adjacency offsets and their round boundaries. Discovery and execution occur on separate opportunities. A route carries registered pool IDs and epochs. A seven-slot cache stores route identities, never value totals. On execution the selected route and additional distinct cached positions are repriced up to the shared probe and gas budgets. The native-only shortcut omits the B observation when there is no IGRA inventory and the selected endpoint is native. In this mode other non-native endpoints are conservatively excluded.

Each request allows at most ten candidate probes. Hints are validation-only, with at most ten sorted non-core assets, two routes and two hops each. Every hinted leg consumes budget. Exact duplicate routes are rejected. Matching second-leg pool and input pairs reuse the same in-memory observation in a call. Different directions, first versus second legs and hints can consume additional slots. The sending party cannot specify a transfer, amount, price or destination. Fixed A/B observations and final settlement snapshots are separate from route discovery. The guard may end a page early. Fee tiers are discovered through registered keys. A direct route can suppress further exploration through an already useful core endpoint. Routes inspected for the chosen token rank by expected native output, then fewer hops, then ordered IDs. The core scheduler retains its useful-value ranking.

Only current-epoch active pairs with required history can contribute. The start must be 1,800 to 2,700 seconds old with two interior samples, a latest sample no older than 900 seconds and pre-market spot consistency within 1% in both directions. Ratios represent actual base units. The oracle composes directional Q128 factors before rounding down, including up to two extra core valuation factors. A position needs at least 300 iKAS per non-core token. The inventory and final output gates are independent. NON_CORE_INVENTORY_MIN and NON_CORE_OUTPUT_MIN are each 300 iKAS. Same-token unreserved fee ticks aggregate by address. Subthreshold balances from distinct addresses cannot combine. A qualifying holding can support the aggregate even when its current sale would return less than 300. There is no separate input tranche floor.

For each non-core sale the quote uses the last AMM output after the fee on each hop. Native units count directly. ZEAL2 uses the core A price. IGRA uses the product of B and A with the final division rounded down. Intermediate amounts do not contribute. The quote's value must reach 300. The job binds the exact output units and endpoint. PoolManager recomputes the integer trade and checks its balance change. Both settlement and POLManager require equality to the original final units. For the same endpoint and frozen valuation factors, equality implies identical final value. A mismatch rolls back the whole job. This avoids reading a changed post-trade market. No output gate is applied to core balancing, reserve purchases, refill, joint assignment, permanent mints, PLL or user trades.

Ordinary market work requires at least 2,000 iKAS of current verified core plus qualifying non-core value. Opening, preview and core rebalancing can use a freshly repriced aggregate when the eligible core balance falls short. The oracle already includes core balances, so the larger verified lower bound is used without adding the two totals. Non-core execution calls the same bounded repricing path and commits only its selected sale. Each decision uses current free income plus processing and ready stock. A reservation is excluded. commitIncome moves only the authorized opening amounts. The manager retains the one-use ticket and opening caps. Direct pairing and reserve purchases retain their distinct gates.

When the ten candidate slots cannot establish 2,000, waiting is intentional even if total holdings would qualify. No prior aggregate is reusable. A later call can use new income and fresh observations. Discovery and cache rotation carry identities only. Preview gives an indication, with a conservative four-slot reservation for nonempty routes. Execution charges actual hinted lengths. Ineligible, expired and illiquid positions can remain pending indefinitely.

The AMM quote retains only real balance, output demand, capacity, fee, rounding and pricing checks. No POL impact ceiling, post-trade deviation rejection, TWAP output floor or minimum-depth gate applies. Settlement calculates exact integer output using live reserves, direction, fee and epoch and reconciles each hop. Failure at either leg rolls back the pair. The public swap API remains single-hop.

### Cost and payment

At positive effective gas price p, the forecast H is 2,700,000 times p. At zero price the accounting forecast is one wei and paid work is disabled. Both H at most free reserve and H at most floor(V / 10) are required. The confirmed basis B uses the lesser of input and output reference values, including actual top-up on purchases. Input alone cannot authorize work. The committed value of each permanent mint excludes unspent legs. Joint reservation forecasts each side independently. An unsupported payer can still perform primary operations and unpaid accounting.

The direct actor must equal the transaction origin and have zero code. Both managers require a positive gas price within the network profile. The local profile permits 1,100 Gwei and 0.7 iKAS. The Galleon profile permits 2,000 Gwei and 1.4 iKAS. Production source disables all others. The isolated 38833 simulation uses the Galleon limits. No role can change a profile.

An ordinary transaction may skip all optional work. The outer manager checks for more than 2,560,000 remaining gas before preparing the child. The 60,000 margin includes dispatch overhead and EIP-150 headroom. The child requests at most 2,500,000. Its advance call explicitly leaves 20,000 and EIP-150 can retain more. Settlement is another nested call. Subtracting two upper holdbacks of floor(2,500,000 / 64) yields the conservative starting meter 2,421,876. Subtract gasleft before payment to obtain M. Unused ancestor gas earns no payment. Search-only calls earn nothing. The 2,700,000 forecast includes 200,000 above the child limit for surrounding work. It applies to the optional work, independently of a user's primary transaction. At 2,000 Gwei it requires reserve of at least 5.4 iKAS and useful value of at least 54 iKAS.

For a successful sale or permanent deposit at validated positive price p, the raw estimate R equals floor(55 M / 100). The peer measures S and requires S at least 120,000 and 30(S + 150,000) ≤ 100R ≤ 90 min(floor(4S / 5), S − 120,000). This check runs on the raw amount even if the payment is capped. Let U be transaction units consumed and C actual wei paid. All purposes share g = min(R, 700000 − U, floor((profileCap − C) / p)). The native quote q = gp cannot exceed remaining cost. The checked remainders bound both accumulator additions. This is the only reduction to a successful payment quote. Exhaustion yields zero, skips the call and preserves the job. The partial payment may cover less than 30 percent. No purpose can reacquire an allowance.

The manager consumes g, debits q from free and makes one native call with 5,000 requested gas plus value stipend. A rejection restores q and leaves C unchanged. A successful send increments C. No credit, payment claim, administrator, upgrade control, emergency switch, forced sale or router exists. Only a successful market conversion advances the shared timestamp, including when the recipient refuses.


### Window selection and route semantics

Each pool resets a 32-sample ring when seeded. Before a reserve change, integrate each previous directional Q128 spot over elapsed seconds into a 320-bit cumulative value. A repeated timestamp adds nothing. Write a sample at least 60 seconds after the preceding saved timestamp when accruing. The cursor may be newer than the last saved sample. Page offsets count chronologically, including after wrap. Use a page size of 1–32. Pin pages to the same epoch and block.

Consult accepts a window argument of 1,800 seconds. Choose the latest saved start no later than the cutoff. Exclude an end-time observation from the two strictly interior samples. Extend the cursor to the query time with the live spot and divide the cumulative difference by elapsed seconds, flooring the result. Compute each direction separately. Require absolute deviation at most floor(average / 100). B additionally requires valid A support. A can stand alone. A failed ObservationResult clears both times and the ratio.

| Consult reason | Meaning |
|---|---|
| 0 | Valid |
| 1 | Inactive protocol, missing samples or inconsistent times |
| 2 | Status or epoch invalid |
| 3 | No start in range |
| 4 | Interior observation too old |
| 5 | Empty reserves |
| 6 | Spot outside tolerance |
| 7 | Unsupported window, identity or arithmetic failure |

An unavailable external call may revert. Route checks have their own failure returns. A successful checkRoute reports the proposed input and exact resulting output. The field named maxSafeInput does not promise an independent estimate of market depth. Use current evidence on every execution. For a selected non-core holding, compute endpoint demand using the currently verified aggregate during execution (core value plus the proposed holding during discovery), then cap backwards by the endpoint deficit, each hop's reserve capacity and available whole tokens. The wider basket helps qualify total value without being spent as a group. A very shallow valid route can destroy substantial reference value.

Hints are limited to 4,096 calldata bytes. Assets must be strictly increasing, nonzero and outside the core set. Legs require a nonzero epoch, distinct assets and connected endpoints. Reject circular and duplicate routes. Bind the request context to the caller and supplied data. No hinted route is an instruction to trade.

### Time, payment and observability

The eight slots rotate modulo eight. A nested failure can consume its slot. Admission, preparation and joint assignment may try another accounting slot when no progress is available. Discovery earns no payment. With free funds below 150, reserve recovery has priority over non-core work. Deposits use the current reserve ratio and maturity for their own side. A direct top-up takes precedence through the inclusive 299 boundary. Waiting for a market turn does not postpone a qualifying direct top-up.

A swap continues to call the existing automatic dispatcher with its opening witness. It carries no separate paid purpose for the swap. Primary work, including registration, never enters the reimbursement meter. Service eligibility does not override paid-work qualification. Use matched receipts with and without the optional path to assess incremental cost. The 30–90% observation target applies before clipping. Record clipped cases separately. Ineligible callers cannot direct payment to another account.

## 08. Security Architecture

### Trust boundaries

The only token funding source for ordinary operations is the submitting account. Donor identities are fixed for initialization. No ERC-20 allowance authorizes an arbitrary third party to select a different owner. An ordinary exit must debit the caller's balance even if the recipient differs. Pool-local exitSelf remains available without the manager. Neither permanent class has a redeeming account.

The shared manager and the pool each enforce their own operation locks and backing equations. Bind the active pool, operation, key, token direction, amounts and permitted callbacks before handing control to external code. Native receipts require the expected active frame. Consume one-shot authority before reuse and clear transaction context on completion. A commitment binds the chain, manager, POL peer, purpose, witness and domain. A peer must match the bound identity and expected runtime. Only an active self-call may advance a turn. A paid purpose mark limits repeated work on the same input and kind. The global compensation limits still apply across purposes.

### Token and receiver requirements

A token balance query must succeed with one word. Transfer calls require success with empty data or one word equal to one. Check sender and recipient balance deltas for exact required delivery. Tokens with transfer taxes, changing balances or nonstandard reporting cannot be assumed compatible. Reject unexpected native value, insufficient backing, stale epoch, incompatible key, invalid tags or a failed required transfer. Native recipients must accept the required payment without changing the expected balance delta. An optional reimbursement refusal has the separate rule in Chapter 07.

### Residual limitations

Code identity checks cannot certify external asset economics. Price history, timely triggers, gas availability, redemption delivery and future liquidity are external conditions. A market may remain untradeable indefinitely. User limits apply even when POL has no impact ceiling. There is no privileged recovery path. A local simulation cannot establish network billing or future protocol behavior. Report concerns under [SECURITY](../SECURITY.md).

## 09. Testing and Acceptance

### Required evidence

Run a clean build with the locked compiler and check deployed runtime and full constructor bytes. Check all 48 distinct selectors and 29 event topics, including indexed fields, against implementation ABIs. Run exact quotes, posting, rounding, supply, closing, epoch and independent-exit tests. Include 1,024 fuzz runs per configured test and two invariant suites of 128 sequences by 64 calls. Require zero unexpected reverts. Check the 40 quote and 2,193 fee-posting vectors independently in the SDK.

For creation exercise both funding modes, native and two-token pairs and three tiers. Inspect the fee boundary by one wei, mandatory rollback, service restrictions and repeated reopening. Verify registration receipts against principal, assigned rights and wallet deltas. Include the 1,999/2,000/2,001 transition and one-wei neighbors. A failed optional call must preserve the primary receipt. Use 14,399/14,400/14,401 seconds, 300 per token and output, 150/299 reserve boundaries, cold two-hop sales and ten probes. Test direct funding, partial work, clipping, refusal and disabled networks.

Run the 10,000 continuous, 10,000 recurring and 3,000 mixed local sequences. Reconstruct reserve movement and liabilities by token. Compare amount differences under aligned reimbursement histories separately from ordinary execution. A diagnostic run with adjusted VM state cannot count as an independent production receipt. Verify the 1,875 low-price control and compare matched gas limits. Treat skipped work, deferred work, success and mandatory failure distinctly.

### Candidate status

See [local results and remaining checks](validation.md). The public build reproduces ordinary regression and SDK checks. Extended receipt archives remain outside this distribution. Additional state-property campaigns and bounded arithmetic proofs cover only the executed inputs or named assertions. A timeout leaves its assertion open. Release review, independent audit and network acceptance are separate decisions. This candidate has no mainnet approval.

## 10. Deployment and Initialization

### Build and identity manifest

Use Solidity 0.8.30, Cancun, viaIR, optimizer enabled with one run and metadata bytecode hash none. Enforce 24,576 runtime bytes and 49,152 complete initcode bytes per creation. Measure the actual returned PoolCreationData runtime. Include all ABI-encoded constructor words. Bind one chain and fresh addresses. Confirm Cancun support and the selected network policy independently. Do not substitute the isolated 38833 paid profile.

Record the expected manager address, POL and oracle addresses, token addresses, deployed runtime hashes, three donor addresses, four seed amounts and the exact native gas contribution. Derive addresses from the reviewed creation sequence. Construct POLManager and PriceOracle against the planned manager. Hash deployed code including immutable substitutions. Include the four hashes in POL, oracle, IGRA, ZEAL2 order. Confirm all five protocol and token identities are distinct and do not overlap the creation data store.

### Opening sequence

1. Encode Plan in IGRA, ZEAL2, native donor, IGRA donor, ZEAL2 donor and [a0,a1,b0,b1] order. Encode Bindings in chain, manager, POL, oracle and hash-array order. Verify both integer seed calculations and capacities.
2. Create PoolManager at its planned identity. Check the data runtime against STOP followed by the pool creation template. Confirm protocolConfig fields, the inactive flag, both reserved IDs and the network caps. Stop on any mismatch.
3. Check donor balances and manager allowances for b0 IGRA and a1+b1 ZEAL2. The designated native donor invokes activate exactly once with a0 plus 300 native iKAS. Activation rechecks the chain and runtime commitments. The whole operation must succeed atomically.
4. Verify both registrations, 50 bps keys, canonical reserve order, epoch one, active status, permanent opening shares, zero donor redemption rights, 300 free native coins and initial history. Verify the absence of ordinary creation fees. Reconcile manager and pool backing before allowing further activity.
5. Require valid observation history before relying on prices. Archive the network, block, constructor encodings, runtime and receipt evidence outside the public source tree. No address in a local fixture is a deployment instruction.

An incorrect immutable plan requires a separately reviewed fresh initialization. The candidate contains no upgrade, migration authority or post-activation configuration method.
