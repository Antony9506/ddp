/*

 *	Flow van ons project
 * Step 1: Montgomery multiplication through HW/SW interface
 * Step 2: EC addition in C (ec.c), multiplications on the FPGA
 * Step 3: EC scalar multiplication in C (ec_mul in ec.c)
 * Step 4: ECDSA verification (ecdsa_verify.c) with testvector.c
 *
 * ARM Cortex-A9:
 *   - Prepares operands A, B and M
 *   - Calls hw_montmul() (hw_accel.c), which talks to the FPGA
 *   - Checks the result
 *
 * FPGA:
 *   - Reads A, B, M using DMA
 *   - Performs Montgomery multiplication
 *   - Writes the result using DMA
 *
 * MontMul(A,B) = A * B * 2^(-377) mod M
 *
 * Part A and Part B (registers, DMA buffers, hw_montmul) moved to hw_accel.c,
 * so that ec.c can use hw_montmul() as well.
 */

#include "common.h"

#include <stdint.h>
#include <string.h>

#include "hw_accel.h"
#include "ec.h"
#include "ecdsa_verify.h"

// ============================================================
// PART C - Helper functions
// ============================================================

// 377 bits require 12 x 32-bit words
#define WORDS      OPERAND_WORDS
#define DMA_WORDS  32


// Print a 377-bit number in hexadecimal
//
// Word 0 is the least significant word.
// We print word 11 first, to match Verilog notation.

 void print_num(const char* name,
                      const uint32_t* x)
{
    xil_printf("%s 0x", name);

    for (int i = WORDS - 1; i >= 0; i--) {
        xil_printf("%08x", (unsigned int)x[i]);
    }

    xil_printf("\n\r");
}


// Compare the 12 result words

 int is_equal(const uint32_t* x,
                    const uint32_t* y)
{
    for (int i = 0; i < WORDS; i++) {

        if (x[i] != y[i])
            return 0;
    }

    return 1;
}


// Check that words 12..31 of the last DMA result block are zero

 int padding_is_zero(void)
{
    const uint32_t* block = hw_last_block();

    for (int i = WORDS; i < DMA_WORDS; i++) {

        if (block[i] != 0)
            return 0;
    }

    return 1;
}
//this function copies the coordinates X, Y, Z and T from testvector.c
// Build an ec_point from the four separate arrays in testvector.c
  void load_point(ec_point* p,
                        const uint32_t* x, const uint32_t* y,
                        const uint32_t* z, const uint32_t* t)
 {
     memcpy(p->x, x, sizeof(p->x));
     memcpy(p->y, y, sizeof(p->y));
     memcpy(p->z, z, sizeof(p->z));
     memcpy(p->t, t, sizeof(p->t));
 }

 //this function Compare a computed point with the expected arrays in testvector.c
  int point_matches(const ec_point* p,
                          const uint32_t* x, const uint32_t* y,
                          const uint32_t* z, const uint32_t* t)
 {
     return is_equal(p->x, x) && is_equal(p->y, y) &&
            is_equal(p->z, z) && is_equal(p->t, t);
 }


// ============================================================
// PART D - Test vectors
// ============================================================

// we have 4 different groups of test vectors, each testing a different level of the ECDSA project.

// These variables are defined in mont_testvectors.c, thats why we use extern
//extern tells the compiler that the variable exists but is defined in another file.
// Arrays contain 32 words per number.
// Word 0 is the least significant word.


extern const int n_tv;

extern uint32_t tv_a[][32];
extern uint32_t tv_b[][32];
extern uint32_t tv_m[][32];
extern uint32_t tv_exp[][32];


// ec_testvectors.c (gen_ec_tv.py): P1 + P2 = expected
extern const int      n_ec_tv;
extern const ec_point ec_tv_p1[];
extern const ec_point ec_tv_p2[];
extern const ec_point ec_tv_exp[];

// ec_testvectors.c (gen_ec_tv.py): s * P = expected
extern const int      n_mul_tv;
extern const uint32_t mul_tv_s[][SCALAR_WORDS];
extern const ec_point mul_tv_p[];
extern const ec_point mul_tv_exp[];

// testvector.c (testvectors.py ECDSA_verify <seed>)
extern uint32_t modulus[32];                      // q
extern uint32_t R2_N[32];                         // R^2 mod q
extern uint32_t message[32];                      // m
extern uint32_t K_X[32], K_Y[32], K_Z[32], K_T[32];   // signature point K
extern uint32_t s[32];                            // signature s
extern uint32_t Public_X[32], Public_Y[32], Public_Z[32], Public_T[32];
extern uint32_t G_X[32], G_Y[32], G_Z[32], G_T[32];
extern uint32_t K_X_Modn[32];                     // r = K.x mod n
extern uint32_t C_X[32], C_Y[32], C_Z[32], C_T[32];               // expected C
extern uint32_t C_Prime_X[32], C_Prime_Y[32], C_Prime_Z[32], C_Prime_T[32];  // expected C'

