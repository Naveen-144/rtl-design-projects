`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Testbench   : tb_async_fifo
// Author      : Naveen Kumar R
// Description : Self-checking testbench for async_fifo. Independent write/read
//               clocks (100 MHz / ~71.43 MHz), monitors and a scoreboard
//               checking data order, overflow, underflow and flag behaviour.
//               9 tests, 526 checks.
//////////////////////////////////////////////////////////////////////////////////

module tb_async_fifo;

    reg        reset;
    reg        wr_en;
    reg        rd_en;
    reg  [7:0] data_in;
    reg        wr_clk;
    reg        rd_clk;

    wire [7:0] data_out;
    wire       full;
    wire       empty;

    // DUT
    async_fifo dut (
        .reset   (reset),
        .wr_clk  (wr_clk),
        .wr_en   (wr_en),
        .data_in (data_in),
        .full    (full),
        .rd_clk  (rd_clk),
        .rd_en   (rd_en),
        .data_out(data_out),
        .empty   (empty)
    );

    // Independent clocks
    initial wr_clk = 0;
    initial rd_clk = 0;
    always #5 wr_clk = ~wr_clk;     // 10 ns period, 100 MHz
    always #7 rd_clk = ~rd_clk;     // 14 ns period, ~71.43 MHz

    // ------------------------------------------------
    // Scoreboard state
    // ------------------------------------------------
    reg [7:0] expected [0:255];     // circular record of accepted writes

    integer wr_total;               // accepted writes since last reset
    integer rd_total;               // accepted reads  since last reset
    integer wr_acc_all, rd_acc_all; // accepted operations, whole run
    integer wr_rej_all, rd_rej_all; // rejected requests,   whole run

    integer errors;
    integer checks;
    integer test_errors_start;
    integer verbose;

    integer last_wr_time;
    integer last_rd_time;

    reg [7:0] wdata;                // next value to write
    reg [7:0] exp_data;
    reg [7:0] held;

    // ------------------------------------------------
    // Write-side monitor (samples values before the edge)
    // ------------------------------------------------
    always @(posedge wr_clk) begin
        if (!reset && wr_en) begin
            if (full) begin
                wr_rej_all = wr_rej_all + 1;
                if (verbose)
                    $display("T=%0d ns  WRITE %h rejected (full=1)", $time, data_in);
            end
            else begin
                checks = checks + 1;
                if ((wr_total - rd_total) >= 8) begin
                    $display("FAIL: OVERFLOW - write accepted while FIFO holds %0d items (T=%0d ns)",
                             wr_total - rd_total, $time);
                    errors = errors + 1;
                end
                expected[wr_total % 256] = data_in;
                wr_total     = wr_total + 1;
                wr_acc_all   = wr_acc_all + 1;
                last_wr_time = $time;
                if (verbose)
                    $display("T=%0d ns  WRITE %h accepted (count=%0d)",
                             $time, data_in, wr_total - rd_total);
            end
        end
    end

    // ------------------------------------------------
    // Read-side monitor (checks data_out after the edge)
    // ------------------------------------------------
    always @(posedge rd_clk) begin
        if (!reset && rd_en) begin
            if (empty) begin
                rd_rej_all = rd_rej_all + 1;
                if (verbose)
                    $display("T=%0d ns  READ rejected (empty=1) dout=%h", $time, data_out);
            end
            else begin
                checks = checks + 2;
                if (rd_total >= wr_total) begin
                    $display("FAIL: UNDERFLOW - read accepted while FIFO is empty (T=%0d ns)", $time);
                    errors = errors + 1;
                end
                exp_data     = expected[rd_total % 256];
                rd_total     = rd_total + 1;
                rd_acc_all   = rd_acc_all + 1;
                last_rd_time = $time;

                #1;     // let the DUT nonblocking assignments settle

                if (data_out !== exp_data) begin
                    $display("FAIL: Data mismatch. Expected=%h Actual=%h (T=%0d ns)",
                             exp_data, data_out, $time);
                    errors = errors + 1;
                end
                if (verbose)
                    $display("T=%0d ns  READ  %h accepted, expected %h (count=%0d)",
                             $time, data_out, exp_data, wr_total - rd_total);
            end
        end
    end

    // ------------------------------------------------
    // Helper tasks
    // ------------------------------------------------
    task begin_test;
        input [511:0] name;
        begin
            $display("\n========== %0s ==========", name);
            test_errors_start = errors;
        end
    endtask

    task end_test;
        input [511:0] name;
        begin
            if (errors == test_errors_start)
                $display("PASS: %0s", name);
            else
                $display("FAIL: %0s (%0d errors)", name, errors - test_errors_start);
        end
    endtask

    // Reset: asserted and released in the write clock domain
    task apply_reset;
        begin
            @(negedge wr_clk);
            reset   = 1;
            wr_en   = 0;
            rd_en   = 0;
            data_in = 0;
            wr_total = 0;
            rd_total = 0;

            #1;
            checks = checks + 1;
            if (full !== 1'b0 || empty !== 1'b1 || data_out !== 8'h00) begin
                $display("FAIL: Reset test. full=%b empty=%b data_out=%h", full, empty, data_out);
                errors = errors + 1;
            end
            else
                $display("PASS: Reset test (full=0, empty=1, data_out=00)");

            repeat (2) @(posedge wr_clk);
            repeat (2) @(posedge rd_clk);
            @(negedge wr_clk);
            reset = 0;
        end
    endtask

    // Drive wr_en for n write-clock cycles with 'gap' idle cycles between writes
    task wr_burst;
        input integer n;
        input integer gap;
        begin
            repeat (n) begin
                @(negedge wr_clk);
                wr_en   = 1;
                data_in = wdata;
                wdata   = wdata + 1;
                repeat (gap) begin
                    @(negedge wr_clk);
                    wr_en = 0;
                end
            end
            @(negedge wr_clk);
            wr_en = 0;
        end
    endtask

    // Drive rd_en for n read-clock cycles with 'gap' idle cycles between reads
    task rd_burst;
        input integer n;
        input integer gap;
        begin
            repeat (n) begin
                @(negedge rd_clk);
                rd_en = 1;
                repeat (gap) begin
                    @(negedge rd_clk);
                    rd_en = 0;
                end
            end
            @(negedge rd_clk);
            rd_en = 0;
        end
    endtask

    // Wait long enough for the pointers to cross both synchronizers
    task settle;
        begin
            repeat (6) @(posedge wr_clk);
            repeat (6) @(posedge rd_clk);
            #1;
        end
    endtask

    // After settling, flags must match the true occupancy
    task check_flags;
        integer occ;
        begin
            settle;
            occ    = wr_total - rd_total;
            checks = checks + 2;
            if (full !== (occ == 8)) begin
                $display("FAIL: Full flag mismatch. occupancy=%0d full=%b", occ, full);
                errors = errors + 1;
            end
            if (empty !== (occ == 0)) begin
                $display("FAIL: Empty flag mismatch. occupancy=%0d empty=%b", occ, empty);
                errors = errors + 1;
            end
            $display("INFO: settled flags: occupancy=%0d full=%b empty=%b", occ, full, empty);
        end
    endtask

    task check_occupancy;
        input integer expected_occ;
        begin
            checks = checks + 1;
            if ((wr_total - rd_total) !== expected_occ) begin
                $display("FAIL: Occupancy mismatch. Expected=%0d Actual=%0d",
                         expected_occ, wr_total - rd_total);
                errors = errors + 1;
            end
        end
    endtask

    // Wait for empty to fall after a write and report the CDC latency
    task measure_empty_fall;
        integer cyc;
        begin
            cyc = 0;
            while (empty === 1'b1 && cyc < 10) begin
                @(posedge rd_clk);
                cyc = cyc + 1;
            end
            #1;
            checks = checks + 1;
            if (empty !== 1'b0) begin
                $display("FAIL: empty did not deassert after a write");
                errors = errors + 1;
            end
            else
                $display("INFO: empty fell %0d ns after the write (%0d rd_clk cycles)",
                         $time - last_wr_time, cyc);
        end
    endtask

    // Wait for full to fall after a read and report the CDC latency
    task measure_full_fall;
        integer cyc;
        begin
            cyc = 0;
            while (full === 1'b1 && cyc < 10) begin
                @(posedge wr_clk);
                cyc = cyc + 1;
            end
            #1;
            checks = checks + 1;
            if (full !== 1'b0) begin
                $display("FAIL: full did not deassert after a read");
                errors = errors + 1;
            end
            else
                $display("INFO: full fell %0d ns after the read (%0d wr_clk cycles)",
                         $time - last_rd_time, cyc);
        end
    endtask

    // Watchdog
    initial begin
        #500000;
        $display("FAIL: TIMEOUT");
        $finish;
    end

    // ------------------------------------------------
    // MAIN TEST SEQUENCE
    // ------------------------------------------------
    initial begin
        reset   = 1;
        wr_en   = 0;
        rd_en   = 0;
        data_in = 0;
        wdata   = 8'h01;

        errors = 0;  checks = 0;
        wr_total = 0; rd_total = 0;
        wr_acc_all = 0; rd_acc_all = 0;
        wr_rej_all = 0; rd_rej_all = 0;
        last_wr_time = 0; last_rd_time = 0;
        verbose = 1;

        // TEST 1: RESET
        begin_test("TEST 1: RESET");
        apply_reset;
        end_test("TEST 1: RESET");

        // TEST 2: SINGLE WRITE THEN SINGLE READ
        begin_test("TEST 2: SINGLE WRITE AND READ");
        wr_burst(1, 0);
        measure_empty_fall;
        rd_burst(1, 0);
        check_flags;
        end_test("TEST 2: SINGLE WRITE AND READ");

        // TEST 3: READ WHEN EMPTY (UNDERFLOW)
        begin_test("TEST 3: READ WHEN EMPTY");
        held = data_out;
        rd_burst(5, 0);
        checks = checks + 1;
        if (data_out !== held) begin
            $display("FAIL: data_out changed during reads of an empty FIFO");
            errors = errors + 1;
        end
        check_occupancy(0);
        check_flags;
        end_test("TEST 3: READ WHEN EMPTY");

        // TEST 4: FILL FIFO AND WRITE WHEN FULL (OVERFLOW)
        begin_test("TEST 4: FILL AND OVERFLOW");
        wr_burst(12, 0);                // 12 requests, only 8 may be accepted
        check_occupancy(8);
        check_flags;
        end_test("TEST 4: FILL AND OVERFLOW");

        // TEST 5: DRAIN FIFO AND READ WHEN EMPTY
        begin_test("TEST 5: DRAIN AND UNDERFLOW");
        rd_burst(12, 0);                // 12 requests, only 8 may be accepted
        check_occupancy(0);
        check_flags;
        end_test("TEST 5: DRAIN AND UNDERFLOW");

        // TEST 6: FULL FLAG RELEASE AFTER A READ
        begin_test("TEST 6: FULL RELEASE LATENCY");
        wr_burst(8, 0);
        settle;
        rd_burst(1, 0);
        measure_full_fall;
        rd_burst(7, 0);
        check_flags;
        end_test("TEST 6: FULL RELEASE LATENCY");

        // TEST 7: CONTINUOUS TRAFFIC, FAST WRITER (FIFO FILLS REPEATEDLY)
        begin_test("TEST 7: STREAM, WRITER FASTER THAN READER");
        verbose = 0;
        fork
            wr_burst(120, 0);
            rd_burst(160, 0);
        join
        settle;
        rd_burst(12, 0);
        check_flags;
        verbose = 1;
        $display("INFO: stream totals: writes=%0d reads=%0d", wr_total, rd_total);
        end_test("TEST 7: STREAM, WRITER FASTER THAN READER");

        // TEST 8: CONTINUOUS TRAFFIC, SLOW WRITER (FIFO OFTEN EMPTY)
        begin_test("TEST 8: STREAM, WRITER SLOWER THAN READER");
        verbose = 0;
        fork
            wr_burst(60, 3);
            rd_burst(300, 0);
        join
        settle;
        check_occupancy(0);
        check_flags;
        verbose = 1;
        $display("INFO: stream totals: writes=%0d reads=%0d", wr_total, rd_total);
        end_test("TEST 8: STREAM, WRITER SLOWER THAN READER");

        // TEST 9: RESET WHILE FIFO CONTAINS DATA, THEN NORMAL OPERATION
        begin_test("TEST 9: RESET DURING ACTIVITY");
        wr_burst(3, 0);
        settle;
        apply_reset;
        check_flags;
        wr_burst(1, 0);
        measure_empty_fall;
        rd_burst(1, 0);
        check_flags;
        end_test("TEST 9: RESET DURING ACTIVITY");

        // FINAL REPORT
        repeat (4) @(posedge rd_clk);
        #1;
        $display("\n====================================");
        $display("   ASYNC FIFO VERIFICATION REPORT");
        $display("====================================");
        $display("Writes accepted  : %0d", wr_acc_all);
        $display("Writes rejected  : %0d", wr_rej_all);
        $display("Reads accepted   : %0d", rd_acc_all);
        $display("Reads rejected   : %0d", rd_rej_all);
        $display("Total checks     : %0d", checks);
        $display("Total errors     : %0d", errors);

        if (errors == 0)
            $display("FINAL RESULT: ALL TESTS PASSED");
        else
            $display("FINAL RESULT: TEST FAILED");
        $display("====================================");

        $finish;
    end

endmodule