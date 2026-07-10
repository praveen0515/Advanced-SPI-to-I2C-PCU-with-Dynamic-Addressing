# Advanced SPI-to-I2C Protocol Conversion Unit (PCU) with Dynamic Addressing

A Verilog-based Protocol Conversion Unit (PCU) that bridges a high-speed SPI master with slower I2C peripherals. The design features a synchronous FIFO for clock-domain matching, dynamic 7-bit slave addressing extracted at runtime, and full bidirectional (read + write) I2C transactions surfaced back to the SPI master over MISO.

## Overview

SPI and I2C sit at opposite ends of the serial-protocol design space: SPI is fast, full-duplex, and needs a dedicated select line per device; I2C is slow, half-duplex, open-drain, and addresses devices over a shared two-wire bus. This PCU acts as a standalone IP core — an SPI slave on the front end, an I2C master on the back end — so a microcontroller that only speaks SPI can transparently drive any number of I2C peripherals without hardware changes per device.

Two design problems had to be solved to make that work:

1. **Clock-domain mismatch** — SPI runs around 10 MHz while I2C runs at 100–400 kHz. A synchronous FIFO buffer decouples the two domains so fast incoming SPI packets never overwrite an in-progress I2C transaction.
2. **Static addressing** — rather than hardcoding a target I2C address into the RTL, the PCU parses the address out of every incoming packet, so it can talk to an arbitrary number of distinct I2C slaves without reconfiguration.

## Key Features

- **16-bit packet protocol**: Byte 1 = 7-bit I2C address + R/W bit, Byte 2 = data payload (or `0x00` padding on reads).
- **Dynamic target addressing**: address is extracted live from each packet rather than fixed in hardware.
- **Synchronous FIFO buffer**: SPI acts as producer, the I2C FSM acts as consumer, pulling packets only when the I2C bus is idle — verified to absorb high-speed SPI bursts with zero data loss.
- **Bidirectional MISO reads**: on a read request, the FSM samples data returning from the I2C slave, latches it into an internal register, and shifts it back to the SPI master over MISO on the next dummy clock sequence.
- **I2C Master FSM**: handles START/STOP conditions and ACK/NACK handshaking on every 9th clock cycle, per the I2C spec.

## Repository Structure

```
Advanced-SPI-to-I2C-PCU-with-Dynamic-Addressing/
├── README.md
├── src/
│   ├── pcu_top.v              — Top-level integration of all submodules
│   ├── spi_slave_sync.v       — SPI slave / SIPO capture logic
│   ├── i2c_master_advanced.v  — I2C master FSM with dynamic addressing + read support
│   ├── fifo.v                 — Synchronous FIFO for clock-domain matching
│   └── tb_top.v               — Testbench driving and checking the full PCU
├── Images/                     — Architecture diagrams and simulation waveforms
├── SPI_to_I2C_Implementation_Report.pdf  — Full technical implementation & verification report
└── SPI_to_I2C_Reference_Guide.pdf        — SPI/I2C protocol background reference
```

## Architecture

The PCU is split across two clock domains:

- **High-speed SPI domain (~10 MHz)**: SPI interface / SIPO register assembles incoming 16-bit packets from SCLK, MOSI, and SS.
- **Slow I2C domain (100–400 kHz)**: dynamic address extraction, a 3-phase I2C timing generator, the I2C master FSM, and SDA line control drive the actual bus transaction.

The two domains are bridged by a synchronous FIFO (producer: SPI side, consumer: I2C side), with a second elastic buffer on the return path staging retrieved read data before it's shifted back out over MISO.

![Architecture Diagram](Images/Top_Level_Design.png)

### Data Packet Format

| Byte | Bits | Meaning |
|---|---|---|
| Byte 1 (Control & Address) | [7:1] | 7-bit target I2C address |
| Byte 1 (Control & Address) | [0] | R/W bit — 0 = Write, 1 = Read |
| Byte 2 (Payload) | [7:0] | Data to write, or `0x00` padding on a read |

![Data Frame](Images/I2c_Data_Frame.png)

### I2C Master FSM

`IDLE → START → SEND ADDRESS & R/W → wait ACK → SEND/RECEIVE DATA → wait ACK → STOP`

On a read request, the FSM transmits the address in read mode, releases SDA, samples the incoming byte from the slave, latches it into an internal `tx_data` register, and drives it out over MISO once the SPI master issues a subsequent dummy clock sequence.

![I2C FSM](Images/I2C_Master_Flow_Chart.png)

## Module Descriptions

- **`spi_slave_sync.v`** — SIPO shift register triggered by the falling edge of SS, capturing serial MOSI data on each SCLK rising edge and assembling it into 16-bit parallel packets.
- **`fifo.v`** — Synchronous FIFO queue between the SPI and I2C domains; the SPI side writes packets in as they arrive, the I2C FSM reads them out only when the bus is free.
- **`i2c_master_advanced.v`** — The I2C master state machine: START/STOP generation, address + R/W transmission with dynamically extracted addresses, ACK/NACK handling, and data read/write phases including MISO read-back.
- **`pcu_top.v`** — Top-level module wiring the SPI interface, FIFO, and I2C master together into a single integrated core.
- **`tb_top.v`** — Testbench exercising FIFO burst handling, multi-slave dynamic addressing, and bidirectional read operations, matching the scenarios covered in the implementation report.

## Verification Results

Simulated in Icarus Verilog, waveforms analyzed in EPWave. Three scenarios were verified:

1. **FIFO elasticity**: three high-speed SPI bursts sent back-to-back with only 2 µs gaps. The FIFO absorbed the burst and the I2C FSM drained the queue cleanly over ~300 µs with zero data loss.
2. **Dynamic multi-slave routing**: packets targeting address `0x55` immediately followed by address `0x33` were both correctly decoded and broadcast to the right target on SDA.
3. **Bidirectional read**: a simulated read returning `0xB5` from a dummy sensor was correctly latched and shifted back to the SPI master over MISO, with the line waking from high-impedance exactly on the master's dummy clock.

**FIFO burst waveform**
![FIFO Burst](Images/SPI_to_I2C_Fifo_Buffer.png)

**MISO read-back waveform**
![MISO Readback](Images/Bidirectional_SPI_to_I2C.png)

See `SPI_to_I2C_Implementation_Report.pdf` for the full waveform captures and analysis.

## Getting Started (Simulation)

```bash
cd src
iverilog -o pcu_sim tb_top.v pcu_top.v spi_slave_sync.v i2c_master_advanced.v fifo.v
vvp pcu_sim
```

Open the resulting `.vcd` file in GTKWave (or EPWave, as used in the original verification) to inspect the SPI-in → I2C-out conversion, FIFO buffering, and MISO read-back behavior.

## Documentation

- **`SPI_to_I2C_Implementation_Report.pdf`** — Architecture, packet format, module-level design, and simulation results with waveform captures.
- **`SPI_to_I2C_Reference_Guide.pdf`** — Background reference on SPI (four-wire interface, CPOL/CPHA) and I2C (open-drain two-wire bus, START/STOP conditions, address framing, ACK/NACK) for anyone unfamiliar with the underlying protocols.

## Author

**Praveen** — B.Tech, Electronics and Communication Engineering (VLSI Specialization), IIIT Manipur
