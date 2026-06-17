# Agent Deal Room — Demo Script

Terminal-based verification workflow using two wallets: **Poster** and **Worker**.

## Setup

```bash
# Atlantic testnet
export PRIVATE_KEY=0x<POSTER_KEY>
export RPC_URL=https://atlantic.dplabs-internal.com
export DEAL_ROOM=<your_deployed_address>

# Or local Anvil for rehearsal:
# anvil --port 8545
# forge script script/DeployAgentDealRoom.s.sol:DeployAgentDealRoom --rpc-url http://127.0.0.1:8545 --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 --broadcast
# export DEAL_ROOM=0x5FbDB2315678afecb367f032d93F642f64180aa3
```

Worker key (separate terminal session): `export PRIVATE_KEY=0x<WORKER_KEY>`

---

## Natural Language Prompts (for AI agent demo)

Use these in Claude Code / Cursor with the skill loaded:

### 1. Post bounty (Poster wallet)

```
Post a 0.05 PHRS bounty on Pharos using agent-deal-room at contract <DEAL_ROOM>.
Task: Analyze wallet 0x742d35Cc6634C0532925a3b844Bc9e7595f0bEb and produce a risk report.
Deadline: 24 hours from now.
```

### 2. Submit bid (Worker wallet)

```
Submit a bid on bounty 0 for 0.04 PHRS with 300 second ETA.
Capability tags: wallet-analysis, pharos-skill-engine.
Contract: <DEAL_ROOM> on Atlantic testnet.
```

### 3. Accept bid (Poster wallet)

```
Accept bid index 0 on bounty 0 at deal room <DEAL_ROOM>.
```

### 4. Submit delivery (Worker wallet)

```
Submit delivery for bounty 0 with hash of "delivery:sample-risk-report-v1".
Contract: <DEAL_ROOM>.
```

### 5. Release payment (Poster wallet)

```
Release payment for bounty 0 at deal room <DEAL_ROOM>.
```

### 6. Check reputation

```
Show on-chain reputation stats for worker <WORKER_ADDRESS> on deal room <DEAL_ROOM>.
```

---

## One-Command Smoke Test (local)

```powershell
# Terminal 1: anvil --port 8545
# Terminal 2:
$env:Path = "$env:USERPROFILE\.foundry\bin;$env:Path"
forge script script/DeployAgentDealRoom.s.sol:DeployAgentDealRoom --rpc-url http://127.0.0.1:8545 --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 --broadcast
powershell -ExecutionPolicy Bypass -File scripts/smoke-lifecycle.ps1
```

## One-Command Smoke Test (Atlantic)

```powershell
.\scripts\setup-wallets.ps1
.\scripts\smoke-lifecycle.ps1
```

Expected output ends with `=== SMOKE TEST PASSED ===` and worker stats `1, 0, 40000000000000000`.

---

## DoraHacks Submission Checklist

- [x] Public GitHub repo URL
- [x] Atlantic testnet contract address in README
- [x] Verified contract on https://atlantic.pharosscan.xyz/
- [x] Submit BUIDL at https://dorahacks.io/hackathon/pharos-phase1/
