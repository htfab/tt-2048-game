/*
 * Copyright (c) 2024 Uri Shaked
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

module draw_game (
    input wire clk,
    input wire [63:0] grid,
    input wire [15:0] new_tiles,
    input wire [4:0] new_tiles_counter,
    input wire [5:0] frame,
    input wire [9:0] x,
    input wire [9:0] y,
    input wire retro_colors,
    input wire debug_mode,
    input wire       anim_active,
    input wire [1:0] anim_dir,
    input wire [5:0] anim_offset,
    input wire [31:0] disp_map,
    output reg [5:0] rrggbb
);

  localparam CELL_SIZE = 64;
  localparam BOARD_X_POS = 192;
  localparam BOARD_Y_POS = 128;
  localparam BOARD_WIDTH = CELL_SIZE * 4;
  localparam BOARD_HEIGHT = CELL_SIZE * 4;
  localparam BOARD_X_RIGHT = BOARD_X_POS + BOARD_WIDTH;
  localparam BOARD_Y_BOTTOM = BOARD_Y_POS + BOARD_HEIGHT;

  // ========== STAGE 1: Cell identification (combinational) ==========

  wire [9:0] board_x = x - BOARD_X_POS;
  wire [9:0] board_y = y - BOARD_Y_POS;

  // Animation axis parameters
  wire horizontal = (anim_dir == 2'd0 || anim_dir == 2'd1);
  wire shift_neg  = (anim_dir == 2'd0 || anim_dir == 2'd2);

  wire [7:0] par_coord = horizontal ? board_x[7:0] : board_y[7:0];
  wire [1:0] perp_idx  = horizontal ? board_y[7:6] : board_x[7:6];
  wire [5:0] perp_sub  = horizontal ? board_y[5:0] : board_x[5:0];

  // Precompute offset multiples (anim_offset * 1/2/3)
  wire [7:0] ofs_1x = {2'b0, anim_offset};
  wire [7:0] ofs_2x = {1'b0, anim_offset, 1'b0};
  wire [7:0] ofs_3x = ofs_1x + ofs_2x;

  // Extract 4 displacements and 4 grid values along animation axis
  reg [1:0] d0, d1, d2, d3;
  reg [3:0] v0, v1, v2, v3;

  always @(*) begin
    case ({horizontal, perp_idx})
      3'b100: begin
        {d3, d2, d1, d0} = disp_map[7:0];
        v0 = grid[3:0]; v1 = grid[7:4]; v2 = grid[11:8]; v3 = grid[15:12];
      end
      3'b101: begin
        {d3, d2, d1, d0} = disp_map[15:8];
        v0 = grid[19:16]; v1 = grid[23:20]; v2 = grid[27:24]; v3 = grid[31:28];
      end
      3'b110: begin
        {d3, d2, d1, d0} = disp_map[23:16];
        v0 = grid[35:32]; v1 = grid[39:36]; v2 = grid[43:40]; v3 = grid[47:44];
      end
      3'b111: begin
        {d3, d2, d1, d0} = disp_map[31:24];
        v0 = grid[51:48]; v1 = grid[55:52]; v2 = grid[59:56]; v3 = grid[63:60];
      end
      3'b000: begin
        d0 = disp_map[1:0]; d1 = disp_map[9:8]; d2 = disp_map[17:16]; d3 = disp_map[25:24];
        v0 = grid[3:0]; v1 = grid[19:16]; v2 = grid[35:32]; v3 = grid[51:48];
      end
      3'b001: begin
        d0 = disp_map[3:2]; d1 = disp_map[11:10]; d2 = disp_map[19:18]; d3 = disp_map[27:26];
        v0 = grid[7:4]; v1 = grid[23:20]; v2 = grid[39:36]; v3 = grid[55:52];
      end
      3'b010: begin
        d0 = disp_map[5:4]; d1 = disp_map[13:12]; d2 = disp_map[21:20]; d3 = disp_map[29:28];
        v0 = grid[11:8]; v1 = grid[27:24]; v2 = grid[43:40]; v3 = grid[59:56];
      end
      3'b011: begin
        d0 = disp_map[7:6]; d1 = disp_map[15:14]; d2 = disp_map[23:22]; d3 = disp_map[31:30];
        v0 = grid[15:12]; v1 = grid[31:28]; v2 = grid[47:44]; v3 = grid[63:60];
      end
    endcase
  end

  // Per-cell pixel offsets: displacement * anim_offset
  reg [7:0] off0, off1, off2, off3;
  always @(*) begin
    case (d0) 2'd0: off0 = 8'd0; 2'd1: off0 = ofs_1x; 2'd2: off0 = ofs_2x; default: off0 = ofs_3x; endcase
    case (d1) 2'd0: off1 = 8'd0; 2'd1: off1 = ofs_1x; 2'd2: off1 = ofs_2x; default: off1 = ofs_3x; endcase
    case (d2) 2'd0: off2 = 8'd0; 2'd1: off2 = ofs_1x; 2'd2: off2 = ofs_2x; default: off2 = ofs_3x; endcase
    case (d3) 2'd0: off3 = 8'd0; 2'd1: off3 = ofs_1x; 2'd2: off3 = ofs_2x; default: off3 = ofs_3x; endcase
  end

  // Animated cell positions (9-bit to handle under/overflow)
  wire [8:0] pos0 = shift_neg ? (9'd0   - {1'b0, off0}) : (9'd0   + {1'b0, off0});
  wire [8:0] pos1 = shift_neg ? (9'd64  - {1'b0, off1}) : (9'd64  + {1'b0, off1});
  wire [8:0] pos2 = shift_neg ? (9'd128 - {1'b0, off2}) : (9'd128 + {1'b0, off2});
  wire [8:0] pos3 = shift_neg ? (9'd192 - {1'b0, off3}) : (9'd192 + {1'b0, off3});

  // Hit test: par_coord in [pos, pos+63] and cell non-empty
  wire [8:0] delta0 = {1'b0, par_coord} - pos0;
  wire [8:0] delta1 = {1'b0, par_coord} - pos1;
  wire [8:0] delta2 = {1'b0, par_coord} - pos2;
  wire [8:0] delta3 = {1'b0, par_coord} - pos3;

  wire hit0 = (delta0[8:6] == 3'b000) && (v0 != 4'd0);
  wire hit1 = (delta1[8:6] == 3'b000) && (v1 != 4'd0);
  wire hit2 = (delta2[8:6] == 3'b000) && (v2 != 4'd0);
  wire hit3 = (delta3[8:6] == 3'b000) && (v3 != 4'd0);

  reg [3:0] sel_val;
  reg [5:0] sel_sub_par;
  reg [1:0] sel_idx;

  always @(*) begin
    if (hit0)      begin sel_val = v0; sel_sub_par = delta0[5:0]; sel_idx = 2'd0; end
    else if (hit1) begin sel_val = v1; sel_sub_par = delta1[5:0]; sel_idx = 2'd1; end
    else if (hit2) begin sel_val = v2; sel_sub_par = delta2[5:0]; sel_idx = 2'd2; end
    else if (hit3) begin sel_val = v3; sel_sub_par = delta3[5:0]; sel_idx = 2'd3; end
    else           begin sel_val = 4'd0; sel_sub_par = 6'd0; sel_idx = 2'd0; end
  end

  // Mux between animated and static cell lookup
  wire [1:0] cell_x = anim_active ? (horizontal ? sel_idx  : perp_idx) : board_x[7:6];
  wire [1:0] cell_y = anim_active ? (horizontal ? perp_idx : sel_idx)  : board_y[7:6];
  wire [3:0] current_number = anim_active ? sel_val : grid[{board_y[7:6], board_x[7:6], 2'b00} +: 4];
  wire is_new_tile = new_tiles_counter != 0 && new_tiles[{cell_y, cell_x}];

  wire [5:0] glyph_x = anim_active ? (horizontal ? sel_sub_par : perp_sub) : board_x[5:0];
  wire [5:0] glyph_y = anim_active ? (horizontal ? perp_sub : sel_sub_par) : board_y[5:0];

  wire board_area = x >= BOARD_X_POS && y >= BOARD_Y_POS && x < BOARD_X_RIGHT && y < BOARD_Y_BOTTOM;
  wire debug_rect = x >= BOARD_X_POS - 64 && x < BOARD_X_RIGHT + 64 && y >= 16 && y < 32;

  // Title: the "2048" glyph at 2x scale, centered above the board (x 256..383, y 0..127)
  wire title_area = y[9:7] == 3'b000 && x[9:7] == 3'b010;

  // Rounded-corner test: (ex, ey) is the distance from the shape's nearest corner edges
  function corner_ok(input [4:0] ex, input [4:0] ey);
    case (ex)
      5'd0: corner_ok = ey >= 5'd5;
      5'd1: corner_ok = ey >= 5'd3;
      5'd2: corner_ok = ey >= 5'd2;
      5'd3, 5'd4: corner_ok = ey != 5'd0;
      default: corner_ok = 1'b1;
    endcase
  endfunction

  // Fold a 0..63 cell coordinate to the distance from the nearest cell edge (0..31)
  function [4:0] fold(input [5:0] c);
    fold = c[5] ? ~c[4:0] : c[4:0];
  endfunction

  // Empty slots: rounded squares in the static grid
  wire [5:0] slot_dx = {1'b0, fold(board_x[5:0])} - 6'd2;
  wire [5:0] slot_dy = {1'b0, fold(board_y[5:0])} - 6'd2;
  wire slot = !slot_dx[5] && !slot_dy[5] && corner_ok(slot_dx[4:0], slot_dy[4:0]);

  // Board panel: board plus a 6px margin, rounded, with a 2px glowing rim
  localparam PANEL_L = BOARD_X_POS - 6, PANEL_R = BOARD_X_RIGHT + 5;
  localparam PANEL_T = BOARD_Y_POS - 6, PANEL_B = BOARD_Y_BOTTOM + 5;
  wire [9:0] panel_dx = x < 10'd320 ? x - PANEL_L : PANEL_R - x;
  wire [9:0] panel_dy = y < 10'd256 ? y - PANEL_T : PANEL_B - y;
  wire panel_near = panel_dx[9:5] == 0 && panel_dy[9:5] == 0;
  wire panel = !panel_dx[9] && !panel_dy[9] &&
               (panel_dx[9:5] != 0 || panel_dy[9:5] != 0 || corner_ok(panel_dx[4:0], panel_dy[4:0]));
  wire panel_rim = panel_dx[9:1] == 0 || panel_dy[9:1] == 0 ||
                   (panel_near && !corner_ok(panel_dx[4:0] - 5'd2, panel_dy[4:0] - 5'd2));

  // Background: navy -> purple gradient (4x2 ordered dither) with slowly moving diagonal lines
  wire [2:0] bayer = {x[0] ^ y[0], y[0], x[1] ^ y[1]};
  wire sky_r = y[8:6] > bayer;
  wire [4:0] stripe_sum = x[4:0] + y[4:0] + {frame, 1'b0};
  wire stripe = stripe_sum[4:1] == 4'd0;
  wire [5:0] sky = {1'b0, sky_r, 2'b00, stripe ? 2'b10 : 2'b01};

  localparam [5:0] COLOR_PANEL = 6'b000001;
  localparam [5:0] COLOR_SLOT = 6'b010001;
  localparam [5:0] COLOR_RIM = 6'b001011;

  wire [5:0] bg_color =
      board_area ? (slot ? COLOR_SLOT : COLOR_PANEL) :
      panel ? (panel_rim ? COLOR_RIM : COLOR_PANEL) :
      debug_mode && debug_rect ? x[8:3] : sky;

  // ========== PIPELINE REGISTER ==========

  reg [3:0] number_r;
  reg [5:0] glyph_x_r, glyph_y_r;
  reg tile_r, title_r, is_new_tile_r, anim_active_r;
  reg [5:0] bg_color_r;
  reg [4:0] new_tiles_counter_r;
  reg [2:0] frame_r;
  reg retro_colors_r, y0_r;

  always @(posedge clk) begin
    tile_r <= board_area && current_number != 4'd0;
    title_r <= !board_area && title_area;
    number_r <= board_area ? current_number : 4'd11;
    glyph_x_r <= board_area ? glyph_x : x[6:1];
    glyph_y_r <= board_area ? glyph_y : y[6:1];
    is_new_tile_r <= is_new_tile;
    anim_active_r <= anim_active;
    bg_color_r <= bg_color;
    new_tiles_counter_r <= new_tiles_counter;
    frame_r <= frame[5:3];
    retro_colors_r <= retro_colors;
    y0_r <= y[0];
  end

  // ========== STAGE 2: Glyph ROM + tile shape + color (from registered values) ==========

  wire pixel;
  draw_numbers draw_numbers_inst (
      .index(number_r),
      .x(glyph_x_r),
      .y(glyph_y_r),
      .pixel(pixel)
  );

  // New tiles "pop": they grow from the center during the first frames after appearing
  wire [3:0] pop = new_tiles_counter_r[3:0];
  wire popping = is_new_tile_r && !anim_active_r && new_tiles_counter_r[4];
  wire [4:0] inset = popping ? {pop, 1'b0} + {1'b0, pop} + 5'd2 : 5'd2;

  wire [5:0] tile_ex = {1'b0, fold(glyph_x_r)} - {1'b0, inset};
  wire [5:0] tile_ey = {1'b0, fold(glyph_y_r)} - {1'b0, inset};
  wire tile_inside = !tile_ex[5] && !tile_ey[5] && corner_ok(tile_ex[4:0], tile_ey[4:0]);
  wire edge_x = tile_ex[4:2] == 0;  // within 4px of the left/right edge
  wire edge_y = tile_ey[4:2] == 0;  // within 4px of the top/bottom edge
  wire highlight = (edge_x && !glyph_x_r[5]) || (edge_y && !glyph_y_r[5]);
  wire shadow = (edge_x && glyph_x_r[5]) || (edge_y && glyph_y_r[5]);

  // Hue index per tile value; 2048 (and the title) cycle through the rainbow
  wire rainbow = number_r == 4'd11;
  wire [3:0] hue = rainbow ? {1'b0, frame_r - (title_r ? glyph_x_r[5:3] : glyph_y_r[5:3])} + 4'd1 : number_r;

  reg [5:0] tile_color;
  reg dark_text;
  always @(*) begin
    case (hue)
      4'd1: {tile_color, dark_text} = {6'b001111, 1'b1};  // 2: cyan
      4'd2: {tile_color, dark_text} = {6'b000111, 1'b0};  // 4: azure
      4'd3: {tile_color, dark_text} = {6'b010111, 1'b0};  // 8: blue
      4'd4: {tile_color, dark_text} = {6'b100111, 1'b0};  // 16: violet
      4'd5: {tile_color, dark_text} = {6'b110011, 1'b0};  // 32: magenta
      4'd6: {tile_color, dark_text} = {6'b110001, 1'b0};  // 64: hot pink
      4'd7: {tile_color, dark_text} = {6'b110100, 1'b0};  // 128: red-orange
      4'd8: {tile_color, dark_text} = {6'b111000, 1'b1};  // 256: orange
      4'd9: {tile_color, dark_text} = {6'b111100, 1'b1};  // 512: yellow
      4'd10: {tile_color, dark_text} = {6'b101100, 1'b1};  // 1024: lime
      default: {tile_color, dark_text} = {6'b111111, 1'b1};
    endcase
  end

  // Per-channel brighten (+1, saturating) and darken (/2)
  function [5:0] brighten(input [5:0] c);
    brighten = {c[5] | c[4], c[5] | ~c[4], c[3] | c[2], c[3] | ~c[2], c[1] | c[0], c[1] | ~c[0]};
  endfunction
  function [5:0] darken(input [5:0] c);
    darken = {1'b0, c[5], 1'b0, c[3], 1'b0, c[1]};
  endfunction

  // Retro mode draws every tile the same mid level with black digits
  wire [5:0] face_color = retro_colors_r ? 6'b101010 : tile_color;
  wire [5:0] text_color = retro_colors_r ? 6'b000000 : dark_text && !rainbow ? 6'b000001 : 6'b111111;
  wire [5:0] tile_pixel = pixel ? text_color : highlight ? brighten(face_color) : shadow ? darken(face_color) : face_color;

  wire [5:0] color =
      tile_r && tile_inside ? tile_pixel :
      title_r && pixel ? face_color :
      bg_color_r;

  // Retro mode: green phosphor with scanlines
  wire [1:0] lum = color[5:4] | color[3:2] | color[1:0];
  wire [1:0] retro_g = y0_r ? {1'b0, lum[1]} : lum;

  always @(*) begin
    rrggbb = retro_colors_r ? {2'b00, retro_g, 2'b00} : color;
  end

endmodule
