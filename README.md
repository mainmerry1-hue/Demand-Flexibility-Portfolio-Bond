# Demand Flexibility Portfolio Bond

A blockchain-based smart contract system for managing demand response (DR) programs through portfolio-level outcomes for load shifting, shedding, and shaping.

## Overview

The Demand Flexibility Portfolio Bond system enables utilities and grid operators to manage flexible demand resources through a transparent, automated platform built on the Stacks blockchain using Clarity smart contracts. This system coordinates demand response events, tracks performance metrics, and calculates payouts based on verified energy flexibility.

## System Architecture

The platform consists of three core smart contracts:

### 1. Event Orchestration Contract
Manages the complete lifecycle of demand response events including:
- **Event Scheduling**: Create and schedule DR events with configurable parameters
- **Telemetry Tracking**: Record real-time energy consumption data during events
- **Verification Engine (VEE)**: Validate energy savings and load modifications
- **Event Status Management**: Track events from creation through completion

### 2. Flex KPI Model Contract
Calculates and tracks key performance indicators for demand flexibility:
- **kW Shed Tracking**: Measure peak demand reduction in kilowatts
- **kWh Shifted Analysis**: Quantify energy shifted across time periods
- **Rebound Control**: Monitor and manage post-event demand rebounds
- **Customer Fatigue Index**: Track participation frequency to prevent customer burnout
- **Performance Metrics**: Aggregate portfolio-level flexibility outcomes

### 3. Payout Curve Contract
Implements sophisticated compensation models for DR participants:
- **Stair-Stepped Payouts**: Tiered reward structure based on performance levels
- **Peak Coincidence Multipliers**: Bonus payments for reducing demand during system peaks
- **Reliability Multipliers**: Reward consistent, reliable participation
- **Settlement Calculations**: Automated payout computation based on verified performance

## Key Features

- **Transparent Verification**: All measurements and calculations are recorded on-chain
- **Automated Settlements**: Smart contracts handle payout calculations without intermediaries
- **Performance Tracking**: Comprehensive KPI monitoring for portfolio optimization
- **Flexible Event Design**: Support for various DR program types and durations
- **Customer Protection**: Built-in fatigue tracking prevents over-utilization
- **Grid Integration**: Designed to complement existing utility infrastructure

## Use Cases

- **Peak Demand Management**: Reduce strain during high-demand periods
- **Renewable Integration**: Balance intermittent renewable energy sources
- **Grid Stabilization**: Provide fast-response load balancing
- **Cost Optimization**: Lower energy costs for both utilities and participants
- **Emergency Response**: Rapid demand reduction during grid emergencies

## Technical Specifications

- **Blockchain**: Stacks (Bitcoin-secured)
- **Smart Contract Language**: Clarity
- **Contract Architecture**: Modular, single-contract design (no cross-contract calls)
- **Data Types**: Native Clarity types for security and efficiency

## Getting Started

### Prerequisites
- Clarinet CLI tool installed
- Node.js and npm for testing
- Stacks wallet for deployment

### Installation

```bash
git clone https://github.com/mainmerry1-hue/Demand-Flexibility-Portfolio-Bond.git
cd Demand-Flexibility-Portfolio-Bond
npm install
```

### Testing

```bash
# Check contract syntax
clarinet check

# Run test suite
npm test
```

### Deployment

```bash
# Deploy to testnet
clarinet deployments apply -p testnet

# Deploy to mainnet
clarinet deployments apply -p mainnet
```

## Contract Interfaces

### Event Orchestration
- `create-event`: Schedule a new DR event
- `record-telemetry`: Log consumption data
- `verify-event`: Run VEE validation
- `get-event-status`: Query event details

### Flex KPI Model
- `calculate-shed`: Compute kW demand reduction
- `track-shift`: Record energy time-shifting
- `monitor-rebound`: Measure post-event demand spikes
- `check-fatigue`: Assess customer participation load
- `get-portfolio-metrics`: Retrieve aggregate KPIs

### Payout Curve
- `calculate-base-payout`: Compute tiered compensation
- `apply-coincidence-multiplier`: Adjust for peak timing
- `apply-reliability-bonus`: Reward consistent performance
- `finalize-settlement`: Execute payment distribution
- `get-payout-parameters`: Query compensation structure

## Security Considerations

- **Immutable Logic**: Smart contract code cannot be altered after deployment
- **Access Controls**: Role-based permissions for sensitive operations
- **Data Validation**: Input sanitization and bounds checking
- **Audit Trail**: Complete transaction history on-chain
- **Bitcoin Security**: Inherits security from Bitcoin through Stacks

## Governance

The system supports decentralized governance for:
- Payout structure modifications
- Event parameter adjustments
- KPI calculation updates
- System upgrades and improvements

## Roadmap

- **Phase 1**: Core contract deployment and testing
- **Phase 2**: Integration with utility telemetry systems
- **Phase 3**: Advanced analytics and reporting dashboard
- **Phase 4**: Multi-utility portfolio aggregation
- **Phase 5**: Machine learning-based optimization

## Contributing

Contributions are welcome! Please follow these guidelines:
1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

## License

MIT License - see LICENSE file for details

## Contact

For questions, support, or partnership inquiries:
- GitHub Issues: [Project Issues](https://github.com/mainmerry1-hue/Demand-Flexibility-Portfolio-Bond/issues)
- Project Repository: [Demand-Flexibility-Portfolio-Bond](https://github.com/mainmerry1-hue/Demand-Flexibility-Portfolio-Bond)

## Acknowledgments

Built with Clarity smart contracts on the Stacks blockchain, leveraging Bitcoin's security for critical energy infrastructure applications.

---

**Disclaimer**: This system is designed for demand flexibility management and should be integrated with existing utility systems and regulatory frameworks. Always ensure compliance with local energy regulations and grid codes.
