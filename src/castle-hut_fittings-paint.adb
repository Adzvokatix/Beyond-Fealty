separate (Castle.Hut_Fittings)
function Paint (Dye : Finish; Index : Positive; Face : Castle.Bodies.Face;
                U, V, Width, Height : Natural) return Pixel is
   package C renames Castle.Colors;
   use type Castle.Bodies.Face;
   use type Interfaces.Unsigned_32;
   use Castle.Bodies;

   function Ink (Colour : C.Hex_Code; Value : Float) return Pixel is
      RGB : constant C.RGB := C.Of_Hex (Colour);
      function Channel (N : Interfaces.Unsigned_8) return Pixel is
        (Pixel (Float'Min (255.0, Value * Float (N))));
   begin
      return 16#FF00_0000# + Channel (RGB.R) + 256 * Channel (RGB.G) + 65_536 * Channel (RGB.B);
   end Ink;

   Grain : constant Float := 0.93 + 0.021 * Float ((17 * U + 31 * V + 11 * Index + 3 * U * V) mod 8);
   X : constant Float := (Float (if Face = Neg_Y then Width - U - 1 else U) + 0.5) / Float (Width);
   Ends : constant Boolean := (case Dye is
                                 when Post => Face in Pos_Z | Neg_Z,
                                 when End_Grain => Face in Pos_Y | Neg_Y,
                                 when others => Face in Pos_X | Neg_X);
   Along : constant Natural := (if Dye = Post then V else U);
   Across : constant Natural := (if Dye = Post then U else V);
   Speck : constant Natural := (U * U * 3 + U * V * 7 + V * 11 + V * V + Index * 5) mod 29;
   Fibre : constant Float := Grain * (0.84 + 0.055 * Float ((Index + Along / 6 + 5 * Across) mod 7));
begin
   case Dye is
      when Post | Rail | Slat | Blackened | Cover | End_Grain =>
         if Ends then
            return Ink (C.Copper_Brown, (if (U + 2 * V) mod 3 = 0 then 1.05 else 1.33) * Grain);
         elsif Dye = Cover and then Face in Pos_Y | Neg_Y and then V = Height / 2 and then U mod 5 in 1 .. 3 then
            return Ink (C.Charcoal, 0.56);
         elsif Dye = Blackened and then Face = Neg_Y then
            declare
               Soot : constant Float := Float'Max (0.0, 0.73 - 1.6 * abs (X - 0.50)
                                                    + 0.007 * Float (Speck - 14));
            begin
               return Ink (C.Mudstone, (if V = 0 then 0.53 else 1.35 - Soot) * Fibre);
            end;
         elsif Dye = Cover and then Face = Pos_Z and then U mod 5 = 0 then
            return Ink (C.Dark_Bark, Fibre);
         end if;
         return Ink ((if Dye = Post then C.Warm_Umber else C.Aged_Leather), 1.18 * Fibre);
      when Peg     => return Ink (C.Sand_Tan, 1.42 * Grain);
      when Binding => return Ink (C.Thatch_Straw, (if (U + V * 2) mod 4 = 1 then 0.89 else 1.44));
      when Forged  => return Ink (C.Silvered_Steel, (if U = 0 then 1.57 else 1.08) * Grain);
      when Tile    =>
         if Face = Pos_Z and then Height > 2 then
            return Ink (C.Warm_Gray, (if Speck < 5 then 1.24 else 0.78) * Grain);
         end if;
         return Ink (C.Ashen_Brown, (if V = 0 then 0.95 else 1.45) * Grain);
      when Coal    => return Ink (C.Charcoal, (if Speck < 6 then 1.52 else 0.86) * Fibre);
      when Hot =>
         return Ink ((case Speck is
                         when 0 => C.Flame_Core,
                         when 1 .. 6 => C.Flame_Edge,
                         when 7 .. 19 => C.Ember_Glow,
                         when others => C.Heraldic_Crimson), Grain);
      when Silver  => return Ink (C.Salt_Pale, 1.30 * Grain);
      when Gill    => return Ink (C.Mist_Iron, 1.04 * Grain);
      when Head    => return Ink ((if X > 0.64 then C.Silvered_Steel else C.Fog_Blue), 1.50 * Grain);
      when Iris    => return Ink (C.Brightened_Gold, 1.12);
      when Pupil   => return Ink (C.Abyss_Blue, 0.51);
      when Fin     => return Ink (C.Warm_Copper, (if U mod 2 = 0 then 1.42 else 1.08) * Grain);
      when Scales =>
         if Face = Neg_X or else X < 0.20 then
            return Ink (C.River_Slate, 1.12 * Grain);
         elsif Face = Pos_X or else X > 0.74 then
            return Ink (C.Salt_Pale, 1.30 * Grain);
         elsif X < 0.47 and then (7 * V + 13 * U + U * V + V * V / 3) mod 17 < 3 then
            return Ink (C.Abyss_Blue, 1.34);
         elsif abs (X - 0.54) < 0.047 then
            return Ink (C.Copper_Brown, 1.55 * Grain);
         end if;
         return Ink (C.Silvered_Steel, (if (U + V) mod 3 = 0 then 1.71 else 1.43) * Grain);
   end case;
end Paint;
