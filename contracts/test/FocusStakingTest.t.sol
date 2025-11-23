// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {FocusStaking} from "../src/FocusStaking.sol";

contract FocusStakingTest is Test {
    FocusStaking focusStaking;
    address owner = address(1);
    address bot = address(2);
    address user1 = address(3);
    address user2 = address(4);
    address user3 = address(5);
    address stakingProtocol = address(6);
    address communityPool = address(7);

    uint256 stakeAmount = 1 ether;
    uint256 maxSize = 3;
    uint256 sessionDuration = 1 hours;
    uint256 maxInactivity = 5 minutes;

    function setUp() public {
        vm.startPrank(owner);
        focusStaking = new FocusStaking();
        focusStaking.initialize(stakingProtocol, communityPool);
        focusStaking.setBot(bot);
        vm.stopPrank();
    }

    function testCreateGroup() public {
        vm.prank(user1);
        uint256 groupId = focusStaking.createGroup(
            FocusStaking.TokenType.NATIVE,
            address(0),
            stakeAmount,
            maxSize,
            sessionDuration,
            maxInactivity
        );

        (
            uint256 id,
            FocusStaking.TokenType tokenType,
            address tokenAddr,
            uint256 stakeAmt,
            uint256 maxSz,
            uint256 sessDur,
            uint256 maxInact,
            bool started,
            bool finalized,
            uint256 startTs,
            uint256 totalColl,
            uint256 totalComp,
            uint256 joinedCount,
            address creator
        ) = focusStaking.getGroupSummary(groupId);

        assertEq(id, groupId);
        assert(tokenType == FocusStaking.TokenType.NATIVE);
        assertEq(tokenAddr, address(0));
        assertEq(stakeAmt, stakeAmount);
        assertEq(maxSz, maxSize);
        assertEq(sessDur, sessionDuration);
        assertEq(maxInact, maxInactivity);
        assert(!started);
        assert(!finalized);
        assertEq(startTs, 0);
        assertEq(totalColl, 0);
        assertEq(totalComp, 0);
        assertEq(joinedCount, 0);
        assertEq(creator, user1);
    }

    function testJoinGroup() public {
        vm.prank(user1);
        uint256 groupId = focusStaking.createGroup(
            FocusStaking.TokenType.NATIVE,
            address(0),
            stakeAmount,
            maxSize,
            sessionDuration,
            maxInactivity
        );

        vm.deal(user2, 2 ether);
        vm.prank(user2);
        focusStaking.joinGroup{value: stakeAmount}(groupId);

        vm.deal(user3, 2 ether);
        vm.prank(user3);
        focusStaking.joinGroup{value: stakeAmount}(groupId);

        (
            ,
            ,
            ,
            ,
            ,
            ,
            ,
            ,
            ,
            ,
            uint256 totalColl,
            ,
            uint256 joinedCount,
        ) = focusStaking.getGroupSummary(groupId);

        assertEq(totalColl, stakeAmount * 2);
        assertEq(joinedCount, 2);
    }

    function testStartSession() public {
        uint256 groupId = _createAndJoinGroup();

        vm.prank(user1);
        focusStaking.startSession(groupId);

        (
            ,
            ,
            ,
            ,
            ,
            ,
            ,
            bool started,
            ,
            uint256 startTs,
            ,
            ,
            ,
        ) = focusStaking.getGroupSummary(groupId);

        assert(started);
        assertEq(startTs, block.timestamp);
    }

    function testUserPing() public {
        uint256 groupId = _createJoinAndStartGroup();

        vm.prank(user2);
        focusStaking.userPing(groupId);

        assertEq(focusStaking.lastAlive(groupId, user2), block.timestamp);
    }

    function testMarkAFK() public {
        uint256 groupId = _createJoinAndStartGroup();

        vm.prank(bot);
        focusStaking.markAFK(groupId, user2);

        (, , FocusStaking.ParticipantStatus status, ) = focusStaking.getParticipant(groupId, 0);
        assertEq(uint256(status), uint256(FocusStaking.ParticipantStatus.FAILED));
    }

    function testSuccessfulCompletion() public {
        uint256 groupId = _createJoinAndStartGroup();

        // Users ping to stay alive
        vm.prank(user2);
        focusStaking.userPing(groupId);
        vm.prank(user3);
        focusStaking.userPing(groupId);

        // Mark all as completed
        vm.prank(user2);
        focusStaking.markCompleted(groupId);
        vm.prank(user3);
        focusStaking.markCompleted(groupId);

        // Warp to end of session
        vm.warp(block.timestamp + sessionDuration + 1);

        // Finalize
        focusStaking.finalizeGroup(groupId);

        // Check finalization
        (
            ,
            ,
            ,
            ,
            ,
            ,
            ,
            ,
            bool finalized,
            ,
            uint256 totalColl,
            uint256 totalComp,
            ,
        ) = focusStaking.getGroupSummary(groupId);

        assert(finalized);
        assertEq(totalColl, stakeAmount * 2);
        assertEq(totalComp, 2);

        // Withdraw
        uint256 balanceBefore = user2.balance;
        vm.prank(user2);
        focusStaking.withdraw(groupId);
        uint256 balanceAfter = user2.balance;
        assertEq(balanceAfter - balanceBefore, stakeAmount); // No bonus since no dropouts

        balanceBefore = user3.balance;
        vm.prank(user3);
        focusStaking.withdraw(groupId);
        balanceAfter = user3.balance;
        assertEq(balanceAfter - balanceBefore, stakeAmount);
    }

    function testWithDropouts() public {
        uint256 groupId = _createJoinAndStartGroup();

        // Users ping to stay alive
        vm.prank(user2);
        focusStaking.userPing(groupId);
        vm.prank(user3);
        focusStaking.userPing(groupId);

        // Mark user3 as AFK
        vm.prank(bot);
        focusStaking.markAFK(groupId, user3);

        // Mark user2 as completed
        vm.prank(user2);
        focusStaking.markCompleted(groupId);

        // Warp to end of session
        vm.warp(block.timestamp + sessionDuration + 1);

        // Finalize
        focusStaking.finalizeGroup(groupId);

        // Check finalization
        (
            ,
            ,
            ,
            ,
            ,
            ,
            ,
            ,
            bool finalized,
            ,
            uint256 totalColl,
            uint256 totalComp,
            ,
        ) = focusStaking.getGroupSummary(groupId);

        assert(finalized);
        assertEq(totalColl, stakeAmount * 2);
        assertEq(totalComp, 1);

        // Withdraw - user2 should get bonus
        uint256 balanceBefore = user2.balance;
        vm.prank(user2);
        focusStaking.withdraw(groupId);
        uint256 balanceAfter = user2.balance;
        assertEq(balanceAfter - balanceBefore, stakeAmount + stakeAmount); // stake + bonus

        // user3 should get 0
        balanceBefore = user3.balance;
        vm.prank(user3);
        focusStaking.withdraw(groupId);
        balanceAfter = user3.balance;
        assertEq(balanceAfter - balanceBefore, 0);
    }

    // Helper functions
    function _createAndJoinGroup() internal returns (uint256) {
        vm.prank(user1);
        uint256 groupId = focusStaking.createGroup(
            FocusStaking.TokenType.NATIVE,
            address(0),
            stakeAmount,
            maxSize,
            sessionDuration,
            maxInactivity
        );

        vm.deal(user2, 2 ether);
        vm.prank(user2);
        focusStaking.joinGroup{value: stakeAmount}(groupId);

        vm.deal(user3, 2 ether);
        vm.prank(user3);
        focusStaking.joinGroup{value: stakeAmount}(groupId);

        return groupId;
    }

    function _createJoinAndStartGroup() internal returns (uint256) {
        uint256 groupId = _createAndJoinGroup();

        vm.prank(user1);
        focusStaking.startSession(groupId);

        return groupId;
    }
}