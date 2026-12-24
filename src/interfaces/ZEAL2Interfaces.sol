// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

// ZEAL2 DEX | Draft 9 local candidate
// Wire definitions only. Stage 05 defines record ownership, storage and units.
// One external base unit is 250,000 ticks. Never mix base units, ticks and LP shares.
// Use gasReserve and Reimbursed for native payments.

/// @notice Canonical asset order. Only asset fields may identify native iKAS with address(0).
struct Key {
    address asset0;
    address asset1;
    uint16 feeBps;
}

/// @notice Each hop binds the expected pool epoch and its immutable rate in basis points.
struct Hop {
    address assetIn;
    address assetOut;
    uint16 feeBps;
    uint64 epoch;
}

/// @notice The action selects the exact side. The limit protects the other side. Deadline is in Unix seconds.
struct Trade {
    Hop hop;
    uint256 specified;
    uint256 limit;
    address recipient;
    address ui;
    uint64 deadline;
}


/// @notice Actual input, delivered output and native change to the payer, all in external base units.
struct Fill {
    uint256 input;
    uint256 output;
    uint256 refund;
}

/// @notice Use previousEpoch zero for a new ordinary key or the last closed epoch for a reopen.
struct Seed {
    Key key;
    uint64 previousEpoch;
    uint256[2] amounts;
    uint128 minShares;
    address recipient;
    uint64 deadline;
}

/// @notice Bound both asset costs and both rounding excesses. Paired arrays follow canonical asset order.
struct Add {
    bytes32 pool;
    uint64 epoch;
    uint256[2] maxima;
    uint128 minShares;
    uint32[2] maxExcessPpm;
    address recipient;
    uint64 deadline;
}

/// @notice Only ordinary shares may be burned. A single zero payout requires explicit consent.
struct Exit {
    bytes32 pool;
    uint64 epoch;
    uint128 shares;
    uint256[2] minima;
    bool allowOneZero;
    address recipient;
    uint64 deadline;
}

/// @notice Reserve amounts are ticks. Supply includes ordinary shares, permanent POL and permanent PLL.
struct Pool {
    Key key;
    uint64 epoch;
    uint8 status;
    uint128[2] reserves;
    uint128 supply;
    uint128 pol;
    uint128 pll;
}

/// @notice A cumulative observation in both directions. Each high and low pair represents one 320-bit sum.
struct Sample {
    uint64 epoch;
    uint64 time;
    uint64[2] high;
    uint256[2] low;
}

/// @notice Candidate assets and conversion paths are untrusted and bounded.
struct Hints {
    address[] assets;
    Hop[][] routes;
}

/// @notice A single-use opening. Bind the submitter, action context, ordered assets and matching tick balances.
struct Witness {
    uint256 routeSeq;
    bytes32 context;
    address actor;
    address[3] candidates;
    uint256[3] opening;
}

/// @notice The ratio is the directional average scaled by 2^128. Require a valid observation window.
struct ObservationResult {
    bool valid;
    uint8 reason;
    uint64 start;
    uint64 end;
    uint256 rawRatioX128;
}

/// @notice Completion concerns the bounded request. Other assets may remain pending.
enum Outcome {
    Skipped,
    Deferred,
    Partial,
    Complete
}

/// @notice Single-pool owner actions on PoolManager. Only the owner may submit native funding.
interface IUser {
    /// @notice Collect the specified input and enforce the minimum final output.
    function swapExactIn(Trade calldata t) external payable returns (Fill memory);

    /// @notice Enforce the maximum input. Refund all unused native prepayment to the payer.
    function swapExactOut(Trade calldata t) external payable returns (Fill memory);

    /// @notice Seed an absent or closed ordinary pool with fresh principal. Reject active and reserved keys.
    /// @dev A new ID requires 100 native coins above principal. Service mode pays the direct sender half.
    /// Closed IDs require principal only and ignore the service flag.
    function seedPool(Seed calldata s, bool service)
        external payable returns (bytes32 id, uint64 epoch, uint128 minted);

    /// @notice Collect the verified costs within both maxima and issue ordinary shares to the authorized recipient.
    function addLiquidity(Add calldata p)
        external payable returns (uint128 minted, uint256[2] memory paid);

