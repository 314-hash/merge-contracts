// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "../interfaces/IQRHRPVerifier.sol";

/**
 * @title MockQRHRPVerifier
 * @notice Development stub — always returns true for verification.
 */
contract MockQRHRPVerifier is IQRHRPVerifier {
    function verifyProof(
        address /* user */,
        bytes32 /* root */,
        bytes calldata /* proof */
    ) external pure override returns (bool valid) {
        return true; // Always accept proof for testing
    }
}
