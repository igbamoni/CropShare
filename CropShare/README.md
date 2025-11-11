# CropShare Protocol

> Decentralized Agricultural Harvest Financing on Stacks Blockchain

CropShare is a peer-to-peer agricultural financing protocol that connects farmers seeking capital with investors looking to fund harvest cycles. Built on the Stacks blockchain, it provides transparent, trustless financing for agricultural projects with built-in incentives and protections for both parties.

## Overview

CropShare enables:
- **Farmers** to secure funding for harvest cycles by depositing seed capital and offering yield returns
- **Investors** to earn returns by financing agricultural projects with transparent terms
- **Cooperative** to facilitate transactions and earn fees for platform maintenance

The protocol uses smart contracts to automate the entire lifecycle from planning through harvest completion, with built-in protections against default through collateral requirements.

## Key Features

### 🌱 Harvest Planning
Farmers create harvest plans specifying funding needs, yield percentages, and growing periods.

### 💰 Seed Deposit Collateral
Farmers must deposit at least 150% of requested funding as collateral, protecting investors.

### ⏰ Time-Based Maturity
Each harvest has a defined growing period measured in blockchain blocks.

### 🔒 Automated Settlement
Smart contracts automatically handle fund transfers and fee distributions.

### ⚠️ Withered Crop Protection
Investors can claim collateral if farmers fail to complete harvest by maturity date.

### 📊 Reputation Tracking
The protocol tracks statistics for both farmers and investors, building on-chain reputation.

## How It Works

### The Harvest Lifecycle

```
1. PLANNING → 2. GROWING → 3. HARVESTED/WITHERED
```

#### Stage 1: Planning (STAGE_PLANNING)

A farmer creates a harvest plan by calling `plan-harvest`:
- Specifies funding needed and expected yield percentage
- Deposits seed capital (minimum 150% of funding amount)
- Sets growing period in blocks
- Harvest enters planning stage, awaiting investor

#### Stage 2: Growing (STAGE_GROWING)

An investor funds the harvest by calling `invest-in-harvest`:
- Transfers funding amount directly to farmer
- Maturity block is calculated (current block + growing period)
- Farmer can now use capital for harvest operations
- Clock starts ticking toward maturity

#### Stage 3: Completion

Two possible outcomes:

**Success - Harvested (STAGE_HARVESTED)**
- Farmer calls `complete-harvest` before maturity block
- Investor receives principal + yield - cooperative fee (2.5%)
- Farmer receives seed deposit back
- Everyone profits

**Failure - Withered (STAGE_WITHERED)**
- Maturity block passes without completion
- Investor calls `claim-withered-crop`
- Investor receives the seed deposit as compensation
- Farmer loses collateral

## Contract Architecture

### Constants

```clarity
STAGE_PLANNING   = 0  // Awaiting investor
STAGE_GROWING    = 1  // Funded, in progress
STAGE_HARVESTED  = 2  // Successfully completed
STAGE_WITHERED   = 3  // Failed, past maturity
```

### Data Structures

**Harvest Record**
```clarity
{
  farmer: principal,              // Harvest creator
  investor: (optional principal), // Harvest funder
  funding-needed: uint,           // Capital required
  seed-deposit: uint,             // Collateral amount
  yield-percentage: uint,         // Basis points (500 = 5%)
  growing-period: uint,           // Duration in blocks
  stage: uint,                    // Current lifecycle stage
  planned-at: uint,               // Creation block
  invested-at: (optional uint),   // Funding block
  harvested-at: (optional uint),  // Completion block
  maturity-block: (optional uint) // Deadline block
}
```

### State Variables

- `harvest-counter`: Total number of harvests created
- `cooperative-fee-rate`: Platform fee in basis points (default: 250 = 2.5%)
- `total-harvests-planned`: Cumulative harvest count
- `total-investment-volume`: Total STX invested through platform

## Functions Reference

### Public Functions

#### `plan-harvest`
Creates a new harvest plan.

**Parameters:**
- `funding-needed` (uint): Amount of STX needed
- `seed-deposit` (uint): Collateral amount (≥150% of funding)
- `yield-percentage` (uint): Return rate in basis points
- `growing-period` (uint): Duration in blocks