    /// @notice Enforce owner rights, minima and zero-output consent. On true closure move residual reserve ticks to isolated prior PLL.
    /// @dev Recompute at execution and debit only the direct caller.
    function removeLiquidity(Exit calldata p)
        external returns (uint256[2] memory received);
}

/// @notice PoolManager reads. Pin every multi-page query to one canonical block.
interface IViews {
    function neighbor(address token, uint256 index) external view returns (bytes32 item, uint256 count);
    function availableIncome(address token) external view returns (uint256);
    /// @notice Expose immutable bindings, activation, seed commitments and payment settings and the last successful conversion timestamp.
    function protocolConfig()
        external view
        returns (
            address polManager,
            address oracle,
            address igra,
            address zeal2,
            bool active,
            bytes32 a,
            bytes32 b,
            uint256[4] memory seedBase,
            uint256 gasSeed,
            bool enabled,
            uint256 jobUnits,
            uint256 price,
            uint256 txUnits,
            uint256 txCost,
            uint64 lastConversionAt
        );

    /// @notice Sort the assets numerically. Use the canonical key encoding from Stage 05.
    function poolId(address x, address y, uint16 fee) external pure returns (bytes32);

    /// @notice Report actual backing and any unassigned surplus. Avoid unsigned subtraction on a deficit.
    function custody(address asset)
        external view
        returns (
            uint256 actualBase,
            uint256 assignedTicks,
            uint256 surplusBase,
            bool covered
        );

    /// @notice Return only the shared UI claim in ticks.
    function uiCredit(address owner, address asset) external view returns (uint256 uiTicks);

    /// @notice Return the fixed registered pool or zero if absent. Query its local views at the same block.
    function poolAddress(bytes32 id) external view returns (address);

    function gasReserve() external view returns (uint256 freeBase, uint256 targetBase);

    /// @notice Return POL income not yet committed.
    function unbatched(address asset) external view returns (uint256 ticks);


}

/// @notice Managers and registered pools emit only their designated records.
interface ILog {
    /// @notice Confirm the user trade. A refund goes to the payer. Reconcile against actual asset movements.
    event RoutePaid(
        bytes32 indexed operation,
        address indexed payer,
        address indexed recipient,
        address assetIn,
        address assetOut,
        uint256 actualInput,
        uint256 actualOutput,
        uint256 nativeRefund
    );

    /// @notice Close the operation group. The authenticated actor alone grants no reimbursement entitlement.
    event JobResult(
        bytes32 indexed job,
        address indexed actor,
        uint8 triggerKind,
        Outcome outcome
    );

    /// @notice Record one actual external movement. Exactly one side is positive.
    event AssetFlow(
        bytes32 indexed operation,
        address indexed owner,
        address indexed recipient,
        address asset,
        uint256 receivedBase,
        uint256 paidBase
    );

    error Denied();
    error Expired();
    error InvalidKey();
    error InvalidRoute();
    error StaleEpoch(bytes32 pool);
    error BadPayment();
    error LimitViolation();
    error RoundingExceeded();
    error ZeroShares();
    error TransferMismatch(address asset);
    error InsufficientBacking(address asset);
    error InvalidWitness();
    error UnsafePrice();
    error Capacity();
    error InvalidPage();
    error NoProgress();
    error CapExceeded();

    error BadPhase();

    event Activated(bytes32 indexed coreA, bytes32 indexed coreB, uint256 gasBase);

    event PoolState(bytes32 indexed id, uint64 indexed epoch, Pool state);

    event PositionChanged(
        bytes32 indexed id,
        uint64 indexed epoch,
        address indexed owner,
        uint128 afterShares
    );

    /// @notice Identify ordinary, core POL or pool PLL shares. Tick amounts follow canonical pool order.
    /// @dev On withdrawal ticks equals D times actual payouts. Closing assignments are internal only.
    event Liquidity(
        bytes32 indexed id,
        uint64 indexed epoch,
        address indexed holder,
        uint8 kind,
        bool increase,
        uint128 shares,
        uint256[2] ticks
    );

    /// @notice The fee breakdown in ticks is ordered as LP, core POL, originating PLL and UI.
    event Swap(
        bytes32 indexed id,
        uint64 indexed epoch,
        address indexed payer,
        address assetIn,
        uint256 input,
        uint256 output,
        address ui,
        uint256[4] feeTicks
    );

    /// @notice Absolute post-state. At closure prior includes current and the assigned reserve fraction once.
    event PLLState(bytes32 indexed id, uint64 indexed epoch, uint256[2] current, uint256[2] prior);

