// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.28;

import { DeployScript } from "../../utils/DeployScript.sol";

import { MarketManagerIsolated } from "contracts/market/isolated/MarketManagerIsolated.sol";

contract DeployValosPart2 is DeployScript {
    function run(
        address market,
        address cToken0,
        address cToken1,
        MarketManagerIsolated.TokenConfig memory tokenConfig0,
        MarketManagerIsolated.TokenConfig memory tokenConfig1
    ) external recordEvents {
        MarketManagerIsolated m = MarketManagerIsolated(market);
        m.listTokens(cToken0, cToken1);
        m.setMintPaused(cToken0, true);
        m.setMintPaused(cToken1, true);
        m.updateTokenConfig(tokenConfig0);
        m.updateTokenConfig(tokenConfig1);
    }
}
