// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Script} from "forge-std/Script.sol";
import {ERC20UTXO} from "../src/UTXOERC20.sol";

contract UTXOERC20Script is Script {
    ERC20UTXO public token;

    function setUp() public {}

    function run() public {
        vm.startBroadcast();

        token = new ERC20UTXO();

        vm.stopBroadcast();
    }
}
