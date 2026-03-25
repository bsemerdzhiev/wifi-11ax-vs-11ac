
MATLAB simulation comparing IEEE 802.11ax MU-OFDMA and single-user (SU)
round-robin scheduling under various network conditions, implemented for
the Wireless IoT and LAN (CESE4060) course at TU Delft.

## Overview

The simulation investigates under which network conditions IEEE 802.11ax
OFDMA improves system performance compared to single-user transmission
(802.11ac-like scheduling). Both downlink and uplink scenarios are modeled
at the PHY layer using MATLAB's WLAN Toolbox.

## File Structure
```
wireless-iot/
├── main.m                                       # entry point, runs all scenarios
├── simulate_physical_layer.m                    # 4-user 4-user scenario with SNR sweep
├── simulate_physical_layer_different_models.m   # 9-user scenario with SNR sweep
├── simulate_throughput.m                        # system level simulations
├── downlink_mu.m                                # MU-OFDMA downlink pipeline
├── downlink_su.m                                # SU downlink pipeline
└── util/
    ├── SimulationResults.m                      # results aggregation class
    ├── heSIGBCommonFieldDecode.m                # HE-SIG-B common field decoder
    └── heSIGBUserFieldDecode.m                  # HE-SIG-B user field decoder
```

## Requirements

- MATLAB R2022a or later
- WLAN Toolbox
- Communications Toolbox
- Parallel Computing Toolbox (optional, for parfor acceleration)

### Channel
- Standard: IEEE 802.11ax (Wi-Fi 6)
- Channel model: TGax indoor (Model-B small office, Model-D large office)
- Bandwidth: CBW20 / CBW80
- Guard interval: 0.8 μs

### Users
Heterogeneous traffic mix per scenario:

| Traffic | APEPLength | MCS | p_arrival |
|---------|------------|-----|-----------|
| Video   | 1400 bytes | 6-9 | 0.8-0.9  |
| Data    | 1000 bytes | 4-5 | 0.5-0.6  |
| Voice   | 100 bytes  | 2-3 | 0.25-0.3 |
| IoT     | 50 bytes   | 0-1 | 0.1-0.15 |

### Scheduling
- **SU**: round-robin, one user per TXOP, full channel bandwidth
- **MU-OFDMA**: all users served simultaneously, one RU per user

## Performance Metrics

- Packet Error Rate (PER) vs SNR
- Per-user and aggregate throughput (Mbps)
- Jain's Fairness Index
- Spectral efficiency (bits/s/Hz)
- Packet delay
- Packet drop rate and drop reason breakdown

## Running the Simulation
```matlab
% run all scenarios
main

% run specific scenario
simulate_physical_layer()
simulate_physical_layer_different_models()
```

## Key Findings

- MU-OFDMA outperforms SU in aggregate throughput when number of users
  is large (≥4) and traffic is heterogeneous
- SU achieves lower per-user PER at the same SNR due to full channel
  frequency diversity (996 tones vs 242 per user in OFDMA)
- OFDMA provides significantly better fairness under heterogeneous SNR
  conditions — near/far users are served simultaneously rather than
  competing for the channel
- At low user count or high per-user load, SU can outperform OFDMA due
  to reduced RU size overhead in OFDMA

## Assumptions and Limitations

- PHY-layer simulation only — MAC contention (CSMA/CA), beacon frames,
  and association procedures are not modeled
- Perfect uplink synchronization assumed — no timing advance or power
  control modeled
- Channel reset between packets models independent fading realizations
- Packet errors counted at packet level (PER), not bit level (BER)
- Bernoulli traffic arrival modeled per user with fixed arrival probability
- SU greedily chooses the available user with highest SNR when choosing who to transmit to
