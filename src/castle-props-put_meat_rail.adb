separate (Castle.Props)
procedure Put_Meat_Rail (Base : Frame; Pounds : Natural; Unhook : Float) is
   use Castle.Colors;
   package EQ renames Castle.Equipment;
   --  Forked uprights and loose cuts after Tacuinus XIV, p. 65.
   --  The light fly stays within the tub's place, open on both long sides.
   Pole : constant Float := 27.8;
   Grip : constant Float := EQ.Rail_Grip_M / Px;

   function Timber (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Wf, Hf);
   begin
      if Box >= 5 then
         return Hex (Thatch_Straw, 1.28 + H * 0.22);
      elsif F = Pos_Z or else (V + 3 * U) mod 11 = 3 then
         return Hex (Warm_Umber, 1.32 + H * 0.2);
      end if;
      return Hex (Weathered_Oak, 1.08 + H * 0.40);
   end Timber;

   function Cloth (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Hf);
   begin
      if Box = 2 or else (F in Pos_Z | Neg_Z and then (U = 1 or else U + 2 = Wf)) then
         return Hex (Heraldic_Crimson, 0.86 + 0.16 * H);
      end if;
      return Hex (Daub_Clay, (if (U + V) mod 4 = 0 then 0.85 else 0.96) + H * 0.10);
   end Cloth;

   function Cut (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Wf, Hf);
   begin
      if Box = 1 then
         return Hex (Thatch_Straw, 1.26 + 0.30 * H);
      elsif Box = 2 or else (U + V) mod 9 = 3 then
         return Hex (Daub_Clay, 1.15);
      elsif F in Neg_Y | Pos_Y then
         return Hex (Brightened_Crimson, 0.72 + 0.29 * H);
      end if;
      return Hex (Burgundy_Velvet, 1.06 + 0.31 * H);
   end Cut;

begin
   if not Meat_Rail_Made then
      Post_L := Many_Boxes
        ([(Lo => (-0.8, -2.6, 0.0), Size => (1.6, 5.2, 1.3), others => <>),
          (Lo => (-0.7, -0.7, 1.0), Size => (1.4, 1.4, Pole - 1.6), Round => 0.35, others => <>),
          (Lo => (-0.5, -1.1, Pole - 2.4), Size => (1.0, 0.6, 4.1), others => <>),
          (Lo => (-0.5,  0.5, Pole - 2.4), Size => (1.0, 0.6, 4.1), others => <>),
          (Lo => (-0.8, -1.2, Pole - 2.0), Size => (1.6, 2.4, 0.5), others => <>),
          (Lo => (-0.8, -1.2, Pole - 1.3), Size => (1.6, 2.4, 0.4), others => <>),
          (Lo => (-0.8, -0.8, 2.0), Size => (1.6, 1.6, 0.8), others => <>)], Timber'Access);
      Bar_L := Many_Boxes
        ([(Lo => (-9.3, -0.62, Pole - 0.62), Size => (18.6, 1.24, 1.24), Round => 0.35, others => <>),
          (Lo => (-9.0, -0.50, Pole + 1.65), Size => (18.0, 1.0, 1.1), others => <>)], Timber'Access);
      Fly_L := Many_Boxes
        ([(Lo => (-9.4, -0.12, 0.0), Size => (18.8, 5.3, 0.35), others => <>),
          (Lo => (-9.4,  4.95, -0.5), Size => (18.8, 0.4, 0.8), others => <>)], Cloth'Access);
      Flank_L := Many_Boxes
        ([(Lo => (-0.4, -0.8, -2.4), Size => (0.8, 1.6, 3.2), others => <>),
          (Lo => (-0.5, -0.6, -4.3), Size => (1.1, 1.2, 2.4), others => <>),
          (Lo => (-0.9, -0.7, -6.8), Size => (1.9, 1.4, 3.9), Round => 0.45, others => <>),
          (Lo => (-1.3, -0.8, -8.3), Size => (2.3, 1.6, 3.0), Round => 0.48, others => <>),
          (Lo => (-1.1, -0.6, -9.1), Size => (1.3, 1.2, 2.1), Round => 0.45, others => <>)], Cut'Access);
      Loop_L := Many_Boxes
        ([(Lo => (-0.25, -0.75, Grip - Pole), Size => (0.5, 1.5, Pole - Grip + 0.85), others => <>)], Cut'Access);
      Meat_Rail_Made := True;
   end if;
   Put_In (Bar_L, Base);
   for I in 1 .. 2 loop
      declare
         S : constant Float := (if I = 1 then 1.0 else -1.0);
         X : constant Vec3 := Base.X * S;
         Slope : constant Vec3 := Normalize (Base.Y * S - Base.Z * 0.39);
      begin
         Put_In (Post_L, (X, Base.Y * S, Base.Z, Place (Base, (7.95 * S, 0.0, 0.0))));
         Put_In (Fly_L, (X, Slope, Cross (X, Slope), Place (Base, (0.0, 0.0, Pole + 2.66))));
         if Pounds > I * 5 then
            Put_In (Flank_L, (X, Base.Y * S, Base.Z * (if I = 1 then 1.0 else 0.83),
                              Place (Base, (5.1 * S, 0.0, Pole))));
         end if;
      end;
   end loop;
   --  The short sling slips free as the hands close. Once withdrawn,
   --  only the carried prop remains, even on the very last pound.
   if Pounds > 0 and then Unhook < 1.0 then
      Put_In (Loop_L, (Base.X, Base.Y, Base.Z * (1.0 - 0.75 * Unhook), Place (Base, (0.0, 0.0, Pole))));
      Put_In (Joint, (Base.X, Base.Y, Base.Z, Place (Base, (0.0, 0.0, Grip - EQ.Joint_Grip_M / Px))));
   end if;
end Put_Meat_Rail;
