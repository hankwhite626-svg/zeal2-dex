# ZEAL2 DEX — Draft 8 | Chapter 02

[Specification index](README.md) · [Source revision 1ee1650](https://github.com/hankwhite626-svg/zeal2-dex/tree/1ee1650a9e664343c71612ca35c6b95fa4245348)

## 02 Contract Architecture

### 02.01 Contracts and trust boundaries

One immutable pool address serves each key for its lifetime. Three shared modules coordinate the exchange. A fourth address stores fixed creation bytes. With N registered pools this architecture uses N + 4 addresses, excluding token contracts and external applications.

#### Duties and limits

| Component | Authority and state |
| --- | --- |
| IndependentPool | Holds local assets for exits and tracks reserves, ordinary positions, permanent shares, current and prior PLL balances, and price samples. |
| PoolManager | Creates and registers pools. Verifies direct instructions. Settles transfers, tags, UI claims, aggregate POL, uncommitted income and gas accounts. |
| PoolCreationData | Stores fixed pool creation code. No callable protocol function, asset mandate or administrative key. |
| POLManager | Schedules work and records Processing, Ready and four reserved amounts. It cannot hold protocol inventory or select a payout destination. |
| PriceOracle | Validates core observations, allocation prices and market execution limits. Cannot move tokens. |

#### Independent withdrawal

Recover the pool address from the Registered event or poolAddress on the correct chain and registry. Read account and quoteExit directly at the pool. A holder can call exitSelf with local state, compiled math, token transfers and their own receiving address. No live registry, oracle, keeper or delegated contract is required.

> Managed calls still trust the fixed PoolManager to authorize restricted operations. Independent exit protects against shared unavailability. It cannot repair a damaged pool, a prior invalid transfer or a token that no longer pays.

### 02.02 Creation, activation and reopening

Sort the two different asset addresses, using zero for native iKAS. Encode the canonical pair and the uint16 fee in basis points with standard ABI encoding. Validate 20, 50 or 100 bps. Index by network, manager, key and registered pool address.

```text
id = keccak256(abi.encode(asset0, asset1, feeBps))
```

#### Fixed deployment code

PoolManager creates PoolCreationData once in its constructor, fixing its address and code hash. This internal creation consumes no additional deployer account nonce. For each new pool verify the hash, skip the initial STOP byte, copy the initialization code and append the key and core flag. Only the manager issues CREATE. No delegatecall or replacement is allowed.

The pool binds its creator as manager. Verify a nonzero new address and the expected key, initial status and epoch zero. Record the address once and emit Registered. A caller cannot nominate a replacement pool.

#### Three paths into an active epoch

| Path | Conditions |
| --- | --- |
| Joint activation | Check immutable network, peer and token identities and code hashes. Fund both cores and the reserve atomically. Verify epoch one and permanent ownership. |
| First ordinary seed | After activation require previous epoch zero, two positive receipts, the specified ratio, minimum shares and valid recipient. Any failure cancels registration and funding. |
| Reopen | Require closed status, zero supply and the exact prior epoch below the uint64 maximum. Increment once. Keep address, fee, prior PLL and tags. Reset pricing history using fresh receipts. |

> Before committing addresses, measure runtime and full initialization code with arguments. Enforce target-chain limits. Epoch exhaustion blocks reopening, never a valid withdrawal.

### 02.03 Custody by asset and operation

For each pool and token add active reserve ticks, current PLL and isolated prior PLL. Divide by 250,000. Keep the whole base units at that pool. Record the remainder as a tag backed by PoolManager. Maintain an aggregate tag sum separately for each token.

#### Movement across the boundary

| Movement | Effect on custody |
| --- | --- |
| Ordinary funding | Deliver both verified amounts to the pool. Ordinary deposits leave the tags unchanged. |
| Trade input | Keep the calculated whole fee settlement at PoolManager. Fund the balance to the pool. Update full fee rights and the input tag together. |
| Trade output | Pool pays PoolManager exactly. Deliver to the stated recipient or continue an authorized internal POL conversion. |
| PLL pairing | Move the exact matched costs to reserves locally. No external transfer or tag change. |
| POL deposit | Combine the old tag with the tick debit. Transfer its whole units and replace the tag with the remainder. |
| Ordinary exit | Pool pays the permitted recipient directly. Closure reclassifies residual ticks locally. Both operations preserve tags. |

#### Shared backing

PoolManager must cover aggregate POL, UI credits and all tags. For native iKAS add free reserve and outstanding gas claims. The sum in ticks must equal an integral number of base units. A tag is a reconciliation record. It gives no person a right to move funds.

> Track surplus at its receiving address. A transfer outside the authorized flow cannot open a position, refill gas or change a quote. No administrator may sweep it.

### 02.04 Required settlement and direct withdrawal

#### Managed actions

The immediate caller supplies the funds or owns the ordinary shares. Bind the pool key, direction where applicable, epoch, deadline, quantity limits and recipient to one action. Reject delegated order signatures and standing authority over another holder’s LP position.

| Phase | Checks and effects |
| --- | --- |
| Collect | Take a live snapshot and check both tags. Collect exact ERC-20 costs or hold native input and any change separately. Recheck the snapshot for swaps and additions. |
| Fund | Bind one authorization to the registered pool, operation, assets and amounts. Pass exact native value. Only that pool can use fundPool once for the corresponding ERC-20 amounts. Grant no standing allowance. |
| Settle | The pool locks before balance queries, recomputes locally and verifies exact receipts and payments. Verify remaining callback and native obligations are zero before clearing context. |
| Complete | Check manager entries and tags even for zero whole transfers. Deliver output, return change to the caller and reconcile. Only a settled trade can trigger optional work automatically. |

#### Withdrawal without shared services

The holder calls exitSelf at the pool with themselves as recipient. Managed removeLiquidity instead invokes exitFor with the caller as owner. Both share quoteExit and the same burn logic. Recompute from live reserves and check both minimum amounts, epoch, deadline and single-zero consent.

> Burn once and reconcile ordinary and permanent supplies. A rejected native payment or a token delivery mismatch reverses both legs and restores the shares.

### 02.05 POL execution and gas reimbursement

#### One entry for automatic and public work

Snapshot uncommitted iKAS, IGRA and ZEAL2 before the user swap. For public work, processPOL uses empty hints and processPOLWithHints validates all hints. POLManager passes the caller and request context to PoolManager for a fresh snapshot. Bind network, both modules, purpose, actor, sequence and opening limits to a single authorization.

With more than 1,310,000 gas remaining, the manager may dispatch runBounded with a cap of 1,250,000 and a 60,000 outer budget. A skip leaves rotation unchanged. POLManager advances the six-turn schedule before the inner attempt. An inner failure may preserve this advance while reversing the job.

#### At most one successful action

| Action | Settlement rule |
| --- | --- |
| Refill | At 299 iKAS or below, take available native POL first up to the 300 target. No compensation. |
| Bookkeeping | Admit income, prepare inventory or reserve for both cores. Confirm both projected mints and cost limits before reservation. |
| Deposit | Spend only the mature reservation of A or B against a verified permanent mint. Keep the other reservation intact. |
| Convert | Require 2,000 iKAS except eligible purchases below 150 free. Recheck routes and prices. One 3,600-second success clock covers all conversions. |

#### Paid work

POLManager checks value, receipts and metering. PoolManager checks the payer, backing, 1% limit, actual transfers and cumulative caps. A failure rolls back the work and credit together. A deposit into core A only needs the price of A. A ZEAL2 reserve purchase below 150 free also uses A alone when IGRA Processing and Ready are both zero. Joint reservation and a B deposit need both prices.

### 02.06 Libraries, repository and acceptance

The ten internal Solidity libraries in src/libraries share calculations across contracts. They compile into the consuming code. No extra custodian or linked service sits on the direct withdrawal path.

#### Shared calculation and transfer rules

| Library | Responsibility |
| --- | --- |
| PoolId | Canonical address order, validated fee tier and key hash. |
| PoolMath | Trading, fee split, tags, ordinary and permanent minting, exit and rounding limits. |
| Delivery | Read balances and verify native and ERC-20 delivery. |
| History | Maintain cumulative prices and a 32-sample ring per pool. |
| Observation | Check observation windows and directional time-weighted prices. |
| Ratio | Scale price products and preserve fractional components. |
| Opening | Limit new income by the snapshot and value eligible amounts. |
| Admission | Forecast both core mints and their separate cost tests. |
| Work | Construct restricted paths, size conversions and check proceeds. |
| WorkCost | Check payer profile, forecast costs and bound measured credits. |

#### Reproducible build

Use the MIT-licensed revision 1ee1650 of hankwhite626-svg/zeal2-dex. Run ./scripts/bootstrap and ./scripts/check on Linux x86-64. Pin Solidity 0.8.30, Cancun, viaIR, one optimizer run and no bytecode hash. Check the four interfaces, fixtures and SDK with the same inputs.

> Compare the ABI, runtime, complete initialization code and fixed bindings. Check receipts and shares on both withdrawal paths. Keep local, authorized fork and testnet runs separate. Before connecting, verify chain IDs 38833 (mainnet) and 38836 (Galleon), opcode support and fee rules.

### 02.07 Availability and failure isolation

Determine whether the failed component is required for the requested action. An optional failure may delay work without invalidating a settled trade. Failure of required payment, custody or authorization checks reverses the entire affected action.

#### Expected behavior by failure

| Failure | What remains available |
| --- | --- |
| UI or aggregator | Call the contracts directly. A trader controls only assets they can supply themselves. |
| POLManager | Skip unavailable work. If required settlement works, valid trades, additions, removals and local exits continue. |
| PoolCreationData | Reject new deployment before registration or payment. Existing pools settle, reopen, pay withdrawals and receive eligible permanent POL deposits without the data contract. |
| Missing price evidence | Defer dependent allocation, conversion or deposit. Ordinary swaps may pair current PLL. Prior PLL remains isolated. |
| PoolManager or shared custody | Managed actions and shared claims can become unavailable. Healthy local pools retain position reads, quotes for withdrawal and exitSelf. |
| One pool unavailable | Reject dependent actions. Never make another pool cover the loss. Other healthy pools retain independent exits. |
| Token delivery fails | Revert both amounts and the burn. No substitute token or forced one-sided payment. |
| Tag mismatch | Reject affected managed settlement. Local exits use actual local coverage without rewriting the missing shared entry. |

#### Limits of isolation

Immutable code offers no privileged rescue. A permanent shared outage may leave claims inaccessible indefinitely. Direct exit requires the holder’s own call, valid terms, local execution and working tokens. There is no signature nonce to obtain or cancel.

> The initiator still pays for gas spent during failed attempts. A transaction-wide revert reverses even a previously successful inner settlement.
