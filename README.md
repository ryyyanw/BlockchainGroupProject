# 💳 Over-Collateralized Lending Challenge

Build a lending and borrowing platform on Ethereum. Users deposit ETH as collateral and can borrow CORN tokens. The protocol maintains a 120% collateralization ratio and includes a liquidation mechanism.

![Hero Image](https://raw.githubusercontent.com/scaffold-eth/se-2-challenges/challenge-over-collateralized-lending/extension/packages/nextjs/public/hero.png)

## 📋 Overview

The Lending contract allows users to:
- Deposit ETH as collateral
- Borrow CORN tokens (up to 120% of collateral value)
- Repay loans
- Liquidate unsafe positions (10% reward for liquidators)

**Key Features:**
- 120% minimum collateralization ratio
- Automatic liquidation when positions become unsafe
- 10% liquidation reward for liquidators
- Price oracle via DEX contract

## 🚀 Quick Start

### Prerequisites
- Node.js (>= v20.18.3)
- Yarn
- Git

### Setup

1. **Start local blockchain:**
```bash
yarn chain
```

2. **Deploy contracts (in new terminal):**
```bash
yarn deploy
```

3. **Start frontend (in new terminal):**
```bash
yarn start
```

4. Open http://localhost:3000

> **Note:** Restart `yarn chain` and run `yarn deploy --reset` after contract changes.

## 📚 Challenge Checkpoints

### Checkpoint 0: Environment Setup
- Install dependencies
- Start local network
- Deploy contracts
- Launch frontend

### Checkpoint 1: Contract Overview
Review the `Lending.sol` contract structure:
- **Corn**: ERC20 token that can be borrowed
- **CornDEX**: DEX used for swapping and price oracle
- **Lending**: Main contract for deposits, loans, and liquidations
- **MovePrice**: Utility contract for price manipulation (testing)

**File:** `packages/hardhat/contracts/Lending.sol`

### Checkpoint 2: Add/Remove Collateral

**`addCollateral()`**
- Revert if `msg.value == 0`
- Update `s_userCollateral[msg.sender] += msg.value`
- Emit `CollateralAdded` event with current price

**`withdrawCollateral(uint256 amount)`**
- Revert if amount is 0 or exceeds user's collateral
- Calculate remaining collateral after withdrawal
- If user has debt, validate that remaining collateral value (in CORN) >= `(borrowed * COLLATERAL_RATIO) / 100`
- Update `s_userCollateral[msg.sender]`
- Transfer ETH to user
- Emit `CollateralWithdrawn` event

### Checkpoint 3: Helper Methods

**`calculateCollateralValue(address user)`**
- Returns user's ETH collateral value in CORN
- Formula: `(collateralEth * currentPrice()) / 1 ether`

**`_calculatePositionRatio(address user)`**
- Returns collateral-to-debt ratio as a percentage (e.g., 120 means 120%)
- Formula: `(collateralValue * 100) / borrowedAmount`
- Returns `type(uint256).max` if no debt

**`isLiquidatable(address user)`**
- Returns `true` if position ratio < 120%
- Formula: `_calculatePositionRatio(user) < COLLATERAL_RATIO`
- Since `_calculatePositionRatio` returns percentage form, direct comparison works

**`_validatePosition(address user)`**
- Reverts with `Lending__UnsafePositionRatio` if liquidatable
- Uses `isLiquidatable(user)` to check position safety
- Used to protect against unsafe operations

### Checkpoint 4: Borrowing & Repaying

**`borrowCorn(uint256 borrowAmount)`**
- Revert if `borrowAmount == 0`
- Calculate new borrowed amount: `newBorrowed = currentBorrowed + borrowAmount`
- Calculate new collateral ratio: `(collateralValue * 100) / newBorrowed`
- Validate: `newCollateralRatio >= COLLATERAL_RATIO` (must maintain 120% ratio)
- Update `s_userBorrowed[msg.sender] = newBorrowed`
- Transfer CORN from contract to user using `i_corn.transfer()`
- Emit `AssetBorrowed` event

**`repayCorn(uint256 repayAmount)`**
- Revert if amount is 0 or exceeds debt
- Transfer CORN from user to contract using `i_corn.transferFrom()`
- Update `s_userBorrowed[msg.sender] -= repayAmount`
- Emit `AssetRepaid` event

### Checkpoint 5: Liquidation

**`liquidate(address user)`**
- Revert if position not liquidatable
- Revert if liquidator lacks sufficient CORN
- Transfer CORN from liquidator to contract using `i_corn.transferFrom()`
- Clear borrower's debt: `s_userBorrowed[user] = 0`
- Calculate reward: `rewardInCorn = (debt * (100 + LIQUIDATOR_REWARD)) / 100`
- Convert to ETH: `rewardInEth = (rewardInCorn * 1 ether) / price`
- Cap at user's collateral: `rewardInEth = min(rewardInEth, userCollateral)`
- Update `s_userCollateral[user] -= rewardInEth`
- Transfer ETH collateral to liquidator
- Emit `Liquidation` event

**Liquidation Math:**
```
rewardInCorn = (debt * (100 + LIQUIDATOR_REWARD)) / 100  // 110% of debt in CORN
rewardInEth = (rewardInCorn * 1 ether) / price            // Convert to ETH
rewardInEth = min(rewardInEth, userCollateral)            // Cap at available collateral
```

## 🎯 Optional Side Quests

### Side Quest 1: Flash Loans
Implement flash loan functionality allowing users to borrow CORN without collateral, as long as it's repaid in the same transaction.

### Side Quest 2: Leverage Contract
Create a contract that automatically leverages positions by iteratively borrowing, swapping, and depositing.

## 📁 Project Structure

```
packages/
├── hardhat/
│   ├── contracts/        # Smart contracts
│   │   ├── Lending.sol   # Main lending contract
│   │   ├── Corn.sol      # ERC20 token
│   │   ├── CornDEX.sol   # DEX contract
│   │   └── MovePrice.sol  # Price manipulation utility
│   ├── deploy/           # Deployment scripts
│   └── test/             # Tests
└── nextjs/               # Frontend application
    ├── app/              # Next.js pages
    ├── components/       # React components
    └── hooks/            # Custom hooks
```

## 🔗 Resources

- [SpeedRun Ethereum](https://speedrunethereum.com) - Submit your challenge
- [Challenge Telegram Group](https://t.me/+xQr5d-oVhLMwZmUx) - Get help and connect with builders
- [Scaffold-ETH 2 Docs](https://docs.scaffoldeth.io) - Framework documentation
- [Scaffold-ETH 2 Website](https://scaffoldeth.io) - Learn more about the toolkit

## 🛠️ Scaffold-ETH 2

This project uses [Scaffold-ETH 2](https://github.com/scaffold-eth/scaffold-eth-2), a toolkit for building dApps on Ethereum.

**Tech Stack:**
- Next.js (App Router)
- RainbowKit
- Wagmi
- Hardhat
- TypeScript

**Features:**
- Contract hot reload
- Custom React hooks
- Pre-built components
- Burner wallet & local faucet
- Wallet integration

## 📝 Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for guidelines.

---

**Need Help?** Join the [Scaffold-ETH developers chat](https://t.me/joinchat/F7nCRK3kI93PoCOk)