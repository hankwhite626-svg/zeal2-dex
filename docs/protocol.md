# Current protocol candidate

## Architecture

PoolManager is the public single-pool entry point. IndependentPool handles per-pool accounting, settlement and liquidity exits. PoolCreation and Activation establish the immutable pool and peer relationships. POLManager, Inventory and PaidInventory coordinate bounded protocol inventory work; PriceOracle uses core-pool observations. Libraries implement arithmetic, admission, custody delivery, observations and work-cost accounting.

The candidate implements the four public interfaces listed under the ABI directory: 42 distinct method selectors and 28 event topics. A declared interface is not evidence that all network conditions have been validated.

## Economics

The supported fee tiers are 100, 50 and 20 basis points, with 50 basis points for core pools. 80% of trading fees is distributed proportionally to all existing liquidity shares, including permanent liquidity shares. The remaining trading fees are allocated to core POL (12%), pool permanent liquidity (4%) and an explicitly selected UI beneficiary (4%). Without a UI beneficiary, core POL receives 16% and the UI share is zero. The separate 4% pool permanent liquidity allocation is distinct from the 80% earned proportionally by all existing liquidity shares. There is no pool-creation fee.

Core permanent liquidity targets the native iKAS/ZEAL2 and IGRA/ZEAL2 pairs. Optional automation can process eligible core assets; a token without supported price evidence is isolated without affecting ordinary user swaps and LP exits. Non-core conversion remains unimplemented. No recovery, sweep or future upgrade is assumed for isolated assets.

## Execution and compensation

Positive core-pool reserves, valid observation history, freshness, epoch and pre-trade price consistency are required where applicable. The candidate no longer requires a fixed minimum core-pool depth. Internal market conversions retain impact, projected deviation and minimum-output checks; direct permanent-liquidity pairing can proceed without a market conversion where inventory allows.

The local sender-paid profile (chain 31337) has a 1,100 Gwei price cap and 0.7 iKAS compensation cost cap; the simulated Galleon profile (38836) has a 2,000 Gwei price cap and 1.4 iKAS compensation cost cap. Other chain profiles are disabled in the current candidate. The shared maximum work forecast is 1,400,000 gas units and the compensation unit cap is 700,000. The work-cost coefficient is 55%; a 1% useful-progress cost gate and a 300 iKAS native reserve target apply. Direct native refill and native purchases have distinct eligibility rules; purchases require a reserve below 150 iKAS. Payment identity, effective pricing, refunds and separate credit claims are pending actual Galleon receipt validation.

## Validation boundaries

The current source is the development candidate, not a completed audit or production release. Local fixtures cover arithmetic, asset accounting, deposit and withdrawal paths, launch, observations, POL work, fault isolation and profile billing. Simulated market outcomes, gas measurements and long-running tests cannot establish live network behavior. Mainnet deployment, formal security audit and real testnet acceptance remain open. No deployed addresses are supplied.
