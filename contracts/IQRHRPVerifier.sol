// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title IQRHRPVerifier
 * @notice Interface for quantum-resistant hash-based proof verification.
 */
interface IQRHRPVerifier {
    /**
     * @notice Verifies a quantum-resistant proof.
     * @param user The address of the user submitting the proof.
     * @param root The root hash (commitment).
     * @param proof The proof bytes.
     * @return valid True if the proof is valid.
     */
    function verifyProof(
        address user,
        bytes32 root,
        bytes calldata proof
    ) external view returns (bool valid);
}
