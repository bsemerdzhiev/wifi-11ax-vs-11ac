# WiFiPolice
# Wireshark sniffing (WiFi) 

## Description

This project analyzes WiFi traffic at the IEEE 802.11 MAC layer using packet captures collected in monitor mode. The goal is to understand how different real-world application workloads influence wireless frame behavior and Quality of Service (QoS) mechanisms.

Traffic was captured using a wireless network interface operating in monitor mode and processed using **tshark/Wireshark**. The collected packet capture files were then converted into CSV format and analyzed to extract statistics about frame types, traffic direction, and QoS control fields.

The analysis focuses on three common network workloads:

- **Video Streaming**
- **Web Browsing**
- **VoIP (Voice over IP)**

By comparing these workloads, the project investigates how application-level behavior translates into different patterns of **data, control, and management frames** in IEEE 802.11 networks.

### Features

- Capture WiFi frames in **monitor mode**
- Extract frame-level statistics from **pcapng files**
- Analyze **traffic direction (AP → Device vs Device → AP)**
- Compare **frame distributions across workloads**
- Investigate **IEEE 802.11 QoS control fields** such as:
  - Traffic Identifier (TID)
  - ACK policy
  - A-MSDU aggregation
  - EOSP (End of Service Period)

### Background

Modern WiFi networks rely on the **IEEE 802.11 protocol**, which defines several frame types used for communication:

- **Management frames** – used for association, authentication, and network management  
- **Control frames** – used for acknowledgments and medium access coordination  
- **Data frames** – used to transmit actual user data  

Understanding how these frames are distributed across different application workloads helps reveal how wireless networks handle latency-sensitive traffic such as video streaming and VoIP.

More information about the protocol can be found in the official IEEE documentation:

- https://standards.ieee.org/ieee/802.11/

## Visuals
Depending on what you are making, it can be a good idea to include screenshots or even a video (you'll frequently see GIFs rather than actual videos). Tools like ttygif can help, but check out Asciinema for a more sophisticated method.

## Installation

Follow the steps below to reproduce the analysis.

### Requirements

- Python 3.9 or newer
- `pip`
- CSV dataset files used in the project

### Setup

1. Clone the repository:

```bash
git clone https://gitlab.ewi.tudelft.nl/et4394/2025-2026/WiFiPolice.git
cd WiFiPolice
```

2. Install requirements:
```bash
pip install -r requirements.txt
```

3. Run script:

```bash
python main.py

```

## Usage
...
## Support
...
## Roadmap
...
## Contributing
...

## Authors and acknowledgment
Luca De Nobili
Borislav Semerdzhiev 

## License
...

## Project status
Work in Progress