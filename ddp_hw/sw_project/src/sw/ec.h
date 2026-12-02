#ifndef _EC_H_
#define _EC_H_

#include <stdint.h>
#include "hw_accel.h"

// Point on the twisted Edwards curve in extended coordinates (X, Y, Z, T),
// with x = X/Z, y = Y/Z and T = X*Y/Z.
typedef struct {
  uint32_t x[OPERAND_WORDS];
  uint32_t y[OPERAND_WORDS];
  uint32_t z[OPERAND_WORDS];
  uint32_t t[OPERAND_WORDS];
} ec_point;

// Has to be called once before ec_add.
//   q    : modulus
//   r2_q : R^2 mod q, with R = 2^377
// Loads q into the FPGA and precomputes k*R mod q.
void ec_init(const uint32_t* q, const uint32_t* r2_q);

// res = p1 + p2. res may be the same point as p1 or p2.
// Same computation as Algorithm 1 (slide 9) and EC_addition in testvectors/SW.py.
void ec_add(const ec_point* p1, const ec_point* p2, ec_point* res);

// Scalars (253 bits) are stored in 8 x 32-bit words, word 0 = least significant.
// The arrays in testvector.c (message, s, K_X_Modn) have 32 words; only 0..7 are used.
#define SCALAR_WORDS 8

// res = s * P, Algorithm 2 (slide 12): double-and-add, from the top bit down.
// Same computation as EC_scalar_mult in testvectors/SW.py: it starts from
// O = (0,1,1,0) and at the highest 1-bit of s, so the coordinates come out
// exactly equal to the Python values. res may be the same point as p.
void ec_mul(const uint32_t* s, const ec_point* p, ec_point* res);

// res = (a + b) mod q and res = (a - b) mod q, for a and b smaller than q.
// res may be the same array as a or b.
// (Named fe_ = "field element" so they don't clash with mod_add/mod_sub in mp_arith.c.)
void fe_add(const uint32_t* a, const uint32_t* b, uint32_t* res);
void fe_sub(const uint32_t* a, const uint32_t* b, uint32_t* res);

#endif
