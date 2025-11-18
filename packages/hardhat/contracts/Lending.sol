// SPDX-License-Identifier: UNLICENSED
// All codes in this file is assisted by AI. 
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";
import "./Corn.sol";
import "./CornDEX.sol";

error Lending__InvalidAmount();
error Lending__TransferFailed();
error Lending__UnsafePositionRatio();
error Lending__BorrowingFailed();
error Lending__RepayingFailed();
error Lending__PositionSafe();
error Lending__NotLiquidatable();
error Lending__InsufficientLiquidatorCorn();

contract Lending is Ownable {
    uint256 private constant COLLATERAL_RATIO = 120; // 120% collateralization required
    uint256 private constant LIQUIDATOR_REWARD = 10; // 10% reward for liquidators

    Corn private i_corn;
    CornDEX private i_cornDEX;

    mapping(address => uint256) public s_userCollateral; // User's collateral balance
    mapping(address => uint256) public s_userBorrowed; // User's borrowed corn balance

    event CollateralAdded(address indexed user, uint256 indexed amount, uint256 price);
    event CollateralWithdrawn(address indexed user, uint256 indexed amount, uint256 price);
    event AssetBorrowed(address indexed user, uint256 indexed amount, uint256 price);
    event AssetRepaid(address indexed user, uint256 indexed amount, uint256 price);
    event Liquidation(
        address indexed user,
        address indexed liquidator,
        uint256 amountForLiquidator,
        uint256 liquidatedUserDebt,
        uint256 price
    );

    constructor(address _cornDEX, address _corn) Ownable(msg.sender) {
        i_cornDEX = CornDEX(_cornDEX);
        i_corn = Corn(_corn);
        i_corn.approve(address(this), type(uint256).max);
    }

    /**
     * @notice Allows users to add collateral to their account
     */
    function addCollateral() public payable {
        if(msg.value == 0){
            revert Lending__InvalidAmount();
        }
        //增加用户抵押记录
        s_userCollateral[msg.sender] += msg.value;
        //获取当前 ETH 对 CORN 的价格（1 ETH 可兑换多少 CORN）
        uint256 price = i_cornDEX.currentPrice();
        //触发声明，以便前端追踪
        emit CollateralAdded(msg.sender, msg.value, price);
    }

    /**
     * @notice Allows users to withdraw collateral as long as it doesn't make them liquidatable
     * @param amount The amount of collateral to withdraw
     */
    function withdrawCollateral(uint256 amount) public {
        if(amount == 0 || amount > s_userCollateral[msg.sender]){
            revert Lending__InvalidAmount();
        }
        //计算提取后的抵押余额
        uint256 remainingCollateral  = s_userCollateral[msg.sender] - amount;
        //获取当前 ETH 对 CORN 的价格
        uint256 price = i_cornDEX.currentPrice();
        // 计算剩余抵押的价值（单位：CORN）
        uint256 collateralValueInCorn = (remainingCollateral * price) / 1 ether;
        // 获取用户当前借出的 CORN 数量
        uint256 borrowed = s_userBorrowed[msg.sender];
        //如果用户有借款，检查抵押率是否仍然安全
        if(borrowed > 0){
            uint256 requiredCollateral = (borrowed * COLLATERAL_RATIO) / 100;
            if(collateralValueInCorn < requiredCollateral){
                revert Lending__UnsafePositionRatio();
            }
        }
        //更新用户抵押记录
        s_userCollateral[msg.sender] = remainingCollateral;
        //转出ETH给用户
        (bool sent,) = payable(msg.sender).call{value: amount}("");
        if (!sent){
             revert Lending__TransferFailed();
        }
        //触发事件
        emit CollateralWithdrawn(msg.sender, amount, price);
    }

    /**
     * @notice Calculates the total collateral value for a user based on their collateral balance
     * @param user The address of the user to calculate the collateral value for
     * @return uint256 The collateral value
     */
    function calculateCollateralValue(address user) public view returns (uint256) {
        uint256 collateralEth = s_userCollateral[user];
        uint256 price = i_cornDEX.currentPrice();
        return (collateralEth * price) / 1 ether;
    }

    /**
     * @notice Calculates the position ratio for a user to ensure they are within safe limits
     * @param user The address of the user to calculate the position ratio for
     * @return uint256 The position ratio
     */
    function _calculatePositionRatio(address user) internal view returns (uint256) {
        uint256 borrowed = s_userBorrowed[user];
        if(borrowed == 0){
            return type(uint256).max; // 没有借款，抵押率无限大
        }
        uint256 collateralValue = calculateCollateralValue(user); // 抵押 ETH 按 CORN 计价
        return (collateralValue * 100) / borrowed; // 返回百分比形式的抵押率
    }

    /**
     * @notice Checks if a user's position can be liquidated
     * @param user The address of the user to check
     * @return bool True if the position is liquidatable, false otherwise
     */
    function isLiquidatable(address user) public view returns (bool) {
        uint256 collateralRatio  =  _calculatePositionRatio(user);
        return collateralRatio < COLLATERAL_RATIO;
    }

    /**
     * @notice Internal view method that reverts if a user's position is unsafe
     * @param user The address of the user to validate
     */
    function _validatePosition(address user) internal view {
        if (isLiquidatable(user)){
            revert Lending__UnsafePositionRatio();
        }
    }

    /**
     * @notice Allows users to borrow corn based on their collateral
     * @param borrowAmount The amount of corn to borrow
     */
    function borrowCorn(uint256 borrowAmount) public {
        if (borrowAmount == 0) {
            revert Lending__InvalidAmount();
        }
        // 计算借款后的抵押率是否安全
        uint256 currentBorrowed = s_userBorrowed[msg.sender];
        uint256 newBorrowed = currentBorrowed + borrowAmount;

        uint256 collateralValue  = calculateCollateralValue(msg.sender);
        uint256 newCollateralRatio = (collateralValue * 100) / newBorrowed;

        if(newCollateralRatio < COLLATERAL_RATIO){
            revert Lending__UnsafePositionRatio();
        }
        //更新借款记录
        s_userBorrowed[msg.sender] = newBorrowed;
        // 转出 CORN 给用户
        bool success = i_corn.transfer(msg.sender, borrowAmount);
        if(! success){
            revert Lending__BorrowingFailed();
        }
        uint256 price = i_cornDEX.currentPrice();
        emit AssetBorrowed(msg.sender,borrowAmount,price);
    }

    /**
     * @notice Allows users to repay corn and reduce their debt
     * @param repayAmount The amount of corn to repay
     */
    function repayCorn(uint256 repayAmount) public {
        if(repayAmount == 0 || repayAmount > s_userBorrowed[msg.sender]){
            revert Lending__InvalidAmount();
        }
        bool success = i_corn.transferFrom(msg.sender, address(this), repayAmount);
        if(! success){
            revert Lending__RepayingFailed();
        }
        //更新借款记录
        s_userBorrowed[msg.sender] -= repayAmount;
        // 转出 CORN 给平台
        uint256 price = i_cornDEX.currentPrice();
        emit AssetRepaid(msg.sender,repayAmount,price);
    }

    /**
     * @notice Allows liquidators to liquidate unsafe positions
     * @param user The address of the user to liquidate
     * @dev The caller must have enough CORN to pay back user's debt
     * @dev The caller must have approved this contract to transfer the debt
     */
    function liquidate(address user) public {
        if (!isLiquidatable(user)) {
            revert Lending__NotLiquidatable();
        }
        uint256 debt = s_userBorrowed[user];
        // 清算人偿还用户的债务（CORN）
        bool success = i_corn.transferFrom(msg.sender, address(this), debt);
        if (!success) {
            revert Lending__InsufficientLiquidatorCorn();
        }
        uint256 price = i_cornDEX.currentPrice();
        // 清算人获得 110% 的抵押价值（即借款 + 10% 奖励）
        uint256 rewardInCorn = (debt * (100 + LIQUIDATOR_REWARD)) / 100;
        uint256 rewardInEth = (rewardInCorn * 1 ether) / price;

        uint256 collateral = s_userCollateral[user];
        if(rewardInEth > collateral){
            rewardInEth = collateral; // 最多只能拿走全部抵押
        }
        // 更新状态
        s_userCollateral[user] -= rewardInEth;
        s_userBorrowed[user] = 0;

        // 转 ETH 给清算人
        (bool sent,) = payable(msg.sender).call{value: rewardInEth}("");
        if(!sent){
             revert Lending__TransferFailed();
        }
        emit Liquidation(user, msg.sender, rewardInEth, debt, price);
    }
}
