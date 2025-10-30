// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "@openzeppelin/contracts/access/AccessControl.sol";

/**
 * @title UserRegistry
 * @dev Manages user roles (SELLER, BUYER, ARBITER) and reputation for the entire platform.
 * This contract is the single source of truth for user roles.
 */
contract UserRegistry is AccessControl {
    bytes32 public constant SELLER_ROLE = keccak256("SELLER_ROLE");
    bytes32 public constant BUYER_ROLE = keccak256("BUYER_ROLE");
    bytes32 public constant ARBITER_ROLE = keccak256("ARBITER_ROLE");

    struct UserInfo {
        bool active;
        uint256 reputation;
    }

    mapping(address => UserInfo) public users;

    event UserRegistered(address indexed user, bytes32 indexed role);
    event UserRevoked(address indexed user, bytes32 indexed role);
    event ReputationUpdated(address indexed user, uint256 newScore);

    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
    }

    /**
     * @dev Registers a new seller.
     * @param account The address to grant the SELLER_ROLE to.
     */
    function registerSeller(address account) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _grantRole(SELLER_ROLE, account);
        users[account].active = true;
        emit UserRegistered(account, SELLER_ROLE);
    }

    /**
     * @dev Registers a new buyer.
     * @param account The address to grant the BUYER_ROLE to.
     */
    function registerBuyer(address account) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _grantRole(BUYER_ROLE, account);
        users[account].active = true;
        emit UserRegistered(account, BUYER_ROLE);
    }

    /**
     * @dev Registers a new arbiter.
     * @param account The address to grant the ARBITER_ROLE to.
     */
    function registerArbiter(address account) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _grantRole(ARBITER_ROLE, account);
        users[account].active = true;
        emit UserRegistered(account, ARBITER_ROLE);
    }

    /**
     * @dev Revokes a specific role from a user.
     * If the user has no other roles left, they are marked as inactive.
     * @param account The address of the user.
     * @param role The role to revoke.
     */
    function revokeRoleFor(address account, bytes32 role) external onlyRole(DEFAULT_ADMIN_ROLE) {
        require(hasRole(role, account), "User does not have this role");
        _revokeRole(role, account);
        
        // Deactivate user only if they have no other roles left
        if (!hasRole(SELLER_ROLE, account) && !hasRole(BUYER_ROLE, account) && !hasRole(ARBITER_ROLE, account)) {
            users[account].active = false;
        }
        emit UserRevoked(account, role);
    }

    /**
     * @dev Updates the reputation score for a user.
     * @param account The address of the user.
     * @param score The new reputation score.
     */
    function updateReputation(address account, uint256 score) external onlyRole(DEFAULT_ADMIN_ROLE) {
        users[account].reputation = score;
        emit ReputationUpdated(account, score);
    }
}