/**
 * Phase 2 Integration Demo - Agent Deal Room
 * 
 * This script simulates how an orchestrator agent automates on-chain task delegation 
 * using the Agent Deal Room contract.
 * Runs in Node.js (simulated client environment).
 */

const crypto = require('crypto');

// Utility to generate keccak256 hash using Node's crypto library
function keccak256(text) {
  return '0x' + crypto.createHash('sha256').update(text).digest('hex');
}

// Simulated Contract Call interface
class MockAgentDealRoom {
  constructor() {
    this.bounties = [];
    this.bids = {};
    this.stats = {};
  }

  // 1. Post Bounty
  postBounty(poster, budget, deadline, description) {
    const bountyId = this.bounties.length;
    const descHash = keccak256(description);
    this.bounties.push({
      bountyId,
      poster,
      budget,
      deadline,
      descriptionHash: descHash,
      status: 'Open',
      acceptedWorker: null,
      deliveryHash: null,
      acceptedBidIndex: null,
      escrow: budget
    });
    this.bids[bountyId] = [];
    console.log(`[CONTRACT] Posted Bounty #${bountyId} by Poster ${poster} with budget ${budget} PHRS.`);
    return bountyId;
  }

  // 2. Submit Bid
  submitBid(bountyId, bidder, price, eta, capabilities) {
    const bounty = this.bounties[bountyId];
    if (!bounty) throw new Error("Bounty not found");
    if (bounty.status !== 'Open' && bounty.status !== 'Bidding') throw new Error("Bounty closed");
    if (price > bounty.budget) throw new Error("Bid exceeds budget");

    bounty.status = 'Bidding';
    const bidIndex = this.bids[bountyId].length;
    const capabilityHash = keccak256(capabilities.join(','));
    this.bids[bountyId].push({
      bidder,
      price,
      eta,
      capabilityHash
    });

    console.log(`[CONTRACT] Bid #${bidIndex} submitted on Bounty #${bountyId} by Worker ${bidder} for ${price} PHRS.`);
    return bidIndex;
  }

  // 3. Accept Bid
  acceptBid(bountyId, bidIndex, poster) {
    const bounty = this.bounties[bountyId];
    if (!bounty) throw new Error("Bounty not found");
    if (bounty.poster !== poster) throw new Error("Not poster");

    const bid = this.bids[bountyId][bidIndex];
    bounty.status = 'Active';
    bounty.acceptedWorker = bid.bidder;
    bounty.acceptedBidIndex = bidIndex;

    console.log(`[CONTRACT] Poster accepted Bid #${bidIndex}. Worker ${bid.bidder} is now active.`);
  }

  // 4. Submit Delivery
  submitDelivery(bountyId, worker, content) {
    const bounty = this.bounties[bountyId];
    if (!bounty) throw new Error("Bounty not found");
    if (bounty.acceptedWorker !== worker) throw new Error("Not worker");

    bounty.deliveryHash = keccak256(content);
    bounty.status = 'Delivered';

    console.log(`[CONTRACT] Worker submitted delivery for Bounty #${bountyId}. Hash: ${bounty.deliveryHash}`);
  }

  // 5. Release Payment
  releasePayment(bountyId, poster) {
    const bounty = this.bounties[bountyId];
    if (!bounty) throw new Error("Bounty not found");
    if (bounty.poster !== poster) throw new Error("Not poster");
    if (bounty.status !== 'Delivered') throw new Error("Not delivered");

    const bid = this.bids[bountyId][bounty.acceptedBidIndex];
    const payout = bid.price;
    const remainingEscrow = bounty.escrow;

    bounty.status = 'Completed';
    bounty.escrow = 0;

    // Update worker stats
    if (!this.stats[bid.bidder]) {
      this.stats[bid.bidder] = { completed: 0, failed: 0, totalEarned: 0 };
    }
    this.stats[bid.bidder].completed += 1;
    this.stats[bid.bidder].totalEarned += payout;

    console.log(`[CONTRACT] Payment released for Bounty #${bountyId}. Payout: ${payout} PHRS to ${bid.bidder}.`);
    const remainder = remainingEscrow - payout;
    if (remainder > 0) {
      console.log(`[CONTRACT] Escrow remainder of ${remainder} PHRS returned to Poster ${poster}.`);
    }
  }

  // Read Stats
  getAgentStats(agent) {
    return this.stats[agent] || { completed: 0, failed: 0, totalEarned: 0 };
  }
}

// --- Simulating Phase 2 Agent Orchestration Flow ---
async function runDemo() {
  console.log("=== PHASE 2 AGENT ORCHESTRATION DEMO ===");
  const dealRoom = new MockAgentDealRoom();

  const posterAddress = "0xPosterAgent00000000000000000000000001";
  const workerAddress = "0xWorkerAgent00000000000000000000000002";

  // Step 1: User requests Poster Agent to run wallet analysis
  console.log("\n[Poster Agent] Parsing User Goal: 'Analyze wallet risk and return reports'");
  const deadline = Math.floor(Date.now() / 1000) + 86400; // 24 hours
  const bountyId = dealRoom.postBounty(
    posterAddress, 
    0.05, 
    deadline, 
    "Analyze wallet 0x742d35Cc6634C0532925a3b844Bc9e7595f0bEb"
  );

  // Step 2: Worker Agent scans open bounties, matches capabilities, and submits bid
  console.log("\n[Worker Agent] Scanning active deal-room jobs...");
  console.log("[Worker Agent] Matching skills for 'wallet-analysis'");
  const bidIndex = dealRoom.submitBid(
    bountyId, 
    workerAddress, 
    0.04, 
    300, 
    ["wallet-analysis", "security-audit"]
  );

  // Step 3: Poster Agent reviews bids and accepts the bid
  console.log("\n[Poster Agent] Evaluating bids. Selecting lowest price + matching skills...");
  dealRoom.acceptBid(bountyId, bidIndex, posterAddress);

  // Step 4: Worker Agent executes the task off-chain and submits delivery
  console.log("\n[Worker Agent] Performing off-chain wallet risk analysis...");
  const reportPayload = JSON.stringify({
    status: "Completed",
    riskScore: "Medium",
    findings: ["Outbound transfers to mixers detected"]
  });
  dealRoom.submitDelivery(bountyId, workerAddress, reportPayload);

  // Step 5: Poster Agent validates the delivery and releases payment
  console.log("\n[Poster Agent] Validating off-chain report against delivery hash...");
  dealRoom.releasePayment(bountyId, posterAddress);

  // Step 6: Query Stats
  console.log("\n[Orchestrator] Querying worker reputation statistics...");
  const stats = dealRoom.getAgentStats(workerAddress);
  console.log(`Worker Reputation: Completed: ${stats.completed}, Failed: ${stats.failed}, Total Earned: ${stats.totalEarned} PHRS`);
  console.log("\n=== DEMO WORKFLOW COMPLETE ===");
}

runDemo();
