`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11/13/2026 10:11:13 AM
// Design Name: 
// Module Name: tb_ec_adder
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





`define RESET_TIME 25
`define CLK_PERIOD 10
`define CLK_HALF 5

module tb_ec_adder();

    reg clk;
    reg resetn;
    reg start;

    // Input point P
    reg [376:0] X_P;
    reg [376:0] Y_P;
    reg [376:0] Z_P;
    reg [376:0] T_P;

    // Input point Q
    reg [376:0] X_Q;
    reg [376:0] Y_Q;
    reg [376:0] Z_Q;
    reg [376:0] T_Q;

    // Modulus and curve constant
    reg [376:0] in_m;
    reg [376:0] kR;

    // Output point R = P + Q
    wire [376:0] X_R;
    wire [376:0] Y_R;
    wire [376:0] Z_R;
    wire [376:0] T_R;
    wire done;

    reg [376:0] expected;
    reg result_ok;

    reg [376:0] A;
    reg [376:0] B;

    // Instantiating EC adder module
    ec_adder ec_adder_instance (
        .clk    (clk),
        .resetn (resetn),
        .start  (start),

        .X_P (X_P),
        .Y_P (Y_P),
        .Z_P (Z_P),
        .T_P (T_P),

        .X_Q (X_Q),
        .Y_Q (Y_Q),
        .Z_Q (Z_Q),
        .T_Q (T_Q),

        .in_m (in_m),
        .kR   (kR),

        .X_R (X_R),
        .Y_R (Y_R),
        .Z_R (Z_R),
        .T_R (T_R),

        .done (done)
    );

    // Generate a clock
    initial begin
        clk = 0;
        forever #`CLK_HALF clk = ~clk;
    end

    // Reset
    initial begin
        resetn = 0;
        #`RESET_TIME;
        @(negedge clk);
        resetn = 1;
    end

    // Timeout protection
        initial begin
            #160000;
            $fatal(1, "TIMEOUT: EC adder did not finish!");
        end
   
    // Testbench only: x -> x * 2^377 mod q
    function [376:0] mont_encode;
        input [376:0] x;
        input [376:0] modulus;
        reg [753:0] wide_value;
        begin
            wide_value = {x, {377{1'b0}}};
            mont_encode = wide_value % modulus;
        end
    endfunction

    // Test intermediate values t1 and t2
    task run_test;
        input integer test_number;

        input [376:0] expected_diff_P;
        input [376:0] expected_diff_Q;
        input [376:0] expected_sum_P;
        input [376:0] expected_sum_Q;
        input [376:0] expected_t1;
        input [376:0] expected_t2;
        input [376:0] expected_t3;
        input [376:0] expected_t4;
        
        // Expected final EC coordinates
        input [376:0] expected_X;
        input [376:0] expected_Y;
        input [376:0] expected_Z;
        input [376:0] expected_T;

        begin
            // Start EC adder
            @(negedge clk);
            start = 1;

            @(negedge clk);
            start = 0;

            // Wait until both t1 and t2 are ready
            wait (done == 1'b1);
            #1;

            $display("----------------------------------");
            $display("TEST %0d", test_number);
            $display("----------------------------------");

            $display("diff_P calculated = %h",
                     ec_adder_instance.diff_P);
            $display("diff_P expected   = %h",
                     expected_diff_P);

            $display("diff_Q calculated = %h",
                     ec_adder_instance.diff_Q);
            $display("diff_Q expected   = %h",
                     expected_diff_Q);

            $display("sum_P calculated  = %h",
                     ec_adder_instance.sum_P);
            $display("sum_P expected    = %h",
                     expected_sum_P);

            $display("sum_Q calculated  = %h",
                     ec_adder_instance.sum_Q);
            $display("sum_Q expected    = %h",
                     expected_sum_Q);

            $display("t1 calculated     = %h",
                     ec_adder_instance.t1);
            $display("t1 expected       = %h",
                     expected_t1);

            $display("t2 calculated     = %h",
                     ec_adder_instance.t2);
            $display("t2 expected       = %h",
                     expected_t2);
            $display("t3 calculated = %h",
                     ec_adder_instance.t3);
            $display("t3 expected   = %h", expected_t3);
            
            $display("t4 calculated = %h",
                     ec_adder_instance.t4);
            $display("t4 expected   = %h", expected_t4);   
            
            
            // ==================================
            // Final EC coordinates
            // ==================================

            $display("X_R calculated = %h", X_R);
            $display("X_R expected   = %h", expected_X);

            $display("Y_R calculated = %h", Y_R);
            $display("Y_R expected   = %h", expected_Y);

            $display("Z_R calculated = %h", Z_R);
            $display("Z_R expected   = %h", expected_Z);

            $display("T_R calculated = %h", T_R);
            $display("T_R expected   = %h", expected_T);
              


            result_ok =
                // Intermediate arithmetic results
                (ec_adder_instance.diff_P === expected_diff_P)
                &&
                (ec_adder_instance.diff_Q === expected_diff_Q)
                &&
                (ec_adder_instance.sum_P === expected_sum_P)
                &&
                (ec_adder_instance.sum_Q === expected_sum_Q)
                &&
                (ec_adder_instance.t1 === expected_t1)
                &&
                (ec_adder_instance.t2 === expected_t2)
                &&
                (ec_adder_instance.t3 === expected_t3)
                &&
                (ec_adder_instance.t4 === expected_t4)

                // Final coordinates
                &&
                (X_R === expected_X)
                &&
                (Y_R === expected_Y)
                &&
                (Z_R === expected_Z)
                &&
                (T_R === expected_T);

            if (result_ok)
               $display("PASS: Complete EC adder test %0d correct!",
         test_number);
            else begin
                $display("FAIL: Complete EC adder test %0d incorrect!",
         test_number);
                $fatal(1);
            end

            @(negedge clk);
        end
    endtask


    // Test data
    initial begin

        start = 0;
        X_P = 0;
        Y_P = 0;
        Z_P = 0;
        T_P = 0;
        X_Q = 0;
        Y_Q = 0;
        Z_Q = 0;
        T_Q = 0;
        in_m = 0;
        kR = 0;
        expected = 0;
        result_ok = 0;
        A = 0;
        B = 0;

        wait (resetn == 1'b1);

        // ==========================================
        // TEST 1: HW3 seed 2026.1
        // ==========================================

        A = 377'h04c3692b85a7da93d70aeeddea6058113db27d9990076d6b8a757d136a7f9846c56f7073d6a377192b5cf12f67dfa29;

        B = 377'h162fd71d637a7c6264d2aad3292f14b1dbea934e3b3208206945da7e189b6d36a0548274289563b6e6e8f9b2d9e20ed;

        in_m = 377'h17b371c026465f337aca5f5abaf45851ea5feae2f71cd639f34d36bc2e32b540b484adca5777bfa1a37dc96e771b6ad;

        expected = 377'h07665503f2d47892e552a73b792b287a24d675f84b03201ea785e80d91b6dd44b83bcd2f1c87b58535c77899e7460d5;

        // Set up the inputs so that:
        // Y_P - X_P = A
        // Y_Q - X_Q = B

        X_P = 377'd5;
        Y_P = A + 377'd5;

        X_Q = 377'd7;
        Y_Q = B + 377'd7;

        T_P = mont_encode(377'd2, in_m);
        T_Q = mont_encode(377'd3, in_m);
        
        Z_P = mont_encode(377'd4, in_m);
        Z_Q = mont_encode(377'd5, in_m);
        
        kR = mont_encode(377'd7, in_m);

        
       
        
        run_test(
            1,

            // diff_P, diff_Q
            A,
            B,

            // sum_P, sum_Q
            A + 377'd10,
            B + 377'd14,

            // Expected t1
            expected,

            // Expected t2
            377'h1125570ca5afa09f7f88937df6c54cdddacb892b5ab002552e070f593b6a226bec3869614edd3197bbce9c86a4a939e,

            // Expected t3 and t4
            mont_encode(377'd42, in_m),
            mont_encode(377'd40, in_m),

            // Expected X_R
            377'h04356daec0900f1a465e86d5bfc00f8a7e75c47cd7c311cce64ae824dacc2af24c8b7565f2ccc77c976f8194fc5511b,

            // Expected Y_R
            377'h15dbca444b38d54003d185a082d89b4efa6aa6f1fdeabe1691d1492e8bee6d5971b073ddb307263bbcccac2dbda5c12,

            // Expected Z_R
            377'h0d9ca4a131068ea47b7eb0ae1fe497093f2db0d24b01c640fcf577300ff92e1c8b0eb577d9d82e2bc714adcb49c6a06,

            // Expected T_R
            377'h121c12e92e0dd23331c0c469858b880d3ea148620a92858c547eee5f13efd14ac679c2a13c452b406de94aeb40d1a3d
        );

        

        // ==========================================
        // TEST 2: Negative modular subtractions
        // ==========================================

        // diff_P = (3 - 10) mod in_m
        //        = in_m - 7
        //
        // diff_Q = (2 - 5) mod in_m
        //        = in_m - 3

        X_P = 377'd10;
        Y_P = 377'd3;

        X_Q = 377'd5;
        Y_Q = 377'd2;
        
        T_P = mont_encode(377'd8, in_m);
        T_Q = mont_encode(377'd9, in_m);
        
        Z_P = mont_encode(377'd10, in_m);
        Z_Q = mont_encode(377'd11, in_m);
        
        kR = mont_encode(377'd7, in_m);

        // Montgomery product:
        // (in_m - 7)*(in_m - 3)*R^-1 mod in_m
        // = 21*R^-1 mod in_m

        expected = 377'h08c629b6a5aa68066d8a5ca57d00f2438d6cc75be7c88105926af4bdcde25686dfbdec7a5262a6319b7068d05124d5a;

        

       
        run_test(
            2,

            // diff_P, diff_Q
            in_m - 377'd7,
            in_m - 377'd3,

            // sum_P, sum_Q
            377'd13,
            377'd7,

            // Expected t1
            expected,

            // Expected t2
            377'h0e51edaca79c0e3db537dcc7b80fc17d7a7775009ff2ae33872cedcfa34cc1b26a5cfd9d0d89108aa8bea76d932edd9,

            // Expected t3 and t4
            mont_encode(377'd504, in_m),
            mont_encode(377'd220, in_m),

            // Expected X_R
            377'h0ce9605fdc5685259e7ccec56985392d5f41d6aa5dc1f22f2605037755368ba17642796d45b92c83071e4173e90c263,

            // Expected Y_R
            377'h0af5e2ad237a4bed25f9cffd38552453df54daa556f797e559e8fbc8df8b5ad472bb6fe065da104d97b235d3ba359cf,

            // Expected Z_R
            377'h04c482a26d5ae40faeb9289efaf8cfa0dbcffbe449816f217ef2587a9147de2f60e77750a4e4c7bce0fc4dcf4610a56,

            // Expected T_R
            377'h1414aafdabcf808ac1aec28b1c2b4f8b455e19308cb5faeee33627f630163cba8811ad5bb42b6f3b6bd2691e7d2b03c
        );
        
        // ==========================================
        // TEST 3: Official EC_add testvector
        // Seed: 2026
        // ==========================================

        $display("Official EC_add testvector - Seed 2026");

        // Official BLS12-377 field modulus
        in_m = 377'h1ae3a4617c510eac63b05c06ca1493b1a22d9f300f5138f1ef3622fba094800170b5d44300000008508c00000000001;

        // Point P
        X_P = 377'h0b6dde346383f98e55a5461a7da76dfa61c560644480a1ffb9762025bef092a02a7189db0a59e77ad40a59abbf403b0;
        Y_P = 377'h0680908be301195eb68ade4a3b9181a93c7d105d7692b0baeca2c39bb3606afc574ff5d1456d95c8aa567f718849db6;
        Z_P = 377'h17831172e2de658135788c471ad164fdac4e3b5dc3790bcb7b1455c0ac5bf9124e0431e73c62fe6a33b03d6baa402ea;
        T_P = 377'h019f3a082cfd4b92fbaf55bece6b8b2736ce7de67d32e065fc2a803a76583cedbe69a51e768951152498d25f2a47867;

        // Point Q
        X_Q = 377'h1614adf08f5d5e6db1a92e19a2ce3238898d99bf562bd5a91a64a9d78374e88cff63ad86796e7092326108f84b16ead;
        Y_Q = 377'h0c63144c1a67102a801a1826b777e3744133e12ac29e63de2da2c90a1c8cf6875acfcc3b19c8d5ffd8b5b67e2633693;
        Z_Q = 377'h06814d5c695bc0984dbfdcce885eb4c4ea8b37b8f4a09aa9effaf713b93a687cd8256cbfd9395cfc080e5ca9c1ead75;
        T_Q = 377'h0f753491628a3865628a9662db3c30d7249c4f92359917ecf71d8cc91357d1ab44a3c7c916d2daf2f4ece0f7f51d11d;

        // Curve constant in Montgomery domain
        kR = 377'h0c5e2f3c8bd4a6f76eaac1eeb5440814482f8d517faf2532624e377854a1bbf5646e689d0c1f552322c8dfd08894e0e;

        // Check all intermediate and final results
        run_test(
            3,

            // Expected diff_P
            377'h15f656b8fbce2e7cc495f43687fea7607ce54f29416347ad2262c6719504585d9d9440393b13ae5626d825c5c909a07,

            // Expected diff_Q
            377'h11320abd075ac06932214613debe44ed59d3e69b7bc3c7270274422e39ac8dfbcc21f2f7a05a6575f6e0ad85db1c7e7,

            // Expected sum_P
            377'h11ee6ec0468512ed0c302464b938efa39e4270c1bb1352baa618e3c17250fd9c81c17fac4fc77d437e60d91d478a166,

            // Expected sum_Q
            377'h07941ddb2d735febce12ea39903181fb2893dbba0979009558d14fe5ff6d5f12e97da57e93374689ba8abf76714a53f,

            // Expected t1
            377'h155f1dfa05fc0cad5df36c2e0c2e3f5dda21867f635626f4ac1bfc5096386e933b03f6ef6dc2f6e5ba23e8203342af2,

            // Expected t2
            377'h179499ecbb6e0a5dbdf73f7fceec4f6b75d93f253cbf223d7c2e9db30c2511d28063adcb9b2fc101d907cbdd1feff24,

            // Expected t3
            377'h01830749d0d0deefa089e5ed7506ebbafec1768710fc16b5619caa183a99e12e5efa3f71a8111fb5913b078489c025e,

            // Expected t4
            377'h041364afabd072b87dec28df5f0e4bdce94f2fabd4e4f0c41e2ce7703ee27970bf7943c09b7fe0baebd88699c3c153f,

            // Expected X_R
            377'h14c0735d06b00785cb8caf4b0e75296967ddb423366f8f20d83cd714164565168d9e413fe6f981e26bbe159307c884c,

            // Expected Y_R
            377'h1184a6f28669563fbeae082958c436497b1211360a37ef581bc4277fa5b46c9b352cb5db5ae21a05c9a21473dd08b83,

            // Expected Z_R
            377'h10def2d46214983d0707b959c0b0f0cdb66dac0998f7ac9bfb3cef0207a7f3e0c691e75117e32e6c3f4781ade8ee6f8,

            // Expected T_R
            377'h05f29f830e55a78c9e830697d178309b1cdf2f7ee949bb27e2625dd4450416d8bca78227f8c808b85973da3752831ec
        );



        if (errors == 0) $display("ALL COMPLETE EC ADDER TESTS PASSED!");
        else             $display("%0d TEST(S) FAILED!", errors);
            
        #`CLK_PERIOD;
        $finish;

    end

endmodule

