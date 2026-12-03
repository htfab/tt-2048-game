/*
 * Copyright (c) 2024 Uri Shaked
 * SPDX-License-Identifier: Apache-2.0
 */

module draw_numbers (
    input wire [3:0] index,
    input wire [5:0] x,
    input wire [5:0] y,
    output wire pixel
);

  // Tile number glyphs (index 1 = "2" ... 11 = "2048"); 0 and 12..15 draw nothing
  glyph_rom glyph_rom_inst (
      .index(index),
      .x(x),
      .y(y),
      .pixel(pixel)
  );

endmodule
