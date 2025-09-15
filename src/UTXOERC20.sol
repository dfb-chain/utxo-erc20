// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Minimal ERC-20 interface for DEX compatibility.
interface IERC20 {
    function totalSupply() external view returns (uint256);
    function balanceOf(address) external view returns (uint256);
    function transfer(address, uint256) external returns (bool);
    function allowance(address, address) external view returns (uint256);
    function approve(address, uint256) external returns (bool);
    function transferFrom(address, address, uint256) external returns (bool);

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
}

/**
 * @title ERC20-UTXO (account-compatible)
 * @notice ERC-20 surface for DEXes; UTXO engine inside.
 * - transfers/transferFrom: select unspent outputs, mark them spent, mint (to, amount) and (change back).
 * - balanceOf mirrors sum of unspent outputs (kept in sync on spend/mint).
 * - Added helpers:
 *     * transferWithInputs() for exact-input spending (routers/bots)
 *     * consolidate() to merge many small outs into one (reduces fragmentation)
 * - Guardrails to forbid zero-amount operations.
 */
contract ERC20UTXO is IERC20 {
    // ---- Metadata ----
    string public name = "ERC20-UTXO";
    string public symbol = "UTXO";
    uint8 public constant decimals = 18;

    // ---- Ownership (simple) ----
    address public owner;

    modifier onlyOwner() {
        require(msg.sender == owner, "not owner");
        _;
    }

    // ---- UTXO model ----
    struct Out {
        address owner;
        uint256 amount;
        bool spent;
    }

    // Output id => Out
    mapping(bytes32 => Out) public outs;

    // Per-owner list of output ids (append-only; we advance a cursor to skip spent-at-front)
    mapping(address => bytes32[]) private ownerUtxos;
    mapping(address => uint256) private ownerCursor; // first index not yet skipped

    // Balances & allowances (standard ERC-20 surface)
    mapping(address => uint256) public override balanceOf;
    mapping(address => mapping(address => uint256)) public override allowance;
    uint256 public override totalSupply;

    // UTXO events for indexing
    event OutputCreated(bytes32 indexed id, address indexed owner, uint256 amount);
    event OutputSpent(bytes32 indexed id);

    // Nonce for unique output ids
    uint256 private nextOutNonce;

    constructor() {
        owner = msg.sender;
    }

    // ---------- Public ERC-20 API ----------

    function approve(address spender, uint256 value) public override returns (bool) {
        allowance[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    function transfer(address to, uint256 amount) public override returns (bool) {
        require(amount > 0, "zero");
        _transferUTXO(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) public override returns (bool) {
        require(amount > 0, "zero");
        uint256 a = allowance[from][msg.sender];
        require(a >= amount, "allowance");
        // Spend first (can revert), then reduce allowance
        _transferUTXO(from, to, amount);
        if (a != type(uint256).max) {
            allowance[from][msg.sender] = a - amount;
            emit Approval(from, msg.sender, allowance[from][msg.sender]);
        }
        return true;
    }

    // ---------- Owner test mint/burn ----------

    function mint(address to, uint256 amount) external onlyOwner {
        require(amount > 0, "zero");
        _mintUTXO(to, amount, _newId(to, amount));
        totalSupply += amount;
        emit Transfer(address(0), to, amount);
    }

    function burn(uint256 amount) external {
        require(amount > 0, "zero");
        // spend own UTXOs, but don't mint change; destroy tokens instead
        uint256 collected = _spendFrom(msg.sender, amount);
        // If collected > amount, mint change back
        if (collected > amount) {
            uint256 change = collected - amount;
            _mintUTXO(msg.sender, change, _newId(msg.sender, change));
        }
        totalSupply -= amount;
        emit Transfer(msg.sender, address(0), amount);
    }

    // ---------- UTXO helpers ----------

    /// @notice Spend EXACT input UTXOs you specify, mint `amount` to `to`, and mint change back to msg.sender.
    /// @dev Reverts if selected inputs don't cover `amount`. Useful for routers/bots/keepers.
    function transferWithInputs(bytes32[] calldata inIds, address to, uint256 amount) external returns (bool) {
        require(to != address(0), "to=0");
        require(amount > 0, "zero");

        uint256 collected;
        for (uint256 i = 0; i < inIds.length && collected < amount; ++i) {
            bytes32 id = inIds[i];
            Out storage o = outs[id];
            require(!o.spent && o.owner == msg.sender, "bad input");
            o.spent = true;
            collected += o.amount;
            balanceOf[msg.sender] -= o.amount;
            emit OutputSpent(id);
        }
        require(collected >= amount, "insufficient inputs");

        // Mint recipient and change
        _mintUTXO(to, amount, _newId(to, amount));
        if (collected > amount) {
            uint256 change = collected - amount;
            _mintUTXO(msg.sender, change, _newId(msg.sender, change));
        }

        // Keep cursor tight
        _advanceCursor(msg.sender);

        emit Transfer(msg.sender, to, amount);
        return true;
    }

    /// @notice Merge up to `maxCount` of your earliest unspent outs into a single new out to reduce fragmentation.
    /// @return merged total amount.
    function consolidate(uint256 maxCount) external returns (uint256) {
        require(maxCount > 1, "count");
        uint256 idx = ownerCursor[msg.sender];
        bytes32[] storage list = ownerUtxos[msg.sender];

        uint256 merged;
        uint256 used = 0;

        while (idx < list.length && used < maxCount) {
            bytes32 id = list[idx];
            Out storage o = outs[id];
            if (!o.spent && o.owner == msg.sender) {
                o.spent = true;
                merged += o.amount;
                balanceOf[msg.sender] -= o.amount;
                emit OutputSpent(id);
                used++;
            }
            unchecked {
                idx++;
            }
        }
        require(merged > 0 && used > 1, "nothing to merge");

        _mintUTXO(msg.sender, merged, _newId(msg.sender, merged));
        _advanceCursor(msg.sender);
        return merged;
    }

    // ---------- Views to help testing/indexing ----------

    function outputsOf(address a) external view returns (bytes32[] memory) {
        return ownerUtxos[a];
    }

    function outputInfo(bytes32 id) external view returns (address o, uint256 amt, bool spent) {
        Out storage out = outs[id];
        return (out.owner, out.amount, out.spent);
    }

    function ownerFirstUnspentIndex(address a) external view returns (uint256) {
        return ownerCursor[a];
    }

    // ---------- Internal engine ----------

    function _transferUTXO(address from, address to, uint256 amount) internal {
        require(to != address(0), "to=0");
        require(amount > 0, "zero");
        require(balanceOf[from] >= amount, "balance");

        // 1) Spend inputs from 'from'
        uint256 collected = _spendFrom(from, amount);
        // NOTE: _spendFrom already subtracted each input amount from balanceOf[from]

        // 2) Mint recipient output (amount)
        _mintUTXO(to, amount, _newId(to, amount));

        // 3) Mint change back to 'from' if needed
        if (collected > amount) {
            uint256 change = collected - amount;
            _mintUTXO(from, change, _newId(from, change));
        }

        // 4) Emit standard ERC-20 Transfer (net view)
        emit Transfer(from, to, amount);
    }

    /// @dev Spend UTXOs from 'owner_' in FIFO order until >= amount collected.
    ///      Mutates state by marking outs spent and subtracting from balanceOf[owner_].
    function _spendFrom(address owner_, uint256 amount) internal returns (uint256 collected) {
        uint256 idx = ownerCursor[owner_];
        bytes32[] storage list = ownerUtxos[owner_];

        while (idx < list.length && collected < amount) {
            bytes32 id = list[idx];
            Out storage o = outs[id];

            if (!o.spent && o.owner == owner_) {
                o.spent = true;
                collected += o.amount;
                // reflect spend against ERC-20 balance
                balanceOf[owner_] -= o.amount;
                emit OutputSpent(id);
            }
            unchecked {
                idx++;
            }
        }

        require(collected >= amount, "utxo selection failed");

        _advanceCursor(owner_);
        return collected;
    }

    function _advanceCursor(address a) internal {
        uint256 newCursor = ownerCursor[a];
        bytes32[] storage list = ownerUtxos[a];
        while (newCursor < list.length) {
            bytes32 id2 = list[newCursor];
            if (outs[id2].spent) {
                unchecked {
                    newCursor++;
                }
            } else {
                break;
            }
        }
        ownerCursor[a] = newCursor;
    }

    function _mintUTXO(address to, uint256 amount, bytes32 id) internal {
        require(amount > 0, "zero");
        require(outs[id].amount == 0 && !outs[id].spent, "id used");
        outs[id] = Out({owner: to, amount: amount, spent: false});
        ownerUtxos[to].push(id);
        balanceOf[to] += amount;
        emit OutputCreated(id, to, amount);
    }

    function _newId(address to, uint256 amount) internal returns (bytes32) {
        // Unique and deterministic per contract
        unchecked {
            nextOutNonce++;
        }
        return keccak256(abi.encodePacked(address(this), to, amount, nextOutNonce, block.chainid));
    }
}
