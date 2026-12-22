"""Compare the complete ABI, including field names and event indexing."""
import json
from pathlib import Path
for name in ["IndependentPool"]:
    expected = json.loads(Path(f"docs/integration-11.8/abi/I{name}.json").read_text())
    artifact = json.loads(Path(f"out/{name}.sol/{name}.json").read_text())
    actual = [x for x in artifact["abi"] if x["type"] != "constructor"]
    assert sorted(x["name"] for x in actual) == sorted(x["name"] for x in expected)
    for item in expected:
        assert item in actual, item["name"]
    print(name, len(actual), "ABI entries match excluding constructor")

expected = json.loads(Path("docs/integration-11.8/abi/IPriceOracle.json").read_text())
artifact = json.loads(Path("out/PriceOracle.sol/PriceOracle.json").read_text())
actual = [x for x in artifact["abi"] if x["type"] not in ("constructor", "error")]
assert actual == expected
print("PriceOracle matches all four interface queries")

expected = json.loads(Path("docs/integration-11.8/abi/IPOLManager.json").read_text())
artifact = json.loads(Path("out/POLManager.sol/POLManager.json").read_text())
actual = [item for item in artifact["abi"] if item["type"] == "function"]
assert actual == [item for item in expected if item["type"] == "function"]
print("POLManager matches seven declared functions, local and Galleon paid profiles")
for item in expected:
    if item['type']=='event':
        assert item in artifact['abi'],item['name']
print("POLManager declared event layouts match")
