// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";

contract GovernanceSimple is AccessControl {
    bytes32 public constant PROPOSER = keccak256("PROPOSER");
    bytes32 public constant EXECUTOR = keccak256("EXECUTOR");

    struct Proposal {
        address proposer;
        bytes callData;
        address target;
        uint256 votesFor;
        uint256 votesAgainst;
        uint256 endBlock;
        bool executed;
    }

    Proposal[] public proposals;

    event ProposalCreated(uint256 indexed id, address indexed proposer, address target);
    event Voted(uint256 indexed id, address indexed voter, bool support);
    event Executed(uint256 indexed id);

    constructor(address admin) {
        // grant initial admin and give admin proposer & executor roles for bootstrapping
        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(PROPOSER, admin);
        _grantRole(EXECUTOR, admin);
    }

    function propose(address target, bytes calldata callData, uint256 durationBlocks)
        external
        onlyRole(PROPOSER)
        returns (uint256)
    {
        proposals.push(Proposal({
            proposer: msg.sender,
            callData: callData,
            target: target,
            votesFor: 0,
            votesAgainst: 0,
            endBlock: block.number + durationBlocks,
            executed: false
        }));
        uint256 id = proposals.length - 1;
        emit ProposalCreated(id, msg.sender, target);
        return id;
    }

    function vote(uint256 id, bool support) external {
        Proposal storage p = proposals[id];
        require(block.number <= p.endBlock, "ended");
        if (support) p.votesFor++; else p.votesAgainst++;
        emit Voted(id, msg.sender, support);
    }

    function execute(uint256 id) external onlyRole(EXECUTOR) {
        Proposal storage p = proposals[id];
        require(block.number > p.endBlock, "not-ended");
        require(!p.executed, "done");
        require(p.votesFor > p.votesAgainst, "failed");
        (bool ok,) = p.target.call(p.callData);
        require(ok, "call-failed");
        p.executed = true;
        emit Executed(id);
    }
}
