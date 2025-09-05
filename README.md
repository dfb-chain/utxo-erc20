# UTXOERC20

**A hybrid ERC-20 token that implements UTXO (Unspent Transaction Output) mechanics under the hood while maintaining full ERC-20 compatibility for DEX integration.**

## Overview

This project implements a novel approach to token design that combines the benefits of both account-based and UTXO-based models:

- **ERC-20 Surface**: Full compatibility with existing DEXes, wallets, and DeFi protocols
- **UTXO Engine**: Internal UTXO mechanics for enhanced privacy, better transaction batching, and improved scalability
- **Change Handling**: Automatic change generation when spending UTXOs, similar to Bitcoin
- **FIFO Spending**: Outputs are spent in First-In-First-Out order for predictable behavior

## Architecture

### Key Components

- **`ERC20UTXO.sol`**: Main contract implementing the hybrid ERC-20/UTXO functionality
- **UTXO Model**: Each transfer creates new unspent outputs and marks old ones as spent
- **Change Generation**: Automatic change creation when spending outputs larger than needed
- **Owner Controls**: Minting functionality restricted to contract owner

### How It Works

1. **Minting**: Creates new UTXOs owned by the recipient
2. **Transfers**: Spends existing UTXOs and creates new ones for recipient and change
3. **Burning**: Spends UTXOs and destroys tokens without creating change
4. **Balance Tracking**: ERC-20 balance mirrors the sum of unspent outputs

## Features

- ✅ **Full ERC-20 Compliance**: Works with all existing DeFi infrastructure
- ✅ **UTXO Privacy**: Each transfer creates new outputs, breaking transaction links
- ✅ **Change Handling**: Automatic change generation for efficient UTXO management
- ✅ **FIFO Spending**: Predictable output selection order
- ✅ **Event Logging**: Comprehensive events for indexing and tracking
- ✅ **Gas Efficient**: Optimized for minimal gas consumption
- ✅ **Comprehensive Testing**: 100% test coverage with 31 test cases

## Contract Interface

### ERC-20 Functions
- `transfer(address to, uint256 amount)` - Transfer tokens
- `transferFrom(address from, address to, uint256 amount)` - Transfer with allowance
- `approve(address spender, uint256 amount)` - Approve spending
- `balanceOf(address account)` - Get balance
- `allowance(address owner, address spender)` - Get allowance

### UTXO-Specific Functions
- `mint(address to, uint256 amount)` - Mint new tokens (owner only)
- `burn(uint256 amount)` - Burn tokens
- `outputsOf(address owner)` - Get all outputs for an address
- `outputInfo(bytes32 id)` - Get output details
- `ownerFirstUnspentIndex(address owner)` - Get first unspent output index

## Development

This project uses [Foundry](https://book.getfoundry.sh/) for development, testing, and deployment.

### Prerequisites

- [Foundry](https://book.getfoundry.sh/getting-started/installation)
- Solidity ^0.8.24

### Setup

```bash
# Clone the repository
git clone <repository-url>
cd utxo-erc20

# Install dependencies
forge install

# Build the project
forge build
```

### Testing

```bash
# Run all tests
forge test

# Run tests with coverage
forge coverage

# Run specific test
forge test --match-test test_Transfer

# Run tests with gas reporting
forge test --gas-report
```

### Test Coverage

The project includes comprehensive test coverage:

- **31 test cases** covering all functionality
- **100% line coverage** for the main contract
- **100% statement coverage**
- **94.44% branch coverage**
- **Fuzz testing** for robustness

### Deployment

```bash
# Deploy to local network
forge script script/UTXOERC20.s.sol:UTXOERC20Script --rpc-url http://localhost:8545 --broadcast

# Deploy to testnet
forge script script/UTXOERC20.s.sol:UTXOERC20Script --rpc-url <testnet_rpc_url> --private-key <private_key> --broadcast

# Deploy to mainnet
forge script script/UTXOERC20.s.sol:UTXOERC20Script --rpc-url <mainnet_rpc_url> --private-key <private_key> --broadcast
```

### Gas Optimization

```bash
# Generate gas snapshots
forge snapshot

# Compare gas usage
forge snapshot --diff
```

## Usage Examples

### Basic Token Operations

```solidity
// Mint tokens
token.mint(alice, 1000);

// Transfer tokens (creates new UTXOs)
token.transfer(bob, 300);

// Approve and transferFrom
token.approve(charlie, 500);
token.transferFrom(alice, charlie, 200);

// Burn tokens
token.burn(100);
```

### UTXO Queries

```solidity
// Get all outputs for an address
bytes32[] memory outputs = token.outputsOf(alice);

// Get output details
(address owner, uint256 amount, bool spent) = token.outputInfo(outputs[0]);

// Get first unspent output index
uint256 firstUnspent = token.ownerFirstUnspentIndex(alice);
```

## Events

The contract emits standard ERC-20 events plus UTXO-specific events:

- `Transfer(address indexed from, address indexed to, uint256 value)`
- `Approval(address indexed owner, address indexed spender, uint256 value)`
- `OutputCreated(bytes32 indexed id, address indexed owner, uint256 amount)`
- `OutputSpent(bytes32 indexed id)`

## Security Considerations

- **Owner Privileges**: Only the contract owner can mint new tokens
- **UTXO Integrity**: Each output can only be spent once
- **Change Handling**: Change is automatically generated and returned to sender
- **Input Validation**: All inputs are validated before processing

## License

MIT License - see [LICENSE](LICENSE.md) file for details

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests for new functionality
5. Ensure all tests pass
6. Submit a pull request

## Foundry Documentation

For more information about Foundry, visit: https://book.getfoundry.sh/
