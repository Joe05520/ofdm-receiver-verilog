# Fixed-Point OFDM Receiver in Verilog

This RTL accepts complex baseband samples, finds symbol timing by correlating the cyclic prefix, removes the prefix, and runs a 64-point FFT. It emits FFT bins in natural order and decodes them as QPSK or Gray-coded 16-QAM.

| Module | Function |
| --- | --- |
| `ofdm_receiver` | Streams samples through timing acquisition, symbol alignment, the FFT, and demapping |
| `cp_sync` | Correlates the cyclic prefix with samples delayed by 64 positions and selects a timing phase |
| `fft64_sdf` | Buffers input in two banks and computes an unscaled 64-point FFT |
| `sdf_stage` | Implements a radix-2 butterfly with single-delay feedback and saturating fixed-point arithmetic |
| `twiddle_rom` | Supplies fixed-point FFT coefficients |
| `qam_demapper` | Converts each complex bin to two QPSK bits or four 16-QAM bits |

## Interface

- Drive signed 18-bit I/Q samples on `in_re` and `in_im` with 14 fractional bits. Advance to the next sample only when `in_valid` and `in_ready` are both high.
- After reset, pulse `start` to begin acquisition and latch `mode_16qam`. The default acquisition uses 40 symbols. Each symbol has 64 useful samples and a 16-sample cyclic prefix.
- On `fft_valid`, read `fft_re` and `fft_im` as signed 15-bit values with 11 fractional bits. `fft_index` identifies the bin. On `bit_valid`, read `bit_count` decoded bits from `bit_data`, starting at bit 0. The output has no backpressure signal.
- `sync_locked` and `sync_peak` expose the timing decision. `frame_done` pulses on completion of an FFT frame.

## Compile the RTL

From the repository root, run Icarus Verilog to compile and elaborate the top module.

```sh
iverilog -g2005 -s ofdm_receiver -tnull rtl/*.v
```
