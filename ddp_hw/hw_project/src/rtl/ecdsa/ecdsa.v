//a basic example about how to interact with your interface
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

 
 
  // Control and Status Registers (CSR)
 

  // rin0[0] = start command
  // rin0[11:8] = opcode: 0x0 = Montgomery multiply, 0x1 = load M
  wire       cmd_start = rin0[0];
  wire [3:0] opcode    = rin0[11:8];
  wire       op_load_m = (opcode == 4'h1);

  // rin1 = address of the packed A|B buffer (A = words 0..11, B = words 12..23)
  // rin2 = unused
  // rin3 = address of M (only read by the load-M command)
  // rin4 = address for result

  // rout0 = status
  // rout1 = cycle counter (later)
  
  
  
  // FSM States
  // Every command does exactly one DMA read:
  //   multiply: the packed A|B buffer, then multiply and write the result
  //   load M:   the modulus, stored in m until the next load-M (no multiply)

  localparam [3:0]
    S_IDLE       = 4'd0,
    S_RX         = 4'd1,
    S_RX_WAIT    = 4'd2,
    S_MONT_START = 4'd3,
    S_MONT_WAIT  = 4'd4,
    S_TX         = 4'd5,
    S_TX_WAIT    = 4'd6,
    S_DONE       = 4'd7;

  reg [3:0] state = S_IDLE;
  reg [3:0] next_state;
  
  // Completion signal from Montgomery multiplier
  wire mont_done;


 
  // FSM Next-State Logic
  

  always @(*) begin

    // By default, remain in current state
    next_state = state;

    case (state)

      // Wait for CPU start command
      S_IDLE: begin
        if (cmd_start)
          next_state = S_RX;
      end

      // Request DMA read
      S_RX: begin
        if (!dma_idle)
          next_state = S_RX_WAIT;
      end

      // Wait for DMA read completion
      S_RX_WAIT: begin
        if (dma_done) begin
          if (op_load_m)
            next_state = S_DONE;        // M stored, no multiplication
          else
            next_state = S_MONT_START;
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


  // DMA Address Selection
  assign dma_rx_address = op_load_m ? rin3 : rin1;

  assign dma_tx_address = rin4;
  

  // Operand Registers


  reg [376:0] a, b, m;
  reg         m_valid;   // 1 once M has been loaded since reset
//determines when the received DMA data should be stored in our operand registers (a, b, m)
  wire capture = (state == S_RX_WAIT) && dma_done;

  always @(posedge clk) begin
      if (capture) begin
          if (op_load_m)
              m <= dma_rx_data[376:0];
          else begin
              a <= dma_rx_data[376:0];      // words 0..11
              b <= dma_rx_data[760:384];    // words 12..23
          end
      end
  end

  always @(posedge clk) begin
      if (!resetn)
          m_valid <= 1'b0;
      else if (capture && op_load_m)
          m_valid <= 1'b1;
  end

 
  // Montgomery Multiplier
  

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
      m_valid,      // bit 3
      dma_error,
      isStateIdle,
      isStateDone
  };

  
  // counts the hardware clock cycles spent reading the operands, computing the multiplication and writing the result.
  reg [31:0] cycles;

  always @(posedge clk) begin
      if (!resetn)
          cycles <= 32'd0;
      else if (state == S_IDLE && cmd_start)
          cycles <= 32'd0;
      else if (state != S_IDLE && state != S_DONE)
          cycles <= cycles + 32'd1;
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
