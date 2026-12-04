// Q(18,16) forward twiddles; generated from exp(-j*2*pi*k/64).
module twiddle_rom(input [4:0] k,output reg signed [17:0] wr,wi);
always @* begin
case(k)
5'd0:begin wr=18'sd65536;wi=18'sd0;end
5'd1:begin wr=18'sd65220;wi=-18'sd6424;end
5'd2:begin wr=18'sd64277;wi=-18'sd12785;end
5'd3:begin wr=18'sd62714;wi=-18'sd19024;end
5'd4:begin wr=18'sd60547;wi=-18'sd25080;end
5'd5:begin wr=18'sd57798;wi=-18'sd30893;end
5'd6:begin wr=18'sd54491;wi=-18'sd36410;end
5'd7:begin wr=18'sd50660;wi=-18'sd41576;end
5'd8:begin wr=18'sd46341;wi=-18'sd46341;end
5'd9:begin wr=18'sd41576;wi=-18'sd50660;end
5'd10:begin wr=18'sd36410;wi=-18'sd54491;end
5'd11:begin wr=18'sd30893;wi=-18'sd57798;end
5'd12:begin wr=18'sd25080;wi=-18'sd60547;end
5'd13:begin wr=18'sd19024;wi=-18'sd62714;end
5'd14:begin wr=18'sd12785;wi=-18'sd64277;end
5'd15:begin wr=18'sd6424;wi=-18'sd65220;end
5'd16:begin wr=18'sd0;wi=-18'sd65536;end
5'd17:begin wr=-18'sd6424;wi=-18'sd65220;end
5'd18:begin wr=-18'sd12785;wi=-18'sd64277;end
5'd19:begin wr=-18'sd19024;wi=-18'sd62714;end
5'd20:begin wr=-18'sd25080;wi=-18'sd60547;end
5'd21:begin wr=-18'sd30893;wi=-18'sd57798;end
5'd22:begin wr=-18'sd36410;wi=-18'sd54491;end
5'd23:begin wr=-18'sd41576;wi=-18'sd50660;end
5'd24:begin wr=-18'sd46341;wi=-18'sd46341;end
5'd25:begin wr=-18'sd50660;wi=-18'sd41576;end
5'd26:begin wr=-18'sd54491;wi=-18'sd36410;end
5'd27:begin wr=-18'sd57798;wi=-18'sd30893;end
5'd28:begin wr=-18'sd60547;wi=-18'sd25080;end
5'd29:begin wr=-18'sd62714;wi=-18'sd19024;end
5'd30:begin wr=-18'sd64277;wi=-18'sd12785;end
5'd31:begin wr=-18'sd65220;wi=-18'sd6424;end
default:begin wr=18'sd65536;wi=18'sd0;end
endcase
end
endmodule
