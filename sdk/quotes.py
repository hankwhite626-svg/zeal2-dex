"""Draft 10 single-pool integer quotes. Supply a verified active pool at one block."""
from math import isqrt

D = 250_000
M = (1 << 128) - 1

def quote(x, y, fee, specified, *, exact_out=False):
    """Use directed reserves in ticks. Return input and output in base units."""
    if fee not in (20, 50, 100) or not (0 < x <= M and 0 < y <= M and specified > 0):
        raise ValueError("Invalid reserves, fee or amount")
    h = 10_000 - fee
    if exact_out:
        b = specified
        if D*b >= y:
            raise ValueError("Insufficient reserve")
        a = -(-10_000*x*b // ((y-D*b)*h))
    else:
        a = specified
        b = y*a*h // (10_000*x+D*a*h)
    if b == 0 or a > M//D or x+a*(D-5*(fee//2)) > M:
        raise ValueError("Zero output or capacity exceeded")
    return a, b

def seed(a, b):
    if not (0 < a <= M//D and 0 < b <= M//D):
        raise ValueError("Invalid seed")
    return isqrt(a*b)

def add(x, y, supply, maximum0, maximum1):
    """Return shares, both actual base debits and both upward-rounded ppm bounds."""
    if not (0 < x <= M and 0 < y <= M and 0 < supply <= M//D):
        raise ValueError("Inactive pool or invalid state")
    shares = min(maximum0*D*supply//x, maximum1*D*supply//y)
    if not 0 < shares <= M//D-supply:
        raise ValueError("Invalid mint")
    costs, limits = [], []
    for reserve in (x, y):
        n = -(-shares*reserve//(D*supply))
        if reserve + D*n > M:
            raise ValueError("Reserve capacity exceeded")
        paid = n*D*supply
        costs.append(n)
        limits.append(-(-(paid-shares*reserve)*1_000_000//paid))
    return shares, costs, limits


def non_core_preview(unreserved_native_wei):
    """One asset only. An indicative value cannot establish independent market evidence."""
    if type(unreserved_native_wei) is not int or unreserved_native_wei < 0:
        raise ValueError("Expected a non-negative integer valuation")
    return {"amount_eligible": unreserved_native_wei >= 300 * 10**18,
            "execution_eligible": False}

def pol_output(amount, directed_reserves):
    """Reproduce exact AMM output only. A quote confers no route or payer eligibility."""
    if len(directed_reserves) not in (1, 2):
        raise ValueError("Expected one or two registered pairs")
    for leg in directed_reserves:
        x, y, fee = (*leg, 50) if len(leg)==2 else leg
        _, amount = quote(x, y, fee, amount)
    return amount

def paid_limits(chain_id):
    """Return the price and cumulative transaction caps in wei."""
    return {31337: (1100 * 10**9, 7 * 10**17),
            38836: (2000 * 10**9, 14 * 10**17)}.get(chain_id, (0, 0))

def cost_gate(price, free, input_value, output_value):
    """Check the economic guard in wei. Check the active profile and actor separately."""
    if any(type(v) is not int or v < 0 for v in (price, free, input_value, output_value)):
        raise ValueError("Expected unsigned base units")
    value = min(input_value, output_value)
    return 0 < price * 2_700_000 <= min(free, value // 10)


def decode_reimbursement(topics, data, price, chain_id=38836, used_units=0, used_cost=0):
    """Decode a PoolManager Reimbursed log after checking its emitter at the call site."""
    from pathlib import Path
    manifest = Path(__file__).resolve().parents[1] / 'docs/abi/events.tsv'
    signature = next(line.split()[0] for line in manifest.read_text().splitlines()
                     if '\tReimbursed(' in line)
    if len(topics) != 3 or topics[0].lower() != signature or len(data) != 386 or not data.startswith('0x'):
        raise ValueError("Invalid log shape")
    if any(len(t) != 66 or not t.startswith('0x') for t in topics) or int(topics[2],16) >= 1<<160:
        raise ValueError("Invalid topics")
    measured, units, calculated, actual, sent, free = (
        int(data[i:i+64],16) for i in range(2,386,64))
    price_cap, cap = paid_limits(chain_id)
    if not (0 < price <= price_cap and 0 <= used_units <= 700000 and 0 <= used_cost <= cap):
        raise ValueError("Invalid budget")
    allowed = min(measured*55//100, 700000-used_units, (cap-used_cost)//price)
    if (measured <= 0 or units != allowed or sent not in (0,1)
            or calculated != units*price or (sent and calculated == 0) or actual != sent*calculated):
        raise ValueError("Inconsistent reimbursement")
    return dict(job=topics[1], payer='0x'+topics[2][-40:], measured=measured,
                units=units, calculated=calculated, actual=actual, sent=bool(sent), free=free)


def non_core_gates(inventory, output, eligible_total):
    """Evaluate independent native base-unit gates after authenticated pricing."""
    if any(type(v) is not int or v < 0 for v in (inventory, output, eligible_total)):
        raise ValueError("Expected unsigned valuations")
    return inventory >= 300 * 10**18, output >= 300 * 10**18, eligible_total >= 2000 * 10**18
