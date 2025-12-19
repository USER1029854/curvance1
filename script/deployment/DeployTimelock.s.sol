// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.28;

import { DeployScript } from "../utils/DeployScript.sol";

import { CentralRegistry } from "contracts/architecture/CentralRegistry.sol";
import { DAOTimelock } from "contracts/architecture/DAOTimelock.sol";
import { ICentralRegistry } from "contracts/interfaces/ICentralRegistry.sol";

contract DeployDAOTimelock is DeployScript {

    address constant centralRegistry = 0x1310f352f1389969Ece6741671c4B919523912fF;

    function run(
    ) external recordEvents {
        ICentralRegistry icr = ICentralRegistry(centralRegistry);

        DAOTimelock timelock = new DAOTimelock(icr);
        emit ContractDeployed(address(timelock), "DAOTimelock");

        require(address(timelock) != address(0));

        CentralRegistry(centralRegistry).transferTimelockPermissions(
            address(timelock)
        );
    }
}

