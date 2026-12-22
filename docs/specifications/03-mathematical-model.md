# ZEAL2 DEX — Draft 8 | Chapter 03

[Specification index](README.md) · [Source revision 1ee1650](https://github.com/hankwhite626-svg/zeal2-dex/tree/1ee1650a9e664343c71612ca35c6b95fa4245348)

## 03 Mathematical Model

### 03.01 Market rules and settlement order

Each independent two-token pool uses a full-range constant-product curve. Only its active reserves enter the marginal price. Creation carries no protocol charge. The chosen fee remains fixed through every epoch.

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

> A one-sided balance can wait indefinitely. The opening ratio, elapsed time and later deposits cannot release prior PLL. Section 04.07 distinguishes the protected balance from any conditional use.

### 03.09 POL valuation, admission and reserve

#### Directional prices and unit conversions

Let Q = 2^128. For a validated pool, epoch and direction, C accumulates floor(yQ/x) times elapsed seconds. Compute the directional time-weighted price over t1 > t0. Decimal adjustments are for display only.

```text
TWAP = floor((C(t1) − C(t0)) / (t1 − t0))
```

A is native base units per ZEAL2 base unit, B is ZEAL2 base units per IGRA base unit. Scale both by Q. Let n, i and z denote native, IGRA and ZEAL2 ticks. Sum the three positions at full precision before rounding.

```text
V_tick = n + i × B × A / Q² + z × A / Q
V_base = floor(V_tick / D)
```

V_tick retains fractional native ticks. Use V_base in native base units for admission. A reverse TWAP may differ from the reciprocal of the forward TWAP.

#### What enters the test

| Purpose | Admissible inventory |
| --- | --- |
| New income | Use the smaller of the opening snapshot and live income per asset. Existing unreserved stock can support admission. Commit only new amounts. |
| Ordinary conversion | Revalue Processing + Ready. Require at least 2,000 iKAS. Trade only whole units. Direct pairing bypasses this threshold. |
| Non-core | The 300 iKAS test per token is only a prerequisite. No independent market source is bound. Exclude all non-core tokens from execution. |

#### Direct reserve funding

With free G ≤ 299 iKAS, take whole native base units N from eligible opening income, otherwise from unreserved stock. Refill by min(N, 300 iKAS − G). Stop for this turn. Recheck G < 150 iKAS on the market turn before purchasing. Exclude locked funds, claims, PLL and prior refills.

### 03.10 POL conversion size and remaining inventory

#### Depth of each market

Prefer viable direct pairing. Otherwise cover a deficit or buy native gas funds. Both cores use f = 50. No minimum market depth applies. The impact limit j is 50 bps for one hop or 25 bps per hop through ZEAL2. I measures curve impact after fees, before output rounding.

```text
I = 9,950 × D × a / (10,000 × x + 9,950 × D × a)
a_depth = floor(10,000 × x × j / (D × 9,950 × (10,000 − j)))
```

| Input reserve (tokens) | One hop, approx. | Two hops, approx. per hop |
| --- | --- | --- |
| 10,000 | 50.5038 | 25.1886 |
| 100,000 | 505.0378 | 251.8860 |
| 1,000,000 | 5,050.3775 | 2,518.8600 |

#### Solve backwards from the output deficit

For an output ceiling b in base units, when y > D(b+1), also cap the input at the following amount. The subtraction of one enforces the strict boundary before rounding down.

```text
a_out = floor((10,000 × x × (b+1) − 1) / (9,950 × (y − D × (b+1))))
```

Cap input by available units, impact, demand and headroom floor((2^128−1−x)/(D−125)). Use hop two’s input cap as hop one’s output ceiling. Try up to four positive sizes, halving on rejection. Stop below the cost threshold. Check prices and output limits, then settle exactly at the chosen quote.

#### Settlement

Use the smaller native value of input and output. Each hop uses 90/6/4/0 and cannot trigger further work. Spend Processing before Ready. Credit output to Processing except native refills. Keep residuals and reservations separate. Failed jobs roll back fees and credits.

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

Test each proposed deposit alone for a positive mint and the 1% limit. At zero gas price, admission uses a one-wei forecast but paid work stays disabled. Reserve all four legs together or leave all in Ready. If both old legs of one core are empty, set maturity to now + 1 second. Otherwise retain its maturity.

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

G = D × (free + totalDue) only for native currency and zero otherwise. Consolidated obligations equal ΣBi + polTotal + uiTotal + G. Tags already back fractions of Bi. Check each change locally using maintained totals. Direct exits need only the pool’s balance.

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

### 03.14 Timing, work value and gas credits

#### Opening balances and the clock

After a user swap, allow one bounded attempt using pre-swap income caps. A public attempt takes its own opening snapshot. Internal swaps cannot recurse. Only a successful market conversion advances the shared 3,600-second clock. Direct funding, pairing and permanent deposits do not restart it.

#### Forecast before spending

Let p be the gas price per unit, G the free balance and V the verified useful value. Use native base units. Count only actual mint costs for a deposit. Apply 03.10 to a conversion. Verify G before any purchase.

```text
H = 1,400,000 × p      H ≤ G      H ≤ floor(V / 100)
```

At 1,000 Gwei require at least 1.4 iKAS free and 140 iKAS useful value. At 2,000 Gwei require 2.8 and 280 respectively. Forecasting creates no credit.

#### Metering and independent check

Require an eligible direct payer and positive gas price. Caps are 1,100 Gwei locally (31337) and 2,000 Gwei on simulated Galleon (38836). From 1,250,000 child gas the meter starts at 1,210,469. Let r be gas left at settlement measurement and s the peer’s measured spend.

```text
g = floor((1,210,469 − r) × 55 / 100)      q = g × p
s ≥ 120,000      L = min(floor(4s / 5), s − 120,000)
30 × (s + 150,000) ≤ 100g ≤ 90 × L
```

Per transaction require Σg ≤ 700,000. Limit Σq to 0.7 iKAS on 31337 or 1.4 on 38836. Other chains disable paid work. Credit each success once. Claims do not reset caps. Verify 30–90% coverage against actual eligible charges after network refunds.

> With 1,994 eligible iKAS and 6 newly earned, ordinary conversion waits for a later snapshot unless other eligible stock already covers the gap.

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
