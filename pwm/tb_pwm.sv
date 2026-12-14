`timescale 1ns/1ps
module tb;
  logic       clk = 0;
  logic       rst, en;
  logic [7:0] duty;
  logic [3:0] dead_time;
  logic       pwm_hs, pwm_ls;

  pwm_gen dut (.clk(clk), .rst(rst), .en(en), .duty(duty),
               .dead_time(dead_time), .pwm_hs(pwm_hs), .pwm_ls(pwm_ls));

  always #5 clk = ~clk;

  int errors = 0;
  int checks = 0;
  bit chk    = 0;

  // ---------------------------------------------------------------
  // Reference model: written differently from the RTL on purpose.
  // It keeps a history of the raw signal and ANDs the last dt+1 bits.
  // Inputs are driven on negedge, sampled here on posedge.
  // ---------------------------------------------------------------
  logic [7:0]  m_cnt = 0, m_duty = 0;
  logic [3:0]  m_dt = 0;
  logic [31:0] hist_hi = 0, hist_lo = 0;
  logic        exp_hs = 0, exp_ls = 0;
  logic        t_raw, ok_hs, ok_ls;
  int          k;
  int          run_m = 0;

  // coverage counters
  int cov_d0 = 0, cov_d1 = 0, cov_dm = 0, cov_d254 = 0, cov_d255 = 0;
  int cov_t0 = 0, cov_t1 = 0, cov_tm = 0, cov_t15 = 0;
  int cov_swallow = 0, cov_enrst = 0;

  always @(posedge clk) begin
    if (rst || !en) begin
      if (m_cnt != 8'd0) cov_enrst = cov_enrst + 1;
      m_cnt = 0; hist_hi = 0; hist_lo = 0;
      exp_hs = 0; exp_ls = 0; run_m = 0;
    end else begin
      if (m_cnt == 8'd0) begin
        m_duty = duty;
        m_dt   = dead_time;
        if      (duty == 8'd0)   cov_d0   = cov_d0 + 1;
        else if (duty == 8'd1)   cov_d1   = cov_d1 + 1;
        else if (duty == 8'd254) cov_d254 = cov_d254 + 1;
        else if (duty == 8'd255) cov_d255 = cov_d255 + 1;
        else                     cov_dm   = cov_dm + 1;
        if      (dead_time == 4'd0)  cov_t0  = cov_t0 + 1;
        else if (dead_time == 4'd1)  cov_t1  = cov_t1 + 1;
        else if (dead_time == 4'd15) cov_t15 = cov_t15 + 1;
        else                         cov_tm  = cov_tm + 1;
      end
      t_raw   = (m_cnt < m_duty);
      hist_hi = {hist_hi[30:0], t_raw};
      hist_lo = {hist_lo[30:0], ~t_raw};
      ok_hs = 1'b1;
      ok_ls = 1'b1;
      for (k = 0; k <= m_dt; k = k + 1) begin
        if (!hist_hi[k]) ok_hs = 1'b0;
        if (!hist_lo[k]) ok_ls = 1'b0;
      end
      exp_hs = ok_hs;
      exp_ls = ok_ls;
      // swallowed-pulse coverage: raw pulse ended but never reached the output
      if (t_raw) run_m = run_m + 1;
      else begin
        if (run_m > 0 && run_m <= m_dt) cov_swallow = cov_swallow + 1;
        run_m = 0;
      end
      m_cnt = m_cnt + 8'd1;
    end
  end

  // ---------------------------------------------------------------
  // Checkers (run every cycle)
  // ---------------------------------------------------------------
  always @(negedge clk) if (chk) begin
    checks = checks + 1;
    if (pwm_hs !== exp_hs || pwm_ls !== exp_ls) begin
      errors = errors + 1;
      if (errors <= 20)
        $error("Mismatch at %0t: hs=%b ls=%b expected hs=%b ls=%b (duty=%0d dt=%0d)",
               $time, pwm_hs, pwm_ls, exp_hs, exp_ls, duty, dead_time);
    end
    // Safety property: outputs never high together
    if (pwm_hs === 1'b1 && pwm_ls === 1'b1) begin
      errors = errors + 1;
      $error("OVERLAP at %0t: both outputs high", $time);
    end
  end

  // ---------------------------------------------------------------
  // Stimulus helpers
  // ---------------------------------------------------------------
  task cycles(input int n);
    repeat (n) @(negedge clk);
  endtask

  // Independent check from the spec: count high cycles over one period.
  //   hs high cycles = duty - dt   (if duty > dt, else 0)
  //   ls high cycles = 256 - duty - dt (if > 0, else 0); duty=0 -> 256
  task check_counts(input [7:0] d, input [3:0] t);
    int hs_cnt, ls_cnt, exp_h, exp_l, di, ti;
    begin
      duty = d; dead_time = t;
      cycles(600);                       // settle past the next period boundary
      hs_cnt = 0; ls_cnt = 0;
      repeat (256) begin
        @(negedge clk);
        if (pwm_hs) hs_cnt = hs_cnt + 1;
        if (pwm_ls) ls_cnt = ls_cnt + 1;
      end
      di = d; ti = t;
      exp_h = (di > ti) ? (di - ti) : 0;
      if (di == 0) exp_l = 256;
      else         exp_l = ((256 - di) > ti) ? (256 - di - ti) : 0;
      if (hs_cnt != exp_h || ls_cnt != exp_l) begin
        errors = errors + 1;
        $error("Count check failed duty=%0d dt=%0d: hs=%0d (exp %0d) ls=%0d (exp %0d)",
               di, ti, hs_cnt, exp_h, ls_cnt, exp_l);
      end
    end
  endtask

  int  i, j;
  int  dlist [0:3];
  int  tlist [0:2];

  initial begin
    $dumpfile("dump.vcd");
    $dumpvars(0, tb);

    rst = 1; en = 1; duty = 0; dead_time = 0;
    cycles(3);
    chk = 1;
    rst = 0;

    // 1. en / rst toggled mid-period
    duty = 8'd128; dead_time = 4'd2;
    cycles(300);
    en = 0; cycles(10); en = 1; cycles(300);
    rst = 1; cycles(2); rst = 0; cycles(300);

    // 2. Duty sweep (all 256 values) with dead_time = 3
    for (i = 0; i < 256; i = i + 1) check_counts(i[7:0], 4'd3);

    // 3. Edge cases: duty x dead_time
    dlist[0] = 0; dlist[1] = 1; dlist[2] = 254; dlist[3] = 255;
    tlist[0] = 0; tlist[1] = 1; tlist[2] = 15;
    for (i = 0; i < 4; i = i + 1)
      for (j = 0; j < 3; j = j + 1)
        check_counts(dlist[i][7:0], tlist[j][3:0]);

    // 4. dead_time >= on-time (swallowed pulses)
    check_counts(8'd5,  4'd5);
    check_counts(8'd5,  4'd15);
    check_counts(8'd15, 4'd15);

    // 5. Random: settings changed mid-period, en/rst toggled at random
    for (i = 0; i < 30000; i = i + 1) begin
      @(negedge clk);
      if ($urandom % 40 == 0) begin
        case ($urandom % 6)
          0: duty = 8'd0;
          1: duty = 8'd1;
          2: duty = 8'd254;
          3: duty = 8'd255;
          default: duty = $urandom;
        endcase
      end
      if ($urandom % 40 == 0) dead_time = ($urandom % 3 == 0) ? 4'd15 : $urandom;
      if ($urandom % 500 == 0) en  = ~en;
      rst = ($urandom % 700 == 0);
    end
    en = 1; rst = 0;
    cycles(600);

    // ---------------- Summary ----------------
    $display("---- Coverage ----");
    $display("duty bins : 0=%0d 1=%0d mid=%0d 254=%0d 255=%0d", cov_d0, cov_d1, cov_dm, cov_d254, cov_d255);
    $display("dt bins   : 0=%0d 1=%0d mid=%0d 15=%0d", cov_t0, cov_t1, cov_tm, cov_t15);
    $display("swallowed pulses=%0d  en/rst mid-period=%0d", cov_swallow, cov_enrst);
    if (cov_d0==0 || cov_d1==0 || cov_dm==0 || cov_d254==0 || cov_d255==0 ||
        cov_t0==0 || cov_t1==0 || cov_tm==0 || cov_t15==0 ||
        cov_swallow==0 || cov_enrst==0) begin
      errors = errors + 1;
      $display("COVERAGE HOLE: at least one bin was never hit");
    end
    if (errors == 0) $display("PASS: %0d cycles checked, no mismatches", checks);
    else             $display("FAIL: %0d errors", errors);
    $finish;
  end
endmodule
