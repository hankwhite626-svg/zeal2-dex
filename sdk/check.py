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
print('Non-core amount previews checked separately. Amount alone cannot certify the route.')

from quotes import paid_limits, pol_output
assert paid_limits(31337) == (1100 * 10**9, 7 * 10**17)
assert paid_limits(38836) == (2000 * 10**9, 14 * 10**17)
assert paid_limits(38833) == paid_limits(42) == (0, 0)
assert pol_output(100, [(100*D, 100*D)]) == 49
assert pol_output(100, [(100*D, 100*D)] * 2) == 32

# Check the current fee allocation independently from Solidity.
from collections import defaultdict
def rows_of(name, width):
    raw = Path("test/fixtures/" + name + ".bin").read_bytes()
    assert len(raw) % (32 * width) == 0
    for offset in range(0, len(raw), 32 * width):
        yield [int.from_bytes(raw[j:j+32], "big")
               for j in range(offset, offset + 32 * width, 32)]

for _, _, amount, _, rate, ui, _, *parts in rows_of("quotes", 11):
    if rate in (20, 50, 100):
        assert [100 * x for x in parts] == [
            amount * rate * 25 * pct for pct in (90, 6, 4 - 2 * ui, 2 * ui)
        ]
posted = defaultdict(int)
for i, (asset, amount, rate, ui, pol, total) in enumerate(rows_of("postings-a", 6)):
    assert ui in (0, 1) and rate in (1, 5, 20, 50, 100)
    # The two retired tiers are archived mathematical controls.
    pct = 6 if rate >= 20 else (12 if ui else 16)
    assert 100 * pol == amount * rate * 25 * pct
    key = (i >= 1020, asset)
    posted[key] += pol
    assert total == posted[key]
assert i + 1 == 2193
print("Fee allocation and 2193 cumulative posting vectors passed")

from quotes import cost_gate, decode_reimbursement
U=10**18
p=2000*10**9
for v in (54*U-1,54*U,54*U+1):
    assert cost_gate(p,300*U,v,v)==(v>=54*U)
assert not cost_gate(p,300*U,20*U,300*U)
assert not cost_gate(p,300*U,300*U,20*U)
for fee in (20,50,100):
    assert pol_output(100,[(100*D,100*D,fee)])==quote(100*D,100*D,fee,100)[1]
topic=next(r.split()[0] for r in Path('docs/abi/events.tsv').read_text().splitlines()
           if '\tReimbursed(' in r)
for sent in (0,1):
    data='0x'+''.join(f'{x:064x}' for x in [800000,440000,440000*p,sent*440000*p,sent,300*U-sent*440000*p])
    assert decode_reimbursement([topic,'0x'+'01'*32,'0x'+'00'*31+'01'],data,p)['sent']==bool(sent)
print("Draft 9 cost, tier and reimbursement vectors passed")
from quotes import non_core_gates
for d in (-1, 0, 1):
    for i, threshold in enumerate([300, 300, 2000]):
        values = [300*U, 300*U, 2000*U]
        values[i] = threshold*U+d
        assert all(non_core_gates(*values)) == (d >= 0)
print("R2 independent eligibility and output vectors passed")
