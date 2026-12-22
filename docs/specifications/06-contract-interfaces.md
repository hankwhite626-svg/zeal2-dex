# ZEAL2 DEX — Draft 8 | Chapter 06

[Specification index](README.md) · [Source revision 1ee1650](https://github.com/hankwhite626-svg/zeal2-dex/tree/1ee1650a9e664343c71612ca35c6b95fa4245348)

## 06 Contract Interfaces

### 06.01 Interface scope and access control

A client integrates four callable interfaces. Count the selectors once per declaring interface. PoolCreationData supplies fixed creation bytes without a user entry point. An ABI entry identifies a method. The role and the live call phase determine whether it can act.

| Interface | Count | Access model |
| --- | --- | --- |
| PoolManager | 20 | Five user actions, seven reads, three launch or claim entries and five restricted commands. |
| IndependentPool | 11 | Five reads, one independent exit and five manager-only actions. |
| POLManager | 7 | Two public triggers, three reads, one manager callback and one self-call. |
| PriceOracle | 4 | Price, valuation, path test and dual-core snapshot. All read-only. |

#### Encoding and identity

Match each runtime to its ABI. Pin the chain, manager address and block hash before resolving a pool. Use sections 16–23 for parameter order. Compute the four-byte selector from the first four bytes of keccak256 over the canonical function signature. Expand tuples in their declared order and omit parameter names.

#### Decoding the result

Return types, field names and mutability do not enter the selector. Check return layout, payable status and call authority independently. Reject unknown selectors or malformed responses. Expose one pool per user trade. The protocol offers no Router or delegated order entry.

> The four interfaces define 42 selectors. The manager’s restricted native receive handler has no selector. Section 23 specifies its conditions.

### 06.02 Who may submit an order

The executing account is msg.sender at the user entry. It pays the input or supplies the ordinary shares to burn. It may choose a permitted recipient independently of the UI address. This identity rule also applies to contracts composing calls.

| Actor | Permitted operation | Boundary |
| --- | --- | --- |
| Direct wallet | Trade, seed, add, exit or claim. | A claim belongs to the caller. A direct pool exit pays only the caller. |
| Smart wallet | Act for its own balances. | Gas sponsorship is a separate question. No right to a POL reward follows from trading. |
| Aggregator | Call a sequence of single-pool orders using assets under its control. | No privileged access to a customer’s LP record, gas claim or token approval. |
| UI operator | Collect its accrued UI balance for one asset. | Hosting a site grants no control over a pool, price or fee tier. |

#### Caller authorization

ERC-20 allowances permit collection from the immediate payer only. No owner field, order signature, relayer nonce or cancellation request can substitute another account. Sign the blockchain transaction from the account submitting it.

> If Alice calls an aggregator which calls the manager, the manager sees the aggregator. Native change goes to the aggregator. Returning it to Alice is the aggregator’s responsibility.

#### Payer identity and claims

If an aggregator names Alice as the recipient, the aggregator still submits the call. Her recipient address cannot authorize a withdrawal or gas claim. Both supported chain profiles reject an intermediary as the direct payer even when Alice pays for the outer transaction.

### 06.03 Quotes, limits and settlement

Each Trade references exactly one directed Hop. Derive the pool ID from both assets and the immutable fee. Confirm registration, live status, current epoch and deadline. Calculate from raw reserves in ticks with the Chapter 03 integer functions. Apply the user limit before taking funds.

| Field | swapExactIn | swapExactOut |
| --- | --- | --- |
| specified | Exact input a | Exact output b |
| limit | Minimum output | Maximum input |
| Native input value | a | limit |
| Failure | output < limit | input > limit |
| Fill.refund | 0 | limit − actual native input, or 0 for a token |

#### Execution order

- Use the actual selector to choose the exact side. Check the snapshot again after collecting payment. For token input, attach zero native value. Reject a change of owner-visible state that invalidates the quote.
- Settle the pool swap, verify incoming output, deliver it to the recipient, refund native change to the caller and reconcile both assets. Report RoutePaid and user completion separately from the optional attempt.

#### Actual fee base

Compute fees on actual input. Native change earns no fee. Trade.recipient receives output. A nonzero Trade.ui earns 2% of fees. A zero address, including on internal POL hops, raises the originating PLL allocation from 2% to 4%. LP shares retain 90% and core POL receives 6% in both cases.

### 06.04 Activation, seeding and additions

#### Reserved keys

The immutable native donor calls activate after verifying all peer bindings. Attach the native A seed plus exactly 300 iKAS. Both token donors must be funded and approve the required amounts. Register and seed A and B in one transaction. The launch produces permanent POL shares and a separately backed gas reserve.

#### Ordinary pool creation

| Existing key | Value of previousEpoch | Required result |
| --- | --- | --- |
| Absent | 0 | Register one address, seed at epoch 1. |
| Closed | Exactly the last closed epoch | Reopen the same address with zero prior supply. Increment the epoch once. |
| Live, reserved or exhausted epoch | Any | Reject. Never replace an existing instance or wrap an epoch. |

Verify a canonical key, positive amounts and minimum seed shares. Do not price the new pool from prior PLL. The activation deposit belongs to the protocol. A valid ordinary seed credits its chosen recipient.

#### Add to a live pool

Quote the affordable mint against both maxima. Enforce both rounding tolerances, minShares and the same epoch on execution. Collect actual ERC20 costs. Attach the native maximum and refund unused native value. Return shares and the two amounts paid in canonical order.

### 06.05 Withdrawals, refunds and claims

#### Ordinary shares

Recompute quoteExit at execution. Reject zero shares, a burn larger than the caller’s ordinary position, a stale epoch, a missed minimum, or two zero payouts. Only allowOneZero permits exactly one zero output. Withdrawals reduce the owner balance and total supply equally.

| Entry | Destination | Failure consequence |
| --- | --- | --- |
| removeLiquidity | Valid recipient selected by the caller. | Undo the burn and all required transfers. |
| exitSelf | Caller alone. | Pool checks survive service outages. The recipient must accept both transfers. |
| claimUI(asset) | Caller alone. | Retain all ticks on failure. On success retain only the fraction below one base unit. |
| claimGas() | Caller alone. | Pay the full approved due or revert, preserving the liability. |

#### Refund example

A native maximum of 5,100 base units against a required 5,051 returns 49 to the payer in the original trade. This refund does not enter gasDue. A later claimGas is a separate transaction with its own network fee.

> There is no protocol order cancellation endpoint. A failed mandatory payment cannot be acknowledged as a completed user job.

### 06.06 Public POL requests and discovery

A public caller can submit processPOL() or processPOLWithHints(hints). It cannot choose a payment recipient, dictate the job amount or override market evidence. Treat previews as estimates and trigger outcomes as the result of one opportunity.

#### Input validation

| Item | Bound and behavior |
| --- | --- |
| Hinted calldata | At most 4,096 bytes including the selector. Validate the same envelope for preview. |
| Extra addresses | At most ten. Strictly increasing, nonzero and distinct from IGRA and ZEAL2. Reject unsorted or duplicate entries. |
| Routes | At most two. Each uses one or two connected non-self hops. Reject loops, zero epoch and unknown pools. |

#### Inventory discovery

Read Income by asset and query unbatched, stock and reserved at one block. Only native iKAS, IGRA and ZEAL2 can enter the opening. A non-core token reaching 300 iKAS of indicative value remains isolated.

> Valid hints confer no spending authority. The contracts choose the canonical routes. This version has no independent price source or conversion path for non-core balances. These balances may remain unused indefinitely.

#### Why the preview may differ from execution

canOpen is a snapshot of admission eligibility, including direct matching and the reserve exception. Execution checks the available income and stock again. Other calls may have consumed them or changed the reserve or clock. A false preview leaves committed work eligible for its own checks. Never issue credit from a preview.

### 06.07 One-use witness and callback

#### Automatic path

Capture routeSeq, actor, keccak256(msg.data), candidates and opening ticks before taking input. Settle the swap first. Exclude its new income. Dispatch only if gasleft() exceeds 1,310,000. Request 1,250,000 gas for the child call and accept only one valid 32-byte status word.

#### Public path

POLManager records publicContext = keccak256(abi.encode(msg.sender, hints)). Use empty hints for processPOL(). PoolManager checks the bound peer and runtime hash, active status and idle state. It increments routeSeq and captures a fresh opening. Reject nested calls and mismatched contexts.

| Commitment component | Required binding |
| --- | --- |
| Domain | ABI-encode chain ID, manager, bound peer, mode 2 or 3, full Witness and the literal below, in order. Apply keccak256. |
| Limits | Native, IGRA and ZEAL2 opening amounts use transient keys 16, 17 and 18. |
| Consumption | Reject zero or mismatched ticket. Erase it before restricted state changes. Clear caps and phase on return. |

```text
bytes32("ZEAL2/06/WITNESS/03")
```

> Both triggers share the dispatch limit. Each ticket permits at most one manager command. The opening fixes actor and available income. The peer selects the job. Section 20 lists settlement checks.

### 06.08 Stock transitions and independent mints

Record stock by asset and purpose. One bounded advance selects at most one action. Each further action checks the current totals again. A commitment alone earns no reimbursement.

| Action | Authority and effect |
| --- | --- |
| Commit | Manager checks the capped fresh amount. Peer classifies new stock in Processing or Ready without minting shares. |
| Prepare | Peer moves processing amounts only after all three legs are available in the supported stock. |
| Reserve | Compute both proposals together and require both forecasts. Add four legs to the earmarks atomically. |
| Mint | A or B consumes its own two legs, proves the exact share increase and charges and emits a debit. |
| Convert | Select a validated route, require exact received output and update the clock only on success. |

#### Failure after reservation

A later failure on B cannot undo an already committed transaction on A. If A and B are nested in one outer transaction and that outer transaction reverts, all nested effects revert. Preserve residual principal and its maturity separately for each core.

#### Read both remaining budgets

Suppose reserved() reports [400, 800, 160, 800] ticks. An A deposit that costs 390 native ticks and 780 ZEAL2 ticks leaves the vector below. A later B failure must preserve the entire vector. The 20 ZEAL2 ticks left in A cannot be used by B.

```text
[400, 800, 160, 800] − [390, 780, 0, 0] = [10, 20, 160, 800]
```

> This is a debit illustration only. A real reservation must pass both cost forecasts, the actual share calculation and maturity checks.

### 06.09 Gas credits and duplicate protection

A job must produce measurable economic progress. PoolManager computes units from a restricted settlement and the peer checks a second measurement before accepting the result. Neither the caller nor the UI can designate a credit amount or a different beneficiary.

#### Three independent checks

| Stage | Condition | On failure |
| --- | --- | --- |
| Before work | Eligible direct payer, pre-existing free funds, 1% cost ceiling on useful work. | Skip or defer the paid attempt. |
| Settlement | Unused purpose mark, exact custody change and valid work receipt. | Revert the bounded work and its accounting. |
| Before return | Peer measurement passes. Transaction totals stay within 700,000 units and 0.7 iKAS locally or 1.4 iKAS on Galleon. | A late failure reverses the job and its credit. |

#### Accounting and payment

For approved q, debit free and credit totalDue and gasDue[payer]. GasCredit.dueAfter is the individual payer balance. An independent claim transfers accrued native units. A reverting recipient retains the claim and a second successful withdrawal without new credit is impossible.

> Automatic and public work share the same transaction counters. Switching entries cannot renew the allowance. See 07.11 for the calculation.

### 06.10 Reading configuration and account state

Decode protocolConfig as 15 ordered return values. The four-element seed array is one field. All values reflect the queried block. Record the address of the responding manager next to its chain ID and block hash.

| Position | Fields | Interpretation |
| --- | --- | --- |
| 1–4 | polManager, oracle, igra, zeal2 | Bound peer addresses and core token identities. |
| 5–7 | active, a, b | Activation flag and the two core pool IDs. |
| 8 | seedBase[4] | A native, A ZEAL2, B IGRA, B ZEAL2. Preserve donation order. |
| 9–10 | gasSeed, enabled | Reserve target in native base units and a flag for a supported paid-work profile. |
| 11–14 | jobUnits, price, txUnits, txCost | Child budget, wei per gas ceiling, aggregate credited units and aggregate value limits. |
| 15 | lastConversionAt | Last successful market conversion, Unix seconds. Zero means none recorded. |

#### Balances at one block

gasAccount(payee) returns global free, this payee’s accrued amount and target. Do not sum free across payees. custody(asset) returns actual base units, assigned ticks, unassigned base units and a coverage flag. If coverage is false, never interpret zero surplus as proof of solvency.

> enabled is true on 31337 and 38836. Their respective price caps are 1,100 and 2,000 Gwei. Other chains, including 38833, return false with price and txCost zero. Check activation, payer, funding and prices separately.

#### Outstanding liabilities

For example, two calls return [280, 2, 300] and [280, 3, 300] in iKAS. The available reserve is 280. The two payees have 5 in claims between them. To derive totalDue, include all claimants, add each GasCredit.cost and subtract Claimed.base for kind 1 only.

### 06.11 Inventory reads and historical pages

#### Read the inventory once per location

| View | Unit | What to include |
| --- | --- | --- |
| unbatched(asset) | Ticks | Fresh POL income still uncommitted in the manager. |
| stock(asset) | Ticks | One Processing and one Ready balance at the peer. |
| reserved() | Ticks | Four legs in order, A native, A ZEAL2, B IGRA, B ZEAL2. |

Example for ZEAL2. Fresh 7, Processing 3, Ready 4 and locked amounts 2 and 5 give 21 ticks of stock. Of those, 7 ticks are already reserved. Never add the aggregate manager liability again. Maturity cannot be inferred from a nonzero reservation alone.

#### Reading the ring

- Pin the block and get the correct epoch and priceHead. Logical position zero is the oldest retained entry. Physical next is the next write index.
- Pass size 1–32 to samplePage. An offset at or beyond count returns no rows. Advance by nextOffset only when more is true. Restart if the epoch or canonical block changes.

```text
physical = (next + 32 − count + offset + i) mod 32
```

> No source cursor or FIFO history is required to compute the current balances.

#### Ring wrap example

With 32 stored samples and next = 3, the oldest physical index is 3. Reading offset 27, size 5 visits slots 30, 31, 0, 1 and 2 in that order. The read ends at the newest retained sample. Overwriting a slot between two pages changes this mapping.

### 06.12 Oracle units and invalid results

consult accepts 1,800 seconds for a core pool and returns the actual interval plus output base units per input base unit in Q128. Query each direction separately. A can be consulted alone. B requires valid price evidence from A first.

| Code | Meaning for price and route reads |
| --- | --- |
| 0 | Valid only when the accompanying success flag and requested context match. |
| 1 | Inactive protocol or an insufficient set of observations within the window. |
| 2 | Pool state or epoch mismatch, including an inconsistent sample epoch. |
| 3 | No eligible start, or the selected start lies outside the age limits. |
| 4 | Recent evidence is stale. |
| 5 | Zero reserves, insufficient numeric capacity or excessive price impact. No fixed minimum depth applies. |
| 6 | Deviation or minimum output test fails. |
| 7 | Unsupported path, calculation failure or invalid request. |

#### Different failure channels

Reject unknown codes and reverted reads. With no eligible start, consult can return 3. The compact route path can return 2 if coreWindow supplies an empty first sample with epoch zero. Missing allocation prices are zero. POL preview uses 0 for eligible, 8 for ineligible and 9 for inactive.

> checkRoute certifies only the size tested. Recheck after resizing. Failed evidence defers the affected operation. Ordinary trades, current PLL and exits follow their own checks.

### 06.13 Operation identity and completion

A transaction can emit several nested groups. Identify each operation by chain ID, transaction hash, emitter and local operation key, then process canonical logs in order. Never deduplicate unrelated calls solely by their operation digest.

#### Identity inputs

| Path | Hash inputs or sequence |
| --- | --- |
| Manager | keccak256(abi.encode(++routeSeq, kind, bytes32(0))). routeSeq lives for one transaction. |
| Peer | keccak256(abi.encode(w.context, w.routeSeq, kind)). Automatic base kind 30, public base kind 40. |
| exitSelf | keccak256(abi.encode(address(this), ++sequence, uint8(6))). |

#### Trigger codes

User actions use 1 through 5 for exact input, exact output, seeding, addition and removal. Direct exit uses 6. Activation, UI claim and gas claim use 20, 21 and 22. Peer offsets 0, 1, 3, 4, 5 and 6 denote opening, preparation or reservation, direct refill, A mint, B mint and conversion respectively.

> Outcome codes are 0 Skipped, 1 Deferred, 2 Partial and 3 Complete. These describe a bounded request. Complete does not certify empty inventory or an immediately withdrawable gas refund.

#### Handling a mixed receipt

A required trade may finish with JobResult Complete followed by OptionalResult Deferred. Record the input, output and actual fee once. Leave the paid-work counters untouched unless the committed receipt also contains the corresponding credit. A transaction-level revert removes both groups.

### 06.14 Financial event dictionary

Event names below cover all 28 distinct topics. Authentication requires the registered emitting address as well as a matching signature. Treat snapshots and deltas differently. Use the matching ABI to decode indexed fields and data.

| Records | Interpretation for replay |
| --- | --- |
| Registered, Activated | Register immutable addresses and core IDs. Check activation reserve separately. |
| GroupOpen, JobResult, OptionalResult | Open and finish groups. Track the optional result separately from the user action. |
| LocalOpen, LocalEnd, LocalBacking | Track a pool frame and reconcile physical, assigned and fractional backing. |
| AssetFlow, RoutePaid | Match actual movements and the final user input, output and refund. |
| PoolState, PLLState, PositionChanged | Replace pool, PLL and ordinary owner snapshots. |
| Swap, Liquidity, SampleWritten | Check input fees, changes to shares and writes to ring slots. |
| TagChanged, CustodyState, UIState | Check old to new tag and replace custody and UI snapshots. |
| Income, StockState, Reserved, Debited | Replace uncommitted and classified stock, add reservations and subtract actual costs. |
| Converted, Refilled | Record the exchange and reserve change. Use section 24 to classify the source. |
| Metered, GasCredit, Claimed | Separate measurement, accrual and payment. Claim kind 0 is UI and 1 is gas. |

Swap.feeTicks uses LP, POL, PLL, UI order. Check 90/6/2/2 with a UI or 90/6/4/0 without. Liquidity.kind 0, 1 and 2 identify ordinary, POL and PLL shares. TagChanged.base records retained input when toPool is false and funding when true. Keep zero-base updates.

### 06.15 Errors and rollback boundaries

Decode errors against the expected contract and entry. A downstream token can return arbitrary revert bytes. Its data must never approve a payment, advance a clock or serve as evidence of market health.

| Error family | Required response |
| --- | --- |
| Denied, Expired, BadPhase | Reject wrong caller, overdue request or invalid phase. Do not retry unchanged authorizations. |
| InvalidKey, InvalidRoute, StaleEpoch(pool) | Resolve a fresh key, route and epoch before quoting again. |
| BadPayment, LimitViolation | Check exact payment, quote, deadline and specified limits. Never widen limits automatically. |
| RoundingExceeded, ZeroShares | Recompute the affordable share count and the excess paid on each side. |
| TransferMismatch(asset), InsufficientBacking(asset) | Isolate the affected operation and reconcile that asset. Do not use another pool’s funds. |
| InvalidWitness, UnsafePrice | Discard the stale request or price and require fresh evidence. |
| Capacity, InvalidPage | Check numeric limits and page length. No silent wraparound. |
| NoProgress, CapExceeded | Roll back unsuccessful work. No credit or spent market interval survives. |

> A reverted required transfer rolls back the order. An isolated failure after required settlement can leave the user order complete. Gas already burned is not restored by a revert.

### 06.16 User tuples in wire order

Use the same tuple order for quotes and submitted instructions. Encode each nested tuple where declared. The zero address denotes native iKAS only in asset fields. In Trade.ui it directs the 2% UI allocation to the originating pool’s PLL.

| Tuple | Fields in wire order |
| --- | --- |
| Key | address asset0, address asset1, uint16 feeBps |
| Hop | address assetIn, address assetOut, uint16 feeBps, uint64 epoch |
| Trade | Hop hop, uint256 specified, uint256 limit, address recipient, address ui, uint64 deadline |
| Fill | uint256 input, uint256 output, uint256 refund |
| Seed | Key key, uint64 previousEpoch, uint256[2] amounts, uint128 minShares, address recipient, uint64 deadline |
| Add | bytes32 pool, uint64 epoch, uint256[2] maxima, uint128 minShares, uint32[2] maxExcessPpm, address recipient, uint64 deadline |
| Exit | bytes32 pool, uint64 epoch, uint128 shares, uint256[2] minima, bool allowOneZero, address recipient, uint64 deadline |

#### Read the limits from the selected entry

Exact input fixes specified as input and enforces limit as the minimum output. Exact output fixes specified as output and caps the input at limit. Fill reports actual base units, including native change to the payer. Hop describes trade direction. Key sorts the two addresses numerically.

#### Bind the pool generation

Seed supplies previousEpoch zero for an absent ordinary key or the closed epoch for a reopen. Add and Exit use the current active epoch. Apply array limits in canonical asset order. Check both token maxima, both rounding ceilings in parts per million and minimum shares before an addition.

> A zero minimum alone does not consent to a zero leg. Exit requires allowOneZero for a single zero payout. Neither side may silently accept an all-zero withdrawal.

### 06.17 State, work and oracle tuples

Decode the fixed arrays with their own index conventions. A pool uses canonical token order. An opening uses native, IGRA and ZEAL2. The two core budgets use a separate four-slot order. Never sort all three structures together.

| Tuple | Fields in wire order |
| --- | --- |
| Pool | Key key, uint64 epoch, uint8 status, uint128[2] reserves, uint128 supply, uint128 pol, uint128 pll |
| LocalAccount | Pool state, uint128 ordinary, uint256[2] current, uint256[2] prior, uint32[2] tags |
| Sample | uint64 epoch, uint64 time, uint64[2] high, uint256[2] low |
| ObservationResult | bool valid, uint8 reason, uint64 start, uint64 end, uint256 rawRatioX128 |
| Hints | address[] assets, Hop[][] routes |
| Witness | uint256 routeSeq, bytes32 context, address actor, address[3] candidates, uint256[3] opening |
| HopOrder | Hop hop, uint256 amountIn, uint256 amountOut, bool exactOut, address payer, address ui, bool allowPrior, uint32 oldTag |
| Request | uint8 kind, address input, address output, uint256 amount, uint256 minimum, uint256[2] budget, uint256 useful |
| Receipt | uint256 output, uint256 top, uint256 units, uint256[2] costs |

#### Units and outcomes

state.supply, state.pol, state.pll and ordinary count shares. Reserves, current, prior, tags, budgets and debits use ticks. Decode each sum as high × 2^256 + low. Receipt.output counts minted shares or output base units. top records native base units paid into the reserve. units counts gas credited.

> Decode Outcome as uint8 in order 0 Skipped, 1 Deferred, 2 Partial, 3 Complete. A completed bounded request can leave stock for a later request.

### 06.18 User actions on PoolManager

Eight entries cover trading, LP changes, activation and claims. The selector identifies the typed ABI entry. Parenthesized types refer to the tuples in section 16. A caller must meet the conditions of the selected entry.

| Selector | Call and return values | Mode |
| --- | --- | --- |
| 0xf761e621 | swapExactIn(Trade t) → Fill | payable |
| 0x9bb3fba6 | swapExactOut(Trade t) → Fill | payable |
| 0x20de6754 | seedPool(Seed s) → bytes32 id, uint64 epoch, uint128 minted | payable |
| 0x9b166511 | addLiquidity(Add p) → uint128 minted, uint256[2] paid | payable |
| 0xebffa6a1 | removeLiquidity(Exit p) → uint256[2] received | nonpayable |
| 0x0f15f4c0 | activate() | payable |
| 0xfc712fa0 | claimUI(address asset) → uint256 base | nonpayable |
| 0xa95d6b1c | claimGas() → uint256 base | nonpayable |

#### Payment and recipient

The caller funds the trade or LP entry. Prepay native value only when required. Use the specified input or exact-output limit as applicable. For LP funding, follow the key and the native amount or maximum. Refund any unused native prepayment to the caller. A token allowance cannot authorize a different owner to be debited.

#### Separate activation and claim authority

Activation binds both donated cores and the initial gas funding in one transaction. It conveys no ordinary position. UI and gas claims pay the caller under separate ledgers. A failed payout must leave the respective entitlement unchanged.

> If shared coordination fails, a holder can call the registered pool directly through exitSelf. Resolve the pool and verify its epoch first.

### 06.19 PoolManager reads

Read all seven views at one block. A derived pool ID proves a key, while the registry determines whether an instance exists. Match the address and Pool.key before trusting a quote or decoding logs.

| Selector | Call and return values | Mode |
| --- | --- | --- |
| 0xf5efbb4f | protocolConfig() → address polManager, address oracle, address igra, address zeal2, bool active, bytes32 a, bytes32 b, uint256[4] seedBase, uint256 gasSeed, bool enabled, uint256 jobUnits, uint256 price, uint256 txUnits, uint256 txCost, uint64 lastConversionAt | view |
| 0xbca5d1a3 | poolId(address x, address y, uint16 fee) → bytes32 | pure |
| 0xf80cb132 | poolAddress(bytes32 id) → address | view |
| 0xe41e91ef | custody(address asset) → uint256 actualBase, uint256 assignedTicks, uint256 surplusBase, bool covered | view |
| 0xa719c6d3 | uiCredit(address owner, address asset) → uint256 uiTicks | view |
| 0xc1b4a2b6 | gasAccount(address payee) → uint256 freeBase, uint256 dueBase, uint256 targetBase | view |
| 0x09140974 | unbatched(address asset) → uint256 ticks | view |

#### Reconcile before displaying spendable balances

- Use custody to distinguish wallet balance, assigned ticks, whole surplus and coverage. An uncovered asset cannot be valued as available POL stock.
- Divide uiCredit by 250,000 and round down for the claimable whole amount. Keep the remainder for that account. Use gasAccount separately for native liabilities and available funding.
- Read processing, Ready and reservations from POLManager. Read ordinary shares and pending PLL from the pool. Deduplicate these balances against the shared custodian before summing assets.

> An enabled field alone cannot prove the payer or certify a target chain. Apply the full rules in chapter 07.

### 06.20 Restricted PoolManager commands

Restrict these commands to an authorized contract and phase. A one-use ticket binds the peer to its opening witness. The op and job arguments to settle are supplied later by POLManager. They are outside the ticket hash.

| Selector | Call and return values | Mode |
| --- | --- | --- |
| 0x33488a4e | fundPool(bytes32 operation) | nonpayable |
| 0x4d86dcc5 | startPublic(address actor, bytes32 context) → Outcome | nonpayable |
| 0x1364f1c3 | commitIncome(bytes32 ticket, uint256[3] ticks) | nonpayable |
| 0x9ed0692b | refill(bytes32 ticket, uint256 processingTicks) → uint256 base | nonpayable |
| 0xca145293 | settle(bytes32 ticket, bytes32 op, Request job) → Receipt result | nonpayable |

#### Registered pool callback

fundPool accepts only the armed pool for this operation. Consume the callback once, then transfer the recorded token amounts to that instance. An extra callback, a stale operation or an unexpected recipient must fail. Native funding travels as call value.

#### Fixed POLManager path

startPublic captures an opening from idle. commitIncome accepts only eligible opening ticks. refill uses eligible native income first. If it provides no whole unit, processingTicks may cover unreserved Processing plus Ready. Neither direct refill nor commitment earns credit.

> POLManager selects the route and calculates job.useful. PoolManager checks the caller, ticket, payer, aggregate backing, 1% limit using that value, actual settlement and credit caps. It cannot accept a caller-specified bill or payee.

### 06.21 POLManager and PriceOracle calls

#### POLManager

| Selector | Call and return values | Mode |
| --- | --- | --- |
| 0x32baa195 | processPOL() → Outcome | nonpayable |
| 0x4b6167eb | processPOLWithHints(Hints hints) → Outcome | nonpayable |
| 0xb26c8e7c | preview(Hints hints) → uint256 eligibleBase, bool canOpen, uint8 reason | view |
| 0xca88552d | stock(address asset) → uint256 processing, uint256 ready | view |
| 0xfe60d12c | reserved() → uint256[4] amounts | view |
| 0x788ba577 | runBounded(Witness proof) → Outcome result | nonpayable |
| 0x16961a0b | advance(Witness w, bytes32 ticket, uint8 kind, uint8 turn) → Outcome | nonpayable |

The first two entries are public. The three views describe eligibility and inventory. Only PoolManager may enter runBounded. Only the scheduler itself may call advance inside the active proof. A valid preview does not reserve assets.

#### PriceOracle

| Selector | Call and return values | Mode |
| --- | --- | --- |
| 0x88a17bde | allocation() → uint256 anchor, uint256 bridge, uint128[6] pairs | view |
| 0xf847f43a | consult(bytes32 id, uint64 epoch, bool zeroForOne, uint32 window) → ObservationResult | view |
| 0xb2f9c03f | valueInIKAS(address asset, uint256 ticks, Hop[] path) → bool valid, uint256 baseDown, uint8 reason | view |
| 0x78e46535 | checkRoute(Hop[] path, uint256 amountIn) → bool valid, uint256 maxSafeInput, uint256 minOutput, uint8 reason | view |

> allocation returns Q128 prices in iKAS per ZEAL2 and ZEAL2 per IGRA. pairs is [iKAS, ZEAL2 A, supply A, IGRA, ZEAL2 B, supply B]. Reserves use ticks. Supply uses shares. Deposits into A use A alone. With free below 150 iKAS and no IGRA in Processing or Ready, ZEAL2 reserve purchases may also use A alone.

### 06.22 IndependentPool calls

Five reads, one direct holder exit and five manager commands belong to the registered pool. Check the asset key and epoch even if a pool address is already known.

| Selector | Call and return values | Mode |
| --- | --- | --- |
| 0x73b9aa91 | account(address owner) → LocalAccount | view |
| 0x5af61b50 | quoteExit(address owner, uint64 epoch, uint128 shares) → uint256[2] out, uint256[2] toPriorPllTicks, bool closes | view |
| 0xf7daa2ee | priceHead() → Sample cursor, uint32 next, uint32 count, uint32 capacity | view |
| 0xef7aacea | samplePage(uint64 epoch, uint32 offset, uint32 size) → Sample[] page, uint32 nextOffset, bool more | view |
| 0x7e991091 | coreWindow(bytes32 expected) → uint128[3] info, Sample cursor, Sample first, uint64 latest | view |
| 0xe06b69e3 | exitSelf(Exit p) → uint256[2] out | nonpayable |
| 0x35a5e034 | seedLocal(bytes32 op, Seed s, bool core) → uint128 minted | payable |
| 0x76a2e23d | addLocal(bytes32 op, Add a) → uint128 minted, uint256[2] paid | payable |
| 0x12e43b4a | exitFor(bytes32 op, address owner, Exit p) → uint256[2] out | nonpayable |
| 0x44192469 | swapLocal(bytes32 op, HopOrder order) → uint32 newTag, uint256 feeBase | payable |
| 0x0d46dbc4 | depositLocal(bytes32 op, uint64 epoch, uint256[2] budgetTicks, uint32[2] oldTags) → uint128 minted, uint256[2] debitTicks, uint32[2] newTags | payable |

#### Exit during an outage

Read account and quoteExit locally. Bind pool, epoch, shares, both minima, consent, recipient and deadline in Exit. Set recipient to the owner. Submit exitSelf from the owner address and verify both actual disbursements. A changing quote must still satisfy the submitted limits.

> The direct path grants no ability to mint, trade, claim someone else’s funds or burn a permanent share.

### 06.23 Pool commands and funding sequence

Resolve the one registered instance for the key. Validate the caller, recipient, epoch and order bounds before moving assets. Open a manager group for a managed action, followed by a local frame for each pool call. A holder’s direct withdrawal starts locally.

#### Funding by command

| Command | Authority and funding | Verify on return |
| --- | --- | --- |
| seedLocal | Fresh seed or the committed core donation. | Class of shares and fresh epoch. |
| addLocal | Owner funds the exact quote within maxima. | Both costs and minted shares. |
| exitFor | Burn the manager-bound caller’s ordinary position. | Whole payouts to the chosen recipient. |
| swapLocal | Deliver net physical input after fee retention and tag adjustment. | Output, retained units and resulting tag. |
| depositLocal | Use the designated permanent budget only. | Shares, exact tick debits and both new tags. |

#### One-use funding and completion

Arm the pool, operation and expected amounts. Forward native funds as value. Use the bounded callback for token funding. Check actual balance differences on both sides. Preserve the opening surplus of every asset. Close the local frame only after reconciling backing, supply, prices and tags.

The unlabelled native receive entry requires phase 6, 7 or 9, the active pool as sender and the exact positive nativeExpected amount. Clear that expectation on receipt and record AssetFlow.

> A matched transfer between two protocol wallets is one movement in consolidated accounting. Reject a missing callback or any unexplained balance change before finalizing the group.

### 06.24 Event ownership and replay

Process canonical receipts in block, transaction and log order. Roll back orphaned logs. Match each emitting address to the registry or immutable binding. The ABI alone cannot identify the sender.

#### Replay each custodian once

| Source | Reconstruction rule |
| --- | --- |
| PoolManager | Resolve Registered. Replace Income, UIState and CustodyState. Reconcile TagChanged to the pool. Match RoutePaid and Claimed with actual disbursements. |
| IndependentPool | Pair LocalOpen with LocalEnd. Read PoolState, PositionChanged and PLLState as closing values. Use Swap and Liquidity to check changes. Rebuild samples by slot and epoch. |
| POLManager | Replace StockState. Add Reserved and subtract Debited by core. Derive the market clock from the successful Converted block. Match Metered to GasCredit. |

#### Classify a refill

Refilled(false) consumes opening income. Refilled(true) can debit Processing or Ready directly, or record a purchase. Match the enclosing group and StockState. A purchase also emits Converted for native output. Its freeAfter precedes the GasCredit deduction. Count the purchase once.

Match LocalOpen and LocalEnd to their group. A direct exit issues its own JobResult. Pair internal AssetFlow records by operation, asset, parties and amount. Exclude paired movements from external totals. Preserve the required order if only the optional call fails.

> Compare reconstructed balances to views at the same block. Stop reconciliation on an unknown source, unmatched payment, orphaned record or inconsistent tag.

### 06.25 Reconstruct a final withdrawal

Start with the holder’s opening balance, pool supply, current and prior PLL and both tags. Verify the burn against the same pre-operation supply on both assets. Apply the same procedure to removeLiquidity and exitSelf.

| Check | Required result |
| --- | --- |
| Payout | Liquidity ticks equal whole units paid × 250,000. Match a local AssetFlow for each positive payment. |
| Supply remains | Deduct only paid ticks. Leave both PLL buckets unchanged. The closing assignment in quoteExit is zero. |
| Supply reaches zero | No permanent shares remain. quoteExit.toPriorPllTicks reports only the reserve remainder for each asset, from 0 to 249,999 ticks. |
| Close | Prior receives current and the reserve remainder once. Active reserves, current PLL and total supply become zero. Both tags stay fixed. |

#### One side after 100 input units at 0.5% with a UI

```text
274,987,500 − 1,099 × 250,000 = 237,500 ticks
prior = 0 + 2,500 + 237,500 = 240,000 ticks
```

From 1,000 opening units, a 100-unit swap adds 24,987,500 reserve ticks. The final holder receives 1,099 whole units. Current PLL adds 2,500 ticks to the closing assignment. The tag stays at 240,000 ticks and no whole unit remains assigned to this side in the pool wallet.

> Do not post an extra payout, fee, tag change, gas credit or mint. Repeat independently for the second asset and check the final local backing.
