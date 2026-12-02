// ecdsa.v - version 2
//
// Changes compared to v1:
//   - LOAD_M: the modulus is sent once and stays in register m
//   - MONTMUL: A and B arrive together in ONE 1024-bit DMA block
//   => 2 DMA transfers per multiplication instead of 4
//   - no operand counter and no address multiplexer any more
module ecdsa (
    input  wire          clk,
    input  wire          resetn,
    output wire   [ 3:0] leds,

    // input registers                     // output registers
    input  wire   [31:0] rin0,             output wire   [31:0] rout0,
    input  wire   [31:0] rin1,             output wire   [31:0] rout1,
    input  wire   [31:0] rin2,             output wire   [31:0] rout2,
    input  wire   [31:0] rin3,             output wire   [31:0] rout3,
    input  wire   [31:0] rin4,             output wire   [31:0] rout4,
    input  wire   [31:0] rin5,             output wire   [31:0] rout5,
    input  wire   [31:0] rin6,             output wire   [31:0] rout6,
    input  wire   [31:0] rin7,             output wire   [31:0] rout7,

    // dma signals
    input  wire [1023:0] dma_rx_data,      output wire [1023:0] dma_tx_data,
    output wire [  31:0] dma_rx_address,   output wire [  31:0] dma_tx_address,
    output reg           dma_rx_start,     output reg           dma_tx_start,
    input  wire          dma_done,
    input  wire          dma_idle,
    input  wire          dma_error
  );

  // ==========================================
  // Control and Status Registers (CSR)
  // ==========================================
  //
  // rin0[0]    = start
  // rin0[11:8] = opcode: 0 = MONTMUL, 1 = LOAD_M
  // rin1       = address of the input block
  //                MONTMUL: A in bits [376:0], B in bits [888:512]
  //                LOAD_M : M in bits [376:0]
  // rin2       = address of the result block (MONTMUL only)
  //
  // rout0      = status: bit 0 done, bit 1 idle, bit 2 dma_error, bits [7:4] state
  // rout1      = clock cycles from start to done

  wire       cmd_start  = rin0[0];
  wire [3:0] cmd_opcode = rin0[11:8];

  localparam [3:0]
    OP_MONTMUL = 4'd0,
    OP_LOAD_M  = 4'd1;


  // ==========================================
  // FSM States (same 8 states as v1)
  // ==========================================

  localparam [3:0]
    S_IDLE       = 4'd0,
    S_RX         = 4'd1,
    S_RX_WAIT    = 4'd2,
    S_MONT_START = 4'd3,
    S_MONT_WAIT  = 4'd4,
    S_TX         = 4'd5,
    S_TX_WAIT    = 4'd6,
    S_DONE       = 4'd7;

  reg [3:0] state = 4'd0;
  reg [3:0] next_state;

  // Opcode stored at the start, so the FSM doesn't depend on rin0 during the operation
  reg [3:0] opcode;

  // Completion signal from Montgomery multiplier
  wire mont_done;


  // ==========================================
  // FSM Next-State Logic
  // ==========================================

  always @(*) begin

    // By default, remain in current state
    next_state = state;

    case (state)

      // Wait for CPU start command
      S_IDLE: begin
        if (cmd_start)
          next_state = S_RX;
      end

      // Request DMA read (one block)
      S_RX: begin
        if (!dma_idle)
          next_state = S_RX_WAIT;
      end

      // Wait for DMA read completion
      S_RX_WAIT: begin
        if (dma_done) begin
          if (opcode == OP_LOAD_M)
            next_state = S_DONE;         // M is stored, nothing to compute
          else
            next_state = S_MONT_START;   // A and B arrived together in one block
        end
      end

      // Start Montgomery multiplication
      S_MONT_START: begin
        next_state = S_MONT_WAIT;
      end

      // Wait until multiplication is finished
      S_MONT_WAIT: begin
        if (mont_done)
          next_state = S_TX;
      end

      // Request DMA write
      S_TX: begin
        if (!dma_idle)
          next_state = S_TX_WAIT;
      end

      // Wait for DMA write completion
      S_TX_WAIT: begin
        if (dma_done)
          next_state = S_DONE;
      end

      // Wait for CPU to clear start
      S_DONE: begin
        if (!cmd_start)
          next_state = S_IDLE;
      end

      default: begin
        next_state = S_IDLE;
      end

    endcase
  end


  // FSM State Register
  always @(posedge clk) begin
    if (!resetn)
      state <= S_IDLE;
    else
      state <= next_state;
  end


  // Opcode register: loaded on the edge where IDLE goes to RX
  always @(posedge clk) begin
    if (!resetn)
      opcode <= OP_MONTMUL;
    else if (state == S_IDLE && cmd_start)
      opcode <= cmd_opcode;
  end


  // ==========================================
  // DMA Start Signals
  // ==========================================

  always @(posedge clk) begin
    if (!resetn) begin
      dma_rx_start <= 1'b0;
      dma_tx_start <= 1'b0;
    end
    else begin
      dma_rx_start <= (state == S_RX);
      dma_tx_start <= (state == S_TX);
    end
  end


  // ==========================================
  // DMA Addresses: one input block, one result block
  // ==========================================

  assign dma_rx_address = rin1;
  assign dma_tx_address = rin2;


  // ==========================================
  // Operand Registers
  // ==========================================

  reg [376:0] a, b, m;

  // The received DMA data is only valid in the cycle where dma_done = 1
  wire capture = (state == S_RX_WAIT) && dma_done;

  always @(posedge clk) begin
    if (capture) begin
      if (opcode == OP_LOAD_M) begin
        m <= dma_rx_data[376:0];         // M: stays until the next LOAD_M
      end
      else begin
        a <= dma_rx_data[376:0];         // A: words 0..11
        b <= dma_rx_data[888:512];       // B: words 16..27
      end
    end
  end


  // ==========================================
  // Montgomery Multiplier
  // ==========================================

  wire mont_start = (state == S_MONT_START);

  wire [376:0] mont_result;

  montgomery u_mont (
      .clk    (clk),
      .resetn (resetn),
      .start  (mont_start),
      .in_a   (a),
      .in_b   (b),
      .in_m   (m),
      .result (mont_result),
      .done   (mont_done)
  );

  // Montgomery result padded to 1024 bits
  assign dma_tx_data = {647'd0, mont_result};


  // ==========================================
  // Status Registers
  // ==========================================

  wire isStateIdle = (state == S_IDLE);
  wire isStateDone = (state == S_DONE);

  assign rout0 = {
      24'd0,
      state,
      1'b0,
      dma_error,
      isStateIdle,
      isStateDone
  };

  // Cycle counter: clock cycles from start until DONE
  reg [31:0] cycles;

  always @(posedge clk) begin
    if (!resetn)
      cycles <= 32'd0;
    else if (state == S_IDLE && cmd_start)
      cycles <= 32'd0;                    // new run: start again from 0
    else if (state != S_IDLE && state != S_DONE)
      cycles <= cycles + 32'd1;           // count while busy
  end

  assign rout1 = cycles;
  assign rout2 = 32'd0;
  assign rout3 = 32'd0;
  assign rout4 = 32'd0;
  assign rout5 = 32'd0;
  assign rout6 = 32'd0;
  assign rout7 = 32'd0;

  // Display FSM state on board LEDs
  assign leds = state[3:0];

endmodule