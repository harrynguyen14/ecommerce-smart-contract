// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "./OrderManager.sol";
import "./UserRegistry.sol";

contract DisputeResolver is AccessControl {
    bytes32 public constant ARBITER_ROLE = keccak256("ARBITER_ROLE");
    
    OrderManager public orderManager;
    UserRegistry public userRegistry;

    enum DisputeStatus { Open, Resolved }
    enum Ruling { None, BuyerWins, SellerWins }

    struct Dispute {
        uint256 id;
        uint256 orderId;
        address initiatedBy;
        string reason;
        DisputeStatus status;
        Ruling ruling;
        address arbiter;
    }

    uint256 public nextDisputeId;
    mapping(uint256 => Dispute) public disputes;
    mapping(uint256 => uint256) public orderToDisputeId;

    event DisputeCreated(uint256 indexed disputeId, uint256 indexed orderId, address indexed initiatedBy);
    event DisputeResolved(uint256 indexed disputeId, Ruling ruling, address indexed arbiter);

    constructor(address _orderManager, address _userRegistry) {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        orderManager = OrderManager(_orderManager);
        userRegistry = UserRegistry(_userRegistry);
    }

    modifier onlyArbiter() {
        require(userRegistry.hasRole(ARBITER_ROLE, msg.sender), "DisputeResolver: Not an arbiter");
        _;
    }

    function setUserRegistry(address _userRegistry) external onlyRole(DEFAULT_ADMIN_ROLE) {
        userRegistry = UserRegistry(_userRegistry);
    }

    function createDispute(uint256 orderId, string memory reason) external returns (uint256) {
        OrderManager.Order memory o = orderManager.getOrder(orderId);
        require(msg.sender == o.buyer || msg.sender == o.seller, "Not a participant in this order");
        require(o.status == OrderManager.OrderStatus.Disputed, "Order is not in a disputed state");
        require(orderToDisputeId[orderId] == 0, "A dispute for this order already exists");

        uint256 disputeId = ++nextDisputeId;
        disputes[disputeId] = Dispute({
            id: disputeId,
            orderId: orderId,
            initiatedBy: msg.sender,
            reason: reason,
            status: DisputeStatus.Open,
            ruling: Ruling.None,
            arbiter: address(0)
        });
        orderToDisputeId[orderId] = disputeId;

        emit DisputeCreated(disputeId, orderId, msg.sender);
        return disputeId;
    }

    function resolveDispute(uint256 disputeId, Ruling ruling) external onlyArbiter {
        Dispute storage d = disputes[disputeId];
        require(d.status == DisputeStatus.Open, "Dispute is already resolved");
        require(ruling == Ruling.BuyerWins || ruling == Ruling.SellerWins, "Invalid ruling");

        d.ruling = ruling;
        d.status = DisputeStatus.Resolved;
        d.arbiter = msg.sender;

        bool buyerWins = (ruling == Ruling.BuyerWins);
        orderManager.markOrderAsResolved(d.orderId, buyerWins);

        emit DisputeResolved(disputeId, ruling, msg.sender);
    }
}