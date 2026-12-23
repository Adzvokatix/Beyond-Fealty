separate (Castle.Props)
function Keeper_Tool (Part : Bee_Tool) return Castle.Figures.Look_Id is
   function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float)
                   return Unsigned_32 is
      pragma Unreferenced (F, Wf, Hf);
      use Castle.Colors;
      D : constant Float := 0.93 + 0.14 * H;
   begin
      case Part is
         when Straw_Rope =>
            return Hex ((if U = 0 then Thatch_Straw else Brightened_Gold), D * 1.20);
         when Smoke_Twist =>
            return Hex ((case Box is when 1 => Thatch_Straw, when 2 .. 3 => Aged_Leather,
                         when 4 => Charcoal, when others => Flame_Edge), D);
         when Comb_Knife =>
            return Hex ((case Box is when 1 => Warm_Umber, when 2 => Iron, when others => Salt_Pale), D);
         when Honeycomb =>
            return Hex ((if Box > 2 then Gilded_Amber
                         elsif (U + V) mod 2 = 0 then Brightened_Gold else Aged_Gold), D * 1.22);
         when Pouring_Honey =>
            return Hex (Aged_Gold, D * 1.18);
      end case;
   end Paint;
begin
   if not Tool_Made (Part) then
      Tool_Looks (Part) := Many_Boxes
        ((case Part is
          when Straw_Rope =>
            [(( -0.28, -0.27, 0.0), (0.56, 0.54, 20.0), others => <>),
             (( -0.15,  0.16, 0.0), (0.34, 0.16, 20.0), others => <>)],
          when Smoke_Twist =>
            [((-0.50, -0.50, -1.4), (1.0, 1.0, 4.55), others => <>),
             ((-0.54, -0.54, -1.0), (1.08, 1.08, 0.28), others => <>),
             ((-0.54, -0.54,  2.0), (1.08, 1.08, 0.28), others => <>),
             ((-0.48, -0.48,  3.1), (0.96, 0.96, 0.42), others => <>),
             ((-0.40, -0.40,  3.5), (0.80, 0.80, 0.18), Glow => True, others => <>)],
          when Comb_Knife =>
            [((-0.34, -0.34, -1.30), (0.68, 0.68, 2.55), others => <>),
             ((-0.36, -0.36,  1.10), (0.72, 0.72, 0.32), others => <>),
             ((-0.45, -0.11,  1.42), (0.90, 0.22, 2.70), others => <>),
             ((-0.45, -0.11,  4.12), (0.50, 0.22, 0.45), others => <>)],
          when Honeycomb =>
            [((-1.78, -0.40, 0.00), (3.56, 0.80, 1.52), others => <>),
             ((-1.38, -0.40, 1.52), (2.51, 0.80, 0.74), others => <>),
             ((-0.99, -0.37, 2.26), (1.03, 0.74, 0.40), others => <>)],
          when Pouring_Honey =>
            [1 => ((-0.13, -0.13, 0.0), (0.26, 0.26, 20.0), others => <>)]), Paint'Access);
      Tool_Made (Part) := True;
   end if;
   return Tool_Looks (Part);
end Keeper_Tool;