**Returns:** Harvest ID

**Validations:**
- Funding amount must be > 0
- Seed deposit must be ≥ 150% of funding
- Growing period must be > 0

---

#### `invest-in-harvest`
Fund an existing harvest plan.

**Parameters:**
- `harvest-id` (uint): ID of harvest to fund

**Returns:** Success boolean

**Requirements:**
- Harvest must be in PLANNING stage
- Harvest must not have existing investor
- Caller must have sufficient STX balance

---

#### `complete-harvest`
Mark harvest as successfully completed and distribute funds.

**Parameters:**
- `harvest-id` (uint): ID of harvest to complete

**Returns:** Success boolean

**Requirements:**
- Caller must be the farmer
- Harvest must be in GROWING stage
- Must be called before maturity block

**Actions:**
1. Calculates payout: principal + yield
2. Deducts cooperative fee (2.5%)
3. Transfers payout to investor
4. Transfers fee to cooperative
5. Returns seed deposit to farmer

---

#### `claim-withered-crop`
Allows investor to claim collateral from failed harvest.

**Parameters:**
- `harvest-id` (uint): ID of withered harvest

**Returns:** Success boolean

**Requirements:**
- Caller must be the investor
- Harvest must be in GROWING stage
- Current block must be > maturity block

**Actions:**
1. Transfers seed deposit to investor
2. Marks harvest as WITHERED

---

#### `cancel-harvest-plan`
Cancel an unfunded harvest and retrieve seed deposit.

**Parameters:**
- `harvest-id` (uint): ID of harvest to cancel

**Returns:** Success boolean

**Requirements:**
- Caller must be the farmer
- Harvest must be in PLANNING stage
- No investor must exist

---

#### `update-cooperative-fee`
Update the platform fee rate (admin only).

**Parameters:**
- `new-fee` (uint): New fee in basis points (max 1000 = 10%)

**Returns:** Success boolean

**Requirements:**
- Caller must be FARM_MASTER
- Fee must be ≤ 10%

### Read-Only Functions

- `get-harvest`: Retrieve harvest details
- `get-harvest-counter`: Get total harvest count
- `get-cooperative-fee`: Get current fee rate
- `get-farmer-harvest-count`: Get farmer's harvest count
- `get-farmer-total-funded`: Get total funding received by farmer
- `get-investor-total-invested`: Get total investment by investor
- `get-total-harvests`: Get platform harvest count
- `get-total-investment-volume`: Get total STX invested
- `calculate-harvest-payout`: Calculate expected payout for harvest
- `is-crop-withered`: Check if harvest has passed maturity

## Economics

### Fee Structure

**Cooperative Fee:** 2.5% (250 basis points) of total payout
- Deducted from investor's return upon successful completion
- Paid to FARM_MASTER (platform operator)
- Adjustable by admin (max 10%)

### Example Calculation

```
Funding Needed:    1,000 STX
Seed Deposit:      1,500 STX (150%)
Yield Percentage:  500 basis points (5%)

Investor Outlay:   1,000 STX
Farmer Collateral: 1,500 STX

--- On Success ---
Gross Payout:      1,050 STX (1,000 + 5%)
Cooperative Fee:   26.25 STX (2.5% of 1,050)
Investor Receives: 1,023.75 STX
Farmer Receives:   1,500 STX (deposit returned)

Investor Profit:   23.75 STX (2.375% net)
Farmer Cost:       26.25 STX (cost of capital)

--- On Failure ---
Investor Receives: 1,500 STX (seed deposit)
Investor Profit:   500 STX (50% gain)
Farmer Loses:      1,500 STX (forfeited collateral)
```

### Incentive Alignment

**For Farmers:**
- Access to capital without traditional banking
- Strong incentive to complete on time (150% collateral at risk)
- Build on-chain reputation for future harvests

**For Investors:**
- Yield generation from agricultural financing
- Downside protection via over-collateralization
- Transparent, verifiable terms

**For Platform:**
- Fee revenue from successful harvests
- Grows agricultural financing ecosystem
- Creates sustainable farmer/investor network

## Security Mechanisms

