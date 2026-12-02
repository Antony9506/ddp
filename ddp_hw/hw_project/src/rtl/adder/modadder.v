/*
Modular adder/subtractor using 2's complement:
- If subtract == 0: out = (in_a + in_b) mod in_m
- If subtract == 1: out = (in_a - in_b) mod in_m

TIP! You can assume that in_a and in_b are smaller than in_m
-> in_a mod in_m = in_a
-> in_b mod in_m = in_b
*/

// 377-bit modular adder/subtractor:
// 1 reused 380-bit adder, 2 clock cycles.

//   ADD: calculate A + B
//   SUB: calculate A - B
//   Store the first result and its sign when needed.
//
// Phase 2:
//   ADD: calculate (A+B) - q
//   SUB: calculate (A-B) + q
//
// Result selection:
//   ADD: if correction is negative, use original A+B.
//        Otherwise, use corrected result.
//
//   SUB: if original A-B was negative, use corrected result.
//        Otherwise, use original A-B.

// Latency: 2 clock cycles (2 computation phases).
// done = 1 at the end of phase 2.
// result is valid when done = 1.




`timescale 1ns / 1ps

module modadder(
    input  wire [376:0] in_a,
    input  wire [376:0] in_b,
    input  wire [376:0] in_m,
    input  wire         subtract,
    input  wire         start,
    input  wire         clk,
    input  wire         resetn,

    output wire [376:0] result,
    output wire         done
);

    // CONTROL REGISTERS
    reg correction_phase;
    reg subtract_reg;
    reg done_reg;

    // STORE PRIMARY RESULT
    reg [376:0] primary_value_reg;
    reg         primary_sign_reg;

    // SHARED ADDER SIGNALS
    wire [379:0] adder_in_a;
    wire [379:0] adder_in_b;
    wire         adder_subtract;
    wire         adder_start;
    wire         primary_start;
    wire [380:0] shared_result;

    // INPUT MULTIPLEXERS
    assign adder_in_a = correction_phase
                      ? shared_result[379:0]
                      : {3'b000, in_a};

    assign adder_in_b = correction_phase
                      ? {3'b000, in_m}
                      : {3'b000, in_b};

    assign adder_subtract = correction_phase
                          ? ~subtract_reg
                          : subtract;

    assign primary_start = start && !correction_phase;
    assign adder_start = primary_start || correction_phase;

    // ONE REUSED ADDER
    adder shared_adder (
        .clk      (clk),
        .resetn   (resetn),
        .start    (adder_start),
        .subtract (adder_subtract),
        .in_a     (adder_in_a),
        .in_b     (adder_in_b),
        .result   (shared_result),
        .done     ()
    );

    // CONTROL - SYNCHRONOUS RESET
    always @(posedge clk) begin
        if (!resetn) begin
            correction_phase  <= 1'b0;
            subtract_reg      <= 1'b0;
            primary_value_reg <= 377'b0;
            primary_sign_reg  <= 1'b0;
            done_reg          <= 1'b0;
        end else begin
            done_reg <= 1'b0;

            // CYCLE 1: PRIMARY OPERATION
            if (!correction_phase) begin
                if (start) begin
                    subtract_reg     <= subtract;
                    correction_phase <= 1'b1;
                end
            end

            // CYCLE 2: MODULAR CORRECTION
            else begin
                primary_value_reg <= shared_result[376:0];
                primary_sign_reg  <= shared_result[380];

                correction_phase <= 1'b0;
                done_reg         <= 1'b1;
            end
        end
    end

    // FINAL RESULT SELECTION
    wire use_correction;

    assign use_correction = subtract_reg
                          ? primary_sign_reg
                          : ~shared_result[380];

    assign result = use_correction
                  ? shared_result[376:0]
                  : primary_value_reg;

    assign done = done_reg;

endmodule
