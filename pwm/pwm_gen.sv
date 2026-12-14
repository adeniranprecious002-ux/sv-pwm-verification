`timescale 1ns/1ps
// PWM generator with dead-time insertion (see SPEC.md)
module pwm_gen (
  input  logic       clk,
  input  logic       rst,         // synchronous, active high
  input  logic       en,
  input  logic [7:0] duty,        // latched at start of each period
  input  logic [3:0] dead_time,   // latched at start of each period
  output logic       pwm_hs,
  output logic       pwm_ls
);
  logic [7:0] cnt, duty_l;
  logic [3:0] dt_l;
  logic [4:0] hs_run, ls_run;     // consecutive-cycle counters, saturate at 16

  // At cnt == 0 the new settings take effect straight from the inputs
  wire       first    = (cnt == 8'd0);
  wire [7:0] duty_eff = first ? duty      : duty_l;
  wire [3:0] dt_eff   = first ? dead_time : dt_l;

  wire       raw  = (cnt < duty_eff);
  wire [4:0] need = {1'b0, dt_eff} + 5'd1;   // cycles required before turn-on

  wire [4:0] hs_run_n = raw ? ((hs_run == 5'd16) ? 5'd16 : hs_run + 5'd1) : 5'd0;
  wire [4:0] ls_run_n = raw ? 5'd0 : ((ls_run == 5'd16) ? 5'd16 : ls_run + 5'd1);

  always_ff @(posedge clk) begin
    if (rst || !en) begin
      cnt    <= 8'd0;
      duty_l <= 8'd0;
      dt_l   <= 4'd0;
      hs_run <= 5'd0;
      ls_run <= 5'd0;
      pwm_hs <= 1'b0;
      pwm_ls <= 1'b0;
    end else begin
      cnt <= cnt + 8'd1;            // wraps 255 -> 0: 256-cycle period
      if (first) begin
        duty_l <= duty;
        dt_l   <= dead_time;
      end
      hs_run <= hs_run_n;
      ls_run <= ls_run_n;
      pwm_hs <= raw  && (hs_run_n >= need);
      pwm_ls <= !raw && (ls_run_n >= need);
    end
  end
endmodule
