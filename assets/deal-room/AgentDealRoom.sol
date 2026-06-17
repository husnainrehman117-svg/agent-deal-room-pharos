// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title AgentDealRoom — On-chain bounty, bid, escrow, and reputation for AI agents
/// @notice Native PHRS escrow for agent-to-agent task coordination on Pharos
contract AgentDealRoom {
    enum BountyStatus {
        Open,
        Bidding,
        Active,
        Delivered,
        Completed,
        Cancelled,
        Refunded
    }

    struct Bounty {
        address poster;
        uint256 budget;
        uint256 deadline;
        bytes32 descriptionHash;
        BountyStatus status;
        address acceptedWorker;
        bytes32 deliveryHash;
        uint256 acceptedBidIndex;
        uint256 escrow;
    }

    struct Bid {
        address bidder;
        uint256 price;
        uint256 eta;
        bytes32 capabilityHash;
    }

    struct AgentStats {
        uint256 completed;
        uint256 failed;
        uint256 totalEarned;
    }

    uint256 public bountyCount;

    mapping(uint256 => Bounty) public bounties;
    mapping(uint256 => Bid[]) internal bids;
    mapping(address => AgentStats) public agentStats;

    // Custom ReentrancyGuard
    uint8 private _unlocked = 1;
    modifier nonReentrant() {
        require(_unlocked == 1, "REENTRANCY_GUARD");
        _unlocked = 0;
        _;
        _unlocked = 1;
    }

    event BountyPosted(
        uint256 indexed bountyId,
        address indexed poster,
        uint256 budget,
        uint256 deadline,
        bytes32 descriptionHash
    );
    event BidSubmitted(
        uint256 indexed bountyId,
        uint256 indexed bidIndex,
        address indexed bidder,
        uint256 price,
        uint256 eta,
        bytes32 capabilityHash
    );
    event BidAccepted(
        uint256 indexed bountyId,
        uint256 indexed bidIndex,
        address indexed worker,
        uint256 price
    );
    event DeliverySubmitted(uint256 indexed bountyId, address indexed worker, bytes32 deliveryHash);
    event PaymentReleased(
        uint256 indexed bountyId,
        address indexed worker,
        uint256 amount
    );
    event BountyCancelled(uint256 indexed bountyId, address indexed poster, uint256 refundAmount);
    event BountyRefunded(uint256 indexed bountyId, address indexed poster, uint256 refundAmount);

    function postBounty(bytes32 descriptionHash, uint256 deadline) external payable returns (uint256 bountyId) {
        require(msg.value > 0, "Must send PHRS");
        require(deadline > block.timestamp, "Deadline must be future");

        bountyId = bountyCount;
        bountyCount++;

        bounties[bountyId] = Bounty({
            poster: msg.sender,
            budget: msg.value,
            deadline: deadline,
            descriptionHash: descriptionHash,
            status: BountyStatus.Open,
            acceptedWorker: address(0),
            deliveryHash: bytes32(0),
            acceptedBidIndex: type(uint256).max,
            escrow: msg.value
        });

        emit BountyPosted(bountyId, msg.sender, msg.value, deadline, descriptionHash);
    }

    function submitBid(
        uint256 bountyId,
        uint256 price,
        uint256 eta,
        bytes32 capabilityHash
    ) external returns (uint256 bidIndex) {
        Bounty storage bounty = bounties[bountyId];
        require(bounty.poster != address(0), "Bounty not found");
        require(
            bounty.status == BountyStatus.Open || bounty.status == BountyStatus.Bidding,
            "Bounty closed"
        );
        require(block.timestamp < bounty.deadline, "Deadline passed");
        require(price <= bounty.budget, "Bid exceeds budget");
        require(price > 0, "Bid must be positive");
        require(msg.sender != bounty.poster, "Poster cannot bid");

        if (bounty.status == BountyStatus.Open) {
            bounty.status = BountyStatus.Bidding;
        }

        bidIndex = bids[bountyId].length;
        bids[bountyId].push(
            Bid({bidder: msg.sender, price: price, eta: eta, capabilityHash: capabilityHash})
        );

        emit BidSubmitted(bountyId, bidIndex, msg.sender, price, eta, capabilityHash);
    }

    function acceptBid(uint256 bountyId, uint256 bidIndex) external {
        Bounty storage bounty = bounties[bountyId];
        require(msg.sender == bounty.poster, "Not poster");
        require(
            bounty.status == BountyStatus.Open || bounty.status == BountyStatus.Bidding,
            "Bounty closed"
        );
        require(bidIndex < bids[bountyId].length, "Invalid bid index");

        Bid storage bid = bids[bountyId][bidIndex];
        require(bid.bidder != address(0), "Invalid bid");

        bounty.status = BountyStatus.Active;
        bounty.acceptedWorker = bid.bidder;
        bounty.acceptedBidIndex = bidIndex;

        emit BidAccepted(bountyId, bidIndex, bid.bidder, bid.price);
    }

    function submitDelivery(uint256 bountyId, bytes32 deliveryHash) external {
        Bounty storage bounty = bounties[bountyId];
        require(msg.sender == bounty.acceptedWorker, "Not worker");
        require(bounty.status == BountyStatus.Active, "Still in progress");
        require(deliveryHash != bytes32(0), "Invalid delivery hash");

        bounty.deliveryHash = deliveryHash;
        bounty.status = BountyStatus.Delivered;

        emit DeliverySubmitted(bountyId, msg.sender, deliveryHash);
    }

    function releasePayment(uint256 bountyId) external nonReentrant {
        Bounty storage bounty = bounties[bountyId];
        require(msg.sender == bounty.poster, "Not poster");
        require(bounty.status == BountyStatus.Delivered, "Not delivered");

        uint256 bidIndex = bounty.acceptedBidIndex;
        require(bidIndex < bids[bountyId].length, "Invalid bid index");

        Bid storage bid = bids[bountyId][bidIndex];
        uint256 payout = bid.price;
        uint256 remainingEscrow = bounty.escrow;
        require(remainingEscrow >= payout, "Insufficient escrow");

        bounty.status = BountyStatus.Completed;
        bounty.escrow = 0;

        AgentStats storage stats = agentStats[bid.bidder];
        stats.completed += 1;
        stats.totalEarned += payout;

        (bool success, ) = payable(bid.bidder).call{value: payout}("");
        require(success, "Transfer failed");

        uint256 remainder = remainingEscrow - payout;
        if (remainder > 0) {
            (bool refundSuccess, ) = payable(bounty.poster).call{value: remainder}("");
            require(refundSuccess, "Refund failed");
        }

        emit PaymentReleased(bountyId, bid.bidder, payout);
    }

    function cancelBounty(uint256 bountyId) external nonReentrant {
        Bounty storage bounty = bounties[bountyId];
        require(msg.sender == bounty.poster, "Not poster");
        require(
            bounty.status == BountyStatus.Open || bounty.status == BountyStatus.Bidding,
            "Bounty closed"
        );
        require(bounty.acceptedWorker == address(0), "Bid already accepted");

        uint256 refundAmount = bounty.escrow;
        require(refundAmount > 0, "Nothing to refund");
        bounty.status = BountyStatus.Cancelled;
        bounty.escrow = 0;

        (bool success, ) = payable(bounty.poster).call{value: refundAmount}("");
        require(success, "Refund failed");

        emit BountyCancelled(bountyId, bounty.poster, refundAmount);
    }

    function refundOnTimeout(uint256 bountyId) external nonReentrant {
        Bounty storage bounty = bounties[bountyId];
        require(bounty.poster != address(0), "Bounty not found");
        require(block.timestamp >= bounty.deadline, "Deadline not reached");
        require(
            bounty.status == BountyStatus.Open
                || bounty.status == BountyStatus.Bidding
                || bounty.status == BountyStatus.Active,
            "Bounty closed"
        );

        uint256 refundAmount = bounty.escrow;
        require(refundAmount > 0, "Nothing to refund");

        if (bounty.acceptedWorker != address(0) && bounty.deliveryHash == bytes32(0)) {
            agentStats[bounty.acceptedWorker].failed += 1;
        }

        bounty.status = BountyStatus.Refunded;
        bounty.escrow = 0;

        (bool success, ) = payable(bounty.poster).call{value: refundAmount}("");
        require(success, "Refund failed");

        emit BountyRefunded(bountyId, bounty.poster, refundAmount);
    }

    function getBounty(uint256 bountyId) external view returns (Bounty memory bounty, uint256 bidCount) {
        bounty = bounties[bountyId];
        bidCount = bids[bountyId].length;
    }

    function getBid(uint256 bountyId, uint256 bidIndex)
        external
        view
        returns (address bidder, uint256 price, uint256 eta, bytes32 capabilityHash)
    {
        require(bidIndex < bids[bountyId].length, "Invalid bid index");
        Bid storage bid = bids[bountyId][bidIndex];
        return (bid.bidder, bid.price, bid.eta, bid.capabilityHash);
    }

    function getAgentStats(address agent)
        external
        view
        returns (uint256 completed, uint256 failed, uint256 totalEarned)
    {
        AgentStats storage stats = agentStats[agent];
        return (stats.completed, stats.failed, stats.totalEarned);
    }

    function getBidCount(uint256 bountyId) external view returns (uint256) {
        return bids[bountyId].length;
    }
}
