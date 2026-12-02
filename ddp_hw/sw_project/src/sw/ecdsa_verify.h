#ifndef ECDSA_VERIFY_H_
#define ECDSA_VERIFY_H_

#include <stdint.h>
#include "ec.h"



// Returns 1 if the signature is valid, 0 if not.
// C and C_prime receive the intermediate points C = Q + L and C' = s*K, so they
// can be compared with C_X.. and C_Prime_X.. in testvector.c.
// ec_init() must have been called before.
int ecdsa_verify(const uint32_t* m, const ec_point* K, const uint32_t* s,
                 const uint32_t* r, const ec_point* P, const ec_point* G,
                 ec_point* C, ec_point* C_prime);

#endif
