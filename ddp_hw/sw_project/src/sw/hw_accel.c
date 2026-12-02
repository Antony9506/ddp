#include <stdalign.h>
#include <string.h>

#include "xil_cache.h"
#include "hw_accel.h"

// ============================================================
// hw_accel.c  -  v2 interface
//
// Only for the v2 bitstream (ecdsa.v with opcodes LOAD_M / MONTMUL).
// Do NOT combine this file with the v1 bitstream, or the v1 file with
// the v2 bitstream: the register maps are different.
//
// v1: 3 DMA reads (A, B, M) + 1 DMA write per multiplication
// v2: M is sent once with LOAD_M and stays in the FPGA.
//     A and B travel together in ONE 1024-bit block:
//       1 DMA read + 1 DMA write per multiplication
// ============================================================

// ------------------------------------------------------------
// Settings
// ------------------------------------------------------------

// 1 = flush / invalidate the DMA buffers around every command.
// 0 = no cache maintenance (the DMA goes through the coherent ACP port).
#define DMA_CACHE_MAINTENANCE 1

// Maximum number of status reads before giving up
#define MAX_POLL 1000000u

// ------------------------------------------------------------
// Register map (same as ecdsa.v v2)
// ------------------------------------------------------------

// CSRs: writing HWreg[i] sets rin_i, reading HWreg[i] gives rout_i
static volatile uint32_t* const HWreg = (volatile uint32_t*)0x40400000;

// Input registers (SW to HW)
#define COMMAND  0   // rin0: bit 0 = start, bits [11:8] = opcode
#define IN_ADDR  1   // rin1: address of the input block (M, or A and B)
#define OUT_ADDR 2   // rin2: address for the result block

// Output registers (HW to SW)
#define STATUS   0   // rout0
#define CYCLES   1   // rout1

#define OP_MONTMUL  0x0
#define OP_LOAD_M   0x1
#define CMD_MONTMUL ((OP_MONTMUL << 8) | 0x1)   // 0x001
#define CMD_LOAD_M  ((OP_LOAD_M  << 8) | 0x1)   // 0x101
#define CMD_IDLE    0x0

// ------------------------------------------------------------
// DMA buffers
// ------------------------------------------------------------

#define DMA_WORDS 32                                   // one transfer = 1024 bits
#define DMA_BYTES (DMA_WORDS * sizeof(uint32_t))       // = 128 bytes
#define OP_BYTES  (OPERAND_WORDS * sizeof(uint32_t))   // = 48 bytes

// Layout of the input block, must match the capture in ecdsa.v:
//   LOAD_M : M in words  0..11  (bits 376:0)
//   MONTMUL: A in words  0..11  (bits 376:0)
//            B in words 16..27  (bits 888:512)
// Words 12..15 and 28..31 are padding and stay 0.
#define B_OFFSET 16

// The FPGA reads every command's input from dma_in and writes every
// result to dma_out. They never move, so their addresses go into
// rin1 and rin2 only once (in hw_load_modulus).
static alignas(128) uint32_t dma_in[DMA_WORDS];
static alignas(128) uint32_t dma_out[DMA_WORDS];

static int hw_err = HW_OK;

static void set_error(int e) {
  if (hw_err == HW_OK) hw_err = e;   // keep the first error
}

// Polls the status register until 'bit' is set.
// Returns the status value, or 0 after MAX_POLL reads (timeout).
static uint32_t wait_status(uint32_t bit) {
  for (uint32_t i = 0; i < MAX_POLL; i++) {
    uint32_t status = HWreg[STATUS];
    if (status & bit) return status;
  }
  return 0;
}

// The FPGA must be idle BEFORE the CPU touches dma_in,
// otherwise it could still be reading the previous block.
// Returns 1 if idle, 0 (and sets the error) if not.
static int wait_idle(void) {
  if (wait_status(STATUS_IDLE) == 0) {
    set_error(HW_ERR_NOT_IDLE);
    return 0;
  }
  return 1;
}

// One full handshake: start -> wait for done -> clear the command.
// Returns 1 on success, 0 (and sets the error) on a timeout or DMA error.
static int run_command(uint32_t cmd) {
  __sync_synchronize();              // dma_in is complete before the start
  HWreg[COMMAND] = cmd;
  uint32_t status = wait_status(STATUS_DONE);
  HWreg[COMMAND] = CMD_IDLE;         // FSM goes back to IDLE

  if (status == 0) {
    set_error(HW_ERR_TIMEOUT);
    return 0;
  }
  if (status & STATUS_ERROR) {
    set_error(HW_ERR_DMA);
    return 0;
  }
  __sync_synchronize();              // done is seen before dma_out is read
  return 1;
}

// ------------------------------------------------------------
// Public functions
// ------------------------------------------------------------

void hw_load_modulus(const uint32_t* m) {
  if (!wait_idle()) return;

  // Zero everything once: the padding words are never written after this
  memset(dma_in, 0, DMA_BYTES);
  memset(dma_out, 0, DMA_BYTES);
  memcpy(dma_in, m, OP_BYTES);       // M in words 0..11

#if DMA_CACHE_MAINTENANCE
  Xil_DCacheFlushRange((INTPTR)dma_in, DMA_BYTES);
  Xil_DCacheFlushRange((INTPTR)dma_out, DMA_BYTES);  // the CPU never writes dma_out after this
#endif

  HWreg[IN_ADDR]  = (uint32_t)dma_in;
  HWreg[OUT_ADDR] = (uint32_t)dma_out;

  // LOAD_M: 1 DMA read, M goes into the m register of ecdsa.v.
  // No multiplication, no DMA write.
  run_command(CMD_LOAD_M);
}

void hw_montmul(const uint32_t* a, const uint32_t* b, uint32_t* res) {
  // 1. The FPGA must be idle
  if (!wait_idle()) return;

  // 2. A and B into ONE block (M is already in the FPGA)
  memcpy(dma_in, a, OP_BYTES);              // words  0..11
  memcpy(dma_in + B_OFFSET, b, OP_BYTES);   // words 16..27
#if DMA_CACHE_MAINTENANCE
  Xil_DCacheFlushRange((INTPTR)dma_in, DMA_BYTES);
#endif

  // 3. Start, wait for done, stop
  if (!run_command(CMD_MONTMUL)) return;     // on an error, res stays unchanged

  // 4. Result out of the DMA buffer
#if DMA_CACHE_MAINTENANCE
  Xil_DCacheInvalidateRange((INTPTR)dma_out, DMA_BYTES);
#endif
  memcpy(res, dma_out, OP_BYTES);
}

int hw_error(void) {
  return hw_err;
}

void hw_clear_error(void) {
  hw_err = HW_OK;
}

const uint32_t* hw_last_block(void) {
  return dma_out;
}

uint32_t hw_status(void) {
  return HWreg[STATUS];
}

uint32_t hw_mul_cycles(void) {
  return HWreg[CYCLES];
}