    event UIState(address indexed account, address indexed asset, uint256 uiTicks);
    event Registered(bytes32 indexed id, address indexed pool);
    event TagChanged(bytes32 indexed id, address indexed asset, uint32 beforeTicks, uint32 afterTicks, uint256 base, bool toPool);
    event GroupOpen(bytes32 indexed operation, uint8 triggerKind);

    /// @notice UI only. Kind zero identifies whole UI credit.
    event Claimed(
        address indexed owner,
        address indexed asset,
        address indexed recipient,
        uint8 kind,
        uint256 base
    );

    event Converted(bytes32 indexed operation,address assetIn,address assetOut,uint256 input,uint256 output);


    event Income(address indexed asset, uint256 unbatchedTicks);

    event StockState(bytes32 indexed operation,address indexed asset,uint256 processing,uint256 ready);
    event Reserved(bytes32 indexed operation,uint256[4] amounts,uint256 anchor,uint256 bridge);
    event Debited(bytes32 indexed operation,uint8 indexed core,uint256 left,uint256 zeal);
    event Refilled(bool indexed fromProcessing,uint256 base,uint256 freeAfter);

    event Reimbursed(bytes32 indexed job, address indexed payer, uint256 measured, uint256 units,
        uint256 calculated, uint256 actual, bool sent, uint256 freeAfter);

    event CustodyState(address indexed asset, uint256 observedBase, uint256 assignedTicks);

    event SampleWritten(bytes32 indexed id, uint32 index, Sample sample);

    /// @notice Summarize one automatic opportunity after required swap settlement.
    event OptionalResult(uint256 indexed routeSeq, Outcome outcome);
}

/// @notice Shared custodian, pool registry and authorized coordinator. Enforce the caller, authorization and phase on every write.
library WorkData {
    struct Request {
        uint8 kind;
        address input;
        address output;
        uint256 amount;
        uint256 minimum;
        uint256[2] budget;
        uint256 useful;
    }

    struct Receipt {
        uint256 output;
        uint256 top;
        uint256 units;
        uint256[2] costs;
    }

}

interface ISettlement {
    /// @notice Bound peer only. Consume one authenticated operation. No bill or payer input.
    function settle(bytes32 ticket, bytes32 op, WorkData.Request calldata job) external returns (WorkData.Receipt memory result);
}

interface IPoolManager is IUser, IViews, ILog, ISettlement {
    /// @notice Exact active pool only. Push the bound ERC20 amounts to that caller once.
    function fundPool(bytes32 operation) external;

    /// @notice Fund both permanent core seeds and the separate donated native reserve atomically and only once.
    function activate() external payable;

    /// @notice Pay only whole units to the calling beneficiary and retain the fractional remainder.
    function claimUI(address asset) external returns (uint256 base);

    /// @notice Fixed POLManager only. Require idle state and capture a new independent opening.
    function startPublic(address actor, bytes32 context) external returns (Outcome);

    /// @notice Consume a single authenticated opening for native, IGRA and ZEAL2 in that order.
    function commitIncome(bytes32 ticket, uint256[3] calldata ticks) external;

    /// @notice Use pre-operation income first, then committed processing inventory.
    function refill(bytes32 ticket,uint256 processingTicks) external returns(uint256 base);
}

/// @notice Public triggers propose work. POLManager owns purpose records. PoolManager verifies restricted custody settlement.
interface IPOLManager is ILog {
    event Metered(bytes32 indexed operation, uint256 spent, uint256 units);
    /// @notice Self-only failure boundary inside the authenticated scheduler.
    function advance(Witness calldata w,bytes32 ticket,uint8 kind,uint8 turn) external returns(Outcome);
    function stock(address asset) external view returns(uint256 processing,uint256 ready);
    function reserved() external view returns(uint256[4] memory amounts);

    /// @notice Use the default candidate assets with independent pre-call balances.
    function processPOL() external returns (Outcome);

    /// @notice Accept bounded suggestions. The caller cannot supply a gas beneficiary, credit or destination.
    function processPOLWithHints(Hints calldata hints) external returns (Outcome);

    /// @notice Read conservative new income eligibility in native base units. Revalidate all terms before execution.
    function preview(Hints calldata hints)
        external view returns (uint256 eligibleBase, bool canOpen, uint8 reason);

