# Draft 10 ABI

Use [IPoolManager](IPoolManager.json), [IIndependentPool](IIndependentPool.json), [IPOLManager](IPOLManager.json) and [IPriceOracle](IPriceOracle.json) for contract calls. The [deployment ABI directory](implementations/) includes constructors and implementation errors. PoolCreationData has no callable application API. Compare the [selector table](selectors.tsv), [topics](events.tsv) and [manager coverage](../manager-abi.md) with the built artifacts.

Use seedPool(Seed,bool) with selector 0xfaf0b8f4. The old one-argument selector 0x20de6754 is unsupported. Attach exact principal plus the registration fee for a new ID. A service sender funds the entire transaction. The LP owner is the recipient. No gas claim interface exists.

For each operation, verify chain, emitter and receipt order. GroupOpen and JobResult delimit manager actions. Reconcile Registered, Liquidity, AssetFlow and Income for creation. Use PoolState, PositionChanged, PLLState, TagChanged and LocalBacking for local ownership. Check Swap, RoutePaid, UIState and Claimed for the trade and beneficiary. Use StockState, Reserved, Debited, Converted and Refilled for POL movement. Match OptionalResult to the trigger. Reimbursed records the amount delivered, which may differ from the quote. Metered is a check on work, never another payment. Do not sum absolute state snapshots as new income.

[Chapter 06](../Draft-10.md#06-contract-interfaces) specifies ordered event reconstruction. All selectors and topics retain the R4 layout.
