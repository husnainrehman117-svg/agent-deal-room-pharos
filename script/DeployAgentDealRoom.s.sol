// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {AgentDealRoom} from "../src/AgentDealRoom.sol";

contract DeployAgentDealRoom is Script {
    function run() external {
        vm.startBroadcast();
        AgentDealRoom dealRoom = new AgentDealRoom();
        vm.stopBroadcast();

        console.log("=== Deploy Result ===");
        console.log("AgentDealRoom address:", address(dealRoom));
        console.log("Deployer:", msg.sender);
    }
}
