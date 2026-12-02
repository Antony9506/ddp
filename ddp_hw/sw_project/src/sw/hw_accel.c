#include <stdalign.h>
#include <string.h>

#include "xil_cache.h"
#include "hw_accel.h"

// ------------------------------------------------------------
// Settings
// ------------------------------------------------------------

// 1 = flush / invalidate the DMA buffers around every multiplication,
//     exactly like the main.c that passed 39/39.
// 0 = no cache maintenance. The DMA goes through the ACP port with the
//     "shared" attribute set, which keeps it coherent with the ARM caches
//     (the DEADBEEF warm-up worked without any flush). Try 0 once all tests
//     pass with 1, and compare the TIMING values.
#define DMA_CACHE_MAINTENANCE 1

// Maximum number of status reads before giving up
#define MAX_POLL 1000000u

// ------------------------------------------------------------
// Register map (same as ecdsa.v)
// ------------------------------------------------------------

// CSRs: writing HWreg[i] sets rin_i, reading HWreg[i] gives rout_i
static volatile uint32_t* const HWreg = (volatile uint32_t*)0x40400000;

// Input registers (SW to HW)
#define COMMAND 0   // rin0: bit 0 = start, bits [11:8] = opcode
#define AB_ADDR 1   // rin1: address of the packed A|B buffer
#define M_ADDR  3   // rin3: address of M (read only by the load-M command)
#define R_ADDR  4   // rin4: address for the result

// Output registers (HW to SW)
#define STATUS  0   // rout0
#define CYCLES  1   // rout1

#define OP_MONTMUL  0x0
#define OP_LOAD_M   0x1
#define CMD_MONTMUL ((OP_MONTMUL << 8) | 0x1)   // opcode + start bit
#define CMD_LOAD_M  ((OP_LOAD_M  << 8) | 0x1)
#define CMD_IDLE    0x0

// ------------------------------------------------------------
// DMA buffers
// ------------------------------------------------------------

#define DMA_WORDS 32                                   // one transfer = 1024 bits
#define DMA_BYTES (DMA_WORDS * sizeof(uint32_t))       // = 128 bytes
#define OP_BYTES  (OPERAND_WORDS * sizeof(uint32_t))   // = 48 bytes

// A and B share one buffer, so a multiplication needs only one DMA read:
//   dma_ab[0..11] = A, dma_ab[12..23] = B, dma_ab[24..31] = zero padding
// M is read once per hw_load_modulus() and then kept inside the FPGA.
// The buffers never move, so their addresses go into the CSRs only once.
#define B_OFFSET OPERAND_WORDS
static alignas(128) uint32_t dma_ab[DMA_WORDS];
static alignas(128) uint32_t dma_m[DMA_WORDS];
static alignas(128) uint32_t dma_r[DMA_WORDS];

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

// ------------------------------------------------------------
// Public functions
// ------------------------------------------------------------

void hw_load_modulus(const uint32_t* m) {
  // Words 12..31 are the zero padding. Only words 0..11 are written after this.
  memset(dma_ab, 0, DMA_BYTES);
  memset(dma_m,  0, DMA_BYTES);
  memset(dma_r,  0, DMA_BYTES);
  memcpy(dma_m, m, OP_BYTES);

#if DMA_CACHE_MAINTENANCE
  Xil_DCacheFlushRange((INTPTR)dma_ab, DMA_BYTES);
  Xil_DCacheFlushRange((INTPTR)dma_m,  DMA_BYTES);
  Xil_DCacheFlushRange((INTPTR)dma_r,  DMA_BYTES);   // the CPU never writes dma_r after this
#endif

  HWreg[AB_ADDR] = (uint32_t)dma_ab;
  HWreg[M_ADDR]  = (uint32_t)dma_m;
  HWreg[R_ADDR]  = (uint32_t)dma_r;

  __sync_synchronize();

  // Let the FPGA read M once into its m register.
  if (wait_status(STATUS_IDLE) == 0) {
    set_error(HW_ERR_NOT_IDLE);
    return;
  }

  HWreg[COMMAND] = CMD_LOAD_M;
  uint32_t status = wait_status(STATUS_DONE);
  HWreg[COMMAND] = CMD_IDLE;

  if (status == 0)
    set_error(HW_ERR_TIMEOUT);
  else if (status & STATUS_ERROR)
    set_error(HW_ERR_DMA);
}


void hw_montmul(const uint32_t* a,
                const uint32_t* b,
                uint32_t* res)
{
    // Do not continue after a previous hardware error.
    if (hw_err != HW_OK)
        return;

    // 1. Wait for IDLE.
    uint32_t idle = wait_status(STATUS_IDLE);
    if (idle == 0) {
        set_error(HW_ERR_NOT_IDLE);
        return;
    }

    // The FPGA must hold a modulus (hw_load_modulus() since reset).
    if (!(idle & STATUS_M_VALID)) {
        set_error(HW_ERR_NO_MODULUS);
        return;
    }

    // 2. Copy both operands into the packed DMA buffer.
    memcpy(&dma_ab[0],        a, OP_BYTES);
    memcpy(&dma_ab[B_OFFSET], b, OP_BYTES);

#if DMA_CACHE_MAINTENANCE
    Xil_DCacheFlushRange((INTPTR)dma_ab, DMA_BYTES);
#endif

    __sync_synchronize();

    // 3. Start the FPGA.
    HWreg[COMMAND] = CMD_MONTMUL;

    // 4. Wait for completion.
    uint32_t status = wait_status(STATUS_DONE);

    // 5. Clear the start command.
    HWreg[COMMAND] = CMD_IDLE;

    if (status == 0) {
        set_error(HW_ERR_TIMEOUT);
        return;
    }

    if (status & STATUS_ERROR) {
        set_error(HW_ERR_DMA);
        return;
    }

    // 6. Make FPGA results visible to the ARM.
    __sync_synchronize();

#if DMA_CACHE_MAINTENANCE
    Xil_DCacheInvalidateRange(
        (INTPTR)dma_r,
        DMA_BYTES
    );
#endif

    __sync_synchronize();

    // 7. Copy only the 12 result words.
    memcpy(res, dma_r, OP_BYTES);
}

int hw_error(void) {
  return hw_err;
}

void hw_clear_error(void) {
  hw_err = HW_OK;
}

const uint32_t* hw_last_block(void) {
  return dma_r;
}

uint32_t hw_status(void) {
  return HWreg[STATUS];
}

uint32_t hw_mul_cycles(void) {
  return HWreg[CYCLES];
}
