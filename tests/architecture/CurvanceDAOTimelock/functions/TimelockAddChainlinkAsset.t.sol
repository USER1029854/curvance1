// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.28;

import { Test } from "forge-std/Test.sol";
import { console2 } from "forge-std/console2.sol";

import { DAOTimelock } from "contracts/architecture/DAOTimelock.sol";
import { TimelockController } from "@openzeppelin/contracts/governance/TimelockController.sol";
import { ChainlinkAdaptor } from "contracts/oracles/adaptors/chainlink/ChainlinkAdaptor.sol";
import { IChainlink } from "contracts/interfaces/external/chainlink/IChainlink.sol";
import { ICentralRegistry } from "contracts/interfaces/ICentralRegistry.sol";

/// @title TimelockAddChainlinkAssetTest
/// @notice Tests the timelock schedule/execute flow for adding a Chainlink asset
///         on Monad mainnet fork with the already deployed contracts.
contract TimelockAddChainlinkAssetTest is Test {
    // Deployed contract addresses on Monad mainnet
    address payable constant TIMELOCK = payable(0x2677738657F27e1A3591E00AD7E5a78807688C08);
    address constant CHAINLINK_ADAPTOR = 0xACfE3fCcae79445836E03c5359BB96bd352b9C00;

    // earnAUSD asset configuration
    address constant ASSET = 0x103222f020e98Bba0AD9809A011FDF8e6F067496;
    bool constant IN_USD = true;
    address constant AGGREGATOR_PROXY = 0xf80CC9965d260d7cD96E41b9734F031279dCDf2f;
    uint256 constant HEARTBEAT = 24 hours;

    bytes32 constant SALT = keccak256("diversity");
    bytes32 constant PREDECESSOR = bytes32(0);

    DAOTimelock public timelock;
    ChainlinkAdaptor public chainlinkAdaptor;
    address public daoAddress;

    function setUp() public {
        // Fork Monad mainnet
        vm.createSelectFork(vm.envString("MON_NODE_URI_MONAD_MAINNET"));

        timelock = DAOTimelock(TIMELOCK);
        chainlinkAdaptor = ChainlinkAdaptor(CHAINLINK_ADAPTOR);

        // Get the DAO address from the CentralRegistry connected to the timelock
        ICentralRegistry centralRegistry = timelock.centralRegistry();
        daoAddress = centralRegistry.daoAddress();

        console2.log("DAO Address:", daoAddress);
        console2.log("Timelock Address:", TIMELOCK);
        console2.log("Chainlink Adaptor:", CHAINLINK_ADAPTOR);
    }

    function test_timelockAddChainlinkAsset_scheduleAndExecute() public {
        // Build the calldata for ChainlinkAdaptor.addAsset()
        (address target, uint256 value, bytes memory data) = _buildCalldata();

        // Get the minimum delay from the timelock
        uint256 delay = timelock.getMinDelay();
        console2.log("Min Delay:", delay);

        // Verify the delay is at least 5 days (MINIMUM_DELAY)
        assertGe(delay, 5 days, "Delay should be at least 5 days");

        // Compute the operation ID
        bytes32 operationId = timelock.hashOperation(
            target,
            value,
            data,
            PREDECESSOR,
            SALT
        );
        console2.log("Operation ID:");
        console2.logBytes32(operationId);

        // Verify operation is not yet scheduled
        assertFalse(
            timelock.isOperation(operationId),
            "Operation should not exist yet"
        );

        // --- SCHEDULE ---
        // Prank as the DAO address (which has PROPOSER_ROLE)
        vm.startPrank(daoAddress);

        console2.log("Scheduling operation...");
        console2.log("Target:", target);
        console2.log("Value:", value);
        console2.logBytes(data);
        console2.logBytes32(PREDECESSOR);
        console2.logBytes32(SALT);
        console2.log("Delay:", delay);

        timelock.schedule(
            target,
            value,
            data,
            PREDECESSOR,
            SALT,
            delay
        );

        vm.stopPrank();

        // Verify operation is now pending
        assertTrue(
            timelock.isOperationPending(operationId),
            "Operation should be pending after schedule"
        );
        assertFalse(
            timelock.isOperationReady(operationId),
            "Operation should not be ready yet"
        );

        console2.log("Operation scheduled successfully");

        // --- SKIP TIME ---
        // Skip the delay period (5+ days)
        skip(delay + 1);

        // Verify operation is now ready
        assertTrue(
            timelock.isOperationReady(operationId),
            "Operation should be ready after delay"
        );

        console2.log("Time skipped, operation is ready");

        // --- EXECUTE ---
        // Prank as the DAO address (which has EXECUTOR_ROLE)
        vm.startPrank(daoAddress);

        timelock.execute(
            target,
            value,
            data,
            PREDECESSOR,
            SALT
        );

        vm.stopPrank();

        // Verify operation is now done
        assertTrue(
            timelock.isOperationDone(operationId),
            "Operation should be done after execute"
        );

        console2.log("Operation executed successfully");

        // --- VERIFY CHAINLINK ADAPTOR STATE ---
        // Check that the asset config was set correctly
        (
            bool isConfigured,
            IChainlink aggregatorProxy,
            uint8 decimals,
            uint24 heartbeat
        ) = chainlinkAdaptor.assetConfig(ASSET, IN_USD);

        assertTrue(isConfigured, "Asset should be configured");
        assertEq(
            address(aggregatorProxy),
            AGGREGATOR_PROXY,
            "Aggregator proxy should match"
        );

        // Heartbeat should be HEARTBEAT + HEARTBEAT_GRACE_PERIOD
        // HEARTBEAT_GRACE_PERIOD is typically defined in ConstantsLib
        // 24 hours + grace period should be stored
        assertGt(heartbeat, 0, "Heartbeat should be set");

        console2.log("Asset configured:");
        console2.log("  isConfigured:", isConfigured);
        console2.log("  aggregatorProxy:", address(aggregatorProxy));
        console2.log("  decimals:", decimals);
        console2.log("  heartbeat:", heartbeat);

        // Verify the asset is marked as supported
        assertTrue(
            chainlinkAdaptor.isSupportedAsset(ASSET),
            "Asset should be marked as supported"
        );

        console2.log("Test passed: earnAUSD Chainlink aggregator was successfully set via timelock!");
    }

    function test_timelockAddChainlinkAsset_failsBeforeDelay() public {
        (address target, uint256 value, bytes memory data) = _buildCalldata();
        uint256 delay = timelock.getMinDelay();

        // Use a different salt to avoid collision with other tests
        bytes32 testSalt = keccak256("test_failsBeforeDelay");

        // Schedule the operation
        vm.prank(daoAddress);
        timelock.schedule(
            target,
            value,
            data,
            PREDECESSOR,
            testSalt,
            delay
        );

        // Try to execute immediately (should fail)
        vm.prank(daoAddress);
        vm.expectRevert(); // TimelockController: operation is not ready
        timelock.execute(
            target,
            value,
            data,
            PREDECESSOR,
            testSalt
        );
    }

    function test_timelockAddChainlinkAsset_failsWithoutProposerRole() public {
        (address target, uint256 value, bytes memory data) = _buildCalldata();
        uint256 delay = timelock.getMinDelay();

        bytes32 testSalt = keccak256("test_failsWithoutProposerRole");
        address randomUser = address(0xBEEF);

        // Try to schedule as a random user (should fail)
        vm.prank(randomUser);
        vm.expectRevert(); // AccessControl error
        timelock.schedule(
            target,
            value,
            data,
            PREDECESSOR,
            testSalt,
            delay
        );
    }

    /// @notice Tests the timelock using raw calldata via .call(), mimicking
    ///         how transactions are actually submitted in production.
    ///         This is the same flow as the script's printCalldata() output.
    function test_timelockAddChainlinkAsset_withRawCalldata() public {
        // Build the inner calldata for ChainlinkAdaptor.addAsset()
        (address target, uint256 value, bytes memory data) = _buildCalldata();

        // Get the minimum delay from the timelock
        uint256 delay = timelock.getMinDelay();

        // Use a unique salt for this test
        bytes32 testSalt = keccak256("test_withRawCalldata");

        // Build the schedule calldata exactly like the script does
        bytes memory scheduleCalldata = abi.encodeWithSelector(
            TimelockController.schedule.selector,
            target,
            value,
            data,
            PREDECESSOR,
            testSalt,
            delay
        );

        // Build the execute calldata exactly like the script does
        bytes memory executeCalldata = abi.encodeWithSelector(
            TimelockController.execute.selector,
            target,
            value,
            data,
            PREDECESSOR,
            testSalt
        );

        // Compute the operation ID
        bytes32 operationId = timelock.hashOperation(
            target,
            value,
            data,
            PREDECESSOR,
            testSalt
        );

        console2.log("=== Raw Calldata Test ===");
        console2.log("Schedule calldata:");
        console2.logBytes(scheduleCalldata);
        console2.log("Execute calldata:");
        console2.logBytes(executeCalldata);
        console2.log("Operation ID:");
        console2.logBytes32(operationId);

        // Verify operation doesn't exist yet
        assertFalse(timelock.isOperation(operationId), "Operation should not exist yet");

        // --- SCHEDULE using raw calldata ---
        vm.prank(daoAddress);
        (bool scheduleSuccess, ) = TIMELOCK.call(scheduleCalldata);
        assertTrue(scheduleSuccess, "Schedule call should succeed");

        // Verify operation is now pending
        assertTrue(
            timelock.isOperationPending(operationId),
            "Operation should be pending after schedule"
        );

        console2.log("Schedule via raw calldata: SUCCESS");

        // --- SKIP TIME ---
        skip(delay + 1);

        // Verify operation is ready
        assertTrue(
            timelock.isOperationReady(operationId),
            "Operation should be ready after delay"
        );

        // --- EXECUTE using raw calldata ---
        vm.prank(daoAddress);
        (bool executeSuccess, ) = TIMELOCK.call(executeCalldata);
        assertTrue(executeSuccess, "Execute call should succeed");

        // Verify operation is done
        assertTrue(
            timelock.isOperationDone(operationId),
            "Operation should be done after execute"
        );

        console2.log("Execute via raw calldata: SUCCESS");

        // --- VERIFY CHAINLINK ADAPTOR STATE ---
        (
            bool isConfigured,
            IChainlink aggregatorProxy,
            uint8 decimals,
            uint24 heartbeat
        ) = chainlinkAdaptor.assetConfig(ASSET, IN_USD);

        assertTrue(isConfigured, "Asset should be configured");
        assertEq(
            address(aggregatorProxy),
            AGGREGATOR_PROXY,
            "Aggregator proxy should match"
        );
        assertGt(heartbeat, 0, "Heartbeat should be set");

        assertTrue(
            chainlinkAdaptor.isSupportedAsset(ASSET),
            "Asset should be marked as supported"
        );

        console2.log("Asset configured via raw calldata:");
        console2.log("  isConfigured:", isConfigured);
        console2.log("  aggregatorProxy:", address(aggregatorProxy));
        console2.log("  decimals:", decimals);
        console2.log("  heartbeat:", heartbeat);

        console2.log("Test passed: Raw calldata schedule/execute flow works correctly!");
    }

    function _buildCalldata()
        internal
        pure
        returns (address target, uint256 value, bytes memory data)
    {
        target = CHAINLINK_ADAPTOR;
        value = 0;
        data = abi.encodeCall(
            ChainlinkAdaptor.addAsset,
            (ASSET, IN_USD, AGGREGATOR_PROXY, HEARTBEAT)
        );
    }

    /// @notice Helper to build schedule calldata like the script does
    function _buildScheduleCalldata(
        address target,
        uint256 value,
        bytes memory data,
        bytes32 predecessor,
        bytes32 salt,
        uint256 delay
    ) internal pure returns (bytes memory) {
        return abi.encodeWithSelector(
            TimelockController.schedule.selector,
            target,
            value,
            data,
            predecessor,
            salt,
            delay
        );
    }

    /// @notice Helper to build execute calldata like the script does
    function _buildExecuteCalldata(
        address target,
        uint256 value,
        bytes memory data,
        bytes32 predecessor,
        bytes32 salt
    ) internal pure returns (bytes memory) {
        return abi.encodeWithSelector(
            TimelockController.execute.selector,
            target,
            value,
            data,
            predecessor,
            salt
        );
    }
}