    /// @notice Fixed PoolManager only. Require the active context and matching proof.
    function runBounded(Witness calldata proof) external returns (Outcome result);
}

struct Leg { Hop hop; uint256 price; uint256 x; uint256 y; }
interface IPriceOracle {
    function validate(Hints calldata hints) external view;
    event Page(address indexed token, uint256 next, uint256 first, uint256 second, uint256 probes, bytes32 winner);
    function readLeg(bytes32 id,address input) external view returns(Leg memory l);
    function discover(uint256 budget) external;
    function reprice(uint256 budget) external view returns(WorkData.Request memory job,uint256 lower);
    /// @notice Canonical anchor and bridge Q128 prices plus reserve, ZEAL and supply for each core.
    function allocation() external view returns(uint256 anchor,uint256 bridge,uint128[6] memory pairs);

    /// @notice Use the requested direction and return the actual window covered.
    function consult(bytes32 id, uint64 epoch, bool zeroForOne, uint32 window)
        external view returns (ObservationResult memory);

    /// @notice Value the given tick amount in native base units with downward rounding.
    function valueInIKAS(address asset, uint256 ticks, Hop[] calldata path)
        external view returns (bool valid, uint256 baseDown, uint8 reason);

    /// @notice Return the requested size and exact AMM output after pre-trade checks.
    function checkRoute(Hop[] calldata path, uint256 amountIn)
        external view returns (bool valid, uint256 maxSafeInput, uint256 minOutput, uint8 reason);
}

/// @notice Pool-local state. Vectors follow the canonical token order.
struct LocalAccount {
    Pool state;
    uint128 ordinary;
    uint256[2] current;
    uint256[2] prior;
    uint32[2] tags;
}

struct HopOrder {
    Hop hop;
    uint256 amountIn;
    uint256 amountOut;
    bool exactOut;
    address payer;
    address ui;
    bool allowPrior;
    uint32 oldTag;
}

/// @notice One immutable instance per pool key. No proxy, sweep or administrator.
interface IIndependentPool is ILog {
    event LocalOpen(bytes32 indexed operation, bool direct);
    event LocalEnd(bytes32 indexed operation);
    event LocalBacking(address indexed asset, uint256 actualBase, uint256 assignedBase, uint32 tag);

    /// @notice Return core reserves, supply and the 1800-second boundary with two verified interior times.
    function legWindow(bytes32 expected, address input) external view returns(Hop memory hop,uint128[2] memory reserves,Sample memory cursor,Sample memory first,uint64 latest);
    function coreWindow(bytes32 expected) external view returns(uint128[3] memory info,Sample memory cursor,Sample memory first,uint64 latest);
    /// @notice Read state, ordinary shares, pending PLL and tags. Check the key and epoch before using the result.
    function account(address owner) external view returns (LocalAccount memory);
    /// @notice The second array holds new closing assignments only. Both entries are zero while shares remain.
    function quoteExit(address owner, uint64 epoch, uint128 shares)
        external view returns (uint256[2] memory out, uint256[2] memory toPriorPllTicks, bool closes);
    function exitSelf(Exit calldata p) external returns (uint256[2] memory out);
    /// @notice Read the local price cursor and physical ring bookkeeping.
    function priceHead() external view returns (Sample memory cursor, uint32 next, uint32 count, uint32 capacity);
    /// @notice Page from the oldest retained sample of the named epoch in logical order.
    function samplePage(uint64 epoch, uint32 offset, uint32 size)
        external view returns (Sample[] memory page, uint32 nextOffset, bool more);
    /// @notice Manager only for the following five calls. All flow destinations are fixed by the operation.
    function seedLocal(bytes32 op, Seed calldata s, bool core) external payable returns (uint128 minted);
    function addLocal(bytes32 op, Add calldata a) external payable returns (uint128 minted, uint256[2] memory paid);
    function exitFor(bytes32 op, address owner, Exit calldata p) external returns (uint256[2] memory out);
    function swapLocal(bytes32 op, HopOrder calldata order) external payable returns (uint32 newTag, uint256 feeBase);
    function depositLocal(bytes32 op, uint64 epoch, uint256[2] calldata budgetTicks, uint32[2] calldata oldTags)
        external payable returns (uint128 minted, uint256[2] memory debitTicks, uint32[2] memory newTags);
}
