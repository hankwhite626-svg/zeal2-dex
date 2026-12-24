# Building and testing

Use Linux x86-64, Node 22.22.1, npm, Python 3, bash, curl and sha256sum. The bootstrap step obtains pinned dependencies and the native Solidity 0.8.30 compiler. Review package-lock.json and tools.sha256 first. No RPC or wallet is required.

```bash
./scripts/bootstrap
./scripts/check
```

After provisioning, check runs offline. It verifies compiler and fixture hashes, ABI documents, Python quote and posting vectors, compilation, implementation interfaces and Forge tests. The compiler uses Cancun, viaIR, optimizer runs 1 and no bytecode metadata hash. Keep the original limits. Inspect constructor encodings before using any size report. The data contract returns a constructed runtime.

```bash
python3 -B sdk/check.py
node scripts/abi.mjs
node_modules/@foundry-rs/forge-linux-amd64/bin/forge test --offline --match-contract R4CreationTest -vv
```

Use sdk/quotes.py with integer base units, tick reserves and basis points. A quote cannot authorize settlement. The reimbursement decoder checks the network and prior transaction usage. Pin all upstream data to a canonical block and check the emitting contract separately. The Python code has no signing or deployment role.

Gas-report mode may isolate top-level calls. It changes transient storage and effective price in the test environment. Retain ordinary and instrumented results separately. See [validation](validation.md).
