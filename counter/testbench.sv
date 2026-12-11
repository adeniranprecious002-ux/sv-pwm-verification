module tb;
  logic       clk = 0;
  logic       rst, en;
  logic [3:0] count;
  logic [3:0] expected;
  int         errors = 0;

  counter dut (.clk(clk), .rst(rst), .en(en), .count(count));

  always #5 clk = ~clk;

  // Reference model
  always @(posedge clk) begin
    if (rst)     expected <= 4'd0;
    else if (en) expected <= expected + 4'd1;
  end

  // Self-check once outputs have settled
  always @(negedge clk) begin
    if (count !== expected) begin
      errors++;
      $error("Mismatch at %0t: count=%0d expected=%0d", $time, count, expected);
    end
  end

  initial begin
    $dumpfile("dump.vcd");
    $dumpvars(0, tb);

    rst = 1; en = 0;
    repeat (2) @(posedge clk);
    #1 rst = 0; en = 1;
    repeat (20) @(posedge clk);   // runs past 15, so it wraps to 0
    #1 en = 0;
    repeat (3) @(posedge clk);    // count should hold
    #1 en = 1;
    repeat (4) @(posedge clk);
    #1 rst = 1;                   // reset mid-count
    @(posedge clk);
    #1 rst = 0;
    repeat (3) @(posedge clk);

    if (errors == 0) $display("PASS: no mismatches");
    else             $display("FAIL: %0d mismatches", errors);
    $finish;
  end
endmodule
