// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import { FocusStaking } from "../src/FocusStaking.sol";
import { ERC1967Proxy } from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import { Script } from "forge-std/Script.sol";
import { console } from "forge-std/console.sol";

/// @title DeployFocusStaking
/// @notice Deployment script for FocusStaking contract using UUPS proxy pattern
contract DeployFocusStaking is Script {
    // Custom errors for deployment verification
    error DeploymentFailed();

    /// @notice Main deployment function
    /// @return proxy The deployed ERC1967Proxy contract instance pointing to FocusStaking implementation
    /// @dev Deploys implementation, then proxy with initialization
    ///      Requires PRIVATE_KEY environment variable
    ///      Run with: forge script script/DeployFocusStaking.s.sol --rpc-url $CELO_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast
    function run() public returns (ERC1967Proxy proxy) {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        // Deploy implementation contract
        FocusStaking implementation = new FocusStaking();

        // Prepare initialization data
        address stakingProtocol = address(0);
        address communityPool = address(0);
        bytes memory initData = abi.encodeWithSelector(
            FocusStaking.initialize.selector,
            stakingProtocol,
            communityPool
        );

        // Deploy proxy
        proxy = new ERC1967Proxy(address(implementation), initData);

        vm.stopBroadcast();

        // Log deployment information
        console.log("FocusStaking implementation deployed to:", address(implementation));
        console.log("FocusStaking proxy deployed to:", address(proxy));
        console.log("Staking Protocol:", stakingProtocol);
        console.log("Community Pool:", communityPool);

        // Verify deployment was successful
        if (address(proxy) == address(0)) revert DeploymentFailed();

        console.log("Deployment verification completed successfully!");
    }
}