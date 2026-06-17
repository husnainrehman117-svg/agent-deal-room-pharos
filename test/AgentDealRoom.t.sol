// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {AgentDealRoom} from "../src/AgentDealRoom.sol";

contract AgentDealRoomTest is Test {
    AgentDealRoom internal dealRoom;
    address internal poster = address(0x1);
    address internal worker = address(0x2);

    function setUp() public {
        dealRoom = new AgentDealRoom();
        vm.deal(poster, 10 ether);
        vm.deal(worker, 1 ether);
    }

    function test_fullLifecycle() public {
        bytes32 descHash = keccak256("Analyze wallet risk");
        uint256 deadline = block.timestamp + 1 days;

        vm.prank(poster);
        uint256 bountyId = dealRoom.postBounty{value: 0.05 ether}(descHash, deadline);

        bytes32 capHash = keccak256("wallet-analysis");
        vm.prank(worker);
        uint256 bidIndex = dealRoom.submitBid(bountyId, 0.04 ether, 300, capHash);

        vm.prank(poster);
        dealRoom.acceptBid(bountyId, bidIndex);

        bytes32 deliveryHash = keccak256("report-content");
        vm.prank(worker);
        dealRoom.submitDelivery(bountyId, deliveryHash);

        uint256 workerBefore = worker.balance;
        vm.prank(poster);
        dealRoom.releasePayment(bountyId);

        assertEq(worker.balance, workerBefore + 0.04 ether);
        (uint256 completed, uint256 failed, uint256 earned) = dealRoom.getAgentStats(worker);
        assertEq(completed, 1);
        assertEq(failed, 0);
        assertEq(earned, 0.04 ether);
    }

    function test_cancelBounty() public {
        bytes32 descHash = keccak256("cancel me");
        uint256 deadline = block.timestamp + 1 days;

        vm.prank(poster);
        uint256 bountyId = dealRoom.postBounty{value: 0.1 ether}(descHash, deadline);

        uint256 before = poster.balance;
        vm.prank(poster);
        dealRoom.cancelBounty(bountyId);

        assertEq(poster.balance, before + 0.1 ether);
    }

    function test_refundOnTimeout() public {
        bytes32 descHash = keccak256("timeout");
        uint256 deadline = block.timestamp + 1 hours;

        vm.prank(poster);
        uint256 bountyId = dealRoom.postBounty{value: 0.1 ether}(descHash, deadline);

        vm.warp(block.timestamp + 2 hours);
        uint256 before = poster.balance;
        dealRoom.refundOnTimeout(bountyId);
        assertEq(poster.balance, before + 0.1 ether);
    }

    function test_escrowIsolation() public {
        // Two poster addresses
        address poster2 = address(0x3);
        vm.deal(poster2, 10 ether);

        bytes32 desc1 = keccak256("Bounty 1");
        bytes32 desc2 = keccak256("Bounty 2");

        // Poster 1 posts Bounty 1 with 1 ether budget
        vm.prank(poster);
        uint256 b1 = dealRoom.postBounty{value: 1 ether}(desc1, block.timestamp + 1 days);

        // Poster 2 posts Bounty 2 with 2 ether budget
        vm.prank(poster2);
        uint256 b2 = dealRoom.postBounty{value: 2 ether}(desc2, block.timestamp + 1 days);

        // Let's settle Bounty 1 completely
        // Worker submits bid of 0.8 ether for Bounty 1
        vm.prank(worker);
        uint256 bidIdx = dealRoom.submitBid(b1, 0.8 ether, 300, keccak256("cap"));

        // Poster 1 accepts
        vm.prank(poster);
        dealRoom.acceptBid(b1, bidIdx);

        // Worker delivers
        vm.prank(worker);
        dealRoom.submitDelivery(b1, keccak256("deliv"));

        // Release payment. Settle b1.
        uint256 workerBefore = worker.balance;
        uint256 posterBefore = poster.balance;

        vm.prank(poster);
        dealRoom.releasePayment(b1);

        // Worker should get 0.8 ether, Poster 1 should get 0.2 ether remainder
        assertEq(worker.balance, workerBefore + 0.8 ether);
        assertEq(poster.balance, posterBefore + 0.2 ether);

        // Verify Bounty 2 is completely untouched
        (AgentDealRoom.Bounty memory bounty2,) = dealRoom.getBounty(b2);
        assertEq(bounty2.escrow, 2 ether);
        assertEq(address(dealRoom).balance, 2 ether);
    }

    function test_submitDelivery_reverts_notWorker() public {
        bytes32 descHash = keccak256("desc");
        uint256 deadline = block.timestamp + 1 days;

        vm.prank(poster);
        uint256 bountyId = dealRoom.postBounty{value: 0.1 ether}(descHash, deadline);

        vm.prank(worker);
        uint256 bidIdx = dealRoom.submitBid(bountyId, 0.08 ether, 300, keccak256("cap"));

        vm.prank(poster);
        dealRoom.acceptBid(bountyId, bidIdx);

        // Random address calls submitDelivery
        address attacker = address(0x99);
        vm.prank(attacker);
        vm.expectRevert("Not worker");
        dealRoom.submitDelivery(bountyId, keccak256("delivery"));
    }

    function test_submitBid_reverts_bidExceedsBudget() public {
        vm.prank(poster);
        uint256 bountyId = dealRoom.postBounty{value: 0.1 ether}(keccak256("desc"), block.timestamp + 1 days);

        vm.prank(worker);
        vm.expectRevert("Bid exceeds budget");
        dealRoom.submitBid(bountyId, 0.11 ether, 300, keccak256("cap"));
    }

    function test_submitBid_reverts_bidMustBePositive() public {
        vm.prank(poster);
        uint256 bountyId = dealRoom.postBounty{value: 0.1 ether}(keccak256("desc"), block.timestamp + 1 days);

        vm.prank(worker);
        vm.expectRevert("Bid must be positive");
        dealRoom.submitBid(bountyId, 0, 300, keccak256("cap"));
    }

    function test_submitBid_reverts_deadlinePassed() public {
        vm.prank(poster);
        uint256 bountyId = dealRoom.postBounty{value: 0.1 ether}(keccak256("desc"), block.timestamp + 1 hours);

        vm.warp(block.timestamp + 2 hours);

        vm.prank(worker);
        vm.expectRevert("Deadline passed");
        dealRoom.submitBid(bountyId, 0.05 ether, 300, keccak256("cap"));
    }

    function test_submitBid_reverts_posterCannotBid() public {
        vm.prank(poster);
        uint256 bountyId = dealRoom.postBounty{value: 0.1 ether}(keccak256("desc"), block.timestamp + 1 days);

        vm.prank(poster);
        vm.expectRevert("Poster cannot bid");
        dealRoom.submitBid(bountyId, 0.05 ether, 300, keccak256("cap"));
    }

    function test_submitDelivery_reverts_invalidDeliveryHash() public {
        vm.prank(poster);
        uint256 bountyId = dealRoom.postBounty{value: 0.1 ether}(keccak256("desc"), block.timestamp + 1 days);

        vm.prank(worker);
        uint256 bidIdx = dealRoom.submitBid(bountyId, 0.05 ether, 300, keccak256("cap"));

        vm.prank(poster);
        dealRoom.acceptBid(bountyId, bidIdx);

        vm.prank(worker);
        vm.expectRevert("Invalid delivery hash");
        dealRoom.submitDelivery(bountyId, bytes32(0));
    }

    function test_acceptBid_reverts_invalidBidIndex() public {
        vm.prank(poster);
        uint256 bountyId = dealRoom.postBounty{value: 0.1 ether}(keccak256("desc"), block.timestamp + 1 days);

        vm.prank(poster);
        vm.expectRevert("Invalid bid index");
        dealRoom.acceptBid(bountyId, 0);
    }

    function test_refundOnTimeout_reverts_deadlineNotReached() public {
        vm.prank(poster);
        uint256 bountyId = dealRoom.postBounty{value: 0.1 ether}(keccak256("desc"), block.timestamp + 1 days);

        vm.expectRevert("Deadline not reached");
        dealRoom.refundOnTimeout(bountyId);
    }

    function test_refundOnTimeout_workerFailedCount() public {
        vm.prank(poster);
        uint256 bountyId = dealRoom.postBounty{value: 0.1 ether}(keccak256("desc"), block.timestamp + 1 days);

        vm.prank(worker);
        uint256 bidIdx = dealRoom.submitBid(bountyId, 0.05 ether, 300, keccak256("cap"));

        vm.prank(poster);
        dealRoom.acceptBid(bountyId, bidIdx);

        // warp past deadline without delivery
        vm.warp(block.timestamp + 2 days);

        dealRoom.refundOnTimeout(bountyId);

        (, uint256 failed,) = dealRoom.getAgentStats(worker);
        assertEq(failed, 1);
    }
}
