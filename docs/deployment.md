# Draft 10 Deployment and Initialization

### Build and identity manifest

Use Solidity 0.8.30, Cancun, viaIR, optimizer enabled with one run and metadata bytecode hash none. Enforce 24,576 runtime bytes and 49,152 complete initcode bytes per creation. Measure the actual returned PoolCreationData runtime. Include all ABI-encoded constructor words. Bind one chain and fresh addresses. Confirm Cancun support and the selected network policy independently. Do not substitute the isolated 38833 paid profile.

Record the expected manager address, POL and oracle addresses, token addresses, deployed runtime hashes, three donor addresses, four seed amounts and the exact native gas contribution. Derive addresses from the reviewed creation sequence. Construct POLManager and PriceOracle against the planned manager. Hash deployed code including immutable substitutions. Include the four hashes in POL, oracle, IGRA, ZEAL2 order. Confirm all five protocol and token identities are distinct and do not overlap the creation data store.

### Opening sequence

1. Encode Plan in IGRA, ZEAL2, native donor, IGRA donor, ZEAL2 donor and [a0,a1,b0,b1] order. Encode Bindings in chain, manager, POL, oracle and hash-array order. Verify both integer seed calculations and capacities.
2. Create PoolManager at its planned identity. Check the data runtime against STOP followed by the pool creation template. Confirm protocolConfig fields, the inactive flag, both reserved IDs and the network caps. Stop on any mismatch.
3. Check donor balances and manager allowances for b0 IGRA and a1+b1 ZEAL2. The designated native donor invokes activate exactly once with a0 plus 300 native iKAS. Activation rechecks the chain and runtime commitments. The whole operation must succeed atomically.
4. Verify both registrations, 50 bps keys, canonical reserve order, epoch one, active status, permanent opening shares, zero donor redemption rights, 300 free native coins and initial history. Verify the absence of ordinary creation fees. Reconcile manager and pool backing before allowing further activity.
5. Require valid observation history before relying on prices. Archive the network, block, constructor encodings, runtime and receipt evidence outside the public source tree. No address in a local fixture is a deployment instruction.

An incorrect immutable plan requires a separately reviewed fresh initialization. The candidate contains no upgrade, migration authority or post-activation configuration method.

The [implementation ABIs](abi/implementations/) include constructor order and types. The [local validation table](validation.md) gives observed complete sizes for this build.
