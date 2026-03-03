// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title IQRHRPVerifier
 * @notice Interface for quantum-resistant hash-based proof verification.
 */
interface IQRHRPVerifier {
    function verifyProof(
        address user,
        bytes32 root,
        bytes calldata proof
    ) external view returns (bool valid);
}
