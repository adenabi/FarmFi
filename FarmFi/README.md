# FarmFi Protocol

A decentralized yield farming protocol built on the Stacks blockchain that enables users to stake tokens and earn yields through an automated market maker mechanism.

## Overview

FarmFi allows users to provide liquidity to farming plots (liquidity pools) and earn rewards through a single transaction. The protocol implements a constant product formula similar to traditional AMMs, adapted for yield farming on Stacks.

## Key Features

- **Automated Yield Farming**: Stake tokens and earn yields automatically
- **Multiple Farm Plots**: Support for multiple independent farming pools with different token pairs
- **Slippage Protection**: Built-in minimum output parameters to protect against unfavorable trades
- **Fee System**: Configurable harvest fees that accrue to the protocol vault
- **Harvest History**: Complete tracking of all farming activities
- **Admin Controls**: Owner functions for managing protocol parameters and emergency pausing

## Core Concepts

### Farm Plots
Each farm plot is a liquidity pool with:
- **Seed Token**: The primary token for liquidity provision
- **Reward Token**: The reward token distributed to farmers
- **Reserves**: Liquidity reserves for both seed and reward tokens
- **Crops**: LP-style tokens representing share of the pool

### Farming Mechanism
The protocol uses a constant product formula where:
- Users stake tokens to provide liquidity
- Crops (LP tokens) are minted based on the pool's current ratio
- Users can harvest (withdraw) by burning crops to receive underlying tokens

## Contract Functions

### Read-Only Functions

#### `get-harvest-fee-rate`
Returns the current harvest fee rate in basis points.

```clarity
(get-harvest-fee-rate)
```

#### `get-plot`
Retrieves information about a specific farm plot.

```clarity
(get-plot plot-id)
```

Returns:
- `seed-token`: Principal of the seed token contract
- `reward-token`: Principal of the reward token contract
- `seed-reserve`: Amount of seed tokens in the pool
- `reward-reserve`: Amount of reward tokens in the pool
- `total-crops`: Total LP tokens (crops) in circulation
- `active`: Whether the plot is currently active

#### `get-farmer-stakes`
Gets a farmer's stake in a specific plot.

```clarity
(get-farmer-stakes farmer plot-id)
```

#### `calculate-harvest-yield`
Calculates the expected yield for a given stake amount.

```clarity
(calculate-harvest-yield plot-id amount-staked)
```

#### `get-harvest-history`
Retrieves historical data for a specific harvest transaction.

```clarity
(get-harvest-history harvest-id)
```

### Public Functions

#### `create-farm-plot`
**Owner Only** - Creates a new farming plot with specified token pairs.

```clarity
(create-farm-plot seed-token reward-token)
```

Parameters:
- `seed-token`: Principal address of the seed token contract
- `reward-token`: Principal address of the reward token contract

Requirements:
- Must be called by contract owner
- Contract must not be paused
- Seed and reward tokens must be different

#### `plant-initial-seeds`
Provides initial liquidity to a newly created farm plot.

```clarity
(plant-initial-seeds plot-id seed-amount reward-amount)
```

Parameters:
- `plot-id`: ID of the farm plot
- `seed-amount`: Amount of seed tokens to provide
- `reward-amount`: Amount of reward tokens to provide

Requirements:
- Plot must be active
- Both amounts must be greater than zero
- Can only be called once per plot (when total-crops is zero)

Returns: Initial crops minted (seed-amount × reward-amount)

#### `stake-and-farm`
Stakes tokens to provide liquidity and earn crops.

```clarity
(stake-and-farm plot-id amount-staked min-crops-out)
```

Parameters:
- `plot-id`: ID of the farm plot
- `amount-staked`: Amount of tokens to stake
- `min-crops-out`: Minimum crops expected (slippage protection)

Process:
1. Deducts harvest fee (default 0.3%)
2. Splits remaining amount equally between seed and reward portions
3. Calculates crops using: `(min(seed-portion, reward-portion) × total-crops) / max(seed-reserve, reward-reserve)`
4. Updates reserves and mints crops to farmer

