separate (Castle.Props)
procedure Put_Tub (Base : Frame; Opening : Float) is
   use Castle.Colors;
   Board : constant Float := Castle.Equipment.Tub_Board_M / Px;

   --  Dark runners, pale vertical staves, two withy hoops and the
   --  ends of a carrying bar at either side. The board is recessed.
   function Wood (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Wf, Hf);
   begin
      if Box in 4 .. 5 then
         return Hex (Thatch_Straw, (if (U + V) mod 2 = 0 then 1.12 else 0.95));
      elsif Box in 3 | 6 .. 9 then
         if F = Pos_Z then
            return Hex (Warm_Umber, (if V mod 3 = 0 then 0.86 else 1.10) + H * 0.14);
         end if;
         return Hex (Warm_Umber, (if U mod 2 = 0 then 1.02 else 1.30) + H * 0.13);
      end if;
      return Hex (Weathered_Oak, 1.0 + H * 0.23);
   end Wood;

   function Linen (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Wf, Hf);
      Thread : constant Natural := (if Box = 1 and then F in Pos_Z | Neg_Z then V else U);
   begin
      return Hex ((if Box <= 2 and then Thread in 2 | 10 then Heraldic_Crimson else Daub_Clay),
                  (if Box = 2 then 0.82 else 0.94) + 0.12 * H);
   end Linen;

begin
   if not Tub_Made then
      Tub_L := Many_Boxes
        ([(Lo => (-6.6, -4.8, 0.0), Size => (13.2, 1.8, 2.0), others => <>),
          (Lo => (-6.6,  3.0, 0.0), Size => (13.2, 1.8, 2.0), others => <>),
          (Lo => (-5.8, -5.8, 2.0), Size => (11.6, 11.6, Board - 2.0), Round => 1.0, others => <>),
          (Lo => (-6.0, -6.0, 3.0), Size => (12.0, 12.0, 0.8), others => <>),
          (Lo => (-6.0, -6.0, 8.1), Size => (12.0, 12.0, 0.8), others => <>),
          (Lo => (-5.8, -5.8, Board), Size => (11.6, 0.8, 2.8), others => <>),
          (Lo => (-5.8,  5.0, Board), Size => (11.6, 0.8, 2.8), others => <>),
          (Lo => (-5.8, -5.0, Board), Size => (0.8, 10.0, 2.8), others => <>),
          (Lo => ( 5.0, -5.0, Board), Size => (0.8, 10.0, 2.8), others => <>),
          (Lo => (-7.0, -3.0, 6.1), Size => (1.5, 6.0, 1.1), others => <>),
          (Lo => ( 5.5, -3.0, 6.1), Size => (1.5, 6.0, 1.1), others => <>)], Wood'Access);
      Linen_L := Many_Boxes
        ([(Lo => (0.0, -6.4, 0.0), Size => (6.2, 12.8, 0.5), others => <>),
          (Lo => (0.0, -6.4, -2.4), Size => (0.5, 12.8, 2.6), others => <>),
          (Lo => (0.0, -6.4, -1.7), Size => (6.2, 0.5, 1.9), others => <>),
          (Lo => (0.0,  5.9, -1.4), Size => (6.2, 0.5, 1.6), others => <>)], Linen'Access);
      Tub_Made := True;
   end if;
   Put_In (Tub_L, Base);
   --  Gather the two halves out to the handles, keeping both outer
   --  hems on the rim. The cloth thickens as it folds.
   for I in 0 .. 1 loop
      declare
         X : constant Vec3 := Base.X * (if I = 0 then 1.0 else -1.0);
      begin
         Put_In (Linen_L,
                 (X * (1.0 - 0.80 * Opening), Cross (Base.Z, X), Base.Z * (1.0 + 0.5 * Opening),
                  Base.O - X * (6.2 * Px) + Base.Z * ((Board + 2.8) * Px)));
      end;
   end loop;
end Put_Tub;
