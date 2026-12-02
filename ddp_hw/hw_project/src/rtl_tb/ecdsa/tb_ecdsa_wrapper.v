`timescale 1ns / 1ps

`define HUGE_WAIT   300
`define LONG_WAIT   100
`define RESET_TIME   25
`define CLK_PERIOD   10
`define CLK_HALF      5

module tb_ecdsa_wrapper();
    
  reg           clk         ;
  reg           resetn      ;
  wire [3:0] leds;       

  reg  [16:0]   mem_addr    = 'b0 ;
  reg  [1023:0] mem_din     = 'b0 ;
  wire [1023:0] mem_dout    ;
  reg  [127:0]  mem_we      = 'b0 ;

  reg  [ 11:0] axil_araddr  ;
  wire         axil_arready ;
  reg          axil_arvalid ;
  reg  [ 11:0] axil_awaddr  ;
  wire         axil_awready ;
  reg          axil_awvalid ;
  reg          axil_bready  ;
  wire [  1:0] axil_bresp   ;
  wire         axil_bvalid  ;
  wire [ 31:0] axil_rdata   ;
  reg          axil_rready  ;
  wire [  1:0] axil_rresp   ;
  wire         axil_rvalid  ;
  reg  [ 31:0] axil_wdata   ;
  wire         axil_wready  ;
  reg  [  3:0] axil_wstrb   ;
  reg          axil_wvalid  ;
      
  tb_ecdsa_project_wrapper dut (
    .clk                 ( clk           ),
    .leds                ( leds          ),
    .resetn              ( resetn        ),
    .s_axi_csrs_araddr   ( axil_araddr   ),
    .s_axi_csrs_arready  ( axil_arready  ),
    .s_axi_csrs_arvalid  ( axil_arvalid  ),
    .s_axi_csrs_awaddr   ( axil_awaddr   ),
    .s_axi_csrs_awready  ( axil_awready  ),
    .s_axi_csrs_awvalid  ( axil_awvalid  ),
    .s_axi_csrs_bready   ( axil_bready   ),
    .s_axi_csrs_bresp    ( axil_bresp    ),
    .s_axi_csrs_bvalid   ( axil_bvalid   ),
    .s_axi_csrs_rdata    ( axil_rdata    ),
    .s_axi_csrs_rready   ( axil_rready   ),
    .s_axi_csrs_rresp    ( axil_rresp    ),
    .s_axi_csrs_rvalid   ( axil_rvalid   ),
    .s_axi_csrs_wdata    ( axil_wdata    ),
    .s_axi_csrs_wready   ( axil_wready   ),
    .s_axi_csrs_wstrb    ( axil_wstrb    ),
    .s_axi_csrs_wvalid   ( axil_wvalid   ),
    .mem_clk             ( clk           ), 
    .mem_addr            ( mem_addr      ),     
    .mem_din             ( mem_din       ), 
    .mem_dout            ( mem_dout      ), 
    .mem_en              ( 1'b1          ), 
    .mem_rst             (~resetn        ), 
    .mem_we              ( mem_we        ));
      
  // Generate Clock
  initial begin
      clk = 0;
      forever #`CLK_HALF clk = ~clk;
  end

  // Initialize signals to zero
  initial begin
    axil_araddr  <= 'b0;
    axil_arvalid <= 'b0;
    axil_awaddr  <= 'b0;
    axil_awvalid <= 'b0;
    axil_bready  <= 'b0;
    axil_rready  <= 'b0;
    axil_wdata   <= 'b0;
    axil_wstrb   <= 'b0;
    axil_wvalid  <= 'b0;
  end

  // Reset the circuit
  initial begin
      resetn = 0;
      #`RESET_TIME
      resetn = 1;
  end

  // Read from specified register
  task reg_read;
    input [11:0] reg_address;
    output [31:0] reg_data;
    begin
      // Channel AR
      axil_araddr  <= reg_address;
      axil_arvalid <= 1'b1;
      wait (axil_arready);
      #`CLK_PERIOD;
      axil_arvalid <= 1'b0;
      // Channel R
      axil_rready  <= 1'b1;
      wait (axil_rvalid);
      reg_data <= axil_rdata;
      #`CLK_PERIOD;
      axil_rready  <= 1'b0;
      $display("[READ]  reg[%x] <= %x", reg_address, reg_data);
      #`CLK_PERIOD;
      #`RESET_TIME;
    end
  endtask

  // Write to specified register
  task reg_write;
    input [11:0] reg_address;
    input [31:0] reg_data;
    begin
      // Channel AW
      axil_awaddr <= reg_address;
      axil_awvalid <= 1'b1;
      // Channel W
      axil_wdata  <= reg_data;
      axil_wstrb  <= 4'b1111;
      axil_wvalid <= 1'b1;
      // Channel AW
      wait (axil_awready);
      #`CLK_PERIOD;
      axil_awvalid <= 1'b0;
      // Channel W
      wait (axil_wready);
      #`CLK_PERIOD;
      axil_wvalid <= 1'b0;
      // Channel B
      axil_bready <= 1'b1;
      wait (axil_bvalid);
      #`CLK_PERIOD;
      axil_bready <= 1'b0;
      $display("[WRITE] reg[%x] <= %x", reg_address, reg_data);
      #`CLK_PERIOD;
      #`RESET_TIME;
    end
  endtask

  // Write to given address in memory
  task mem_write;
    input [  16:0] address;
    input [1023:0] data;
    begin
      mem_addr <= address;
      mem_din  <= data;
      mem_we   <= {128{1'b1}};
      #`CLK_PERIOD;
      mem_we   <= {128{1'b0}};
      $display("[WRITE] mem[%x] <= %x", address, data);
      #`CLK_PERIOD;
    end
  endtask

  // Read from given address in memory
  task mem_read;
    input [  16:0] address;
    begin
      mem_addr <= address;
      #`CLK_PERIOD;
      #`CLK_PERIOD;
      #`CLK_PERIOD;
      $display("[READ]  mem[%x] => %x", address, mem_dout);
    end
  endtask

  
  // ==============================================
  // CSR byte addresses (v2)
  // ==============================================

  localparam COMMAND  = 0,    // rin0: bit 0 = start, bits [11:8] = opcode
             IN_ADDR  = 4,    // rin1: address of the input block
             OUT_ADDR = 8;    // rin2: address of the result block

  // Byte Addresses of 32-bit output registers (HW to SW)
  localparam STATUS = 0,   // rout0: status
             CYCLES = 4;   // rout1: hardware cycle counter

  // Commands: opcode in bits [11:8], start in bit 0
  localparam CMD_MONTMUL = 32'h00000001,   // opcode 0
             CMD_LOAD_M  = 32'h00000101;   // opcode 1


  // ==============================================
  // Memory addresses (128-byte aligned)
  // ==============================================

  localparam MEM_M   = 16'h000,    // M (only for LOAD_M)
             MEM_IN  = 16'h080,    // A in bits [376:0], B in bits [888:512]
             MEM_OUT = 16'h100;    // result


  // ==============================================
  // Test registers
  // ==============================================

  reg [31:0] reg_status;
  reg [31:0] reg_cycles;

  reg [376:0] in_a;
  reg [376:0] in_b;
  reg [376:0] in_m;
  reg [376:0] expected;

  integer errors = 0;


  // ==============================================
  // Helper: start a command, wait for done, clear it
  // ==============================================

  task run_command;
    input [31:0] cmd;
    begin
      reg_write(COMMAND, cmd);

      reg_read(STATUS, reg_status);
      while (reg_status[0] !== 1'b1) begin
          #`LONG_WAIT;
          reg_read(STATUS, reg_status);
      end

      // Read hardware cycle counter
      reg_read(CYCLES, reg_cycles);
      $display("Hardware execution cycles = %0d", reg_cycles);

      reg_write(COMMAND, 32'h00000000);
    end
  endtask


  // ==============================================
  // Helper: one multiplication, M already loaded
  // ==============================================

  task montmul_check;
    input [376:0] x;
    input [376:0] y;
    begin
      // A and B packed in ONE block: A in [376:0], B in [888:512]
      mem_write(MEM_IN,  {135'd0, y, 135'd0, x});
      mem_write(MEM_OUT, 1024'd0);

      run_command(CMD_MONTMUL);

      mem_read(MEM_OUT);

      if ((mem_dout[376:0] === expected) &&
          (mem_dout[1023:377] === 647'd0)) begin
          $display("==================================");
          $display("PASS: Montgomery multiplication!");
          $display("Result: %h", mem_dout[376:0]);
          $display("==================================");
      end
      else begin
          $display("==================================");
          $display("FAIL: Montgomery multiplication!");
          $display("Calculated: %h", mem_dout[376:0]);
          $display("Expected:   %h", expected);
          $display("==================================");
          errors = errors + 1;
      end
    end
  endtask


  // ==============================================
  // Montgomery multiplication test (v2)
  // ==============================================

  initial begin

  // Test vector: seed 2026.3
  in_a = 377'h0fa0bdae6f8bad085ea03041459ba723239943e6e0b1d74660392d1d2d4cd69c31f930d476890846a52c7a817431f90;

  in_b = 377'h0a5ff9fd4823b5678d29568c9c0e5dfc288d3d12b5ec13bac27b98d8e36e0bfb679163278e05d6ef6a8e254dd250c92;

  in_m = 377'h10309f5f121448c0ea4058b29ed65b3a6c24c2fb86eab9a98eb39c3efc5f18bc712e3b404893d423d94dcab80269541;

  expected = 377'h031d8702df0a2cfa1fdb9ab24052b1a069eb7b874729138b18c0a20dbb4b9ef2071e5537b142bf810bb02e78f6b4fca;


    #`LONG_WAIT;


    // STEP 1: Load M once (LOAD_M)

    mem_write(MEM_M, {647'd0, in_m});
    reg_write(IN_ADDR, MEM_M);
    run_command(CMD_LOAD_M);


    // STEP 2: Addresses for the multiplications (they stay the same)

    reg_write(IN_ADDR,  MEM_IN);
    reg_write(OUT_ADDR, MEM_OUT);


    // STEP 3: A*B, then B*A with the SAME M (proves M stays loaded)

    montmul_check(in_a, in_b);
    montmul_check(in_b, in_a);


    // STEP 4: Summary

    if (errors == 0) begin
        $display("ALL v2 TESTS PASSED");
    end
    else begin
        $display("%0d v2 TESTS FAILED", errors);
        $fatal(1);
    end

    $finish;

  end


  // Timeout protection in case hardware gets stuck
  initial begin
      #200000;
      $display("ERROR: Simulation timeout!");
      $fatal(1);
  end

endmodule