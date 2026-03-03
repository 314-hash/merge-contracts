// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

contract TokenVesting is Ownable {
    IERC20 public immutable token;
    uint256 public immutable startTime;
    uint256 public immutable duration;
    uint256 public immutable cliff;

    uint256 public totalVested;
    uint256 public released;

    address public beneficiary;

    event TokensReleased(address indexed to, uint256 amount);

    constructor(
        address _token,
        uint256 _startTime,
        uint256 _duration,
        uint256 _cliff,
        address _initialOwner
    ) Ownable(_initialOwner) {
        require(_token != address(0), "Invalid token");
        require(_initialOwner != address(0), "Invalid owner");
        require(_duration > 0, "Duration must be > 0");
        require(_cliff <= _duration, "Cliff cannot exceed duration");

        token = IERC20(_token);
        startTime = _startTime;
        duration = _duration;
        cliff = _cliff;
        beneficiary = _initialOwner;
    }

    function deposit(uint256 amount) external onlyOwner {
        require(amount > 0, "Amount must be > 0");
        totalVested += amount;
        require(token.transferFrom(msg.sender, address(this), amount), "Transfer failed");
    }

    function releasable() public view returns (uint256) {
        return vestedAmount() - released;
    }

    function vestedAmount() public view returns (uint256) {
        if (block.timestamp < startTime + cliff) {
            return 0;
        } else if (block.timestamp >= startTime + duration) {
            return totalVested;
        } else {
            return (totalVested * (block.timestamp - startTime)) / duration;
        }
    }

    function release() external {
        uint256 amount = releasable();
        require(amount > 0, "No tokens to release");

        released += amount;
        require(token.transfer(beneficiary, amount), "Transfer failed");
        emit TokensReleased(beneficiary, amount);
    }

    function setBeneficiary(address newBeneficiary) external onlyOwner {
        require(newBeneficiary != address(0), "Invalid address");
        beneficiary = newBeneficiary;
    }
}
