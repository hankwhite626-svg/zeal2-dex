"""Draft 6 single-pool integer quotes. Supply a verified active pool at one block."""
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
        raise ValueError("Expected one or two core pairs")
    for x, y in directed_reserves:
        _, amount = quote(x, y, 50, amount)
    return amount

def paid_limits(chain_id):
    """Return the price and cumulative transaction caps in wei."""
    return {31337: (1100 * 10**9, 7 * 10**17),
            38836: (2000 * 10**9, 14 * 10**17)}.get(chain_id, (0, 0))
