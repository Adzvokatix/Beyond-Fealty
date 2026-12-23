separate (Castle.Props)
function Saddle_Seat (Lord : Boolean) return Castle.Figures.Look_Id is
   use Castle.Colors;
   Part : Saddle_Piece := Red_Cloth;
   function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      Shade : constant Float := 0.90 + H * 0.16;
   begin
      if Part = Rein then
         return Hex (Warm_Umber, Shade);
      elsif Box <= 3 then
         --  A double woven border and a line of diamonds on the falls.
         if F in Pos_X | Neg_X and then Box > 1
           and then (V = 1 or else U in 0 | Wf - 1 or else (V = 3 and then U mod 4 = 2))
         then
            return Hex ((if Lord then Aged_Gold else Daub_Clay), Shade);
         end if;
         return Hex ((if Lord then Heraldic_Crimson else Royal_Indigo),
                     Shade * (if (U + V) mod 2 = 1 then 1.0 else 0.94));
      elsif Box in 10 .. 11 then
         return Hex (Aged_Gold, Shade);
      elsif Box in 8 .. 9 and then V in 1 | Hf - 2 then
         return Hex (Sand_Tan, Shade);
      end if;
      return Hex (Aged_Leather, Shade * (if Box in 5 .. 6 then 0.79 else 1.0));
   end Paint;
   Kind : constant Saddle_Piece := (if Lord then Red_Cloth else Blue_Cloth);
begin
   if not Tack_Ready (Lord) then
      Part := Kind;
      Tack_L (Kind) := Many_Boxes
        ([(Lo => (-5.9, -8.6, -1.35), Size => (11.8, 16.1, 0.85), Round => 0.36, others => <>),
          (Lo => (-6.1, -8.4, -9.2), Size => (0.88, 15.7, 8.5), Round => 0.28, others => <>),
          (Lo => (5.22, -8.4, -9.2), Size => (0.88, 15.7, 8.5), Round => 0.28, others => <>),
          (Lo => (-5.0, -5.6, -0.5), Size => (10.0, 10.3, 1.1), Round => 0.51, others => <>),
          (Lo => (-4.8, -6.1, -0.4), Size => (9.6, 1.95, 3.0), Round => 0.79, others => <>),
          (Lo => (-4.4, 3.4, -0.4), Size => (8.8, 1.8, 2.75), Round => 0.74, others => <>),
          (Lo => (-5.0, 0.7, -13.75), Size => (10.0, 1.8, 1.05), Round => 0.45, others => <>),
          (Lo => (-6.42, 0.7, -13.3), Size => (1.18, 1.8, 12.4), Round => 0.42, others => <>),
          (Lo => (5.24, 0.7, -13.3), Size => (1.18, 1.8, 12.4), Round => 0.42, others => <>),
          (Lo => (-6.58, 0.45, -7.8), Size => (0.65, 2.3, 1.3), others => <>),
          (Lo => (5.93, 0.45, -7.8), Size => (0.65, 2.3, 1.3), others => <>)], Paint'Access);
      if not (for some Ready of Tack_Ready => Ready) then
         Part := Rein;
         Tack_L (Rein) := Many_Boxes
           ([(Lo => (-0.19, -0.19, 0.0), Size => (0.38, 0.38, 20.0), others => <>)], Paint'Access);
      end if;
      Tack_Ready (Lord) := True;
   end if;
   return Tack_L (Kind);
end Saddle_Seat;
