// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.28;

import { DeployScript } from "../utils/DeployScript.sol";

import { DAOTimelock } from "contracts/architecture/DAOTimelock.sol";
import { TimelockController } from "@openzeppelin/contracts/governance/TimelockController.sol";
import { ChainlinkAdaptor } from "contracts/oracles/adaptors/chainlink/ChainlinkAdaptor.sol";
import { console2 } from "forge-std/console2.sol";

// Does not execute anything
// Usage:
// forge script script/deployment/TimelockAddChainlinkAsset.s.sol:TimelockAddChainlinkAsset --sig "printCalldata()" --rpc-url <RPC>
contract TimelockAddChainlinkAsset is DeployScript {

    address payable constant TIMELOCK = payable(address(0x2677738657F27e1A3591E00AD7E5a78807688C08));
    DAOTimelock constant TIMELOCK_CONTRACT = DAOTimelock(TIMELOCK);
    address constant CHAINLINK_ADAPTOR = 0xACfE3fCcae79445836E03c5359BB96bd352b9C00;

    // earnAUSD
    address constant ASSET = 0x103222f020e98Bba0AD9809A011FDF8e6F067496;
    // Feed is in USD
    bool constant IN_USD = true;
    // earnAUSD combined aggregator
    address constant AGGREGATOR_PROXY = 0xf80CC9965d260d7cD96E41b9734F031279dCDf2f;
    // Chainlink exchange rate has 24 hour heartbeat
    uint256 constant HEARTBEAT = 24 hours;

    bytes32 constant SALT =
        keccak256("diversity");

    // dont require another action to be done first
    bytes32 constant PREDECESSOR = bytes32(0);

    function printCalldata() external view {
        (address target, uint256 value, bytes memory data) = _buildCalldata();

        // Use minimum delay before executing
        uint256 delay = TIMELOCK_CONTRACT.getMinDelay();

        bytes memory scheduleData = abi.encodeWithSelector(
            TimelockController.schedule.selector,
            target,
            value,
            data,
            PREDECESSOR,
            SALT,
            delay
        );
        bytes memory executeData = abi.encodeWithSelector(
            TimelockController.execute.selector,
            target,
            value,
            data,
            PREDECESSOR,
            SALT
        );

        bytes32 operationId = TIMELOCK_CONTRACT.hashOperation(
            target,
            value,
            data,
            PREDECESSOR,
            SALT
        );

        console2.log("to (schedule/execute):", TIMELOCK);
        console2.log("minDelay:", delay);
        console2.logBytes32(operationId);
        console2.log("schedule calldata:");
        console2.logBytes(scheduleData);
        console2.log("execute calldata:");
        console2.logBytes(executeData);
    }

    function _buildCalldata()
        internal
        pure
        returns (address target, uint256 value, bytes memory data)
    {
        target = CHAINLINK_ADAPTOR;
        value = 0; // Do not send native token / gas
        data = abi.encodeCall(
            ChainlinkAdaptor.addAsset,
            (ASSET, IN_USD, AGGREGATOR_PROXY, HEARTBEAT)
        );
    }
}


