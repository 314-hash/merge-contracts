// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "./interfaces/IQRHRPVerifier.sol";

/**
 * @title MergPresale
 * @notice Presale contract with native contributions and proof verification.
 */
contract MergPresale is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    IERC20 public immutable mergToken;

    // ---- Presale supply ----
    uint256 public constant PRESALE_ALLOCATION = 30_000_000 * 1e18;
    uint256 public constant SOFT_CAP_TOKENS   = 15_000_000 * 1e18;
    uint256 public constant HARD_CAP_TOKENS   = 30_000_000 * 1e18;

    // ---- Price & contribution limits ----
    uint256 public tokensPerNative;
    uint256 public minContributionNative;
    uint256 public maxTokensPerWallet;

    // ---- Timing ----
    uint256 public startTime;
    uint256 public endTime;

    // ---- State tracking ----
    uint256 public totalSoldTokens;
    uint256 public totalRaisedNative;
    mapping(address => uint256) public contributedNative;
    mapping(address => uint256) public allocatedTokens;
    mapping(address => bool) public claimed;
    mapping(address => bool) public refunded;

    // ---- Whitelist ----
    bool public whitelistOnly;
    mapping(address => bool) public whitelist;

    // ---- Anti-bot ----
    uint256 public cooldownTime = 30;
    mapping(address => uint256) public lastContributionTime;
    mapping(address => uint256) public lastContributionBlock;

    // ---- Finalize ----
    bool public finalized;
    bool public saleSuccessful;

    // ---- Proof verification ----
    IQRHRPVerifier public verifier;
    bytes32 public rootHash;

    // ---- Events ----
    event Deposit(address indexed buyer, uint256 nativeAmount, uint256 tokensAllocated);
    event Refund(address indexed buyer, uint256 nativeAmount);
    event Finalize(bool successful, uint256 totalRaisedNative, uint256 totalSoldTokens);
    event Claim(address indexed buyer, uint256 tokens);

    // ------------------------ Constructor ------------------------
    constructor(
        address _mergToken,
        uint256 _tokensPerNative,
        uint256 _minContributionNative,
        uint256 _maxTokensPerWallet,
        uint256 _startTime,
        uint256 _endTime,
        address initialOwner,
        address _verifier,
        bytes32 _rootHash
    ) Ownable(initialOwner) {
        require(_mergToken != address(0), "Invalid token");
        require(_startTime < _endTime, "Invalid times");
        require(_tokensPerNative > 0, "Invalid rate");

        mergToken = IERC20(_mergToken);
        tokensPerNative = _tokensPerNative;
        minContributionNative = _minContributionNative;
        maxTokensPerWallet = _maxTokensPerWallet;
        startTime = _startTime;
        endTime = _endTime;

        verifier = IQRHRPVerifier(_verifier);
        rootHash = _rootHash;

        whitelistOnly = false;
    }

    // ------------------------ Sale helpers ------------------------
    function saleActive() public view returns (bool) {
        return block.timestamp >= startTime && block.timestamp <= endTime && !finalized;
    }

    function remainingTokens() public view returns (uint256) {
        if (totalSoldTokens >= HARD_CAP_TOKENS) return 0;
        return HARD_CAP_TOKENS - totalSoldTokens;
    }

    function tokensForNative(uint256 nativeAmount) public view returns (uint256) {
        return (nativeAmount * tokensPerNative) / 1e18;
    }

    // ------------------------ Buy ------------------------
    receive() external payable { buy(); }

    function buy() public payable nonReentrant {
        require(saleActive(), "Presale not active");
        require(msg.value >= minContributionNative, "Below min contribution");

        if (whitelistOnly) require(whitelist[msg.sender], "Not whitelisted");

        require(lastContributionBlock[msg.sender] < block.number, "Only once per block");
        require(block.timestamp >= lastContributionTime[msg.sender] + cooldownTime, "Cooldown active");

        // ---- Proof verification ----
        require(verifier.verifyProof(msg.sender, rootHash, ""), "Proof invalid");

        uint256 tokens = tokensForNative(msg.value);
        require(tokens > 0, "Value too small -> zero tokens");

        uint256 tokensLeft = remainingTokens();
        require(tokensLeft > 0, "Hard cap reached");

        uint256 tokensToAllocate = tokens;
        uint256 nativeUsed = msg.value;
        uint256 refundAmount = 0;

        if (tokens > tokensLeft) {
            tokensToAllocate = tokensLeft;
            nativeUsed = (tokensToAllocate * 1e18) / tokensPerNative;
            refundAmount = msg.value - nativeUsed;
        }

        uint256 newAlloc = allocatedTokens[msg.sender] + tokensToAllocate;
        require(newAlloc <= maxTokensPerWallet, "Exceeds per-wallet max tokens");

        contributedNative[msg.sender] += nativeUsed;
        allocatedTokens[msg.sender] += tokensToAllocate;
        totalSoldTokens += tokensToAllocate;
        totalRaisedNative += nativeUsed;

        lastContributionTime[msg.sender] = block.timestamp;
        lastContributionBlock[msg.sender] = block.number;

        emit Deposit(msg.sender, nativeUsed, tokensToAllocate);

        if (refundAmount > 0) {
            (bool r,) = payable(msg.sender).call{value: refundAmount}("");
            require(r, "Refund failed");
        }

        if (totalSoldTokens >= HARD_CAP_TOKENS) _finalizeInternal();
    }

    // ------------------------ Finalize ------------------------
    function finalize() external onlyOwner nonReentrant {
        require(!finalized, "Already finalized");
        require(block.timestamp > endTime || totalSoldTokens >= HARD_CAP_TOKENS, "Cannot finalize yet");
        _finalizeInternal();
    }

    function _finalizeInternal() internal {
        finalized = true;
        saleSuccessful = totalSoldTokens >= SOFT_CAP_TOKENS;
        emit Finalize(saleSuccessful, totalRaisedNative, totalSoldTokens);
    }

    function withdrawFunds(address payable to) external onlyOwner nonReentrant {
        require(finalized, "Not finalized");
        require(saleSuccessful, "Sale failed");
        uint256 bal = address(this).balance;
        require(bal > 0, "No funds");
        (bool sent,) = to.call{value: bal}("");
        require(sent, "Transfer failed");
    }

    // ------------------------ Claim & refund ------------------------
    function claimTokens() external nonReentrant {
        require(finalized && saleSuccessful, "Cannot claim");
        uint256 amount = allocatedTokens[msg.sender];
        require(amount > 0 && !claimed[msg.sender], "Nothing to claim");

        uint256 contractBal = mergToken.balanceOf(address(this));
        require(contractBal >= amount, "Insufficient token balance");

        claimed[msg.sender] = true;
        allocatedTokens[msg.sender] = 0;

        mergToken.safeTransfer(msg.sender, amount);
        emit Claim(msg.sender, amount);
    }

    function refund() external nonReentrant {
        require(finalized && !saleSuccessful, "No refunds");
        require(!refunded[msg.sender], "Already refunded");

        uint256 contributed = contributedNative[msg.sender];
        require(contributed > 0, "Nothing to refund");

        refunded[msg.sender] = true;
        contributedNative[msg.sender] = 0;
        allocatedTokens[msg.sender] = 0;

        (bool s,) = payable(msg.sender).call{value: contributed}("");
        require(s, "Refund transfer failed");

        emit Refund(msg.sender, contributed);
    }

    // ------------------------ Admin helpers ------------------------
    function setWhitelistOnly(bool enabled) external onlyOwner {
        whitelistOnly = enabled;
    }

    function batchSetWhitelist(address[] calldata users, bool allowed) external onlyOwner {
        for (uint256 i = 0; i < users.length; i++) {
            whitelist[users[i]] = allowed;
        }
    }

    function setCooldown(uint256 seconds_) external onlyOwner { cooldownTime = seconds_; }
}
