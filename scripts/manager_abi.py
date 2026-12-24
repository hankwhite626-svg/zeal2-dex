"""Check each Draft 9 manager selector, its full ABI, and its tracked status."""
import csv
import json
from pathlib import Path

abi = Path("docs/abi")
expected = json.loads((abi / "IPoolManager.json").read_text())
artifact = json.loads(Path("out/PoolManager.sol/PoolManager.json").read_text())
actual = artifact["abi"]
methods = artifact["methodIdentifiers"]
rows = [r for r in csv.DictReader((abi / "selectors.tsv").read_text().splitlines(), delimiter="\t")
        if r["Contract"] == "IPoolManager"]
assert len(rows) == 21
assert len([v for v in actual if v["type"] == "constructor"]) == 1
assert [v for v in actual if v["type"] == "receive"] == [{"type": "receive", "stateMutability": "payable"}]
assert all(v in expected for v in actual if v["type"] not in ("constructor", "receive"))
assert all(v in actual for v in expected if v["type"] != "function")
assert set(methods) <= {r["Signature"] for r in rows}
notes = {
    "settle": "Bound one-use callback. No payer or gas field.",
    "commitIncome": "One-use ticket, bound runtime and three independent opening caps.",
    "startPublic": "Bound POLManager only. Fresh public snapshot.",
    "refill": "Direct native refills only. No payment or swap.",
    "activate": "Local launch, rollback and retry. Real peer and marker rehearsals.",
    "claimUI": "Pay whole units, retain UI ticks and attempt optional work.",
    "fundPool": "Bound sender, operation, amounts and one consumption.",
    "protocolConfig": "15 outputs. Local and Galleon profiles with shared conversion clock.",
    "gasReserve": "Free and target native reserve.",
    "neighbor": "Registered pool IDs or the non-core income asset index.",
    "availableIncome": "Opening income excluding current swap fees.",
    "custody": "Physical balance, assigned ticks, surplus and coverage.",
    "poolAddress": "One registered address per key.",
    "poolId": "Canonical sorted assets and validated fee.",
    "unbatched": "Fee income less successful commitments and refills.",
    "uiCredit": "Per beneficiary and input asset.",
}
for name in ["seedPool", "addLiquidity", "removeLiquidity", "swapExactIn", "swapExactOut"]:
    notes[name] = "Single-pool caller-funded requests."
notes["seedPool"] = "Exact principal plus 100 iKAS for a new ID. Service=true pays 50 iKAS to the eligible sender on creation only."
lines = ["# Draft 10 PoolManager function coverage", "",
         "Present means the selector and full ABI match. Functional limits remain as recorded below.",
         "The restricted payable receiver has no selector and is checked separately.", "",
         "| Function | Selector | Status | Scope |", "|---|---|---|---|"]
for row in rows:
    sig = row["Signature"]
    name = sig.split("(")[0]
    present = sig in methods
    assert present == (name in notes), name
    if present:
        assert "0x" + methods[sig] == row["Selector"]
        assert next(v for v in expected if v.get("name") == name and v["type"] == "function") in actual
        status = "Present"
        scope = notes[name]
    else:
        status = "Absent"
        scope = "11.8 POL integration"
    lines.append(f'| {name} | {row["Selector"]} | {status} | {scope} |')
doc = Path("docs/manager-abi.md")
if __import__("sys").argv[1:] == ["--write"]:
    doc.write_text("\n".join(lines) + "\n")
assert doc.read_text() == "\n".join(lines) + "\n"
print(f"PoolManager {len(methods)}/21 selectors present, {21-len(methods)} absent, no extra function or fallback")
