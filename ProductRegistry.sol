// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "./UserRegistry.sol";

/**
 * @title ProductRegistry
 * @dev Manages product listings. Relies on UserRegistry for seller role verification.
 */
contract ProductRegistry is AccessControl {
    bytes32 public constant SELLER_ROLE = keccak256("SELLER_ROLE");
    UserRegistry public userRegistry;

    struct Product {
        uint256 id;
        address seller;
        string name;
        string description;
        string categories;
        uint256 price;
        uint256 quantity;
        string metadataURL;
        bool active;
    }

    struct ProductUpdateRequest {
        string name;
        string description;
        string categories;
        uint256 price;
        uint256 quantity;
        string metadataURL;
        bool hasName;
        bool hasDescription;
        bool hasCategories;
        bool hasPrice;
        bool hasQuantity;
        bool hasMetadataURL;
    }

    uint256 public nextProductId;
    mapping(uint256 => Product) public products;
    mapping(address => uint256[]) public sellerProducts;
    address public orderManager; 

    event ProductCreated(uint256 indexed productId, address indexed seller, string name, uint256 price, uint256 quantity);
    event ProductUpdated(uint256 indexed productId);
    event ProductDeactivated(uint256 indexed productId, address indexed seller);

    constructor(address _userRegistryAddress) {
        require(_userRegistryAddress != address(0), "UserRegistry: Invalid address");
        userRegistry = UserRegistry(_userRegistryAddress);
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
    }

    modifier onlySeller() {
        require(userRegistry.hasRole(SELLER_ROLE, msg.sender), "ProductRegistry: Not a seller");
        _;
    }

    modifier onlyProductOwner(uint256 productId) {
        require(products[productId].seller == msg.sender, "ProductRegistry: Not product owner");
        _;
    }

    modifier onlyOrderManager() {
        require(msg.sender == orderManager, "ProductRegistry: Only OrderManager");
        _;
    }

    function setUserRegistry(address _userRegistryAddress) external onlyRole(DEFAULT_ADMIN_ROLE) {
        require(_userRegistryAddress != address(0), "UserRegistry: Invalid address");
        userRegistry = UserRegistry(_userRegistryAddress);
    }

    function setOrderManager(address _orderManagerAddress) external onlyRole(DEFAULT_ADMIN_ROLE) {
        require(_orderManagerAddress != address(0), "OrderManager: Invalid address");
        orderManager = _orderManagerAddress;
    }

    function createProduct(
        string memory name,
        string memory description,
        string memory categories,
        uint256 price,
        uint256 quantity,
        string memory metadataURL
    ) external onlySeller {
        require(bytes(name).length > 0, "Product name is required");
        require(price > 0, "Price must be greater than zero");
        require(quantity > 0, "Quantity must be greater than zero");

        uint256 productId = ++nextProductId;
        products[productId] = Product({
            id: productId,
            seller: msg.sender,
            name: name,
            description: description,
            categories: categories,
            price: price,
            quantity: quantity,
            metadataURL: metadataURL,
            active: true
        });
        sellerProducts[msg.sender].push(productId);

        emit ProductCreated(productId, msg.sender, name, price, quantity);
    }

    function updateProduct(uint256 productId, ProductUpdateRequest calldata update)
        external
        onlySeller
        onlyProductOwner(productId)
    {
        Product storage p = products[productId];
        require(p.active, "Product is inactive");

        if (update.hasName) p.name = update.name;
        if (update.hasDescription) p.description = update.description;
        if (update.hasCategories) p.categories = update.categories;
        if (update.hasPrice) p.price = update.price;
        if (update.hasQuantity) p.quantity = update.quantity;
        if (update.hasMetadataURL) p.metadataURL = update.metadataURL;
        
        emit ProductUpdated(productId);
    }

    function deactivateProduct(uint256 productId) external onlySeller onlyProductOwner(productId) {
        Product storage p = products[productId];
        require(p.active, "Product already inactive");
        p.active = false;
        emit ProductDeactivated(productId, msg.sender);
    }

    function decreaseQuantity(uint256 productId, uint256 qty) external onlyOrderManager {
        Product storage p = products[productId];
        require(p.active, "Product is inactive");
        require(qty > 0 && p.quantity >= qty, "Insufficient quantity");
        p.quantity -= qty;
    }

    function increaseQuantity(uint256 productId, uint256 qty) external onlyOrderManager {
        require(qty > 0, "Quantity must be > 0");
        Product storage p = products[productId];
        p.quantity += qty;
    }

    function getProduct(uint256 productId) external view returns (Product memory) {
        return products[productId];
    }
    
    function getSellerProducts(address seller) external view returns (uint256[] memory) {
        return sellerProducts[seller];
    }
}