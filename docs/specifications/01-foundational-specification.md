# ZEAL2 DEX — Draft 8 | Chapter 01

[Specification index](README.md) · [Source revision 1ee1650](https://github.com/hankwhite626-svg/zeal2-dex/tree/1ee1650a9e664343c71612ca35c6b95fa4245348)

## 01 Foundational Specification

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
| Access and cost | Anyone may seed an ordinary pool after activation. Pool creation costs 0 ZEAL2. The caller pays network gas. |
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

Close only at zero total supply. Stop quoting and isolate current pending PLL and reserve fractions under the original key. Reopening invalidates old orders and observations. Use only fresh deposits for pricing. Prior PLL stays isolated under 03.08 and 04.07. A new opening price alone cannot release it.

### 01.06 POL eligibility and execution

After a user swap settles, PoolManager may attempt one bounded job. Cap eligible new income at pre-swap balances. Anyone may also call processPOL or processPOLWithHints using pre-call balances. Check every hint. No dedicated keeper is required. Work waits for a transaction and never triggers itself.

#### Which thresholds apply

| Action | Eligibility |
| --- | --- |
| Direct matching | With all three core assets available, skip the 2,000 threshold and market clock. Check both mints and cost limits before reserving. Each deposit has its own payment checks. |
| Regular conversion | Revalue eligible unreserved stock at each decision. Require a combined 2,000 iKAS. A previous conversion does not qualify the remainder. |
| Non-core token | The 300 iKAS screen applies per token. Conversion is disabled in this build. Balances may remain isolated indefinitely. Ordinary swaps and exits retain their own rules. |
| Gas purchase | Below 150 free iKAS, a qualifying purchase may bypass the 2,000 threshold. Apply the common interval and cost checks. |

#### Conversion and reservation

Native iKAS has unit value. There is no fixed minimum pool depth. Check price history, freshness, impact, deviation and proceeds before trading whole units. A shallow pool may pair assets directly while a conversion waits. Successful market operations share one 3,600-second clock.

Target half the net value for each core. Scale both targets down together. Validate both mints and costs before reserving all four amounts atomically. Deposit into one core per job. Keep unused balances by token and purpose, without FIFO rows or batch entitlements.

### 01.07 Gas funding and failure isolation

The initiator pays network gas. PoolManager keeps free native funds separate from approved reimbursements. The initial donation and refill target are both 300 iKAS. No permanent floor is withheld.

#### Use the free balance to make decisions

| Condition | Action |
| --- | --- |
| At or below 299 | Use eligible native POL first. Move at most the shortfall to 300. Direct refills earn no credit. |
| Below 150 | Without a direct refill, allow a safe purchase on the market turn up to the remaining gap. Existing free funds must cover the forecast first. |
| Successful paid work | Debit free and credit the verified payer once. The payer later calls claimGas. Failed delivery restores the claim. |

#### Conditions for a credit

Only a verified permanent core deposit or a productive market conversion qualifies. Require forecast cost at most 1% of useful value. Apply a 30–90% target range and cumulative transaction caps. Reject empty retries, bookkeeping, failures and duplicate claims. LP principal and locked assets never fund reimbursement.

The 55% meter in 03.14 applies to local 31337 and Galleon 38836 with separate caps. Paid work is disabled on mainnet 38833 and all other chains. If payment is ineligible or unfunded, defer that work. Ordinary settlement and eligible bookkeeping can continue.

> Reserve gas for outer completion. An isolated POL failure creates no credit and can still cost the initiator gas. If the outer transaction reverts, all its changes roll back.

### 01.08 What a final withdrawal pays

One base unit is the smallest transferable quantity of a token. One base unit equals 250,000 ledger ticks. Compute each payment from the active reserves, redeemed ordinary shares and total supply before burning. Transfer whole base units only.

#### The supply after redemption determines the treatment

| Remaining supply | Treatment per asset |
| --- | --- |
| Some ordinary shares | Pay the proportional whole amount. Rounding remains in active reserves. |
| Only permanent shares | The same rounding applies. The pool remains open even if the last ordinary holder leaves. |
| No shares | Pay every whole reserve unit. Move the remaining ticks and current pending PLL once to this pool’s isolated prior PLL. |

#### Two closures by the same holder

In two separate epochs, a pool closes each time with 1,099.95 X in active reserves and 0.01 X in current PLL, measured in base units. Pay 1,099 X each time. The 237,500 reserve ticks and 2,500 PLL ticks leave 0.96 X per closure in prior PLL. Across both closures that is 1.92 X, all belonging to the same pool.

The assignment is final and creates no personal claim. There is no lifetime policy cap. Numeric capacity rules still apply. Before authorization show both payouts, the closing assignment and the possibility of a change in closure status. This matters especially for indivisible or expensive tokens.

> Direct withdrawal requires healthy pool code, sufficient local backing, working assets and a receiver able to accept both payments. Full redemption pays the current share of reserves. Original deposit quantities can change with trading.
