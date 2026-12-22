# ZEAL2 DEX — Draft 8 | Chapter 10

[Specification index](README.md) · [Source revision 1ee1650](https://github.com/hankwhite626-svg/zeal2-dex/tree/1ee1650a9e664343c71612ca35c6b95fa4245348)

## 10 Deployment and Initialization

### 10.01 Immutable deployment manifest

Prepare one immutable manifest per network for a new exchange. The plan covers three shared contracts, a read-only creation data account and one independent pool per key. Token issuance, migration and website deployment remain separate. Funding comes from documented donations.

| Item | Required terms |
| --- | --- |
| Core pools | A pairs native iKAS with ZEAL2. B pairs IGRA with ZEAL2. Reserve both 50 bps keys before public creation. |
| Ordinary markets | Zero creation fee. Choose 20, 50 or 100 bps once per key. |
| Fee rights | LP / POL / PLL / UI split the fee 90/6/2/2 with a UI or 90/6/4/0 without one. Equal net target value for A and B. |
| POL | 2,000 iKAS for ordinary conversion. No fixed minimum depth or maximum value. Check need, impact and prices. Non-core stock remains isolated even above the 300 screen. |
| Gas | Donate 300 iKAS separately. Direct at or below 299, purchase below 150, market interval 3,600 seconds. Check 1% of useful value and 30–90% of eligible cost independently. |

#### Complete the manifest

Record chain ID, reference block, token addresses, decimals and code identities, donors, four positive seed amounts in base units and opening ratios. Specify source revision, license, compiler, optimizer, EVM target, linked code, constructor arguments, predicted addresses, creation order and runtime hashes, including the data contract.

Record the price checks and network caps in 07. Galleon 38836 has a trial paid profile. Mainnet 38833 does not. Require target receipts for each enabled class. Record the risk that non-core balances can remain unusable permanently. Resolve missing terms before funding.

> No administrator, upgrade key, pause, emergency withdrawal or discretionary parameter setter exists. A change to immutable terms requires a new deployment.

### 10.02 Deploy and verify the shared contracts

Rehearse the sequence before funding. Use a dedicated deployment account and consecutive creation nonces. Predict all three addresses and the manager’s first child. Build POLManager and PriceOracle runtime hashes with the final PoolManager address embedded. The two peers can be created later because the manager binds their identities in advance. Construction must not depend on calling undeployed peers.

| Creation order | Verification before continuing |
| --- | --- |
| 1 · PoolManager | Match chain, own address, donor plan, peers and four ordered runtime hashes. Verify inactive state. |
| Internal creation | PoolCreationData must equal STOP plus IndependentPool creation code. Verify its size and hash. Include its gas in manager deployment. No separate deployer nonce. |
| 2 · POLManager | Verify immutable manager, bytecode and empty stock and reservations. |
| 3 · PriceOracle | Verify immutable manager and bytecode. Confirm protocolConfig and both reserved keys against the manifest. |

#### Binding and size checks

Hash order is POLManager, PriceOracle, IGRA, ZEAL2. Verify distinct addresses and nonempty deployed code. Verify STOP and the creation data hash before appending the key and core flag. Under the local 24,576-byte runtime limit, PoolManager has 422 bytes free and POLManager 587 at revision 1ee1650. Measure complete initcode separately on each target.

Before activation, reject public creation, swaps and POL movements. Verify receipts, inputs, deployed addresses and code at every step. Confirm empty accounting and the custody split in Chapter 04. Unsolicited transfers cannot replace the committed donations.

> Stop on a missing peer, failed creation, changed nonce or wrong order. Recompute the plan without modifying immutable bindings. Earlier confirmed transactions persist. Never fund a mismatched deployment.

### 10.03 Activate both cores in one transaction

The committed native donor calls payable activate() without arguments. All amounts, the three donor roles and both token addresses were fixed at construction. No caller can choose a replacement pool, share recipient or exchange rate. Network gas is an additional expense of the submitter.

| Donation order | Unit and destination |
| --- | --- |
| A0 | Native base units for A’s iKAS reserve |
| A1 | ZEAL2 base units for A |
| B0 | IGRA base units for B |
| B1 | ZEAL2 base units for B |
| 300 × 10^18 | Separate native reserve held by PoolManager |

#### Atomic sequence

- Check chain, runtime commitments, inactive status and caller. Require exactly A0 plus the gas reserve as native value. Check authority to collect A1 + B1 from the ZEAL2 donor and B0 from the IGRA donor.
- Under phase 9, preserve existing surpluses and register both fresh canonical pools. Collect both tokens, verifying exact sender debits and manager receipts. Map donations into numerical asset order and use authenticated funding callbacks.
- Seed A and B separately. Mint the integer square root of each pair’s base-unit product entirely to permanent POL. Reject zero or excess supply. Check reserves, epoch 1 and active state. Initialize fresh price histories.
- Credit free, reconcile all three assets, set active and emit Activated and the completion record. The gas donation contributes no shares.

> Any failure reverts both pool creations and all funding in this transaction. Earlier shared deployments and separate approvals remain. Recheck allowances before retrying.

### 10.04 T06 · Rehearsal and launch checks

Use isolated fixtures for failure cases. Rehearse with the exact candidate, all three shared modules and the data contract. Separate substitutes from the final run. Save pre-state, receipts, logs, post-state and expected balances calculated independently.

| Rehearsal | Required result |
| --- | --- |
| Wrong chain, code or nonce | Stop before funding. No public replacement of bindings or donor terms. |
| Wrong donor or amount | Reject native payment one base unit above and below. Repeat with missing token authorization. No partial reserve or shares. |
| Failure after A seeds | Restore all opening balances and inactive status. Neither core registration nor activation logs survive. |
| Success | Two active 50 bps cores at epoch 1. Exact reserves, permanent supplies and fresh histories. Zero ordinary shares, PLL, UI credits and gas payables. |
| Repeat attempt | Reject activation or creation using either reserved key. Preserve all rights, balances and epochs. |

#### Match one canonical block

Verify protocolConfig, both poolAddress values, account, priceHead, gasAccount and custody. At activation require 300 iKAS free, zero lastConversionAt, empty POL inventory and zero tags. Replay any subsequent same-block calls before comparing block-end reads. Confirm idle callbacks fail.

#### Release decision

Before Stage 14, require all mandatory cases, Stage 12 IGRA testnet evidence, Stage 13 independent audit and verified fixes. Confirm transient storage, fee rules, code limits and actual payer. After authorized activation publish verified addresses, source, ABI, settings, hashes and receipts.

> Keep manifests separate by network. If observed state differs, stop and report the discrepancy. No operator can undo a confirmed transaction. This plan grants no deployment authority.
