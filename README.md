
EduLoan is a blockchain-based student loan management system that tokenizes loan agreements as NFTs on the Stacks blockchain. This system enables transparent, traceable, and efficient management of student loans through smart contracts.

## Features

### Core Functionality
- **Loan NFT Creation**: Each loan is represented as a unique NFT with complete loan details
- **Borrower Management**: Track borrower information and loan history
- **Repayment Tracking**: Monitor payment progress and calculate remaining balances
- **Interest Calculation**: Automatic compound interest calculations
- **Loan Status Management**: Track loan states (active, completed, defaulted)

### Smart Contract Capabilities
- Mint loan NFTs with complete loan terms
- Process repayments and update loan balances
- Calculate accrued interest over time
- Transfer loan ownership (for loan trading/selling)
- Query loan details and payment history
- Manage borrower profiles and credit history

## System Architecture

The EduLoan system consists of a single smart contract that handles:

1. **Loan Creation**: Minting NFTs with loan parameters
2. **Payment Processing**: Recording and validating repayments
3. **Interest Management**: Calculating compound interest
4. **Ownership Transfer**: Enabling loan trading between parties
5. **Data Management**: Storing borrower and loan information

## Contract Structure

### Data Types
- **Loan Record**: Principal amount, interest rate, term, creation time
- **Payment Record**: Payment amount, timestamp, remaining balance
- **Borrower Profile**: Credit score, total loans, payment history

### Key Functions
- `create-loan`: Mint a new loan NFT
- `make-payment`: Process loan repayments
- `calculate-interest`: Compute accrued interest
- `transfer-loan`: Transfer loan ownership
- `get-loan-details`: Query loan information
- `get-borrower-profile`: Retrieve borrower data

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js for testing
- Stacks wallet for deployment

### Development Setup
```bash
# Clone the repository
git clone <repository-url>
cd EduLoan

# Install dependencies
npm install

# Check contract syntax
clarinet check

# Run tests
npm test
```

### Contract Deployment
```bash
# Deploy to devnet
clarinet integrate

# Deploy to testnet/mainnet
clarinet deploy --network testnet
```

## Usage Examples

### Creating a Loan
```clarity
(contract-call? .edu-loan create-loan 
  u50000    ; Principal amount (50,000 STX)
  u500      ; Interest rate (5.00%)
  u48       ; Term in months (4 years)
  'SP1ABC...)  ; Borrower address
```

### Making a Payment
```clarity
(contract-call? .edu-loan make-payment 
  u1        ; Loan ID
  u1000)    ; Payment amount
```

### Querying Loan Details
```clarity
(contract-call? .edu-loan get-loan-details u1)
```

## Security Considerations

- Only authorized parties can create loans
- Borrowers can only make payments on their own loans
- Loan ownership transfers require proper authorization
- Interest calculations are protected against manipulation
- All financial operations include overflow protection

## Technical Specifications

- **Blockchain**: Stacks
- **Language**: Clarity
- **Token Standard**: SIP-009 (NFT)
- **Interest Calculation**: Compound interest with monthly compounding
- **Precision**: Fixed-point arithmetic for financial calculations

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Contributing

1. Fork the repository
2. Create a feature branch
3. Commit your changes
4. Push to the branch
5. Create a Pull Request

## Support

For questions and support, please open an issue in the GitHub repository.