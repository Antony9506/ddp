
#ifndef HW_ACCEL_H_
#define HW_ACCEL_H_

#include <stdint.h>

#define OPERAND_WORDS 12

#define STATUS_DONE   0x1u
#define STATUS_IDLE   0x2u
#define STATUS_ERROR  0x4u
#define STATUS_M_VALID 0x8u   // set once the FPGA holds a modulus

#define HW_OK               0
#define HW_ERR_NOT_IDLE    -1
#define HW_ERR_TIMEOUT     -2
#define HW_ERR_DMA         -3
#define HW_ERR_NO_MODULUS  -4

void hw_load_modulus(const uint32_t* m);

void hw_montmul(const uint32_t* a,
                const uint32_t* b,
                uint32_t* res);

int hw_error(void);
void hw_clear_error(void);

const uint32_t* hw_last_block(void);

uint32_t hw_status(void);
uint32_t hw_mul_cycles(void);

#endif // HW_ACCEL_H_

