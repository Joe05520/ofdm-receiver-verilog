// Decode from bit_data[0] upward. QPSK emits [I<0, Q<0].
// Gray 16-QAM emits [I>=0, |I|<1295, Q>=0, |Q|<1295] in Q(15,11).
// 1295 = round((2/sqrt(10))*2^11). At either threshold, select the outer level.
module qam_demapper(
    input mode_16qam,input signed [14:0] in_re,in_im,
    output [3:0] bit_data,output [2:0] bit_count
);
    wire inner_i=(in_re> -15'sd1295)&&(in_re<15'sd1295);
    wire inner_q=(in_im> -15'sd1295)&&(in_im<15'sd1295);
    assign bit_count=mode_16qam?3'd4:3'd2;
    assign bit_data=mode_16qam?{inner_q,!in_im[14],inner_i,!in_re[14]}:{2'b00,in_im[14],in_re[14]};
endmodule
