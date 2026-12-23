separate (Castle.Props)
procedure Make_Packs is
   use Castle.Colors;
   Part : Pack_Piece := Rack;
   function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      Grain : constant Float := 0.86 + 0.18 * H;
      End_On : constant Boolean := F in Pos_X | Neg_X;
      Hue : Hex_Code;
   begin
      case Part is
         when Rack =>
            Hue := (if V = 1 and then U mod 13 = 0 then Iron
                    elsif Box <= 3 then Weathered_Oak else Warm_Umber);
         when Staves =>
            Hue := (if End_On then Sand_Tan elsif Box in 1 | 6 then Weathered_Oak else Warm_Umber);
         when Bedroll | Bolt =>
            if Box /= 1 or else (not End_On and then U in 2 | Wf - 3) then
               Hue := (if Part = Bolt then Aged_Leather else Sand_Tan);
            elsif End_On then
               Hue := (if V in 1 | Hf - 2 or else U in 1 | Wf - 2 then Aged_Leather else Daub_Clay);
            elsif Part = Bedroll then
               Hue := (if V = Hf - 2 then Daub_Clay else Forest_Gold_Green);
            else
               Hue := (if V = 0 then Aged_Leather else Daub_Clay);
            end if;
         when Chest_Lid =>
            Hue := (if Box > 2 or else U in 1 | Wf - 2 then Iron
                    elsif Box = 2 then Weathered_Oak else Aged_Leather);
      end case;
      return Hex (Hue, Grain * (if V mod 3 = 1 then 0.92 else 1.0));
   end Paint;

begin
   Part := Rack;
   --  Two lift-off racks, 2.6 m long. The end posts sit beyond
   --  the old tailboards. The centre pair bears on the chassis.
   Packs (Rack) := Many_Boxes
     ([(Lo => (-26.0, -0.64,  7.8), Size => (52.0, 1.28, 2.1), others => <>),
       (Lo => (-26.0, -0.64, 12.8), Size => (52.0, 1.28, 2.1), others => <>),
       (Lo => (-26.0, -0.64, 17.8), Size => (52.0, 1.28, 1.8), others => <>),
       (Lo => (-24.9, -1.8, 6.1), Size => (1.4, 1.45, 15.0), others => <>),
       (Lo => (23.5, -1.8, 6.1), Size => (1.4, 1.45, 15.0), others => <>),
       (Lo => (-13.7, -1.8, -2.0), Size => (1.4, 1.45, 23.0), others => <>),
       (Lo => (12.3, -1.8, -2.0), Size => (1.4, 1.45, 23.0), others => <>),
       (Lo => (-26.0, -0.8, 5.5), Size => (52.0, 2.0, 1.8), others => <>)], Paint'Access);
   Part := Staves;
   Packs (Part) := Many_Boxes
     ([for J in 1 .. 6 =>
         (Lo => (-24.8 + 0.22 * Float ((J - 1) mod 3), -2.1 + 1.43 * Float ((J - 1) mod 3), Float ((J - 1) / 3) * 1.25),
          Size => (49.6 - 0.46 * Float ((J - 1) mod 3), 1.38, 1.25), Round => 0.49, others => <>)], Paint'Access);
   Part := Bolt;
   Packs (Part) := Many_Boxes
     ([(Lo => (-7.9, -3.8, 0.0), Size => (15.8, 7.6, 7.4), Round => 2.65, others => <>),
       (Lo => (-5.9, -3.9, 1.0), Size => (0.8, 7.8, 5.5), Round => 0.3, others => <>),
       (Lo => (5.2, -3.9, 1.0), Size => (0.8, 7.8, 5.5), Round => 0.3, others => <>)], Paint'Access);
   Part := Bedroll;
   Packs (Part) := Many_Boxes
     ([(Lo => (-6.4, -3.1, 0.0), Size => (12.8, 6.2, Castle.Caravan.Roll_M / Px), Round => 1.05, others => <>)], Paint'Access);
   Part := Chest_Lid;
   Packs (Part) := Many_Boxes
     ([(Lo => (-9.5, -5.0, 0.0), Size => (19.0, 10.0, 8.0), Round => 0.5, others => <>),
       (Lo => (-9.7, -5.1, 8.0), Size => (19.4, 10.2, 3.6), Round => 1.4, others => <>),
       (Lo => (-0.9, -5.36, 5.5), Size => (1.8, 0.57, 3.2), others => <>),
       (Lo => (-7.2, -5.2, 10.9), Size => (1.35, 10.4, 0.87), others => <>),
       (Lo => (5.85, -5.2, 10.9), Size => (1.35, 10.4, 0.87), others => <>)], Paint'Access);
   Packs_Made := True;
end Make_Packs;
