#include <string.h>

#include "ecdsa_verify.h"
#include "hw_accel.h"

int ecdsa_verify(const uint32_t* m, const ec_point* K, const uint32_t* s,
                 const uint32_t* r, const ec_point* P, const ec_point* G,
                 ec_point* C, ec_point* C_prime)
{
  ec_point Q, L, Cs, Cps;
  uint32_t left[OPERAND_WORDS], right[OPERAND_WORDS];

  ec_mul(m, G, &Q);            // Ec Scalar mult Q  = m * G
  ec_mul(r, P, &L);            // Ec scalar Mult L  = (K.x mod n) * P
  ec_add(&Q, &L, &Cs);         // Ec addition :  C  = Q + L
  ec_mul(s, K, &Cps);          // Ec scalar mult : C' = s * K

  // the check of the correctness of signature  C.z * C'.x == C'.z * C.x
  // Both sides go through MontMul, so both get the same factor R^-1:
  // the comparison stays correct without leaving the Montgomery domain.
  hw_montmul(Cs.z,  Cps.x, left);
  hw_montmul(Cps.z, Cs.x,  right);

  //if the caller provided a non-NULL pointer,we copy the calculated points into it
  //c is pointer
  if (C)       *C       = Cs;
  if (C_prime) *C_prime = Cps;

  return memcmp(left, right, sizeof(left)) == 0;
}
