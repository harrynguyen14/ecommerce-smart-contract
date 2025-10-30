// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/AccessControl.sol";

/**
 * @title Escrow
 * @dev Securely holds funds for transactions. Only allows trusted contracts (OrderManager, DisputeResolver)
 * or admins to trigger fund movements.
 */
contract Escrow is ReentrancyGuard, AccessControl {
    
    mapping(uint256 => mapping(address => uint256)) public deposits;
    mapping(address => bool) public allowedTokens; 

    address public orderManager;
    address public disputeResolver;
    address public treasury;
    uint256 public platformFeeBps; // Basis points (1% = 100)

    event Deposited(uint256 indexed orderId, address indexed token, uint256 amount);
    event Released(uint256 indexed orderId, address indexed token, address indexed recipient, uint256 amount, uint256 fee);
    event Refunded(uint256 indexed orderId, address indexed token, address indexed recipient, uint256 amount);
    
    modifier onlyOrderManagerOrResolver() {
        require(msg.sender == orderManager || msg.sender == disputeResolver, "Escrow: Caller is not authorized");
        _;
    }

    constructor(address _treasury, uint256 _platformFeeBps) {
        require(_treasury != address(0), "Treasury address cannot be zero");
        require(_platformFeeBps <= 500, "Fee cannot exceed 5%"); // 5% cap
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        treasury = _treasury;
        platformFeeBps = _platformFeeBps;
    }

    function setTokenAllowed(address token, bool isAllowed) external onlyRole(DEFAULT_ADMIN_ROLE) {
        allowedTokens[token] = isAllowed;
    }

    function setOrderManager(address _manager) external onlyRole(DEFAULT_ADMIN_ROLE) {
        orderManager = _manager;
    }

    function setDisputeResolver(address _resolver) external onlyRole(DEFAULT_ADMIN_ROLE) {
        disputeResolver = _resolver;
    }
    
    function recordDeposit(uint256 orderId, address token, uint256 amount) external nonReentrant {
        require(msg.sender == orderManager, "Escrow: Only OrderManager can record deposits");
        require(allowedTokens[token], "Token is not allowed");
        deposits[orderId][token] += amount;
        emit Deposited(orderId, token, amount);
    }

    function releaseToSeller(uint256 orderId, address token, address seller) external nonReentrant onlyOrderManagerOrResolver {
        uint256 balance = deposits[orderId][token];
        require(balance > 0, "No funds to release");
        deposits[orderId][token] = 0;

        uint256 fee = (balance * platformFeeBps) / 10000;
        uint256 payout = balance - fee;

        if (fee > 0) {
            IERC20(token).transfer(treasury, fee);
        }
        IERC20(token).transfer(seller, payout);
        emit Released(orderId, token, seller, payout, fee);
    }

    function refundToBuyer(uint256 orderId, address token, address buyer) external nonReentrant onlyOrderManagerOrResolver {
        uint256 balance = deposits[orderId][token];
        require(balance > 0, "No funds to refund");
        deposits[orderId][token] = 0;

        IERC20(token).transfer(buyer, balance);
        emit Refunded(orderId, token, buyer, balance);
    }
}