// Result buffer for software comparison
 uint32_t hw_res[WORDS];


// ============================================================
// PART E - Main program
// ============================================================

int main(void)
{
    int errors = 0;
    int tested = 0;
    int ec_errors = 0;
    int mul_errors = 0;
    int ecdsa_errors = 0;
    // --------------------------------------------------------
    // Initialize platform and timing counters
    // --------------------------------------------------------

    init_platform();

    init_performance_counters(0);

    xil_printf("\n\r");
    xil_printf("========================================\n\r");
    xil_printf("   HW Montgomery Multiplication Test\n\r");
    xil_printf("========================================\n\r");


    // --------------------------------------------------------
    // Check initial FPGA status
    // --------------------------------------------------------

    xil_printf(
        "Initial FPGA status: 0x%08x\n\r",
        (unsigned int)hw_status()
    );

    // Expected status = 0x00000002 (IDLE)


    if (n_tv <= 0) {

        xil_printf("ERROR: No test vectors available!\n\r");

        cleanup_platform();
        return 1;
    }


    // ========================================================
    // TEST 1 - One Montgomery multiplication
    // ========================================================

    xil_printf("\n\r--- Single Montgomery test ---\n\r");

    memset(hw_res, 0, sizeof(hw_res));
    hw_clear_error();
    hw_load_modulus(tv_m[0]);

    START_TIMING

    hw_montmul(tv_a[0], tv_b[0], hw_res);

    STOP_TIMING


    // --------------------------------------------------------
    // Check hardware errors
    // --------------------------------------------------------

    if (hw_error() != HW_OK) {

        xil_printf(
            "ERROR: hw_montmul error %d\n\r",
            hw_error()
        );

        cleanup_platform();
        return 1;
    }


    // --------------------------------------------------------
    // Print the calculated and expected results
    // --------------------------------------------------------

    print_num("Calculated:", hw_res);
    print_num("Expected:  ", tv_exp[0]);


    // --------------------------------------------------------
    // Check correctness (result + zero padding)
    // --------------------------------------------------------

    if (is_equal(hw_res, tv_exp[0]) && padding_is_zero()) {

        xil_printf("Vector 0: PASS\n\r");

    } else {

        xil_printf("Vector 0: FAIL\n\r");
    }


    // --------------------------------------------------------
    // Print FPGA execution cycles
    // --------------------------------------------------------

    xil_printf(
        "Hardware cycles: %u\n\r",
        (unsigned int)hw_mul_cycles()
    );

    xil_printf(
        "Final FPGA status: 0x%08x\n\r",
        (unsigned int)hw_status()
    );


    // ========================================================
    // TEST 2 - All Montgomery test vectors
    // ========================================================

    xil_printf("\n\r--- Multiple Montgomery tests ---\n\r");

    for (int t = 0; t < n_tv; t++) {

        // Clear previous output
        memset(hw_res, 0, sizeof(hw_res));

        // Execute hardware Montgomery multiplication
        hw_load_modulus(tv_m[t]);
        hw_montmul(tv_a[t], tv_b[t], hw_res);

        tested++;

        if (hw_error() != HW_OK) {

            xil_printf(
                "Hardware error in vector %d: %d\n\r",
                t,
                hw_error()
            );

            errors++;
            break;
        }

        // Compare calculated and expected results
        if (!is_equal(hw_res, tv_exp[t]) || !padding_is_zero()) {

            errors++;

            xil_printf(
                "FAIL: vector %d\n\r",
                t
            );

            print_num("  Calculated:", hw_res);
            print_num("  Expected:  ", tv_exp[t]);
        }
    }


    // ========================================================
    // TEST 3 - EC addition (C code, multiplications on FPGA)
    // ========================================================

    xil_printf("\n\r--- EC addition tests ---\n\r");

    // Load q and compute kR = MontMul(k, R^2).
    // Must come after the Montgomery tests: those loaded other moduli.
    hw_clear_error();
    ec_init(modulus, R2_N);

    ec_point r;

    START_TIMING

    ec_add(&ec_tv_p1[0], &ec_tv_p2[0], &r);

    STOP_TIMING

    print_num("X3 calculated:", r.x);
    print_num("X3 expected:  ", ec_tv_exp[0].x);

    for (int t = 0; t < n_ec_tv; t++) {

        // Clear previous output
        memset(&r, 0, sizeof(r));

        ec_add(&ec_tv_p1[t], &ec_tv_p2[t], &r);

        if (hw_error() != HW_OK) {

            xil_printf(
                "Hardware error in EC vector %d: %d\n\r",
                t,
                hw_error()
            );

            ec_errors++;
            break;
        }

        // Compare all four coordinates X, Y, Z, T
        if (memcmp(&r, &ec_tv_exp[t], sizeof(r)) != 0) {

            ec_errors++;

            xil_printf(
                "FAIL: EC vector %d\n\r",
                t
            );

            print_num("  X calculated:", r.x);
            print_num("  X expected:  ", ec_tv_exp[t].x);
            print_num("  Y calculated:", r.y);
            print_num("  Y expected:  ", ec_tv_exp[t].y);
        }
    }

    xil_printf(
        "EC addition: %d / %d vectors correct\n\r",
        n_ec_tv - ec_errors,
        n_ec_tv
    );


    // ========================================================
    // TEST 4 - EC scalar multiplication (Algorithm 2)
    // ========================================================

    xil_printf("\n\r--- EC scalar multiplication tests ---\n\r");

    // ec_init was already done in TEST 3: q and kR are loaded

    START_TIMING

    ec_mul(mul_tv_s[0], &mul_tv_p[0], &r);

    STOP_TIMING

    print_num("X calculated:", r.x);
    print_num("X expected:  ", mul_tv_exp[0].x);

    for (int t = 0; t < n_mul_tv; t++) {

        // Clear previous output
        memset(&r, 0, sizeof(r));

        ec_mul(mul_tv_s[t], &mul_tv_p[t], &r);

        if (hw_error() != HW_OK) {

            xil_printf(
                "Hardware error in EC mul vector %d: %d\n\r",
                t,
                hw_error()
            );

            mul_errors++;
            break;
        }

        // Compare all four coordinates X, Y, Z, T
        if (memcmp(&r, &mul_tv_exp[t], sizeof(r)) != 0) {

            mul_errors++;

            xil_printf(
                "FAIL: EC mul vector %d\n\r",
                t
            );

            print_num("  X calculated:", r.x);
            print_num("  X expected:  ", mul_tv_exp[t].x);
        }
    }

    xil_printf(
        "EC scalar multiplication: %d / %d vectors correct\n\r",
        n_mul_tv - mul_errors,
        n_mul_tv
    );
    // TEST 5 - ECDSA verification (Algorithm 3)
    xil_printf("\n\r--- ECDSA verification (testvector.c) ---\n\r");

    ec_point G, P, K, C, C_prime;
    load_point(&G, G_X, G_Y, G_Z, G_T);
    load_point(&P, Public_X, Public_Y, Public_Z, Public_T);
    load_point(&K, K_X, K_Y, K_Z, K_T);

    // 5a. The real signature: must be VALID
    START_TIMING
    int valid = ecdsa_verify(message, &K, s, K_X_Modn, &P, &G, &C, &C_prime);
    STOP_TIMING

    int c_ok  = point_matches(&C,       C_X, C_Y, C_Z, C_T);
    int cp_ok = point_matches(&C_prime, C_Prime_X, C_Prime_Y, C_Prime_Z, C_Prime_T);
    xil_printf("C  matches testvector.c: %s\n\r", c_ok  ? "yes" : "NO");
    xil_printf("C' matches testvector.c: %s\n\r", cp_ok ? "yes" : "NO");
    xil_printf("Signature:               %s\n\r", valid ? "VALID" : "INVALID");
    if (!c_ok || !cp_ok || !valid || hw_error() != HW_OK)
        ecdsa_errors++;

    // 5b. A wrong message (one bit flipped): must be INVALID
    uint32_t bad_message[SCALAR_WORDS];
    memcpy(bad_message, message, sizeof(bad_message));
    bad_message[0] ^= 1;
    int valid_bad = ecdsa_verify(bad_message, &K, s, K_X_Modn, &P, &G, NULL, NULL);
    xil_printf("Wrong message:           %s\n\r",
               valid_bad ? "VALID (WRONG!)" : "INVALID (correct)");
    if (valid_bad)
        ecdsa_errors++;


    // ========================================================
    // Final summary
    // ========================================================

    xil_printf("\n\r========================================\n\r");

    xil_printf(
        "Montgomery: %d / %d tested vectors correct\n\r",
        tested - errors,
        tested
    );

    xil_printf(
        "Total available vectors: %d\n\r",
        n_tv
    );

    if (errors == 0 && tested == n_tv && ec_errors == 0 && mul_errors == 0) {

        xil_printf("ALL TESTS PASSED!\n\r");

    } else {

        xil_printf("SOME TESTS FAILED OR WERE NOT RUN!\n\r");
    }

    xil_printf("========================================\n\r");


    // --------------------------------------------------------
    // Check final DMA error flag
    // --------------------------------------------------------

    if (hw_status() & STATUS_ERROR) {

        xil_printf(
            "WARNING: FPGA DMA error flag is set!\n\r"
        );
    }


    // --------------------------------------------------------
    // Clean up
    // --------------------------------------------------------

    cleanup_platform();

    return (errors == 0 && tested == n_tv && ec_errors == 0 && mul_errors == 0) ? 0 : 1;
}
