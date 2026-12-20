`timescale 1ns/1ps

module tb_sync_fifo;

    reg clk;
    reg reset;
    reg wr_en;
    reg rd_en;
    reg [7:0] data_in;

    wire [7:0] data_out;
    wire full;
    wire empty;

    // DUT
    sync_fifo dut (
        .clk(clk),
        .reset(reset),
        .wr_en(wr_en),
        .rd_en(rd_en),
        .data_in(data_in),
        .data_out(data_out),
        .full(full),
        .empty(empty)
    );

    // Clock: 100 MHz
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    // Reference model / scoreboard
    reg [7:0] model_mem [0:7];

    integer model_wr_ptr;
    integer model_rd_ptr;
    integer model_count;

    reg [7:0] expected_last_out;

    integer errors;
    integer checks;

    // ------------------------------------------------
    // RESET TASK
    // ------------------------------------------------
    task reset_fifo;
    begin
        @(negedge clk);

        reset = 1;
        wr_en = 0;
        rd_en = 0;
        data_in = 0;

        model_wr_ptr = 0;
        model_rd_ptr = 0;
        model_count = 0;
        expected_last_out = 0;

        #1;

        if (full !== 0 || empty !== 1 || data_out !== 0) begin
            $display("FAIL: Reset test");
            errors = errors + 1;
        end
        else begin
            $display("PASS: Reset test");
        end

        checks = checks + 1;

        @(negedge clk);
        reset = 0;
    end
    endtask

    // ------------------------------------------------
    // COMMON TRANSACTION TASK
    // ------------------------------------------------
    // wr = write enable
    // rd = read enable
    // din = input data
    //
    // The scoreboard predicts accepted operations
    // using the FIFO status before the clock edge.
    // ------------------------------------------------

    task apply_cycle;
        input wr;
        input rd;
        input [7:0] din;

        integer do_write;
        integer do_read;
        reg [7:0] expected_data;

    begin
        @(negedge clk);

        wr_en = wr;
        rd_en = rd;
        data_in = din;

        @(posedge clk);

        // Determine accepted operations using
        // the FIFO state BEFORE this clock edge.
        do_write = wr && (model_count < 8);
        do_read  = rd && (model_count > 0);

        expected_data = expected_last_out;

        // Read old data first
        if (do_read) begin
            expected_data = model_mem[model_rd_ptr];

            if (model_rd_ptr == 7)
                model_rd_ptr = 0;
            else
                model_rd_ptr = model_rd_ptr + 1;

            model_count = model_count - 1;
        end

        // Then perform accepted write
        if (do_write) begin
            model_mem[model_wr_ptr] = din;

            if (model_wr_ptr == 7)
                model_wr_ptr = 0;
            else
                model_wr_ptr = model_wr_ptr + 1;

            model_count = model_count + 1;
        end

        if (do_read)
            expected_last_out = expected_data;

        // Allow DUT nonblocking assignments to settle
        #1;

        // Check read data
        if (data_out !== expected_last_out) begin
            $display("FAIL: Data mismatch. Expected=%h Actual=%h",
                     expected_last_out, data_out);
            errors = errors + 1;
        end

        // Check full flag
        if (full !== (model_count == 8)) begin
            $display("FAIL: Full flag mismatch. Model count=%0d",
                     model_count);
            errors = errors + 1;
        end

        // Check empty flag
        if (empty !== (model_count == 0)) begin
            $display("FAIL: Empty flag mismatch. Model count=%0d",
                     model_count);
            errors = errors + 1;
        end

        checks = checks + 3;

        $display("WR=%b RD=%b DIN=%h DOUT=%h FULL=%b EMPTY=%b COUNT=%0d",
                 wr, rd, din, data_out, full, empty, model_count);

        @(negedge clk);
        wr_en = 0;
        rd_en = 0;
    end
    endtask

    // ------------------------------------------------
    // MAIN TEST SEQUENCE
    // ------------------------------------------------

    integer i;
    integer round;

    initial begin

        reset = 1;
        wr_en = 0;
        rd_en = 0;
        data_in = 0;

        errors = 0;
        checks = 0;

        model_wr_ptr = 0;
        model_rd_ptr = 0;
        model_count = 0;
        expected_last_out = 0;

        // 1. RESET
        $display("\n========== TEST 1: RESET ==========");
        reset_fifo;

        // 2. SINGLE WRITE
        $display("\n========== TEST 2: SINGLE WRITE ==========");
        apply_cycle(1, 0, 8'hA1);

        // 3. SINGLE READ
        $display("\n========== TEST 3: SINGLE READ ==========");
        apply_cycle(0, 1, 8'h00);

        // 4. UNDERFLOW
        $display("\n========== TEST 4: READ WHEN EMPTY ==========");
        apply_cycle(0, 1, 8'h00);

        // 5. FILL FIFO
        $display("\n========== TEST 5: FILL FIFO ==========");
        for (i = 0; i < 8; i = i + 1)
            apply_cycle(1, 0, 8'h10 + i);

        // 6. OVERFLOW
        $display("\n========== TEST 6: WRITE WHEN FULL ==========");
        apply_cycle(1, 0, 8'hFF);

        // 7. SIMULTANEOUS READ/WRITE WHEN FULL
        // Read accepted, write rejected
        $display("\n========== TEST 7: SIMULTANEOUS AT FULL ==========");
        apply_cycle(1, 1, 8'hAA);

        // 8. SIMULTANEOUS READ/WRITE AT NORMAL OCCUPANCY
        $display("\n========== TEST 8: NORMAL SIMULTANEOUS ==========");
        apply_cycle(1, 1, 8'hBB);

        // Restore full condition
        apply_cycle(1, 0, 8'hCC);

        // 9. DRAIN FIFO
        $display("\n========== TEST 9: DRAIN FIFO ==========");
        for (i = 0; i < 8; i = i + 1)
            apply_cycle(0, 1, 8'h00);

        // 10. SIMULTANEOUS READ/WRITE WHEN EMPTY
        // Write accepted, read rejected
        $display("\n========== TEST 10: SIMULTANEOUS AT EMPTY ==========");
        apply_cycle(1, 1, 8'hB1);

        // 11. SIMULTANEOUS WITH ONE ITEM
        $display("\n========== TEST 11: ONE ITEM SIMULTANEOUS ==========");
        apply_cycle(1, 1, 8'hB2);

        // Read remaining item
        apply_cycle(0, 1, 8'h00);

        // 12. POINTER WRAPAROUND
        $display("\n========== TEST 12: POINTER WRAPAROUND ==========");

        for (round = 0; round < 3; round = round + 1) begin

            for (i = 0; i < 8; i = i + 1)
                apply_cycle(1, 0, round * 8 + i);

            for (i = 0; i < 8; i = i + 1)
                apply_cycle(0, 1, 8'h00);

        end

        // 13. CONTINUOUS SIMULTANEOUS OPERATIONS
        $display("\n========== TEST 13: CONTINUOUS READ/WRITE ==========");

        // Preload four items
        for (i = 0; i < 4; i = i + 1)
            apply_cycle(1, 0, 8'h40 + i);

        // Eight consecutive simultaneous operations
        for (i = 0; i < 8; i = i + 1)
            apply_cycle(1, 1, 8'h50 + i);

        // Drain remaining items
        for (i = 0; i < 4; i = i + 1)
            apply_cycle(0, 1, 8'h00);

        // 14. RESET WHILE FIFO CONTAINS DATA
        $display("\n========== TEST 14: RESET DURING ACTIVITY ==========");

        apply_cycle(1, 0, 8'hD1);
        apply_cycle(1, 0, 8'hD2);
        apply_cycle(1, 0, 8'hD3);

        reset_fifo;

        // Verify FIFO works after reset
        $display("\n========== TEST 15: POST RESET OPERATION ==========");

        apply_cycle(1, 0, 8'hE1);
        apply_cycle(0, 1, 8'h00);

        // ------------------------------------------------
        // FINAL REPORT
        // ------------------------------------------------

        @(posedge clk);
        #1;

        $display("\n====================================");
        $display("       FIFO VERIFICATION REPORT");
        $display("====================================");
        $display("Total checks : %0d", checks);
        $display("Total errors : %0d", errors);

        if (errors == 0)
            $display("FINAL RESULT: ALL TESTS PASSED");
        else
            $display("FINAL RESULT: TEST FAILED");

        $display("====================================");

        $finish;
    end

endmodule
