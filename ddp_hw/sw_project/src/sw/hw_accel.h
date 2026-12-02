#ifndef HW_ACCEL_H_
#define HW_ACCEL_H_

#include <stdint.h>

// 377-bit numbers are stored in 12 x 32-bit words, word 0 = least significant
#define OPERAND_WORDS 12

// Bits of the status register rout0 (see the register map at the top of ecdsa.v)
#define STATUS_DONE   0x1
#define STATUS_IDLE   0x2
#define STATUS_ERROR  0x4   // dma_error: an address was not 128-byte aligned

// Error codes, read them with hw_error()
#define HW_OK             0
#define HW_ERR_NOT_IDLE  -1   // FPGA was not idle before a start
#define HW_ERR_TIMEOUT   -2   // done never came
#define HW_ERR_DMA       -3   // dma_error bit was set

// Sends the modulus to the FPGA (command LOAD_M, v2 bitstream only).
// M stays in the FPGA for all following multiplications.
// Call it once before hw_montmul, again for a different modulus, and again
// after anything else has written the address registers rin1..rin2 directly.
void hw_load_modulus(const uint32_t* m);

// res = a * b * 2^-377 mod m, computed by the FPGA.
// Requires a < 2^377 and b < m.
// a, b and res are plain OPERAND_WORDS arrays (no alignment needed),
// and res may be the same array as a or b.
// On an error, res is left unchanged and hw_error() tells what happened.
void hw_montmul(const uint32_t* a, const uint32_t* b, uint32_t* res);

// First error since the start or since hw_clear_error(), HW_OK if none
int  hw_error(void);
void hw_clear_error(void);

// The full 32-word (1024-bit) DMA result block of the last multiplication,
// so a test can check that words 12..31 (the padding) are zero
const uint32_t* hw_last_block(void);

uint32_t hw_status(void);
uint32_t hw_mul_cycles(void);   // HW clock cycles of the last call (rout1)

#endif
