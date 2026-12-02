// Candidate 377-bit Montgomery multiplier, 1 bit processed per clock.
// Requirements: M odd/nonzero, 0<=A<2^377 and 0<=B<M;
// in_b and in_m held stable until done; 380-bit registered adder.

module montgomery (
    input              clk,
    input              resetn,
    input              start,
    input      [376:0] in_a,
    input      [376:0] in_b,
    input      [376:0] in_m,
    output     [376:0] result,
    output             done
);

localparam [1:0] ST_IDLE  = 2'd0,
                 ST_RUN   = 2'd1,
                 ST_FINAL = 2'd2,
                 ST_CORR  = 2'd3;

reg [1:0]   state;
reg [8:0]   cnt;
reg [376:0] a_reg;
reg         sel_b, sel_m, done_reg;

wire last_iter = (cnt == 9'd376);

// main_adder.result is the register holding the previous sum S.
// Each next accumulator C is obtained via wiring (shift by 1).
wire [380:0] s;
wire [380:0] bm;
wire [379:0] c = s[380:1];

reg [379:0] x;
always @(*) begin
    case ({sel_b, sel_m})
        2'b00:   x = 380'd0;
        2'b01:   x = {3'b000, in_m};
        2'b10:   x = {3'b000, in_b};
        2'b11:   x = bm[379:0];
        default: x = 380'd0;
    endcase
end

// Both adders capture their result at a rising edge when start=1.
wire clear_s    = (state == ST_IDLE) && start;
wire main_start = (state == ST_RUN) || (state == ST_FINAL);
wire final_sub  = (state == ST_FINAL);   // C - M is done by main_adder itself

adder main_adder (
    .clk(clk), .resetn(resetn & ~clear_s),
    .start(main_start), .subtract(final_sub),
    .in_a(c), .in_b(x), .result(s), .done()
);

// aux_adder only precomputes B + M once, at the start of an operation.
adder aux_adder (
    .clk(clk), .resetn(resetn),
    .start(clear_s), .subtract(1'b0),
    .in_a({3'b000, in_b}),
    .in_b({3'b000, in_m}), .result(bm), .done()
);

// Predict low bit of NEXT accumulator using bit 1 of the next sum.
// carry into bit 1 is c[0] & x[0].
wire next_c0 = c[1] ^ x[1] ^ (c[0] & x[0]);
wire a_next  = a_reg[1];
wire q_next  = next_c0 ^ (a_next & in_b[0]);

always @(posedge clk) begin
    if (!resetn) begin
        state    <= ST_IDLE;
        cnt      <= 9'd0;
        a_reg    <= 377'd0;
        sel_b    <= 1'b0;
        sel_m    <= 1'b0;
        done_reg <= 1'b0;
    end else begin
        done_reg <= 1'b0;
        case (state)
            ST_IDLE: begin
                if (start) begin
                    a_reg <= in_a;
                    cnt   <= 9'd0;
                    sel_b <= in_a[0];
                    sel_m <= in_a[0] & in_b[0];
                    state <= ST_RUN;
                end
            end
                ST_RUN: begin
        a_reg <= {1'b0, a_reg[376:1]};
        cnt   <= cnt + 9'd1;
        if (last_iter) begin
            // Next cycle: mux selects M, so main_adder (subtract mode) computes C - M.
            sel_b <= 1'b0;
            sel_m <= 1'b1;
            state <= ST_FINAL;
        end else begin
            sel_b <= a_next;
            sel_m <= q_next;
                end
           end
            ST_FINAL: begin
                // Capture final C while main_adder calculates C-M.
                a_reg <= c[376:0];
                state <= ST_CORR;
            end
            ST_CORR: begin
        // s = C - M. Bit 380 = 1 means the result is negative (C < M): keep C.
        // Otherwise C >= M and we take C - M. After the loop C < 2M, so one
        // conditional subtraction replaces the "while C >= M" loop.
        if (!s[380])
            a_reg <= s[376:0];
        done_reg <= 1'b1;
        state <= ST_IDLE;
    end     
            default: state <= ST_IDLE;
        endcase
    end
end

assign result = a_reg;
assign done   = done_reg;

endmodule