### Collateral Requirements
Minimum 150% seed deposit protects investors from farmer default. Even if harvest fails, investors recover more than their principal.

### Time-Lock Protection
Maturity blocks create hard deadlines. Farmers can't indefinitely delay completion.

### Principal Protection
Investors transfer funds directly to farmers, eliminating custody risk.

### Stage Gates
Each function validates current harvest stage, preventing invalid state transitions.

### Authorization Checks
Critical functions verify caller identity (farmer, investor, admin).

## Getting Started

### For Farmers

1. **Plan Your Harvest**
   ```clarity
   (contract-call? .cropshare plan-harvest 
     u1000000      ;; 1,000 STX funding needed
     u1500000      ;; 1,500 STX seed deposit
     u500          ;; 5% yield
     u1000)        ;; 1000 blocks growing period
   ```

2. **Receive Investment**
   - Wait for investor to fund your harvest
   - Funding transfers directly to your address

3. **Complete Before Maturity**
   ```clarity
   (contract-call? .cropshare complete-harvest u1)
   ```

### For Investors

1. **Browse Available Harvests**
   ```clarity
   (contract-call? .cropshare get-harvest u1)
   ```

2. **Evaluate Terms**
   - Check yield percentage
   - Verify seed deposit amount
   - Consider growing period
   - Review farmer reputation

3. **Invest**
   ```clarity
   (contract-call? .cropshare invest-in-harvest u1)
   ```

4. **Monitor Progress**
   ```clarity
   (contract-call? .cropshare is-crop-withered u1)
   ```

5. **Claim Returns**
   - Farmer completes: Receive payout automatically
   - Crop withers: Call `claim-withered-crop`

## Use Cases

### Small-Scale Farmers
Access working capital for seasonal harvests without traditional credit requirements.

### Agricultural Cooperatives
Pool resources to fund member farmers with transparent terms.

### Impact Investors
Support agricultural development with measurable, blockchain-verified outcomes.

### Microfinance Platforms
Integrate agricultural lending into broader financial inclusion strategies.

### Supply Chain Financing
Food processors can pre-finance farmers with built-in delivery incentives.

## Future Enhancements

### Potential Features

- **Multi-Investor Harvests**: Allow pooled funding from multiple investors
- **Partial Harvests**: Enable milestone-based funding releases
- **Insurance Integration**: Connect with crop insurance oracles
- **Weather Oracles**: Adjust terms based on verified weather events
- **Reputation Scoring**: Algorithmic credit scoring based on history
- **Secondary Markets**: Trade harvest investment positions
- **NFT Certificates**: Represent harvest stakes as tradeable NFTs
- **DAO Governance**: Community-driven parameter adjustments
- **Cross-Chain Bridges**: Accept funding from other blockchains
- **Stablecoin Support**: Reduce volatility with stable asset denomination

## Technical Specifications

**Blockchain:** Stacks (Bitcoin Layer)
**Language:** Clarity Smart Contracts
**Token:** STX (native Stacks token)
**Block Time:** ~10 minutes (Bitcoin anchored)

## Error Codes

```
ERR_NOT_AUTHORIZED (u100)       - Unauthorized access attempt
ERR_HARVEST_NOT_FOUND (u101)    - Invalid harvest ID
ERR_HARVEST_EXISTS (u102)       - Duplicate harvest
ERR_INSUFFICIENT_SEEDS (u103)   - Seed deposit too low
ERR_HARVEST_NOT_GROWING (u104)  - Invalid stage for operation
ERR_ALREADY_INVESTED (u105)     - Harvest already funded
ERR_INVESTMENT_FAILED (u106)    - Investment transaction failed
ERR_INVALID_QUANTITY (u107)     - Invalid parameter value
ERR_NO_INVESTOR (u108)          - No investor for harvest
ERR_ALREADY_HARVESTED (u109)    - Harvest already completed
ERR_NOT_FARMER (u110)           - Caller not harvest farmer
ERR_NOT_INVESTOR (u111)         - Caller not harvest investor
ERR_CROP_WITHERED (u112)        - Harvest past maturity
ERR_CLAIM_FAILED (u113)         - Claim transaction failed
```