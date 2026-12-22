# ZEAL2 DEX — Draft 8 | Chapter 05

[Specification index](README.md) · [Source revision 1ee1650](https://github.com/hankwhite626-svg/zeal2-dex/tree/1ee1650a9e664343c71612ca35c6b95fa4245348)

## 05 Data Structures

### 05.01 State ownership and authority

Each asset has a physical custodian and a ledger of rights. Read the pool to determine what its LP can withdraw. Read the manager to determine what shared assets back. The POL allocation ledger explains a subset of those shared obligations. It cannot authorize a transfer on its own.

#### Authoritative records

| Component | Owns or verifies | Boundary |
| --- | --- | --- |
| IndependentPool | Key, supply, ordinary positions, both PLL periods, price samples | Authorizes its own direct exits |
| PoolManager | Registry, fee and gas rights, total POL, tag mirrors, callback context | Reconciles actual shared assets |
| POLManager | Committed stock, earmarks, maturity and rotation | No independent asset transfer |
| PriceOracle | Reads bound pools for evidence | No custody or disbursement |
| PoolCreationData | STOP followed by fixed creation bytes | No mutable configuration |

#### Bind before activation

Commit the network, manager, peers and runtime hashes, IGRA and ZEAL2 addresses, two 50 bps core keys, donor identities and four positive seed amounts. Reserve 300 native iKAS separately. Reject missing or inconsistent bindings. Ordinary creation is free. No account may replace a binding, pause exits or sweep unassigned funds. Migration is separate.

> Index by chain, manager and pool ID. A reopened market keeps the same address and isolated PLL. An indexer may reconstruct history and suggest candidates but never changes ownership. Verify compiler layout and network limits before deploying.

### 05.02 Pool keys and local layout

In an asset field, address zero denotes native iKAS. Any wrapped token uses its own address. Reject identical assets and sort numerically. The immutable fee is 20, 50 or 100 basis points. The direction of a swap is separate from the key.

```text
id = keccak256(abi.encode(Key(asset0, asset1, feeBps)))
```

#### Pool record in declaration order

| Field | Solidity type | Interpretation |
| --- | --- | --- |
| key | Key | Two ordered addresses and uint16 feeBps |
| epoch, status | uint64, uint8 | Generation and lifecycle |
| reserves | uint128[2] | Trading balances in ticks |
| supply, pol, pll | Three uint128 values | Total shares and permanent components |

IndependentPool fixes manager, id and isCorePool at construction. Positions, pending assets and history live outside Pool. The nested Key and fixed array each start at a storage boundary. Verify offsets using the specified compiler. Two fee tiers for the same assets have separate IDs, positions and histories.

#### Lifecycle checks

- Absent. Resolve the registry first. Ordinary creation requires activation, previousEpoch = 0, a fresh key and two positive amounts. Reserve both core keys.
- Active (1). Start at epoch 1 with positive reserves and supply. Initial donated core shares are permanent POL. Subsequent user deposits earn ordinary shares.
- Closed (2). Only zero supply permits reopening. Require the exact previous epoch, seed both sides again and advance once without overflow. Reject stale hops and LP instructions.

### 05.03 Units, bounds and physical backing

One transferable base unit equals D = 250,000 internal ticks. LP shares have their own scale. Never write a portfolio’s native valuation as a token receipt. Every reconciliation concerns one asset at one custodian.

| Record | Width and unit | Bound or check |
| --- | --- | --- |
| Reserve R | uint128 ticks | M = 2^128 − 1 per side |
| Supply S | uint128 shares | S ≤ floor(M/D) |
| Tag | uint32 ticks | 0 ≤ tag < D |
| Assigned H | uint256 ticks | Divisible by D at settlement |
| Actual W | uint256 base units | Measure before subtracting obligations |

#### Reconcile pool and manager independently

```text
B = R + current + prior       tag = B mod D
H_pool = B − tag
H_manager = polTotal + uiTotal + tagSum + nativeOnly((free + totalDue) × D)
```

Require H mod D = 0 and W ≥ H/D at each custodian. Compute surplus as W − H/D before scaling. Exclude incoming call value from the opening native balance. Preserve prior surplus. Match actual changes to authorized receipts less payments. Count each pool tag once through tagSum. Never fund one deficit from another pool.

> Widen before multiplication and use full-precision division if the product exceeds one word. Require R0 × R1 ≥ (D × S)² after checking S. Reject a credit that exceeds capacity before casting. Keep local exits available.

### 05.04 LP ownership, closure and PLL

#### IndependentPool positions

| Record | Stored right | Mutation |
| --- | --- | --- |
| ordinary[owner] | uint128 redeemable shares | Add or burn for this holder |
| state.pol, state.pll | Permanent shares | Never transferable or redeemable |
| current[2] | uint256 ticks per side | Collect fees and consume matched costs |
| prior[2] | uint256 ticks per side | Isolate earlier epochs |

```text
sum(ordinary) = state.supply − state.pol − state.pll
```

The ordinary mapping is keyed by holder alone. Epoch checks apply to instructions. A closed pool has zero supply, so no prior ordinary position can carry into its next epoch. Reconstruct historical ownership from position events. Shares add no separate custody liability.

#### Ordered transitions

- Retain 90% of each fee in reserves for all existing shares. Add 2% to current on the input side with a UI beneficiary, or 4% without one. Attempt one mint at the new ratio. If no shares can be minted, retain the balances. New shares earn from the next trade.
- On exit, check both minima against one supply. One zero payout needs consent. Reject two zeros. If supply reaches zero, move current plus residual reserve ticks into prior once, then zero current and reserves. Preserve both tags.

> Keep the key, final epoch, tags and both prior balances on closure. Reopening resets price history and uses only new seed funds. Set allowPrior = false on user and POL hops. Earlier balances remain isolated in their original pool and create no personal claim.

### 05.05 Fee credits and single-pool settlement

#### Seven ledger classes

| Class | Authoritative entry | Unit |
| --- | --- | --- |
| R | Active reserves including LP fees | Ticks |
| L | Per-pool current and prior PLL | Ticks |
| P | polTotal with mutually exclusive income, processing, ready and locked parts | Ticks |
| U | credits[recipient][asset] and uiTotal | Ticks |
| G | free available for new work | Native base units |
| O | gasDue[payee] and totalDue | Native base units |
| E | Observed, unassigned surplus | Whole base units |

#### One posting per actual hop

Bind the payer, recipient, UI address, deadline, exact side, amount, limit and Hop with its fee and epoch. Match the input tags. Post 6% of each actual fee to POL income. With Trade.ui set, post 2% to its credit and retain fractions after claims. With Trade.ui zero, the same 2% accrues to this pool’s PLL.

```text
tagSum' = tagSum − oldTag + newTag
```

Update the mirror even when retained units are zero. Check the pool output, pay the recipient, refund native change and reconcile both assets. Clear funding and receipt authority before optional work. Leave no user balance or refund outstanding. Revert the order if a required step fails. Internal swaps cannot restart automation.

### 05.06 POL inventory and funding states

Separate committed inventory by asset and purpose. Store amounts as uint256 ticks. Each tick belongs to exactly one balance. Group locked amounts by asset before summing. The manager’s polTotal is a control total and cannot fund a second payment.

```text
polTotal[a] = income[a] + processing[a] + ready[a] + lockedForAsset[a]
```

| Balance | Location | Permitted use |
| --- | --- | --- |
| income[a] | Manager | New POL fees pending commitment |
| cells[a].processing | POLManager | Input for preparation, conversion or permitted refill |
| cells[a].ready | POLManager | Joint allocation or eligible unreserved use |
| locked[i] | POLManager | Only the assigned asset and core |

#### Admission and resumption

Cap incoming ticks at the opening snapshot and available income. When fresh eligible value is positive in selected ticks but below 2,000 iKAS, admission may also value unreserved stock. Debit only the newly authorized amount. A directly pairable combination may move fresh and processing amounts into Ready. Validate actual prices again at allocation.

Revalue Processing plus Ready. Debit Processing first and Ready only as needed. Return output after any native refill to Processing. Each internal hop adds 6% of its fee to new POL income and 4% to its local PLL. A reserve purchase below 150 iKAS free can bypass the 2,000 iKAS threshold.

> Non-core fees stay in income by token. Reaching the 300 iKAS per-token threshold gives no execution rights. This version has no independent market feed or settlement path for those assets. A hint cannot unlock them. They may remain isolated indefinitely.

### 05.07 Joint reservations and independent deposits

One joint decision moves three Ready balances into four dedicated balances. The two claims on ZEAL2 must be distinguishable even when PoolManager holds the tokens together. POLManager keeps locked as four uint256 tick amounts in a fixed order.

| Index | Asset and destination | Debit from Ready |
| --- | --- | --- |
| 0 | Native iKAS for A | Amount 0 |
| 1 | ZEAL2 for A | Amounts 1 and 3 together |
| 2 | IGRA for B | Amount 2 |
| 3 | ZEAL2 for B | Included in the shared debit above |

#### One admission decision

Compute a common value target using both reserve ratios and available stock. Round the four proposed quantities down. Verify the joint ZEAL2 demand, rounding tolerance, positive mints and each core’s 1% cost limit on usable value. If either side fails, leave all four amounts in Ready. Otherwise add to each existing reservation and emit the increments.

#### Maturity belongs to the pair

Set maturityA or maturityB to the current timestamp plus one second only when both old legs of that core are empty. Reject a timestamp that cannot accommodate that increment in uint64. A remaining leg preserves that core’s earlier maturity when more funds arrive.

At maturity, require both amounts positive. Map to pool order, recompute the mint and compare minted shares and both actual debits before recording them. Carry unused ticks in the same fields. No FIFO scan, expiry or transfer between cores is needed.

### 05.08 Gas reserve and reimbursement accounts

PoolManager separates spendable iKAS from amounts already promised. Every native amount in this table uses the smallest transferable unit. Convert to ticks only when reconciling against POL or the full custody ledger.

| Field | Lifetime | Meaning |
| --- | --- | --- |
| free | Persistent | Available for future credits, target 300 iKAS |
| gasDue[payee] | Persistent | Unclaimed reimbursement for this address |
| totalDue | Persistent | Sum of all outstanding gas claims |
| conversionClock | Persistent | Last successful market conversion in seconds |
| usedUnits, usedCost | Transaction | Cumulative credited gas units and value |

#### Credit and claim

On qualified success, decrease free by the credit and increase both the payee balance and totalDue by that same amount. The combined liability stays constant. claimGas pays only its caller, clears their due balance and reduces totalDue. A transfer failure reverts all claim changes.

#### Funding and scope

Up to 299 iKAS free, draw on whole native units from opening income first. If none are available, use unreserved Processing then Ready. Refill only to 300. Purchases below 150 share the 3,600-second conversion clock. Zero permits the first conversion. Direct refills leave the clock intact.

> Per transaction, all jobs share 700,000 gas units and one credit cap. Local 31337 allows 0.7 iKAS at up to 1,100 Gwei. Galleon 38836 allows 1.4 iKAS at up to 2,000 Gwei. Other chains, including 38833, disable paid work. Failed jobs earn nothing. See chapter 07.

### 05.09 Price history and observation windows

Each pool writes its own directional price history. Accrue elapsed time at the reserves that applied during that interval, before changing balances. A same-timestamp operation adds no time. Reject backwards time, an invalid denominator or an overflowing accumulator.

| History.Ring | Type | Purpose |
| --- | --- | --- |
| cursor | Sample | Latest cumulative values and accrual time |
| next, count | uint32 each | Next physical slot and number of valid samples |
| samples | Sample[32] | Circular history, oldest overwritten first |

#### Directional arithmetic

Each Sample records uint64 epoch and time. For each direction, a uint64 high word and uint256 low word form a 320-bit cumulative value. Preserve carries on addition and borrows on subtraction. Each direction uses its own ratio. Inverting a time average changes its meaning.

```text
price[i] = floor(reserve[1 − i] × 2^128 / reserve[i])
cumulative[i] += price[i] × elapsedSeconds
```

#### Retention and validity

Reset the ring on reopening and write the first sample. Ignore slots outside the active count. Advance next modulo 32. Writes are at least 60 seconds apart. At that cadence, 31 samples span 1,800 seconds. Sparser observations can also qualify. Stop accrual while closed.

> Select the latest sample at or before now − 1,800 s, at most 2,700 s old. Require two later samples strictly before now, the latest at most 900 s old. Match epochs, require positive reserves and check both directional deviations against 1%. No fixed minimum depth applies.

### 05.10 Opening snapshot and single-use authority

Before a user swap can generate more income, PoolManager freezes the amounts eligible for that attempt. Public processing takes a separate snapshot at entry. Both use the same Witness structure, passed in memory and calldata, without appending permanent records.

| Witness field | Type | Binding |
| --- | --- | --- |
| routeSeq | uint256 | Sequence within this transaction |
| context | bytes32 | Swap calldata hash or public request digest |
| actor | address | Immediate user at the approved entry |
| candidates | address[3] | Native, IGRA and ZEAL2 in that order |
| opening | uint256[3] | Maximum eligible income in ticks for each asset |

#### Domain and consumption

Hash the ABI encoding below with keccak256. Use purpose 2 for automatic work and 3 for public work. Include the exact bytes32 domain ZEAL2/06/WITNESS/03. Keep the field order and numeric types identical on both sides.

```text
abi.encode(chainId, manager, boundPol, purpose, witness, domain)
```

Match caller, runtime hash, phase and nonzero ticket. Consume the ticket before commitment, refill or settlement. Reject income above either its opening cap or live availability. Clear residual authority after the attempt, including deferral. The ticket binds the opening. POLManager determines the later job under that authority.

> An opening of 1,994 iKAS stays capped there even if this swap earns 100 iKAS in fees. Its 6 iKAS of new POL income first becomes available at a later opening. A ticket never permits arbitrary transfers or payee selection.

### 05.11 Bounded work and storage growth

Each successful entry to runBounded advances rotation modulo six before the isolated attempt. One ticket permits at most one completed job. No persistent queue grows with each failed attempt. Existing native inventory eligible for a direct refill takes priority over the normal turn.

| First turn | Preferred action | Persistent scope |
| --- | --- | --- |
| 0 | Commit eligible income | Three income entries under opening limits |
| 1 | Prepare inventory | Three stock entries |
| 2 | Reserve jointly | Four dedicated amounts, two maturities |
| 3, 4 | Deposit A or B | Only that core’s two legs |
| 5 | Convert or buy native | One shared market clock |

#### Bounded fallback

When eligible for fallback, visit at most three accounting classes in cyclic order. If an automatic conversion is ready but unfunded, skip the repeated eligibility valuation on that turn. Other accounting turns remain available. A caught inner revert can still advance rotation. A reverted outer call cannot retain its writes.

#### Limits on external input

Hinted calldata is limited to 4,096 bytes, ten strictly ascending non-core token addresses and two paths of one or two connected hops. Validate each pool and nonzero epoch. A hint supplies no independent price evidence or spending permission.

> Registered pools, owner positions and recipient accounts can still grow. No swap, withdrawal or POL attempt may iterate through all historical participants to find balances.

### 05.12 Read models and event reconstruction

Pin reads to the same canonical block. Select the registered pool address and verify its key and epoch before joining state from different contracts. Recheck the block hash after a multi-page read. Restart if the chain reorganizes.

| Question | Read | Interpretation |
| --- | --- | --- |
| Pool and owner | account(owner) | Local reserves, rights and owner shares |
| Coverage | custody(asset) | Actual base, assigned ticks, surplus and coverage flag |
| POL | unbatched, stock, reserved | Income, two stock states and four earmarks |
| Claims | uiCredit, gasAccount | UI ticks and native entitlements use different units |
| Prices | priceHead, samplePage | Read offsets from oldest to newest |

#### Page and replay rules

Request 1–32 samples for the expected epoch. Use the returned next offset while more remains true. An offset at or beyond count returns no rows. Do not use the next physical write slot as the page cursor.

- Identify logs by chain, block hash, transaction hash, emitter and log index. Restore pre-block state before replacing orphaned logs.
- Replace balances from PoolState, PLLState, PositionChanged, UIState, Income and StockState. Apply Reserved and Debited as movements. Tie GasCredit to the eventual Claimed event through the payee ledger.

> GroupOpen and LocalOpen identify scope. Match LocalEnd and final custody checks. RoutePaid explains a trade already reflected in asset movements. Do not book it twice or infer an unexposed scheduler field from a missing event.

### 05.13 Worked example of partial settlement

Both pools start at parity. Ready holds 200 iKAS, 200 IGRA and 400 ZEAL2. Assume valid prices, sufficient gas funding and admission checks passing. The combined 800 iKAS is below the market threshold, but all three assets are present. This example uses whole tokens.

#### One joint admission

Allocate equal value of 400 iKAS per core. Deduct the combined 400 ZEAL2 once. Both Ready and committed reservations belong to POL. No transfer to a pool or permanent mint occurs yet.

| After each operation | A · iKAS / ZEAL2 | B · IGRA / ZEAL2 |
| --- | --- | --- |
| Joint reservation | 200 / 200 | 200 / 200 |
| A uses 200 / 100 | 0 / 100 | 200 / 200 |
| B attempt reverts | 0 / 100 | 200 / 200 |
| B later uses 200 / 200 | 0 / 100 | 0 / 0 |

#### A changed ratio

Suppose A now has 40,000 iKAS and 20,000 ZEAL2 with 20,000 normalized shares. Once fresh evidence supports this ratio, A uses 200 iKAS and 100 ZEAL2 to mint 100 shares. A needs only its own price. B needs both prices. A later B failure in another transaction preserves A’s mint.

> Reconcile ZEAL2 independently. Of the original 400, A used 100 and B used 200. The remaining 100 stays assigned to A and can pair with its next allocation. No failed attempt earns a credit.

### 05.14 Persistent and transaction-local fields

Keep persistent rights separate from one-use authority. Each contract has its own transient slots. An identical slot number on a peer refers to a separate value. Use the following PoolManager transient layout.

| Slot | Field | Meaning |
| --- | --- | --- |
| 0–1 | usedUnits, usedCost | Transaction-wide payment totals |
| 2–3 | phase, routeSeq | Execution authority and sequence |
| 4–6 | commitment, activePool, activeOp | Ticket, caller and operation binding |
| 7–8 | first, second | Canonical pool assets |
| 9–10 | amount0, amount1 | Exact amounts authorized for funding |
| 11–12 | nativeExpected, callbackRequired | Remaining native receipt and callback condition |
| 13–15 | Unused | Excluded from dynamic marks |
| 16–18 | Opening caps | Native, IGRA and ZEAL2 tick limits |

#### Other storage domains

POLManager stores running and publicContext transiently. Its rotation, maturity times, stock and four reservations persist. Each independent pool has its own temporary guard, with permanent reserves, ownership, history and direct operation sequence. Preserve claim balances and the market clock across transactions.

> Check both compiler-generated layout and manual transient writes after changing inheritance or field order. Exercise read, revert and cleanup behavior on the target execution environment before relying on it.

### 05.15 Execution phases and callback state

Read the low eight bits of phase as the execution mode. During optional work, bits 8–167 carry the original actor. Keep the actor unchanged when moving through witness checks and restricted settlement. Other phases cannot grant a payment merely by setting an actor.

| Mode | Permitted purpose | Exit condition |
| --- | --- | --- |
| 0 | Idle, protected entry permitted | Acquire the next operation |
| 2, 3 | Automatic or public POL | Consume the ticket or end the attempt |
| 5 | Verify and commit income | Finish or enter restricted settlement |
| 6 | Required user operation | Settle all required movements |
| 7 | Restricted POL settlement | Validate receipt and close authority |
| 8, 9 | Claims or activation | Complete the dedicated operation |

#### Single-use callback

Bind the expected pool and operation, assets, amounts and native receipt before calling a pool. fundPool is restricted to modes 6, 7 and 9. Require the exact caller and operation, and consume the callback flag before sending funds. An expected native receipt must match the recorded amount and authorized pool.

#### Cleanup and sequencing

Disarm only after the callback and receipt obligations are both cleared. Remove the operation’s temporary fields. On optional return, clear opening caps, commitment and phase. Preserve the running sequence, anti-duplication marks and payment totals through the rest of the transaction.

> Unassigned modes confer no authority. A new top-level operation advances the manager’s transaction sequence. A direct pool exit uses its own local sequence and does not depend on the manager’s transient state.

### 05.16 Paid-purpose marks and reset rules

A second invocation in one transaction must not collect twice for the same paid purpose. Build the transient key from the exact domain, a uint8 job kind and an address. Use standard ABI encoding. The domain is a fixed protocol constant.

```text
domain = keccak256("ZEAL2/06/paid-purpose/A3")
key = keccak256(abi.encode(domain, kind, asset))
```

| Kind | Asset field | Permitted once per transaction |
| --- | --- | --- |
| 0 | Zero address | Permanent deposit into core A |
| 1 | Zero address | Permanent deposit into core B |
| 2 | Actual input asset | Market conversion using that input |

#### Key validation and scope

Reject unsupported kinds, a nonzero asset for either deposit or a derived numeric key at or below 18. A zero address for kind 2 represents native input. Read the transient key, mark it and reject a previously marked purpose. The actor, route, trigger and pool operation sequence do not create a second allowance.

A reverted frame rolls back its own mark, payment and asset changes together. A successful frame keeps its mark and contributes to the shared unit and cost limits. Other purposes still require full admission, sufficient funding and valid authority.

> Transaction end clears these marks. It does not clear the 3,600-second conversion clock or the payee’s outstanding credit. Test both same-transaction duplication and a second transaction inside the cooldown.
