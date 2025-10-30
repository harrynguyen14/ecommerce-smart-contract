// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "./ProductRegistry.sol";
import "./Escrow.sol";
import "./UserRegistry.sol";

/**
 * @title OrderManager
 * @dev Manages the entire lifecycle of an order, from creation to completion or dispute resolution.
 * It coordinates between ProductRegistry, Escrow, and UserRegistry.
 */
contract OrderManager is AccessControl {
    bytes32 public constant BUYER_ROLE = keccak256("BUYER_ROLE");
    bytes32 public constant SELLER_ROLE = keccak256("SELLER_ROLE");

    UserRegistry public userRegistry;
    ProductRegistry public productRegistry;
    Escrow public escrow;
    address public disputeResolver;

    enum OrderStatus { Created, Paid, SellerConfirmed, BuyerConfirmed, Completed, Cancelled, Disputed, Resolved }

    struct Order {
        uint256 id;
        uint256 productId;
        address buyer;
        address seller;
        uint256 quantity;
        uint256 totalPrice;
        address token; 
        OrderStatus status;
    }

    uint256 public nextOrderId;
    mapping(uint256 => Order) public orders;
    mapping(address => uint256[]) public buyerOrders;
    mapping(address => uint256[]) public sellerOrders;

    event OrderCreated(uint256 indexed orderId, uint256 indexed productId, address indexed buyer, address seller, uint256 quantity, uint256 totalPrice, address token);
    event OrderPaid(uint256 indexed orderId);
    event OrderStatusChanged(uint256 indexed orderId, OrderStatus newStatus);

    constructor(address _productRegistry, address _escrow, address _userRegistry) {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        productRegistry = ProductRegistry(_productRegistry);
        escrow = Escrow(_escrow);
        userRegistry = UserRegistry(_userRegistry);
    }

    modifier onlyBuyer() {
        require(userRegistry.hasRole(BUYER_ROLE, msg.sender), "OrderManager: Not a buyer");
        _;
    }

    modifier onlySeller() {
        require(userRegistry.hasRole(SELLER_ROLE, msg.sender), "OrderManager: Not a seller");
        _;
    }

    modifier onlyOrderBuyer(uint256 orderId) {
        require(orders[orderId].buyer == msg.sender, "OrderManager: Not the order buyer");
        _;
    }

    modifier onlyOrderSeller(uint256 orderId) {
        require(orders[orderId].seller == msg.sender, "OrderManager: Not the order seller");
        _;
    }

    function setDisputeResolver(address _resolver) external onlyRole(DEFAULT_ADMIN_ROLE) {
        disputeResolver = _resolver;
    }

    function setUserRegistry(address _userRegistry) external onlyRole(DEFAULT_ADMIN_ROLE) {
        userRegistry = UserRegistry(_userRegistry);
    }

    function createOrder(uint256 productId, uint256 quantity, address token) external onlyBuyer returns (uint256) {
        ProductRegistry.Product memory product = productRegistry.getProduct(productId);
        require(product.active, "Product is inactive");
        require(quantity > 0 && quantity <= product.quantity, "Invalid quantity");
        require(escrow.allowedTokens(token), "Token not allowed for escrow");

        uint256 total = product.price * quantity;
        uint256 orderId = ++nextOrderId;
        orders[orderId] = Order({
            id: orderId,
            productId: productId,
            buyer: msg.sender,
            seller: product.seller, 
            quantity: quantity,
            totalPrice: total,
            token: token,
            status: OrderStatus.Created
        });

        buyerOrders[msg.sender].push(orderId);
        sellerOrders[product.seller].push(orderId);
        emit OrderCreated(orderId, productId, msg.sender, product.seller, quantity, total, token);
        return orderId;
    }

    function payOrder(uint256 orderId) external onlyOrderBuyer(orderId) {
        Order storage o = orders[orderId];
        require(o.status == OrderStatus.Created, "Order must be in 'Created' state");
        IERC20 token = IERC20(o.token);
        
        require(token.transferFrom(msg.sender, address(escrow), o.totalPrice), "ERC20 transfer failed");
        escrow.recordDeposit(orderId, o.token, o.totalPrice);

        productRegistry.decreaseQuantity(o.productId, o.quantity);

        o.status = OrderStatus.Paid;
        emit OrderPaid(orderId);
    }

    function sellerConfirm(uint256 orderId) external onlyOrderSeller(orderId) {
        Order storage o = orders[orderId];
        require(o.status == OrderStatus.Paid, "Order must be in 'Paid' state");
        
        o.status = OrderStatus.SellerConfirmed;
        emit OrderStatusChanged(orderId, OrderStatus.SellerConfirmed);
        escrow.releaseToSeller(orderId, o.token, o.seller);
        o.status = OrderStatus.Completed;
        emit OrderStatusChanged(orderId, OrderStatus.Completed);
    }

    function openDispute(uint256 orderId) external {
        Order storage o = orders[orderId];
        require(msg.sender == o.buyer || msg.sender == o.seller, "Not a participant in this order");
        require(o.status == OrderStatus.Paid || o.status == OrderStatus.SellerConfirmed, "Order cannot be disputed at this stage");
        
        o.status = OrderStatus.Disputed;
        emit OrderStatusChanged(orderId, OrderStatus.Disputed);
    }

    function markOrderAsResolved(uint256 orderId, bool buyerWins) external {
        require(msg.sender == disputeResolver || hasRole(DEFAULT_ADMIN_ROLE, msg.sender), "Not authorized resolver");
        Order storage o = orders[orderId];
        require(o.status == OrderStatus.Disputed, "Order is not in dispute");
        
        if (buyerWins) {
            escrow.refundToBuyer(orderId, o.token, o.buyer);
            productRegistry.increaseQuantity(o.productId, o.quantity);
        } else {
            escrow.releaseToSeller(orderId, o.token, o.seller);
        }

        o.status = OrderStatus.Resolved;
        emit OrderStatusChanged(orderId, OrderStatus.Resolved);
    }

    function getOrder(uint256 orderId) external view returns (Order memory) {
        return orders[orderId];
    }
}