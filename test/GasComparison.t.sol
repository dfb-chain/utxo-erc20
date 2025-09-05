// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test} from "forge-std/Test.sol";
import {ERC20UTXO} from "../src/UTXOERC20.sol";

contract GasComparisonTest is Test {
    ERC20UTXO public token;
    address public alice;
    address public bob;

    function setUp() public {
        alice = makeAddr("alice");
        bob = makeAddr("bob");
        token = new ERC20UTXO();
    }

    function test_OriginalTransfer() public {
        token.mint(alice, 1000);
        
        vm.prank(alice);
        token.transfer(bob, 500);
    }

    function test_OriginalMint() public {
        token.mint(alice, 1000);
    }

    function test_OriginalTransferWithChange() public {
        token.mint(alice, 1000);
        
        vm.prank(alice);
        token.transfer(bob, 300);
    }

    function test_OriginalBurn() public {
        token.mint(alice, 1000);
        
        vm.prank(alice);
        token.burn(300);
    }

    function test_OriginalConsolidate() public {
        token.mint(alice, 100);
        token.mint(alice, 200);
        token.mint(alice, 300);
        token.mint(alice, 400);
        
        vm.prank(alice);
        token.consolidate(10);
    }

    function test_OriginalTransferWithInputs() public {
        token.mint(alice, 1000);
        token.mint(alice, 500);
        
        bytes32[] memory outputs = token.outputsOf(alice);
        bytes32[] memory inputIds = new bytes32[](1);
        inputIds[0] = outputs[0];
        
        vm.prank(alice);
        token.transferWithInputs(inputIds, bob, 300);
    }
}
