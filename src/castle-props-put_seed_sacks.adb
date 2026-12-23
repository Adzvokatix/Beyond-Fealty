separate (Castle.Props)
procedure Put_Seed_Sacks (Base : Frame; Kind : Seed_Load; Count, Per_Sack : Positive; On_Farm : Boolean) is
   use Castle.Colors;
   Top : constant Float := 3.0;
   Bags : constant Positive := (Count + Per_Sack - 1) / Per_Sack;
   Mark : Seed_Load := Seed_Load'First;

   function Weave (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Wf, Hf);
   begin
      if Box = 5 then
         return Hex (Thatch_Straw, (if ((U / 2) + V) mod 2 = 0 then 0.93 else 1.18) + H * 0.13);
      elsif Box >= 8 then
         return Hex (Thatch_Straw, 1.24 + H * 0.18);
      elsif F = Pos_Z or else U mod 5 = 2 then
         return Hex (Warm_Umber, 0.95 + H * 0.4);
      end if;
      return Hex (Weathered_Oak, 1.03 + H * 0.28);
   end Weave;

   function Tag (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (U, V, Wf, Hf);
   begin
      if Box = 1 then
         return Hex (Warm_Umber, 0.96 + H * 0.35);
      elsif Box = 2 or else F = Pos_Z then
         return Hex (Thatch_Straw, 1.22 + H * 0.13);
      end if;
      return Hex ((if Mark = Sowing_Load then Aged_Gold else Forest_Gold_Green), 1.04 + H * 0.2);
   end Tag;
begin
   if not Hurdle_Made then
      Hurdle_L := Many_Boxes
        ([(Lo => (-7.9, -6.3, 0.0), Size => (15.8, 1.9, 1.7), others => <>),
          (Lo => (-7.9,  4.4, 0.0), Size => (15.8, 1.9, 1.7), others => <>),
          (Lo => (-7.3, -8.7, 1.7), Size => (1.2, 17.4, 0.8), others => <>),
          (Lo => ( 6.1, -8.7, 1.7), Size => (1.2, 17.4, 0.8), others => <>),
          (Lo => (-8.0, -8.0, 2.5), Size => (16.0, 16.0, Top - 2.5), others => <>),
          (Lo => (-8.4, -8.5, 2.2), Size => (16.8, 0.9, 1.3), others => <>),
          (Lo => (-8.4,  7.6, 2.2), Size => (16.8, 0.9, 1.3), others => <>),
          (Lo => (-7.2, -8.6, 1.8), Size => (0.9, 1.3, 1.9), others => <>),
          (Lo => ( 6.3, -8.6, 1.8), Size => (0.9, 1.3, 1.9), others => <>),
          (Lo => (-7.2,  7.3, 1.8), Size => (0.9, 1.3, 1.9), others => <>),
          (Lo => ( 6.3,  7.3, 1.8), Size => (0.9, 1.3, 1.9), others => <>)], Weave'Access);
      for K in Seed_Load loop
         Mark := K;
         Seed_Marks (K) := Many_Boxes
           ([(Lo => (7.6, 4.6, 0.1), Size => (0.8, 0.8, 14.8), others => <>),
             (Lo => (7.4, 4.4, 3.0), Size => (1.2, 1.2, 1.1), others => <>),
             (Lo => (7.4, 1.8, 13.5), Size => (1.1, 3.9, 1.0), others => <>),
             (Lo => (7.4, 1.9, 12.2), Size => (1.1, (if K = Garden_Load then 3.3 else 1.7), 0.9),
              others => <>)], Tag'Access);
      end loop;
      Hurdle_Made := True;
   end if;

   Put_In (Hurdle_L, Base);
   if On_Farm then
      Put_In (Seed_Marks (Kind), Base);
   end if;
   for J in 0 .. Bags - 1 loop
      declare
         S : constant Float := (if J mod 2 = 0 then 1.0 else -1.0);
         Y : constant Float := (if Bags = 1 then 0.0 else -3.72 * S);
         Z : constant Float := Top + 5.0 * Float (J / 2);
         Fill : constant Float := Float (Natural'Min (Per_Sack, Count - J * Per_Sack)) / Float (Per_Sack);
      begin
         Put_In (Sack (Kind), (Base.X * S, Base.Y * S, Base.Z * (0.48 + 0.52 * Fill),
                               Place (Base, (-0.5 * S, Y, Z))));
      end;
   end loop;
end Put_Seed_Sacks;
