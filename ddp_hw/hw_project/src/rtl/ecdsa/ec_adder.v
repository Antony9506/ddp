`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11/10/2026 03:35:16 PM
// Design Name: 
// Module Name: ec_adder
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module ec_adder (
    input wire clk,
    input wire resetn,
    input wire start,

    // Input point P
    input wire [376:0] X_P,
    input wire [376:0] Y_P,
    input wire [376:0] Z_P,
    input wire [376:0] T_P,

    // Input point Q
    input wire [376:0] X_Q,
    input wire [376:0] Y_Q,
    input wire [376:0] Z_Q,
    input wire [376:0] T_Q,

    // Modulus and curve constant
    input wire [376:0] in_m,
    input wire [376:0] kR,

    // Output point R = P + Q
    output wire [376:0] X_R,
    output wire [376:0] Y_R,
    output wire [376:0] Z_R,
    output wire [376:0] T_R,
    output reg done
);

    
    // ==========================================
    // Intermediate registers
    // ==========================================

    reg [376:0] diff_P;
    reg [376:0] diff_Q;
    
    reg [376:0] sum_P;
    reg [376:0] sum_Q;

    reg [376:0] t1;
    reg [376:0] t2;
    reg [376:0] t3;
    reg [376:0] t4;
    
    reg [376:0] mul_tmp;
    
    
    
    // ==========================================
    // Intermediate terms for final coordinates
    // ==========================================

    reg [376:0] term_A;
    reg [376:0] term_B;
    reg [376:0] term_C;
    reg [376:0] term_D;

    // ==========================================
    // Final result registers
    // ==========================================

    reg [376:0] result_X;
    reg [376:0] result_Y;
    reg [376:0] result_Z;
    reg [376:0] result_T;


    
    // ==========================================
    // Modular Adder / Subtractor
    // ==========================================

    reg  [376:0] add_in_a;
    reg  [376:0] add_in_b;
    reg          add_subtract;
    reg          add_start;

    wire [376:0] add_result;
    wire         add_done;

    modadder u_modadder (
        .clk      (clk),
        .resetn   (resetn),
        .start    (add_start),
        .subtract (add_subtract),
        .in_a     (add_in_a),
        .in_b     (add_in_b),
        .in_m     (in_m),
        .result   (add_result),
        .done     (add_done)
    );
    
    // ==========================================
    // Montgomery Multiplier
    // ==========================================

    reg  [376:0] mul_in_a;
    reg  [376:0] mul_in_b;
    reg          mul_start;

    wire [376:0] mul_result;
    wire         mul_done;

    montgomery u_montgomery (
        .clk    (clk),
        .resetn (resetn),
        .start  (mul_start),
        .in_a   (mul_in_a),
        .in_b   (mul_in_b),
        .in_m   (in_m),
        .result (mul_result),
        .done   (mul_done)
    );


    

   
    // ==========================================
    // FSM States
    // ==========================================

    localparam [4:0]
        ST_IDLE          = 5'd0,

        // t1
        ST_START_P       = 5'd1,
        ST_WAIT_P        = 5'd2,
        ST_START_Q       = 5'd3,
        ST_WAIT_Q        = 5'd4,
        ST_PREP_MUL      = 5'd5,
        ST_START_MUL     = 5'd6,
        ST_WAIT_MUL      = 5'd7,

        // t2
        ST_START_ADD_P   = 5'd8,
        ST_WAIT_ADD_P    = 5'd9,
        ST_START_ADD_Q   = 5'd10,
        ST_WAIT_ADD_Q    = 5'd11,
        ST_PREP_MUL_T2   = 5'd12,
        ST_START_MUL_T2  = 5'd13,
        ST_WAIT_MUL_T2   = 5'd14,

        // t3
        ST_PREP_T3_MUL   = 5'd15,
        ST_START_T3_MUL  = 5'd16,
        ST_WAIT_T3_MUL   = 5'd17,
        ST_PREP_T3_K     = 5'd18,
        ST_START_T3_K    = 5'd19,
        ST_WAIT_T3_K     = 5'd20,

        // t4
        ST_PREP_T4_MUL   = 5'd21,
        ST_START_T4_MUL  = 5'd22,
        ST_WAIT_T4_MUL   = 5'd23,
        ST_PREP_T4_ADD   = 5'd24,
        ST_START_T4_ADD  = 5'd25,
        ST_WAIT_T4_ADD   = 5'd26,

        ST_DONE          = 5'd27;

    reg [5:0] state;
    
    
    // ==========================================
    // FSM states for final EC coordinates
    // ==========================================

    localparam [5:0]
        // A = t2 - t1
        ST_PREP_A  = 6'd28,
        ST_START_A = 6'd29,
        ST_WAIT_A  = 6'd30,

        // B = t2 + t1
        ST_PREP_B  = 6'd31,
        ST_START_B = 6'd32,
        ST_WAIT_B  = 6'd33,

        // C = t4 - t3
        ST_PREP_C  = 6'd34,
        ST_START_C = 6'd35,
        ST_WAIT_C  = 6'd36,

        // D = t4 + t3
        ST_PREP_D  = 6'd37,
        ST_START_D = 6'd38,
        ST_WAIT_D  = 6'd39,

        // Final X coordinate
        ST_PREP_X  = 6'd40,
        ST_START_X = 6'd41,
        ST_WAIT_X  = 6'd42,

        // Final Y coordinate
        ST_PREP_Y  = 6'd43,
        ST_START_Y = 6'd44,
        ST_WAIT_Y  = 6'd45,

        // Final Z coordinate
        ST_PREP_Z  = 6'd46,
        ST_START_Z = 6'd47,
        ST_WAIT_Z  = 6'd48,

        // Final T coordinate
        ST_PREP_T  = 6'd49,
        ST_START_T = 6'd50,
        ST_WAIT_T  = 6'd51;


    always @(posedge clk) begin
        if (!resetn) begin
            state        <= ST_IDLE;
            done         <= 1'b0;

            add_start    <= 1'b0;
            add_subtract <= 1'b0;
            add_in_a     <= 377'd0;
            add_in_b     <= 377'd0;

            mul_start    <= 1'b0;
            mul_in_a     <= 377'd0;
            mul_in_b     <= 377'd0;

            diff_P       <= 377'd0;
            diff_Q       <= 377'd0;
            sum_P        <= 377'd0;
            sum_Q        <= 377'd0;

            t1           <= 377'd0;
            t2           <= 377'd0;
            
            t3      <= 377'd0;
            t4      <= 377'd0;
            mul_tmp <= 377'd0;
            
            
            term_A <= 377'd0;
            term_B <= 377'd0;
            term_C <= 377'd0;
            term_D <= 377'd0;

            result_X <= 377'd0;
            result_Y <= 377'd0;
            result_Z <= 377'd0;
            result_T <= 377'd0;


        end else begin

            // Default: one-cycle start pulses
            add_start <= 1'b0;
            mul_start <= 1'b0;
            done      <= 1'b0;

            case (state)

                // ==================================
                // Calculate t1
                // ==================================

                ST_IDLE: begin
                    if (start) begin
                        // Prepare Y_P - X_P
                        add_in_a     <= Y_P;
                        add_in_b     <= X_P;
                        add_subtract <= 1'b1;
                        state        <= ST_START_P;
                    end
                end

                ST_START_P: begin
                    add_start <= 1'b1;
                    state     <= ST_WAIT_P;
                end

                ST_WAIT_P: begin
                    if (add_done) begin
                        diff_P <= add_result;

                        // Prepare Y_Q - X_Q
                        add_in_a <= Y_Q;
                        add_in_b <= X_Q;
                        state    <= ST_START_Q;
                    end
                end

                ST_START_Q: begin
                    add_start <= 1'b1;
                    state     <= ST_WAIT_Q;
                end

                ST_WAIT_Q: begin
                    if (add_done) begin
                        diff_Q <= add_result;
                        state  <= ST_PREP_MUL;
                    end
                end

                ST_PREP_MUL: begin
                    mul_in_a <= diff_P;
                    mul_in_b <= diff_Q;
                    state    <= ST_START_MUL;
                end

                ST_START_MUL: begin
                    mul_start <= 1'b1;
                    state     <= ST_WAIT_MUL;
                end

                ST_WAIT_MUL: begin
                    if (mul_done) begin
                        t1 <= mul_result;

                        // Prepare first addition
                        add_in_a     <= Y_P;
                        add_in_b     <= X_P;
                        add_subtract <= 1'b0;

                        state <= ST_START_ADD_P;
                    end
                end

                // ==================================
                // Calculate t2
                // ==================================

                ST_START_ADD_P: begin
                    add_start <= 1'b1;
                    state     <= ST_WAIT_ADD_P;
                end

                ST_WAIT_ADD_P: begin
                    if (add_done) begin
                        sum_P <= add_result;

                        // Prepare Y_Q + X_Q
                        add_in_a <= Y_Q;
                        add_in_b <= X_Q;

                        state <= ST_START_ADD_Q;
                    end
                end

                ST_START_ADD_Q: begin
                    add_start <= 1'b1;
                    state     <= ST_WAIT_ADD_Q;
                end

                ST_WAIT_ADD_Q: begin
                    if (add_done) begin
                        sum_Q <= add_result;
                        state <= ST_PREP_MUL_T2;
                    end
                end

                ST_PREP_MUL_T2: begin
                    mul_in_a <= sum_P;
                    mul_in_b <= sum_Q;
                    state    <= ST_START_MUL_T2;
                end

                ST_START_MUL_T2: begin
                    mul_start <= 1'b1;
                    state     <= ST_WAIT_MUL_T2;
                end

                ST_WAIT_MUL_T2: begin
                    if (mul_done) begin
                        t2    <= mul_result;
                        state <= ST_PREP_T3_MUL;
                      end
                  end
                  
                // ==================================
                // Calculate t3 = k * T_Q * T_P
                // ==================================

                // First multiplication: T_Q * T_P
                ST_PREP_T3_MUL: begin
                    mul_in_a <= T_Q;
                    mul_in_b <= T_P;
                    state    <= ST_START_T3_MUL;
                end

                ST_START_T3_MUL: begin
                    mul_start <= 1'b1;
                    state     <= ST_WAIT_T3_MUL;
                end

                ST_WAIT_T3_MUL: begin
                    if (mul_done) begin
                        mul_tmp <= mul_result;
                        state   <= ST_PREP_T3_K;
                    end
                end

                // Second multiplication by the
                // Montgomery-encoded constant kR
                ST_PREP_T3_K: begin
                    mul_in_a <= mul_tmp;
                    mul_in_b <= kR;
                    state    <= ST_START_T3_K;
                end

                ST_START_T3_K: begin
                    mul_start <= 1'b1;
                    state     <= ST_WAIT_T3_K;
                end

                ST_WAIT_T3_K: begin
                    if (mul_done) begin
                        t3    <= mul_result;
                        state <= ST_PREP_T4_MUL;
                    end
                end

                // ==================================
                // Calculate t4 = 2 * Z_Q * Z_P
                // ==================================

                // Multiply Z_Q and Z_P
                ST_PREP_T4_MUL: begin
                    mul_in_a <= Z_Q;
                    mul_in_b <= Z_P;
                    state    <= ST_START_T4_MUL;
                end

                ST_START_T4_MUL: begin
                    mul_start <= 1'b1;
                    state     <= ST_WAIT_T4_MUL;
                end

                ST_WAIT_T4_MUL: begin
                    if (mul_done) begin
                        mul_tmp <= mul_result;
                        state   <= ST_PREP_T4_ADD;
                    end
                end

                // t4 = mul_tmp + mul_tmp (mod q)
                ST_PREP_T4_ADD: begin
                    add_in_a     <= mul_tmp;
                    add_in_b     <= mul_tmp;
                    add_subtract <= 1'b0;
                    state        <= ST_START_T4_ADD;
                end

                ST_START_T4_ADD: begin
                    add_start <= 1'b1;
                    state     <= ST_WAIT_T4_ADD;
                end

                ST_WAIT_T4_ADD: begin
                    if (add_done) begin
                        t4    <= add_result;
                        state <= ST_PREP_A;
                    end
                end
 
                // ==================================
                // A = (t2 - t1) mod q
                // ==================================

                ST_PREP_A: begin
                    add_in_a     <= t2;
                    add_in_b     <= t1;
                    add_subtract <= 1'b1;
                    state        <= ST_START_A;
                end

                ST_START_A: begin
                    add_start <= 1'b1;
                    state     <= ST_WAIT_A;
                end

                ST_WAIT_A: begin
                    if (add_done) begin
                        term_A <= add_result;
                        state  <= ST_PREP_B;
                    end
                end

                // ==================================
                // B = (t2 + t1) mod q
                // ==================================

                ST_PREP_B: begin
                    add_in_a     <= t2;
                    add_in_b     <= t1;
                    add_subtract <= 1'b0;
                    state        <= ST_START_B;
                end

                ST_START_B: begin
                    add_start <= 1'b1;
                    state     <= ST_WAIT_B;
                end

                ST_WAIT_B: begin
                    if (add_done) begin
                        term_B <= add_result;
                        state  <= ST_PREP_C;
                    end
                end

                // ==================================
                // C = (t4 - t3) mod q
                // ==================================

                ST_PREP_C: begin
                    add_in_a     <= t4;
                    add_in_b     <= t3;
                    add_subtract <= 1'b1;
                    state        <= ST_START_C;
                end

                ST_START_C: begin
                    add_start <= 1'b1;
                    state     <= ST_WAIT_C;
                end

                ST_WAIT_C: begin
                    if (add_done) begin
                        term_C <= add_result;
                        state  <= ST_PREP_D;
                    end
                end

                // ==================================
                // D = (t4 + t3) mod q
                // ==================================

                ST_PREP_D: begin
                    add_in_a     <= t4;
                    add_in_b     <= t3;
                    add_subtract <= 1'b0;
                    state        <= ST_START_D;
                end

                ST_START_D: begin
                    add_start <= 1'b1;
                    state     <= ST_WAIT_D;
                end

                ST_WAIT_D: begin
                    if (add_done) begin
                        term_D <= add_result;
                        state  <= ST_PREP_X;
                    end
                end
 
                // ==================================
                // X_R = MontMul(A, C)
                // ==================================

                ST_PREP_X: begin
                    mul_in_a <= term_A;
                    mul_in_b <= term_C;
                    state    <= ST_START_X;
                end

                ST_START_X: begin
                    mul_start <= 1'b1;
                    state     <= ST_WAIT_X;
                end

                ST_WAIT_X: begin
                    if (mul_done) begin
                        result_X <= mul_result;
                        state    <= ST_PREP_Y;
                    end
                end

                // ==================================
                // Y_R = MontMul(B, D)
                // ==================================

                ST_PREP_Y: begin
                    mul_in_a <= term_B;
                    mul_in_b <= term_D;
                    state    <= ST_START_Y;
                end

                ST_START_Y: begin
                    mul_start <= 1'b1;
                    state     <= ST_WAIT_Y;
                end

                ST_WAIT_Y: begin
                    if (mul_done) begin
                        result_Y <= mul_result;
                        state    <= ST_PREP_Z;
                    end
                end

                // ==================================
                // Z_R = MontMul(C, D)
                // ==================================

                ST_PREP_Z: begin
                    mul_in_a <= term_C;
                    mul_in_b <= term_D;
                    state    <= ST_START_Z;
                end

                ST_START_Z: begin
                    mul_start <= 1'b1;
                    state     <= ST_WAIT_Z;
                end

                ST_WAIT_Z: begin
                    if (mul_done) begin
                        result_Z <= mul_result;
                        state    <= ST_PREP_T;
                    end
                end

                // ==================================
                // T_R = MontMul(A, B)
                // ==================================

                ST_PREP_T: begin
                    mul_in_a <= term_A;
                    mul_in_b <= term_B;
                    state    <= ST_START_T;
                end

                ST_START_T: begin
                    mul_start <= 1'b1;
                    state     <= ST_WAIT_T;
                end

                ST_WAIT_T: begin
                    if (mul_done) begin
                        result_T <= mul_result;
                        state    <= ST_DONE;
                    end
                end
               
               // ==================================
                // Temporary completion
                // ==================================

                ST_DONE: begin
                    done  <= 1'b1;
                    state <= ST_IDLE;
                end

                default: state <= ST_IDLE;

            endcase
        end
    end


    
    // ==========================================
    // Final EC point outputs
    // ==========================================

    assign X_R = result_X;
    assign Y_R = result_Y;
    assign Z_R = result_Z;
    assign T_R = result_T;



endmodule

