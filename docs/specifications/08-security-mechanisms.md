# ZEAL2 DEX — Draft 8 | Chapter 08

[Specification index](README.md) · [Source revision 1ee1650](https://github.com/hankwhite626-svg/zeal2-dex/tree/1ee1650a9e664343c71612ca35c6b95fa4245348)

## 08 Security Mechanisms

### 08.01 Assets and rights under protection

Every action must preserve custody by token, the caller’s terms, the rights of existing LPs and the assigned purpose of each permanent balance. Check these properties separately. A correct total cannot excuse a payment to the wrong account. When reading a pool directly, verify its registered address, key and current epoch.

#### Boundaries of responsibility

| Component | Authority and failure boundary |
| --- | --- |
| IndependentPool | Owns local reserves, ordinary and permanent share records, both pending PLL balances and observations. Verifies direct owner exits locally. |
| PoolManager | Authenticates the immediate caller, enforces limits and reconciles required transfers. Holds shared liabilities, tags, free funding and claims. |
| POLManager | Tracks the intended use of committed stock. Requests restricted settlement through one ticket. It cannot pay an arbitrary destination. |
| PriceOracle | Reads registered core markets. Invalid evidence defers dependent work without granting withdrawal or pricing authority to a caller. |

#### Economic invariants

Split each fee in the order all LP shares, core POL, originating PLL and UI. Use 90/6/2/2 with a UI recipient and 90/6/4/0 without one. Only the originating PLL gains the unassigned UI portion. Maintain equal net targets for both cores. Keep the 300 iKAS reserve target separate. On genuine closure assign remaining ticks to that pool’s prior PLL. Reimburse only from free funds and back all claims.

#### Administrative limits

No owner, upgrade hook, privileged keeper, pause key, emergency withdrawal or parameter setter may override these rights. The named donor can activate the precommitted plan once. This grants no ongoing control.

> A shared outage can interrupt managed services. Independent withdrawal still requires sound local code, sufficient physical backing and successful delivery of both required assets.

### 08.02 Authority for each user action

PoolManager treats its immediate caller as the funding account or the owner of the shares being burned. A token allowance authorizes token collection only within a valid action. No user command accepts a separately asserted owner or executor. Treat the output recipient, the UI operator and the gas payer as separate roles.

#### Verify names, amounts and recipients

| Entry | Security rule |
| --- | --- |
| Swap | Fund from the caller. Bind the hop, action, amount, limit, recipient, UI and deadline. Send output to the named recipient and native change to the caller. |
| Seed / add | Collect caller funds and credit shares to the designated eligible account. Verify the prior or active epoch and all contribution limits. |
| Managed exit | Pass only the caller as owner to the registered pool. Validate the requested recipient. No LP allowance applies. |
| Direct exit | The pool requires the holder and recipient both to equal its immediate caller. It accepts no operator. |
| UI / gas claims | Pay only the caller’s accrued credit to that same caller. A claim cannot redirect a different account’s balance. |

#### Funding and deadlines

Require an active protocol and a nonzero recipient other than PoolManager for managed user actions. Reject when the block time exceeds the deadline. Equality is valid. Attach the specified native input or maximum exactly. Token-only funding requires zero native value.

> A contract wallet or aggregator can use its own balance. If it calls the DEX, its downstream customer receives no implicit refund, LP authority or gas entitlement. Any such obligation belongs in the external integration.

### 08.03 Bind the caller and the one-use POL ticket

#### Funding authority

The five managed actions use direct caller authority. Bind the complete Trade, Seed, Add or Exit terms to the selected method, including the distinction between exact input and exact output. A signature, executor field or token allowance alone cannot appoint another caller or alter the payer. Reject delegated requests at the independent pool exit as well.

#### Separate automatic and public work

| Context | Required binding |
| --- | --- |
| Automatic, purpose 2 | PoolManager snapshots the caller, transaction-local sequence, hash of the complete swap calldata, three core assets and their opening income. |
| Public, purpose 3 | POLManager binds the caller and hints, or the empty hints structure. PoolManager validates the peer address and runtime hash before constructing a fresh opening. |

Both contracts derive a single transaction ticket using the same field order and ABI encoding. Use the live chain ID, fixed manager and POLManager addresses, purpose, complete Witness and the exact domain below.

```text
domain = bytes32("ZEAL2/06/WITNESS/03")
ticket = keccak256(abi.encode(chainId, manager, pol, purpose, witness, domain))
```

#### Consumption and expiry

Accept a nonzero matching commitment only in phase 2 or 3 from the bound peer with the expected runtime. Clear it before committing income, refilling or settling. Reject reuse and any substituted opening. The parent clears unused commitments and opening caps at return. A pure POL subledger move may require no custody call.

> The ticket binds the triggering context. POLManager determines the job and useful value under Chapter 07. PoolManager separately checks permitted settlement, actual movements and limits. Verify payer eligibility independently.

### 08.04 Reconcile every asset independently

#### Opening and closing custody

For each affected asset let W be the actual base-unit balance and e the previously classified excess. Exclude attached native funds from the opening balance. In ticks let B include active reserves plus both PLL generations and t = B mod D. At a pool use H = B−t. At the manager use the following obligation.

```text
H_manager = polTotal + uiTotal + tagSum + gasTicks
H mod 250,000 = 0      W = H / 250,000 + e
```

Gas ticks equal 250,000 × (free + totalDue) only for native iKAS. Require the same e after settlement. Validate old and new tags on managed postings. A local exit verifies unchanged tags itself. No other token, unsolicited excess or fresh deposit can make up a missing assigned balance. Classify e before any payment. Reject an unexplained change during settlement.

#### Delivery checks

| Interaction | Required observation |
| --- | --- |
| Native iKAS | Use address zero. Keep WiKAS separate. Verify the positive transfer, sender decrease and recipient increase. |
| Token balance | Check the asset address and code. Require balanceOf to return exactly 32 bytes successfully. |
| Token transfer | Accept success with no return data or a single 32-byte value of one. Require both exact balance deltas and safe arithmetic. |

Reject self-payment ambiguity, taxes, rebasing, failed receipts and unsupported callback effects. Test every intermediate asset and refund. Symbol, decimal count and reported total supply provide no settlement guarantee.

> Permissionless creation cannot establish token honesty. A mutable token may fabricate balances. Fix the eligibility rules for core funding and valuation before deployment. Unrelated pools retain their independent exits.

### 08.05 Isolate external calls and callbacks

#### Manager phases

On entry require a clear phase word, no live commitment and no active pool. Increment the transaction-local sequence. The low byte selects the phase. Optional phases bind the initiating actor above it. Keep transaction-wide counters and paid marks across successful operations.

| Path | Permitted transitions |
| --- | --- |
| User liquidity | Idle → 6 → idle. Reject competing managed instructions during funding or delivery. |
| User swap | Idle → 6 → optional 2 → idle. Complete mandatory payments and reconciliation before entering 2. |
| Public POL | Idle → 3 → idle through the bound peer. Keep public and automatic witnesses separate. |
| Custody step | From 2 or 3 consume once into 5. Income commitment stays in 5. Refill and paid settlement continue to 7. |
| Other writes | Claims use 8 and one-time activation uses 9. Both finish idle. |

#### Restricted callbacks

Only phases 6, 7 and 9 can arm an exact registered pool. Bind operation, two assets, token amounts and expected native receipt. Consume the funding flag before sending tokens. Accept the expected positive native amount once. Refuse to disarm while any required callback remains outstanding.

#### Protect the parent

Dispatch at most once when remaining gas exceeds 1,250,000 + 60,000. Forward up to 1,250,000 and copy at most 32 bytes. Otherwise skip dispatch. POLManager advances rotation outside the inner attempt and withholds 20,000 gas for return.

> A reverted call discards its writes. An invalid return from a successful call can leave writes intact. Verify custody and phase completion. Never infer progress from a revert code or use a temporary balance as an authoritative price.

### 08.06 Protect swaps, LP positions and permanent shares

#### Swap settlement

Resolve the single directed hop against the registered pool. Require active status, exact epoch, immutable fee and matching asset order. Recheck the local snapshot after funding. Require the pool to reproduce the quote, both constant-product checks and the fee tag. Apply these checks to each internal POL hop. Reject repeated pools or a broken asset sequence on an internal route.

Exact input enforces minimum output. Exact output enforces maximum input. For a native maximum of 105 and actual cost of 101, return 4 to the caller even when another account receives the output. A failed refund reverses delivery and fee entries.

#### Liquidity transitions

| Action | Mandatory protection |
| --- | --- |
| Seed | Check both positive receipts, minimum issuance, prior epoch and room for the next epoch. Both core seeds and gas funding activate together. |
| Add | Respect both maxima, minimum shares and both excess limits from 0 to 1,000,000 ppm. Reject zero shares and narrowing overflow. |
| Remove | Burn only owned ordinary shares. Use one supply for both minima. One zero payout needs consent. Two prohibit the burn. |
| Close | Only zero total supply can close. Move current PLL and final reserve ticks once, by asset, to that pool’s prior PLL. |

#### Preserve permanent ownership

No transfer, approval or redemption of POL or PLL shares exists. Pair only current PLL at the post-swap ratio. If capacity alone prevents minting, retain both amounts. Accounting disagreement reverts the operation.

> Reopening uses fresh receipts and resets history. User swaps and internal POL swaps use allowPrior = false. Keep prior PLL isolated by pool and asset. Elapsed time or a stable price alone never transfers it to a new depositor.

### 08.07 Price checks and inventory isolation

#### Core price checks

Use registered 50 bps cores in epoch one. Choose the latest sample at or before the 1,800-second cutoff. Its age must be at most 2,700 seconds. Require two strictly interior samples with the newest at most 900 seconds old. In both directions require spot to stay within 1% of the corresponding average.

Require positive reserves with no absolute depth floor. Project fees, integer output and current PLL pairing at each hop, then recheck both deviations. Requote every size change. A alone suffices for its own deposit and a ZEAL2 purchase below 150 iKAS when both IGRA stock fields are zero. Joint reservations and B deposits require both prices.

For gross reference output R and h hops use the larger rounded-up floor below. Reject zero output. Apply the 50 bps single-hop or 25 bps per double-hop impact limit separately.

```text
minimum = max(ceil(0.99 × R × 0.995^h), ceil(0.98 × R))
```

#### Admission and stock

- Limit new commitments to remaining opening income. Exclude this swap’s fees and all reserved balances. Ordinary market conversion requires at least 2,000 iKAS of eligible inventory. Direct matching and a reserve purchase below 150 have separate tests.
- Aggregate Processing and Ready by asset. Forecast both cores separately before reserving four positive legs together. Spend from the assigned core only. Preserve unspent balances without FIFO scans, forfeiture or paid cleanup.

> The 300 iKAS test alone never authorizes noncore conversion. No independent source or settlement route is bound. Preserve the original rights even under permanent isolation. Hints are limited to 4,096 calldata bytes, ten assets and two paths of up to two hops. Hints cannot set prices or authorize spending.

### 08.08 Prevent duplicate or unearned gas credits

#### Eligibility before settlement

The sender pays network charges upfront. Only a successful positive permanent deposit or useful market conversion can create a native payable. Scans, direct funding, classification, preparation, reservations, claims and failed attempts earn nothing.

Require the initiating actor to equal tx.origin, have no code and pay a positive price at most 1,100 Gwei on 31337 or 2,000 Gwei on 38836. Verify again at settlement. Disable paid work on 38833 and all other chains. A named beneficiary cannot prove payment under sponsorship or delegation. Preserve valid user settlement and eligible unpaid work.

#### Payment controls by chain

| Check | Acceptance condition |
| --- | --- |
| Single use | Consume one witness. Mark deposit A, deposit B or conversion by input token once per transaction. Reject a second use of the same purpose. |
| Affordability | Before settlement, the 1,400,000-unit forecast must fit free funds and 1% of actual useful value. Purchases must be prefunded. |
| Meter | Apply the 55% calculation and 30–90% interval test in 07.11. Cap total credits at 700,000 units and 0.7 iKAS on 31337 or 1.4 iKAS on 38836. Reject any excess. |
| Clock | Only successful market trades and purchases advance the common 3,600-second interval. A reverted attempt restores its marks, clock and credit. |

#### Claim separately

Move the approved amount from free to totalDue and the payer’s gasDue in one operation. Keep UI claims separate. Only the payer can use claimGas to collect that balance. Restore it if payment fails. Claims cannot reset counters. Check free funds before each dispatch and reconcile changes afterward.

### 08.09 Failure handling and event reconciliation

#### Commit only valid effects

| Failure or condition | Required outcome |
| --- | --- |
| Invalid user action | Reject expired terms, a wrong pool or epoch, insufficient ownership or a missed limit. Restore all related balances. |
| Required transfer | A missing receipt, failed refund or inconsistent delivery reverses the whole user operation. Never redirect change. |
| Failed optional job | Discard that job’s writes, transfers and compensation. Keep settled user actions only when the enclosing transaction can close correctly. |
| No eligible paid work | The scheduler may still complete a distinct unpaid step. An unsupported automatic conversion can defer secondary valuation. Keep all unprocessed balances. |
| Gas exhaustion | Catch an isolated child failure if the parent has closing gas. The rotation may advance. No state survives an outer revert. |
| A completed, B deferred | Keep prior successful A and B’s unused earmarks unless their enclosing transaction reverts. Reprice B on a later attempt. |
| Claim refused | Restore the credit and total liability. Retry against the same beneficiary only. |
| Closing mismatch | Any unexplained custody deficit, unsettled required callback or broken phase invalidates the enclosing operation. |

#### Independent reconstruction

Identify logs by chain, canonical block hash, registered emitter, transaction and log position. Match GroupOpen to JobResult and LocalOpen to LocalEnd while preserving nesting. Pair internal sender and receiver records. Apply each physical movement once. Confirmation events never duplicate a transfer.

Rebuild stock, locked legs, permanent shares, gas credits, UI claims and free reserve. Compare with balances at the same block. Undo orphaned blocks before replay. Monitoring grants no power to seize, pause or redistribute funds.

### 08.10 Security acceptance and release gates

#### Required integration evidence

| Boundary | Verification to retain |
| --- | --- |
| User intent | Exercise all five direct actions, contract callers, wrong recipients, altered bounds, expired deadlines and stale epochs. Confirm retired delegated selectors cannot move assets. |
| Independent exit | Disable shared services. Test partial and last-owner burns with and without permanent shares, fractional closure, reopening, failed payments and repeated withdrawals. |
| Token behavior | Test unreadable balances, inaccurate receipts, sender and receiver differences, refused native payments, mutable rules, deficits, surplus and unrelated pool independence. |
| Contract boundaries | Check registration and peer bindings, callback order, one-use tickets, stale dependencies, both pricing directions and late failure after financial writes. |
| Gas and replay | Separate cold and warm runs, no-POL controls and internal deferrals. Rebuild claims and stock from events, then compare balances and one-time payment marks. |

#### Failure isolation and state changes

Exercise stale prices, missing modules, refused transfers and exhausted child gas. Verify parent completion, bounded return data and cleanup of temporary commitments. Inspect tag changes through trades, deposits, closure and reopening. Test a pool whose reserves change during a callback while their ratio stays constant. Require fresh checks of both reserves.

#### Conditions for release

Repeat Chapter 09 on the final build. Verify Chapter 10 donors, addresses, runtime hashes, compiler and complete initcode. Confirm IGRA transient storage, fee rules and payer evidence in each target environment. Require testnet results, independent audit, resolution of material findings and reproducible deployment checks.

### 08.11 Protect the independent exit

#### Local checks in execution order

- For exitSelf require recipient = caller. Validate the pool ID, inclusive deadline, active epoch and idle state. The local quote checks a positive burn no greater than the caller’s ordinary balance. It needs no external read.
- Compute both whole-unit payouts using one opening supply. Check both minima and explicit consent to one zero side. Reject two zero sides. Determine closure against total supply including permanent shares.
- Acquire the pool-local lock before the first external balance query. Record both opening surpluses, verify backing and accrue elapsed price history using the old reserves.
- Reduce ordinary shares, supply and reserves. On closure isolate the two closing fractions and current PLL, clear active amounts and set closed status. Verify unchanged tags. A new epoch resets the observation ring.
- Deliver positive amounts and verify both balance changes. Confirm closing backing and unchanged surplus. Record local state before unlocking. Failure restores the burn and both payments.

#### Cross-pool interactions

The pool cannot depend on a manager-wide lock. Reject nested writes and local account or price reads while that pool is busy. Another idle pool can still change. Revalidate every affected key, epoch, reserve, supply, price and funding assumption after external calls before relying on it. Include the applicable fee tier. A busy pool cannot supply a usable quote.

> Test the backing equation in Section 03.15 with nested calls, a failed second payment and permanent shared outages. If one required token cannot transfer, restore all balances and shares. Unaffected pools keep their local withdrawal paths.
