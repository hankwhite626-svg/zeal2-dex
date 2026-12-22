# ZEAL2 DEX — Draft 8

**Protocol specification · Chapters 01–10 · 22 December 2026**

Based on [ZEAL2 DEX revision 1ee1650](https://github.com/hankwhite626-svg/zeal2-dex/tree/1ee1650a9e664343c71612ca35c6b95fa4245348). This development specification covers the Stage 11.8 candidate. Live network validation and independent audit remain open.

## Contents

- [00 Design overview](#00-design-overview)
- [01 Foundational Specification](01-foundational-specification.md)
- [02 Contract Architecture](02-contract-architecture.md)
- [03 Mathematical Model](03-mathematical-model.md)
- [04 Asset Accounting](04-asset-accounting.md)
- [05 Data Structures](05-data-structures.md)
- [06 Contract Interfaces](06-contract-interfaces.md)
- [07 POL Automation](07-pol-automation.md)
- [08 Security Mechanisms](08-security-mechanisms.md)
- [09 Tests and Acceptance](09-testing-and-acceptance.md)
- [10 Deployment and Initialization](10-deployment-and-initialization.md)
- [A Definitions and worked examples](#a-definitions-and-worked-examples)

## 00 Design overview

| Topic | Rules for this revision |
| --- | --- |
| Architecture | Independent full-range pools. Each user trade names one pool. External aggregators have ordinary caller rights. No protocol Router, upgrade or administrator. |
| Markets | Creation is free. Choose 1%, 0.5% or 0.2% once. Both donated core pools use 0.5%. Native iKAS is distinct from WiKAS. |
| Fee allocation | All LP shares earn 90% pro rata. Core POL gets 6% and targets equal value in A and B. With a UI address, local PLL and the UI operator each get 2%. With none, local PLL gets 4%. |
| Ordinary POL | 2,000 iKAS of combined eligible value for market conversion. Direct matching is separate. No fixed minimum depth or maximum trade value. Price, cost and inventory checks apply. |
| Other assets | Keep each token separate. The 300 iKAS screen alone cannot authorize a conversion. No independent price source or settlement path is enabled for these assets. |
| Market clock | 3,600 seconds between successful market operations. Direct refills, deposits and bookkeeping are outside this clock. |
| Reserve | Target 300 iKAS. Use available native income at or below 299. Only the market turn may buy below 150. No protected floor. |
| Gas | Forecast at most 1% of useful value. The gross credit target is 30–90% of eligible cost. Claim separately. Paid work is enabled only for local 31337 and Galleon 38836. |

#### How the chapters fit together

Chapters 01–02 define rights and responsibilities. Chapters 03–06 specify formulas, accounting, storage and calls. Chapters 07–08 govern automated work and safety. Chapters 09–10 set the acceptance and initialization requirements.

> Draft 8 follows public revision 1ee1650. Chapter 09 sets acceptance criteria. The examples and local results do not certify live execution. No mainnet deployment or independent audit is claimed.

## A Definitions and worked examples

### A1 Terms, units and account ownership

Use the asset address, pool key and epoch to identify the relevant balance. A quantity of tokens, a liquidity share and a right to receive payment use different units.

| Term | Meaning in this specification |
| --- | --- |
| LP | A liquidity provider or a share of the pool. A holder can redeem ordinary shares against the active reserves. |
| POL | Protocol-owned liquidity. Dedicated income first forms inventory. Only a successful deposit creates permanent shares in core A or B. |
| PLL | Permanent liquidity retained by the originating pool. Matching the two local token balances creates permanent shares in that same pool. |
| Ready | Inventory available for a joint proposal. The unreserved amount can also fund an eligible conversion or refill. |
| Reserved | Four fixed balances, with ZEAL2 accounted for separately for A and B. Only the designated core can use its own allocation. |
| Free / due | Free native funds cover future credits. An approved credit belongs to the payer and is no longer available to fund another job. |

#### Reading a number

| Unit | Conversion | Use |
| --- | --- | --- |
| Basis point | 1 bp = 0.01% | Fee and impact parameters. |
| Base unit | 10^d units per token | Transfer a whole number of units for a token with d decimals. |
| Tick | 250,000 ticks per base unit | Track fractions in the ledger. |
| Q128 | Q = 2^128 | Scale a directional raw price. |

> Use 03.02 for arithmetic units, 04.02 for consolidated balances and 06.16 and 06.17 for the fields exposed to callers.

### A2 From one swap to the last ordinary withdrawal

#### Opening position

An ordinary pool starts with 1,000 X and 1,000 Y. All amounts on this page are in token base units. One provider owns all 1,000 shares. There are no earlier fees or permanent shares. A trader pays 250 X at 0.2% and names a UI operator.

```text
Fee = 250 × 0.002 = 0.5 X        Output = floor(1,000 × 249.5 / 1,249.5) = 199 Y
```

| Fee right | X in base units | X in ticks | Destination |
| --- | --- | --- | --- |
| All LP shares | 0.45 | 112,500 | Active reserve |
| Core POL | 0.03 | 7,500 | Shared income |
| Pool PLL | 0.01 | 2,500 | Pending local pair |
| UI operator | 0.01 | 2,500 | UI entitlement |

#### What each contract holds

Active X rises by 249.5 + 0.45 to 1,249.95. The 0.01 X in PLL awaits a matching Y balance. The pool holds 1,249 whole X. The manager holds 1 X to back 0.04 of shared rights and the pool’s 0.96 tag.

```text
1,250 X = 1,249.95 + 0.01 + 0.03 + 0.01          1,000 Y = 801 + 199
```

#### Closing the pool

The sole holder burns all shares and receives 1,249 X and 801 Y. The 0.95 X reserve remainder joins 0.01 X of pending PLL. Prior PLL now holds 0.96 X. The tag identifies backing for that amount and must never be counted as a second asset.

> With no UI recipient, core POL still gets 0.03 X. PLL gets 0.02 X and the tag becomes 0.97 X. Output and whole payouts stay the same. If any permanent shares survive, the pool stays open under 03.07.

### A3 Joint reservation and independent deposits

#### A two-core example without market conversion

Assume equal reference prices, balanced pools, a funded reserve and exact share arithmetic. The Ready amounts are 600 iKAS, 400 IGRA and 1,000 ZEAL2. The initial 2,000 iKAS value suggests 1,000 per core. That would require 500 IGRA for B. Only 400 is available.

The common feasible target is 800 per core. Each core needs 400 of its own non-ZEAL2 asset plus 400 ZEAL2. Both forecasts must pass before a single joint reservation is recorded.

| Stage | Ready value | A reserved | B reserved |
| --- | --- | --- | --- |
| Opening | 2,000 | 0 | 0 |
| Joint reservation | 400 | 800 | 800 |
| A deposited | 400 | 0 | 800 |
| B deferred | 400 | 0 | 800 |
| B deposited | 400 | 0 | 0 |

#### What happens while B waits

After A settles, B still owns its allocation of 400 IGRA and 400 ZEAL2. The 200 iKAS and 200 ZEAL2 left in Ready are distinct. A missed B opportunity cannot undo the settled A deposit. B can retry at its next qualifying turn.

If prices or reserves change, recalculate the mint. Debit only actual amounts. A remaining leg stays with its core. New joint allocations may add to these balances after independently qualifying.

> With unchanged prices and no other flows, 400 stays in Ready and 1,600 enters the two pools. No market conversion occurs. The one-hour clock does not move. The table excludes separate gas funding.

### A4 From eligible gas cost to the final claim

This local example uses 07.11 and 07.13. Assume a single eligible credit, a reserve purchase of 220 iKAS, verified useful value of 220 iKAS and no earlier payables. All figures are illustrative.

#### Cost check and approval

At 1,000 Gwei, each gas unit costs 0.000001 iKAS. The forecast of 1.4 iKAS fits both the opening free balance of 80 and the 1% work limit of 2.2. Only after all conditions pass does the protocol recognize 528,000 units at this price.

| Reserve ledger | Free iKAS | Due iKAS | Total iKAS |
| --- | --- | --- | --- |
| Opening | 80 | 0 | 80 |
| Refill | 300 | 0 | 300 |
| Credit | 299.472 | 0.528 | 300 |
| Successful claim | 299.472 | 0 | 299.472 |

The purchase and credit commit together. Approval moves funds between two accounts. Only a successful claim pays the wallet. A failed claim leaves 0.528 due.

#### What the payer bears

Assume the extra eligible charge was 1.10 iKAS and a separate claim costs 0.055 iKAS. The gross rate uses the approved credit. Net recovery subtracts the claim fee once.

```text
0.528 / 1.10 = 48%        (0.528 − 0.055) / 1.10 = 43%
1.10 − 0.528 + 0.055 = 0.627 iKAS
```

> A combined claim settles the payer’s entire outstanding balance. Count its fee once across the credits. Ordinary swap fees remain separate.

### A5 Why a reserve can remain at 1.875 iKAS

> This local recovery test starts at zero free iKAS. Normal activation starts with 300. The 1.875 at swap 250 is new fee income. No paid work ran during those 250 swaps.

#### What the first native swap earns

In the test, swap 101 supplies 3,125 iKAS to a pool charging 1%. The UI address is zero. The fee is 31.25 iKAS. Existing shares earn 28.125, core POL receives 1.875, and local PLL retains 1.25. Only the core POL amount is available for a direct refill on the next call.

```text
3,125 × 1% × 6% = 1.875 iKAS
```

#### Why the purchase waits

At the simulated Galleon price of 2,000 Gwei, the 1,400,000 gas forecast costs 2.8 iKAS. Existing free funds must cover this estimate. The 1% cost rule also requires at least 280 iKAS of useful work. The two checks are independent.

| Native income | Observed local outcome |
| --- | --- |
| Once at swap 101 | Swap 102 refills 1.875. No paid credit through swap 250. Free stays at 1.875. |
| Again at swap 201 | A second 1.875 raises available funds to 3.75 after refill. The first paid credit occurs at 203. Final free funds are 299.367770. |

At this price the purchase needs at least 2.8 free and a gap of at least 280 to the target of 300. This leaves a possible range of 2.8 to 20 inclusive. A valid route, a qualified payer and the market clock still matter. With no new income, recovery may stall.

```text
Source · hankwhite626-svg/zeal2-dex · 1ee1650 · docs/validation.md · Local VM
```
