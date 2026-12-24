# Contract architecture

[Draft 10](Draft-10.md) defines the normative interfaces and accounting identities. Five concrete runtime types implement the system. Every ordinary ID gets its own IndependentPool instance.

1. PoolManager checks the chain, registration and live account. It collects only the caller's assets, arms the expected local callback and verifies the final balance changes.
2. PoolCreationData supplies the template for a new IndependentPool. A closed ID reuses the same pool. The pool owns reserves, ordinary positions and nonredeemable shares. Its local exit path reads no other pool.
3. PriceOracle derives directional prices from pool history. It maintains bounded search progress without carrying forward a verified amount.
4. POLManager rotates work and maintains committed balances. It calls back into PoolManager under a single-use witness. Settlement rechecks the actual trade or mint.
5. The initiating manager isolates optional failure. Required delivery failures revert mandatory settlement. A refused reimbursement restores free gas funds.

Read the [accounting model](Draft-10.md#04-asset-accounting-model) before reconstructing balances. Use one block for registry, config, history, stock and account reads.
