`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Project author
// Create Date: 11/19/2026 11:14:02 PM
// Design Name: Electric Vehicle Interrupt Manager
// Module Name: tb_irq_manager
// Description: Drives 18 interrupt sources individually and in simultaneous
//              groups, then checks the UART output for the expected event codes
//              and priority order.
//////////////////////////////////////////////////////////////////////////////////

module tb_irq_manager;

    localparam real INPUT_CLK_NS = 10.0;
    localparam real CORE_CLK_NS = 10.0;
    localparam integer UART_DIVISOR = 434;
    localparam real UART_BIT_NS = CORE_CLK_NS * UART_DIVISOR;
    localparam integer BOOT_WAIT_NS = 50_000;

    localparam [17:0] SHARED_EVENTS = 18'h38000;  // P, Q, R
    localparam [17:0] MIXED_EVENTS  = 18'h38201;  // A, J, P, Q, R
    localparam integer MAX_BYTES = 18;

    reg clk_100MHz = 1'b0;
    reg reset_rtl_0 = 1'b1;
    reg [17:0] events = 18'b0;
    wire uart_tx_o_0;

    reg [MAX_BYTES*8-1:0] expected;
    integer remaining = 0;
    reg [7:0] received_byte;
    reg [7:0] expected_byte;
    reg [7:0] single_code;
    integer source;
    integer bit_index;

    always #(INPUT_CLK_NS / 2.0) clk_100MHz = ~clk_100MHz;

    // Replace design_1_wrapper with the wrapper generated for your design.
    design_1_wrapper dut (
        .clk_100MHz                      (clk_100MHz),
        .reset_rtl_0                     (reset_rtl_0),
        .brake_pressure_loss_i           (events[0]),
        .severe_collision_i              (events[1]),
        .battery_rapid_temp_rise_i       (events[2]),
        .hv_isolation_fault_i            (events[3]),
        .unintended_drive_torque_i       (events[4]),
        .rapid_tire_pressure_loss_i      (events[5]),
        .door_unlatched_while_moving_i   (events[6]),
        .pedestrian_detected_in_reverse_i(events[7]),
        .drive_request_while_plugged_in_i(events[8]),
        .window_pinch_i                  (events[9]),
        .tailgate_obstruction_i          (events[10]),
        .seat_movement_obstruction_i     (events[11]),
        .seat_heater_overtemp_i          (events[12]),
        .charge_plug_overtemp_i          (events[13]),
        .charge_plug_release_i           (events[14]),
        .charge_target_reached_i         (events[15]),
        .cabin_target_temp_reached_i     (events[16]),
        .display_night_mode_entered_i    (events[17]),
        .uart_tx_o_0                     (uart_tx_o_0)
    );

    // Decode each 8N1 frame and compare its byte against the test sequence.
    initial begin
        wait (reset_rtl_0 === 1'b0 && uart_tx_o_0 === 1'b1);
        forever begin
            @(negedge uart_tx_o_0);
            #(UART_BIT_NS / 2.0);
            if (uart_tx_o_0 !== 1'b0)
                $fatal(1, "Invalid UART start bit at %0t", $time);

            for (bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
                #(UART_BIT_NS);
                received_byte[bit_index] = uart_tx_o_0;
            end

            #(UART_BIT_NS);
            if (uart_tx_o_0 !== 1'b1)
                $fatal(1, "Invalid UART stop bit at %0t", $time);
            if (remaining == 0)
                $fatal(1, "Unexpected UART byte 0x%02h at %0t", received_byte, $time);

            expected_byte = expected[(remaining - 1)*8 +: 8];
            if (received_byte !== expected_byte)
                $fatal(1, "Expected '%c' (0x%02h), got '%c' (0x%02h) at %0t",
                       expected_byte, expected_byte, received_byte, received_byte, $time);

            $display("UART RX: %c", received_byte);
            remaining = remaining - 1;
        end
    end

    // Arm the receiver before asserting the event inputs together.
    task run_case;
        input [17:0] event_mask;
        input [MAX_BYTES*8-1:0] expected_bytes;
        input integer byte_count;
        begin
            expected = expected_bytes;
            remaining = byte_count;
            @(negedge clk_100MHz);
            events = event_mask;
            #(4.25 * CORE_CLK_NS);
            events = 18'b0;

            wait (remaining == 0);
            // Leave time to catch a duplicate byte before starting the next case.
            #(12.0 * UART_BIT_NS);
        end
    endtask

    initial begin
        #200;
        @(negedge clk_100MHz);
        reset_rtl_0 = 1'b0;
        #(BOOT_WAIT_NS);

        // Check each sensor-to-UART mapping individually.
        for (source = 0; source < 18; source = source + 1) begin
            single_code = 8'h41 + source;
            run_case(18'b1 << source, single_code, 1);
        end
        $display("PASS: all 18 individual sources");

        // Check that Q stays clear when only P and R arrive together.
        run_case(18'h28000, "PR", 2);
        $display("PASS: shared bitmap with a gap");

        run_case(SHARED_EVENTS, "PQR", 3);
        $display("PASS: three simultaneous shared events");

        run_case(MIXED_EVENTS, "AJPQR", 5);
        $display("PASS: simultaneous events across all priority groups");

        run_case(18'h3FFFF, "ABCDEFGHIJKLMNOPQR", 18);
        $display("PASS: all 18 simultaneous sources");
        $display("PASS: interrupt manager testbench");
        $finish;
    end

    // Fail explicitly if an expected byte never arrives.
    initial begin
        #6_000_000;
        $fatal(1, "Simulation timed out with %0d UART byte(s) pending", remaining);
    end

endmodule
