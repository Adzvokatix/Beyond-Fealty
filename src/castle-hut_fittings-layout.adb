separate (Castle.Hut_Fittings)
function Layout (I : Piece) return Part is
   --  Centres in the lengthwise parcel and then in the assembled
   --  trestle, in metres. All sizes are in the member's own axes.
   Sign : constant Float := (if Piece'Pos (I) mod 2 = 0 then -1.0 else 1.0);
   X : constant Float := 0.575 * Sign;
   function Row (First : Piece) return Float is (Float (Piece'Pos (I) - Piece'Pos (First)));
begin
   case I is
      when Tile_1 | Tile_2 | Tile_3 | Tile_4 =>
         return (Tile, (1.006, 0.152, 0.011), (0.0, 0.0, 0.0095 + Row (Tile_1) * 0.011),
                 (0.0, -0.024 + (Row (Tile_1) - 1.5) * 0.152, 0.0055));
      when Foot_L | Foot_R =>
         return (End_Grain, (0.068, 0.652, 0.046), (Sign * 0.326, -0.060, 0.071), (X, 0.0, 0.023));
      when Near_Lip =>
         return (Tile, (1.006, 0.015, 0.083), (0.0, 0.035, 0.0555), (0.0, -0.3205, 0.0525));
      when Far_Lip =>
         return (Tile, (1.006, 0.015, 0.117), (0.0, 0.035, 0.0705), (0.0, 0.2725, 0.0695));
      when Lip_L | Lip_R =>
         return (Tile, (0.015, 0.578, 0.099), (Sign * 0.289, 0.035, 0.0855), (Sign * 0.4955, -0.024, 0.0605));
      when Front_L | Front_R | Back_L | Back_R =>
         return (Post, (0.042, 0.046, 1.346), (0.0, (Row (Front_L) - 1.5) * 0.047, 0.115),
                 (X, (if I <= Front_R then -0.240 else 0.236), 0.717));
      when Low_L | Low_R =>
         return (End_Grain, (0.046, 0.602, 0.050), (Sign * 0.326, -0.0235, 0.161), (X, 0.0, 0.306));
      when High_L | High_R =>
         return (End_Grain, (0.046, 0.598, 0.050), (Sign * 0.326, 0.0235, 0.161), (X, 0.010, 1.373));
      when Near_Rail =>
         return (Rail, (1.330, 0.046, 0.050), (0.0, -0.0705, 0.161), (0.0, -0.238, 1.335));
      when Far_Rail =>
         return (Rail, (1.315, 0.046, 0.050), (0.0, 0.0705, 0.161), (0.0, 0.236, 1.309));
      when Back_1 | Back_2 | Back_3 | Back_4 | Back_5 | Back_6 =>
         return (Blackened, (1.118, 0.008, 0.180), (0.0, 0.0, 0.190 + Row (Back_1) * 0.008),
                 (0.0, 0.239, 0.202 + Row (Back_1) * 0.187));
      when Near_Eave | Far_Eave =>
         return (Cover, (1.356, 0.182, 0.012), (0.0, 0.0, 0.240 + Row (Near_Eave) * 0.012),
                 (0.0, 0.065 + Sign * 0.175, 1.455));
      when Near_Cap | Far_Cap =>
         return (Cover, (1.356, 0.120, 0.012), (0.0, 0.0, 0.264 + Row (Near_Cap) * 0.018),
                 (0.0, 0.065 + Sign * 0.060, 1.520));
   end case;
end Layout;
