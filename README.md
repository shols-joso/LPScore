# LPScore

A decentralized liquidity provider reputation system built on the Stacks blockchain using Clarity smart contracts. LPScore measures LP pool stability, impermanent loss management, and long-term position tracking with performance oracle integration.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage](#usage)
- [Contract Functions](#contract-functions)
- [Deployment](#deployment)
- [Security Notes](#security-notes)
- [License](#license)

## Overview

LPScore provides a comprehensive reputation scoring system for liquidity providers participating in DeFi protocols. The contract tracks provider behavior across multiple dimensions including position stability, impermanent loss performance, and long-term commitment to liquidity pools.

The scoring algorithm uses a weighted average approach:
- **Stability Score (40%)**: Measures consistency of liquidity provision based on withdrawal patterns
- **IL Management Score (30%)**: Evaluates how well providers manage impermanent loss
- **Longevity Score (30%)**: Rewards long-term position holders

## Features

### Pool Management
- Create and manage multiple liquidity pools with unique identifiers
- Track token pairs (token-a and token-b) for each pool
- Monitor total liquidity and provider counts per pool
- Pool activation/deactivation controls

### Position Tracking
- Register new LP positions with liquidity amounts and initial values
- Add to existing positions (deposits)
- Partial and full withdrawals with automatic state updates
- Track entry blocks, update blocks, and action counts

### Reputation Scoring
- Multi-dimensional scoring system with configurable weights
- Stability scoring based on withdrawal-to-deposit ratios
- Impermanent loss management scoring comparing current vs initial values
- Longevity scoring rewarding extended position holding
- Historical snapshot tracking for score progression

### Oracle Integration
- Authorized oracle system for external data feeds
- Pool performance metrics (APR, volatility, IL ratio)
- Position value updates for accurate IL calculations
- Oracle authorization management by contract owner

### Global Statistics
- Total pools count
- Total liquidity providers
- Total liquidity tracked across all pools

## Technical Specifications

| Specification | Value |
|---------------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Version | 1.0.0 |
| Score Precision | 6 decimal places (1,000,000) |
| Maximum Score | 100,000,000 (100 with 6 decimals) |
| Blocks Per Day | 144 (approximate) |
| Minimum Position Duration | 1,008 blocks (~7 days) |

### Score Weight Distribution

| Component | Weight |
|-----------|--------|
| Stability | 40% |
| IL Management | 30% |
| Longevity | 30% |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller lacks required permissions |
| u101 | ERR-POOL-NOT-FOUND | Referenced pool does not exist |
| u102 | ERR-POSITION-NOT-FOUND | Referenced position does not exist |
| u103 | ERR-INVALID-AMOUNT | Amount is zero or invalid |
| u104 | ERR-POOL-EXISTS | Pool already exists |
| u105 | ERR-POSITION-EXISTS | Position already exists |
| u106 | ERR-ORACLE-NOT-AUTHORIZED | Caller is not an authorized oracle |
| u107 | ERR-INVALID-SCORE | Score value is invalid |
| u108 | ERR-INSUFFICIENT-LIQUIDITY | Withdrawal exceeds available liquidity |
| u109 | ERR-INVALID-POOL-ID | Pool ID is invalid |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v1.0.0 or higher)
- [Node.js](https://nodejs.org/) (v16 or higher)
- npm or yarn package manager

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/LPScore.git
cd LPScore
```

2. Install dependencies:
```bash
cd LPScore_contract
npm install
```

3. Verify Clarinet installation:
```bash
clarinet --version
```

4. Run contract checks:
```bash
clarinet check
```

## Usage

### Running Tests

Execute the test suite using Vitest:

```bash
cd LPScore_contract
npm test
```

### Local Development Console

Start the Clarinet console for interactive testing:

```bash
cd LPScore_contract
clarinet console
```

### Example Interactions

#### Create a Pool (Admin Only)

```clarity
(contract-call? .LPScore create-pool "STX-USDC" 'SP1TOKEN_A 'SP2TOKEN_B)
```

#### Register an LP Position

```clarity
(contract-call? .LPScore register-position u1 u1000000 u1000000)
```

#### Add Liquidity to Existing Position

```clarity
(contract-call? .LPScore register-position u1 u500000 u500000)
```

#### Withdraw from Position

```clarity
(contract-call? .LPScore withdraw-position u1 u250000)
```

#### Update Reputation Score

```clarity
(contract-call? .LPScore update-reputation-score u1)
```

#### Query Provider Reputation

```clarity
(contract-call? .LPScore get-reputation 'SP1PROVIDER_ADDRESS)
```

#### Preview Position Score (Read-Only)

```clarity
(contract-call? .LPScore preview-position-score u1 'SP1PROVIDER_ADDRESS)
```

## Contract Functions

### Administrative Functions

| Function | Access | Description |
|----------|--------|-------------|
| `transfer-ownership (new-owner principal)` | Owner | Transfer contract ownership |
| `add-oracle (oracle principal)` | Owner | Authorize an oracle address |
| `remove-oracle (oracle principal)` | Owner | Revoke oracle authorization |
| `create-pool (pool-name (string-ascii 64)) (token-a principal) (token-b principal)` | Owner | Create a new liquidity pool |
| `deactivate-pool (pool-id uint)` | Owner | Deactivate an existing pool |

### Position Management Functions

| Function | Access | Description |
|----------|--------|-------------|
| `register-position (pool-id uint) (liquidity-amount uint) (initial-value uint)` | Public | Register new position or add to existing |
| `withdraw-position (pool-id uint) (withdraw-amount uint)` | Public | Withdraw liquidity from position |
| `update-reputation-score (pool-id uint)` | Public | Recalculate and update caller's reputation |

### Oracle Functions

| Function | Access | Description |
|----------|--------|-------------|
| `update-pool-performance (pool-id uint) (avg-apr uint) (volatility-index uint) (il-ratio uint)` | Oracle | Update pool performance metrics |
| `update-position-value (pool-id uint) (provider principal) (new-value uint)` | Oracle | Update position's current value |

### Read-Only Functions

| Function | Returns | Description |
|----------|---------|-------------|
| `get-pool (pool-id uint)` | Pool data | Get pool information |
| `get-position (pool-id uint) (provider principal)` | Position data | Get LP position details |
| `get-reputation (provider principal)` | Reputation data | Get provider's full reputation |
| `get-pool-performance (pool-id uint)` | Performance data | Get pool performance metrics |
| `get-provider-score (provider principal)` | uint | Get provider's overall score |
| `get-total-pools` | uint | Get total number of pools |
| `get-total-providers` | uint | Get total number of LP providers |
| `get-total-liquidity` | uint | Get total tracked liquidity |
| `is-oracle-authorized (oracle principal)` | bool | Check oracle authorization |
| `get-contract-owner` | principal | Get current contract owner |
| `get-provider-snapshot (provider principal) (snapshot-id uint)` | Snapshot data | Get historical snapshot |
| `get-provider-snapshot-count (provider principal)` | uint | Get number of snapshots |
| `preview-position-score (pool-id uint) (provider principal)` | Score breakdown | Preview score without state change |
| `get-position-duration (pool-id uint) (provider principal)` | uint | Get position age in blocks |
| `meets-min-duration (pool-id uint) (provider principal)` | bool | Check minimum duration requirement |

### Data Structures

#### Pool Data
```clarity
{
    pool-name: (string-ascii 64),
    token-a: principal,
    token-b: principal,
    total-liquidity: uint,
    stability-index: uint,
    created-at: uint,
    is-active: bool,
    total-providers: uint
}
```

#### LP Position Data
```clarity
{
    liquidity-amount: uint,
    entry-block: uint,
    last-update-block: uint,
    initial-value: uint,
    current-value: uint,
    withdrawals-count: uint,
    deposits-count: uint,
    is-active: bool
}
```

#### Reputation Data
```clarity
{
    overall-score: uint,
    stability-score: uint,
    il-management-score: uint,
    longevity-score: uint,
    total-positions: uint,
    active-positions: uint,
    last-updated: uint,
    total-value-locked: uint
}
```

## Deployment

### Testnet Deployment

1. Configure your deployment settings in `settings/Devnet.toml` or create a testnet configuration.

2. Deploy using Clarinet:
```bash
cd LPScore_contract
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Create a mainnet configuration file in the `settings` directory.

2. Ensure your wallet has sufficient STX for deployment fees.

3. Deploy to mainnet:
```bash
clarinet deployments generate --mainnet
clarinet deployments apply --mainnet
```

### Post-Deployment Setup

1. **Add Authorized Oracles**: After deployment, add trusted oracle addresses:
```clarity
(contract-call? .LPScore add-oracle 'SP1ORACLE_ADDRESS)
```

2. **Create Initial Pools**: Set up liquidity pools for tracking:
```clarity
(contract-call? .LPScore create-pool "POOL-NAME" 'TOKEN_A 'TOKEN_B)
```

3. **Configure Oracle Data Feeds**: Ensure oracles begin submitting pool performance data.

## Security Notes

### Access Control
- **Owner Functions**: Pool creation, pool deactivation, and oracle management are restricted to the contract owner
- **Oracle Functions**: Only authorized oracles can update pool performance metrics and position values
- **Public Functions**: Position registration, withdrawal, and score updates are accessible to any user

### Best Practices

1. **Oracle Trust**: Only authorize trusted oracle addresses. Malicious oracles could manipulate position values and affect reputation scores.

2. **Position Verification**: The contract tracks positions but does not handle actual token transfers. Integrate with your LP token contracts separately.

3. **Score Interpretation**: Scores use 6 decimal precision. A score of 50,000,000 represents 50.000000 out of 100.

4. **Minimum Duration**: Positions must be held for at least 1,008 blocks (~7 days) to receive full longevity benefits.

5. **Withdrawal Impact**: Frequent withdrawals negatively impact stability scores. Design your LP strategy accordingly.

### Limitations

- The contract tracks reputation metadata only; it does not custody or transfer tokens
- Oracle data accuracy depends on external data providers
- Historical snapshots are stored on-chain, consuming storage costs
- Score calculations are based on block heights, not timestamps

### Audit Status

This contract has not been audited. Use at your own risk in production environments. A professional security audit is recommended before mainnet deployment with significant value at stake.

## License

This project is open source. See the LICENSE file for details.

---

For questions, issues, or contributions, please open an issue on the project repository.