#### `harvest-and-exit`
Burns crops to withdraw proportional share of underlying tokens.

```clarity
(harvest-and-exit plot-id crops-to-harvest min-amount-out)
```

Parameters:
- `plot-id`: ID of the farm plot
- `crops-to-harvest`: Amount of crops to burn
- `min-amount-out`: Minimum tokens expected out (slippage protection)

Process:
1. Calculates proportional share: `(crops × reserve) / total-crops`
2. Burns crops and transfers seed + reward tokens back to farmer
3. Updates reserves and farmer's stake

### Admin Functions

#### `set-harvest-fee`
**Owner Only** - Updates the harvest fee rate.

```clarity
(set-harvest-fee new-fee)
```

Parameters:
- `new-fee`: New fee in basis points (max 1000 = 10%)

#### `set-vault`
**Owner Only** - Updates the vault address for fee collection.

```clarity
(set-vault new-vault)
```

#### `toggle-pause`
**Owner Only** - Pauses or unpauses the contract.

```clarity
(toggle-pause)
```

#### `deactivate-farm-plot`
**Owner Only** - Deactivates a specific farm plot.

```clarity
(deactivate-farm-plot plot-id)
```

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | `err-owner-only` | Action restricted to contract owner |
| u101 | `err-invalid-amount` | Amount must be greater than zero |
| u102 | `err-insufficient-balance` | Insufficient stake balance |
| u103 | `err-farm-not-found` | Farm plot doesn't exist or is inactive |
| u104 | `err-slippage-exceeded` | Output below minimum threshold |
| u105 | `err-invalid-token` | Invalid token configuration |
| u106 | `err-already-initialized` | Plot already has initial liquidity |
| u107 | `err-not-initialized` | Action requires initialized state |
| u108 | `err-transfer-failed` | Token transfer failed |

## Fee Structure

Default harvest fee: **0.3%** (30 basis points)

Fees are deducted when users stake tokens and accrue to the protocol vault. The fee is applied before liquidity is added to the pool.

## Usage Example

### Creating and Initializing a Farm

```clarity
;; 1. Owner creates a new farm plot
(contract-call? .farmfi create-farm-plot .token-a .token-b)
;; Returns: (ok true) with plot-id 1

;; 2. Initial liquidity provider plants seeds
(contract-call? .farmfi plant-initial-seeds u1 u1000000 u1000000)
;; Returns: (ok u1000000000000) - initial crops minted
```

### Farming (Adding Liquidity)

```clarity
;; Stake 10,000 tokens with 1% slippage tolerance
(contract-call? .farmfi stake-and-farm u1 u10000 u9900)
;; Returns: (ok crops-amount)
```

### Harvesting (Removing Liquidity)

```clarity
;; Harvest 5,000 crops with 1% slippage tolerance
(contract-call? .farmfi harvest-and-exit u1 u5000 u9900)
;; Returns: (ok total-amount-out)
```

## Security Considerations

1. **No Token Transfers**: This contract manages accounting but doesn't handle actual token transfers. Integration requires a wrapper contract with proper token transfer logic.

2. **Slippage Protection**: Always set appropriate `min-crops-out` and `min-amount-out` values to protect against front-running.

3. **Initial Liquidity Risk**: The first liquidity provider sets the initial price ratio. Ensure balanced initial deposits.

4. **Integer Division**: Be aware of rounding in division operations, especially with small amounts.

5. **Pause Mechanism**: Owner can pause the contract in emergencies, preventing new stakes but allowing harvests.

## Development Status

⚠️ **Important**: This contract is missing actual token transfer implementations. Before production use:
- Add SIP-010 compliant token transfer calls
- Implement proper authorization checks for token transfers
- Add comprehensive test coverage
- Conduct security audits
- Verify arithmetic operations for edge cases