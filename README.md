# Priority-Based RISC-V Interrupt Manager

A simulation-based electric-vehicle event reporting system implemented around the µBee RV32IMC SoC in Xilinx Vivado 2025.2. The design handles **18 distinct event sources through 16 external interrupt inputs** by combining three informational events into a memory-mapped shared IRQ.

## Architecture

- 15 dedicated sources: 6 critical (priority 3) and 9 injury-risk (priority 2).
- 3 informational sources (priority 1): a custom Verilog peripheral latches pending bits and asserts one shared IRQ.
- The existing PLIC selects eligible sources. RISC-V assembly firmware uses claim/complete, reads the shared pending register, acknowledges individual bits and emits event codes through the native UART.
- The AXI4-Lite slave accepts independent write-address and write-data channels, supports byte strobes and returns OKAY or SLVERR. New events win over simultaneous acknowledgements.

![Vivado block design](docs/Images/block_design.png)

### Shared IRQ register map

| Address | Register | Access | Function |
|---|---|---|---|
| 0x60001000 | PENDING | Read | Three latched event bits |
| 0x60001004 | ACK | Write-one-to-clear | Clear selected pending bits |
| 0x40001304 | PLIC CLAIM | Read | Claim next eligible source |
| 0x40001308 | PLIC COMPLETE | Write | Complete claimed source |
| 0x40004000 | UART DATA | Write | Transmit event ASCII code |
| 0x40004004 | UART STATUS | Read | Check transmit FIFO |

## Verification

The original 100 MHz Vivado full-system testbench decodes serial UART traffic, comparing it to expected byte sequences and detecting missing or unexpected events.

| Stimulus | Reported UART sequence | Original result |
|---|---|---|
| Each of 18 inputs separately | A–R, one character per trial | PASS |
| Two shared sources | PR | PASS |
| All three shared sources | PQR | PASS |
| Mixed-priority simultaneous sources | AJPQR | PASS |
| All 18 simultaneously | ABCDEFGHIJKLMNOPQR | PASS |

![Shared pending and acknowledge waveforms](docs/Images/pr_waveform.png)

These are recorded simulation results from the original submission, not a new test run. Repeated pulses on one already-pending source may coalesce; the test does not establish worst-case interrupt latency or distinguish priority arbitration independently of ascending IDs in this configuration. This is an educational simulation, not a production vehicle safety controller.

## Repository contents

- [Custom Verilog AXI4-Lite shared IRQ](rtl/shared_irq.v)
- [Full-system UART-checking testbench](sim/tb_irq_manager.v)
- [Vivado block design](vivado/design_1.bd)
- [Compiled RISC-V instruction and data memory images](firmware/)
- [Technical report (PDF)](docs/Interrupt_Manager_Report.pdf), [LaTeX source](docs/main.tex) and waveform figures

## Reproduce

1. Create an Artix-7 project in Vivado 2025.2 and add the course-provided µBee SoC IP repository (uBee.org:user:uBee_soc:1.0).
2. Add rtl/shared_irq.v and the course-provided interrupt_order_manager.v (16-input IRQ vector wiring module) as module references. Import the block design and generate its HDL wrapper.
3. Set the µBee IMEM and DMEM parameters to the absolute paths of firmware/imem.hex and firmware/dmem.hex on your machine. The saved block design uses portable relative placeholders.
4. Add sim/tb_irq_manager.v and set it as the simulation top. Run behavioral simulation and inspect the UART monitor.

The precompiled memory files are included; the original editable assembly source was not present in the submitted folder. Course-supplied processor and IRQ-vector IP are external dependencies and are not redistributed here. Vivado caches and generated files are omitted.
