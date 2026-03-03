// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice CREATE2 helper for deterministic deployments (resurrection patterns).
contract ResurrectionDeployer {
    event Deployed(address indexed addr, bytes32 salt);

    function deploy(bytes memory bytecode, bytes32 salt) public returns (address) {
        address addr;
        assembly {
            addr := create2(0, add(bytecode, 0x20), mload(bytecode), salt)
        }
        require(addr != address(0), "deploy-failed");
        emit Deployed(addr, salt);
        return addr;
    }

    function computeAddress(bytes32 salt, bytes32 bytecodeHash, address deployer) public pure returns (address) {
        bytes32 data = keccak256(abi.encodePacked(bytes1(0xff), deployer, salt, bytecodeHash));
        return address(uint160(uint256(data)));
    }
}
