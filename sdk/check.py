from pathlib import Path
from quotes import D, quote, add, seed

data = Path("test/fixtures/quotes.bin").read_bytes()
assert len(data) == 40*11*32
for row in range(40):
    pos = row*11*32
    x,y,a,b,f,ui,exact,*_ = [int.from_bytes(data[i:i+32],"big") for i in range(pos,pos+11*32,32)]
    if f<20:
        try: quote(x,y,f,a)
        except ValueError: continue
        raise AssertionError(f)
    assert quote(x,y,f,b if exact else a,exact_out=bool(exact)) == (a,b)
assert seed(1000,1000) == 1000
assert quote(1000*D,1000*D,20,100) == quote(1000*D,1000*D,20,90,exact_out=True) == (100,90)
assert add(D,10000*D,100,1,100) == (1,[1,100],[990000,0])
assert add(274990000,227500000,1000,100,100) == (90,[99,82],[37,1220])
print("Off-chain single-pool quotes passed 40 independent vectors and LP rounding examples")

from quotes import non_core_preview
for value in (0, 50, 99, 100, 150, 200, 250, 299, 300, 500, 1000, 2000, 10000):
    assert non_core_preview(value * 10**18) == dict(amount_eligible=value >= 300, execution_eligible=False)
assert not non_core_preview(300 * 10**18 - 1)['amount_eligible']
assert all(not non_core_preview(x*10**18)['amount_eligible'] for x in (150,200))
print('Non-core amount previews checked separately. No independent source is bound.')

from quotes import paid_limits, pol_output
assert paid_limits(31337) == (1100 * 10**9, 7 * 10**17)
assert paid_limits(38836) == (2000 * 10**9, 14 * 10**17)
assert paid_limits(38833) == paid_limits(42) == (0, 0)
assert pol_output(100, [(100*D, 100*D)]) == 49
assert pol_output(100, [(100*D, 100*D)] * 2) == 32
