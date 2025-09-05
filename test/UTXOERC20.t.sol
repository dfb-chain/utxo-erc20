// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test} from "forge-std/Test.sol";
import {ERC20UTXO} from "../src/UTXOERC20.sol";

contract UTXOERC20Test is Test {
    ERC20UTXO public token;
    address public owner;
    address public alice;
    address public bob;
    address public charlie;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event OutputCreated(bytes32 indexed id, address indexed owner, uint256 amount);
    event OutputSpent(bytes32 indexed id);

    function setUp() public {
        owner = address(this);
        alice = makeAddr("alice");
        bob = makeAddr("bob");
        charlie = makeAddr("charlie");
        
        token = new ERC20UTXO();
    }

    // ============ Basic ERC-20 Tests ============

    function test_InitialState() public view {
        assertEq(token.name(), "ERC20-UTXO");
        assertEq(token.symbol(), "UTXO");
        assertEq(token.decimals(), 18);
        assertEq(token.totalSupply(), 0);
        assertEq(token.balanceOf(alice), 0);
        assertEq(token.balanceOf(bob), 0);
    }

    function test_Approve() public {
        vm.prank(alice);
        bool success = token.approve(bob, 1000);
        
        assertTrue(success);
        assertEq(token.allowance(alice, bob), 1000);
    }

    function test_ApproveEvent() public {
        vm.expectEmit(true, true, false, true);
        emit Approval(alice, bob, 1000);
        
        vm.prank(alice);
        token.approve(bob, 1000);
    }

    function test_ApproveMaxUint256() public {
        vm.prank(alice);
        token.approve(bob, type(uint256).max);
        
        assertEq(token.allowance(alice, bob), type(uint256).max);
    }

    // ============ Mint and UTXO Tests ============

    function test_Mint() public {
        uint256 amount = 1000;
        
        vm.expectEmit(true, true, false, true);
        emit Transfer(address(0), alice, amount);
        
        token.mint(alice, amount);
        
        assertEq(token.balanceOf(alice), amount);
        assertEq(token.totalSupply(), amount);
        assertEq(token.outputsOf(alice).length, 1);
    }

    function test_MintMultiple() public {
        token.mint(alice, 500);
        token.mint(alice, 300);
        token.mint(bob, 200);
        
        assertEq(token.balanceOf(alice), 800);
        assertEq(token.balanceOf(bob), 200);
        assertEq(token.totalSupply(), 1000);
        assertEq(token.outputsOf(alice).length, 2);
        assertEq(token.outputsOf(bob).length, 1);
    }

    function test_MintOnlyOwner() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSignature("Error(string)", "not owner"));
        token.mint(bob, 1000);
    }

    function test_OutputInfo() public {
        token.mint(alice, 1000);
        
        bytes32[] memory outputs = token.outputsOf(alice);
        assertEq(outputs.length, 1);
        
        (address outputOwner, uint256 amount, bool spent) = token.outputInfo(outputs[0]);
        assertEq(outputOwner, alice);
        assertEq(amount, 1000);
        assertFalse(spent);
    }

    // ============ Transfer Tests ============

    function test_Transfer() public {
        token.mint(alice, 1000);
        
        vm.expectEmit(true, true, false, true);
        emit Transfer(alice, bob, 500);
        
        vm.prank(alice);
        bool success = token.transfer(bob, 500);
        
        assertTrue(success);
        assertEq(token.balanceOf(alice), 500);
        assertEq(token.balanceOf(bob), 500);
    }

    function test_TransferWithChange() public {
        token.mint(alice, 1000);
        
        vm.prank(alice);
        token.transfer(bob, 300);
        
        assertEq(token.balanceOf(alice), 700);
        assertEq(token.balanceOf(bob), 300);
        assertEq(token.outputsOf(alice).length, 2); // original + change
        assertEq(token.outputsOf(bob).length, 1);
    }

    function test_TransferInsufficientBalance() public {
        token.mint(alice, 100);
        
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSignature("Error(string)", "balance"));
        token.transfer(bob, 200);
    }

    function test_TransferToZeroAddress() public {
        token.mint(alice, 1000);
        
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSignature("Error(string)", "to=0"));
        token.transfer(address(0), 500);
    }

    function test_TransferFrom() public {
        token.mint(alice, 1000);
        
        vm.prank(alice);
        token.approve(bob, 500);
        
        vm.prank(bob);
        bool success = token.transferFrom(alice, charlie, 300);
        
        assertTrue(success);
        assertEq(token.balanceOf(alice), 700);
        assertEq(token.balanceOf(charlie), 300);
        assertEq(token.allowance(alice, bob), 200);
    }

    function test_TransferFromInsufficientAllowance() public {
        token.mint(alice, 1000);
        
        vm.prank(alice);
        token.approve(bob, 100);
        
        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSignature("Error(string)", "allowance"));
        token.transferFrom(alice, charlie, 200);
    }

    function test_TransferFromMaxAllowance() public {
        token.mint(alice, 1000);
        
        vm.prank(alice);
        token.approve(bob, type(uint256).max);
        
        vm.prank(bob);
        token.transferFrom(alice, charlie, 500);
        
        assertEq(token.allowance(alice, bob), type(uint256).max);
    }

    // ============ Burn Tests ============

    function test_Burn() public {
        token.mint(alice, 1000);
        
        vm.expectEmit(true, true, false, true);
        emit Transfer(alice, address(0), 300);
        
        vm.prank(alice);
        token.burn(300);
        
        assertEq(token.balanceOf(alice), 700);
        assertEq(token.totalSupply(), 700);
    }

    function test_BurnWithChange() public {
        token.mint(alice, 1000);
        
        vm.prank(alice);
        token.burn(300);
        
        assertEq(token.balanceOf(alice), 700);
        assertEq(token.totalSupply(), 700);
        // Should have 2 outputs: original (spent) + change
        assertEq(token.outputsOf(alice).length, 2);
    }

    function test_BurnExactAmount() public {
        token.mint(alice, 1000);
        
        vm.prank(alice);
        token.burn(1000);
        
        assertEq(token.balanceOf(alice), 0);
        assertEq(token.totalSupply(), 0);
    }

    function test_BurnInsufficientBalance() public {
        token.mint(alice, 100);
        
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSignature("Error(string)", "utxo selection failed"));
        token.burn(200);
    }

    // ============ UTXO Mechanics Tests ============

    function test_UTXOSpendingOrder() public {
        token.mint(alice, 1000);
        token.mint(alice, 500);
        token.mint(alice, 200);
        
        // Should spend outputs in FIFO order: only first output (1000) needed, with 400 change
        vm.prank(alice);
        token.transfer(bob, 600);
        
        assertEq(token.balanceOf(alice), 1100); // 500 + 200 + 400 change
        assertEq(token.balanceOf(bob), 600);
        
        // Check that only first output is spent, and we have a new change output
        bytes32[] memory outputs = token.outputsOf(alice);
        assertEq(outputs.length, 4); // 3 original + 1 change
        
        (,, bool spent1) = token.outputInfo(outputs[0]);
        (,, bool spent2) = token.outputInfo(outputs[1]);
        (,, bool spent3) = token.outputInfo(outputs[2]);
        (,, bool spent4) = token.outputInfo(outputs[3]);
        
        assertTrue(spent1);  // First output spent
        assertFalse(spent2); // Second output not spent
        assertFalse(spent3); // Third output not spent
        assertFalse(spent4); // Change output
    }

    function test_OwnerCursor() public {
        token.mint(alice, 1000);
        token.mint(alice, 500);
        
        vm.prank(alice);
        token.transfer(bob, 1000);
        
        // Cursor should advance past spent outputs
        assertEq(token.ownerFirstUnspentIndex(alice), 1);
    }

    function test_OutputSpentEvent() public {
        token.mint(alice, 1000);
        bytes32[] memory outputs = token.outputsOf(alice);
        
        vm.expectEmit(true, false, false, false);
        emit OutputSpent(outputs[0]);
        
        vm.prank(alice);
        token.transfer(bob, 1000);
    }

    // ============ Edge Cases ============

    function test_TransferZeroAmount() public {
        token.mint(alice, 1000);
        
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSignature("Error(string)", "zero"));
        token.transfer(bob, 0);
    }

    function test_ApproveZeroAmount() public {
        vm.prank(alice);
        token.approve(bob, 0);
        
        assertEq(token.allowance(alice, bob), 0);
    }

    function test_MintZeroAmount() public {
        vm.expectRevert(abi.encodeWithSignature("Error(string)", "zero"));
        token.mint(alice, 0);
    }

    // ============ Fuzz Tests ============

    function testFuzz_Transfer(uint256 amount) public {
        vm.assume(amount > 0 && amount < type(uint128).max);
        
        token.mint(alice, amount);
        
        vm.prank(alice);
        token.transfer(bob, amount);
        
        assertEq(token.balanceOf(alice), 0);
        assertEq(token.balanceOf(bob), amount);
    }

    function testFuzz_Approve(uint256 amount) public {
        vm.prank(alice);
        token.approve(bob, amount);
        
        assertEq(token.allowance(alice, bob), amount);
    }

    function testFuzz_Mint(uint256 amount) public {
        vm.assume(amount > 0 && amount < type(uint128).max);
        
        token.mint(alice, amount);
        
        assertEq(token.balanceOf(alice), amount);
        assertEq(token.totalSupply(), amount);
    }

    function testFuzz_TransferFrom(uint256 amount, uint256 allowance) public {
        vm.assume(amount > 0 && amount < type(uint128).max);
        vm.assume(allowance >= amount);
        vm.assume(allowance != type(uint256).max); // Exclude max allowance case
        
        token.mint(alice, amount);
        
        vm.prank(alice);
        token.approve(bob, allowance);
        
        vm.prank(bob);
        token.transferFrom(alice, charlie, amount);
        
        assertEq(token.balanceOf(charlie), amount);
        assertEq(token.allowance(alice, bob), allowance - amount);
    }

    // ============ New UTXO Functions Tests ============

    function test_TransferWithInputs() public {
        token.mint(alice, 1000);
        token.mint(alice, 500);
        
        bytes32[] memory outputs = token.outputsOf(alice);
        bytes32[] memory inputIds = new bytes32[](1);
        inputIds[0] = outputs[0]; // Use first output
        
        vm.prank(alice);
        bool success = token.transferWithInputs(inputIds, bob, 300);
        
        assertTrue(success);
        assertEq(token.balanceOf(alice), 1200); // 500 + 700 change
        assertEq(token.balanceOf(bob), 300);
    }

    function test_TransferWithInputsInsufficientInputs() public {
        token.mint(alice, 1000);
        
        bytes32[] memory outputs = token.outputsOf(alice);
        bytes32[] memory inputIds = new bytes32[](1);
        inputIds[0] = outputs[0];
        
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSignature("Error(string)", "insufficient inputs"));
        token.transferWithInputs(inputIds, bob, 1500); // More than available
    }

    function test_TransferWithInputsZeroAmount() public {
        token.mint(alice, 1000);
        
        bytes32[] memory outputs = token.outputsOf(alice);
        bytes32[] memory inputIds = new bytes32[](1);
        inputIds[0] = outputs[0];
        
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSignature("Error(string)", "zero"));
        token.transferWithInputs(inputIds, bob, 0);
    }

    function test_Consolidate() public {
        // Create many small outputs
        token.mint(alice, 100);
        token.mint(alice, 200);
        token.mint(alice, 300);
        token.mint(alice, 400);
        
        uint256 initialOutputs = token.outputsOf(alice).length;
        assertEq(initialOutputs, 4);
        
        vm.prank(alice);
        uint256 consolidated = token.consolidate(10); // Consolidate up to 10 outputs
        
        assertEq(consolidated, 1000); // Should consolidate all 4 outputs (100+200+300+400)
        assertEq(token.outputsOf(alice).length, 5); // Should have 5 outputs (4 spent + 1 new consolidated)
        assertEq(token.balanceOf(alice), 1000); // Balance should remain the same
    }

    function test_ConsolidatePartial() public {
        // Create many small outputs
        token.mint(alice, 100);
        token.mint(alice, 200);
        token.mint(alice, 300);
        token.mint(alice, 400);
        
        vm.prank(alice);
        uint256 consolidated = token.consolidate(2); // Consolidate only 2 outputs
        
        assertEq(consolidated, 300); // Should consolidate 2 outputs (100+200)
        assertEq(token.outputsOf(alice).length, 5); // Should have 5 outputs (2 spent + 2 unspent + 1 new consolidated)
        assertEq(token.balanceOf(alice), 1000); // Balance should remain the same
    }

    function test_ConsolidateZero() public {
        token.mint(alice, 1000);
        
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSignature("Error(string)", "count"));
        token.consolidate(0); // Should fail because maxCount must be > 1
    }

    // ============ Integration Tests ============

    function test_ComplexTransferScenario() public {
        // Setup: Alice has multiple outputs
        token.mint(alice, 1000);
        token.mint(alice, 500);
        token.mint(alice, 200);
        
        // Alice transfers to Bob (should use first two outputs: 1000 + 500 = 1500, with 300 change)
        vm.prank(alice);
        token.transfer(bob, 1200);
        
        // Alice should have 500 left (200 + 300 change)
        assertEq(token.balanceOf(alice), 500);
        assertEq(token.balanceOf(bob), 1200);
        
        // Alice transfers to Charlie (should use remaining 200 output)
        vm.prank(alice);
        token.transfer(charlie, 200);
        
        // Alice should have 300 left (500 - 200)
        assertEq(token.balanceOf(alice), 300);
        assertEq(token.balanceOf(charlie), 200);
        
        // Bob transfers back to Alice
        vm.prank(bob);
        token.transfer(alice, 100);
        
        // Final balances
        assertEq(token.balanceOf(alice), 400); // 300 + 100
        assertEq(token.balanceOf(bob), 1100); // 1200 - 100
        assertEq(token.balanceOf(charlie), 200);
        assertEq(token.totalSupply(), 1700); // 1000 + 500 + 200
    }

    function test_AllowanceEdgeCases() public {
        token.mint(alice, 1000);
        
        // Test max allowance
        vm.prank(alice);
        token.approve(bob, type(uint256).max);
        
        vm.prank(bob);
        token.transferFrom(alice, charlie, 500);
        
        // Allowance should remain max
        assertEq(token.allowance(alice, bob), type(uint256).max);
        
        // Test reducing allowance
        vm.prank(alice);
        token.approve(bob, 200);
        
        vm.prank(bob);
        token.transferFrom(alice, charlie, 200);
        
        assertEq(token.allowance(alice, bob), 0);
    }
}
