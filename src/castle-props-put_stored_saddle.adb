separate (Castle.Props)
procedure Put_Stored_Saddle (Anchor : Frame; Lord : Boolean) is
   use Castle.Colors;

   function Finish (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Wf, Hf);
   begin
      if Box in 5 .. 6 then
         return Hex (Iron, 1.3 + H * 0.22);
      elsif Box >= 7 then
         return Hex (Aged_Gold, 0.91 + H * 0.26);
      elsif Box = 4 or else (Box = 2 and then F = Pos_Y) then
         return Hex (Warm_Umber, 1.35 + H * 0.3);
      end if;
      return Hex (Weathered_Oak, (if (U + 3 * V) mod 7 = 0 then 1.06 else 1.38) + H * 0.28);
   end Finish;

   function Axis (P : Vec3) return Vec3 is (Anchor.X * P.X + Anchor.Y * P.Y + Anchor.Z * P.Z);
   Wood : Frames := [others => Anchor];
   Seat_At : constant Frame := (Anchor.X, Anchor.Y, Anchor.Z, Anchor.O + Anchor.Y * 0.46);

   --  A free stirrup at each side and the two turns of reins left
   --  behind the stop. Work in the local XZ plane so the straps turn
   --  and scale with the arm even when the cart stands at an angle.
   Leather : Castle.Figures.Placements (1 .. 2 * 3 + 2 * 10);
   N : Natural := 0;
   procedure Strap (Y, X0, Z0, X1, Z1 : Float) is
      D : constant Vec3 := (X1 - X0, 0.0, Z1 - Z0);
      Along : constant Vec3 := Normalize (D);
      Lap : constant Vec3 := Along * 0.003;
   begin
      N := N + 1;
      Leather (N) := (Axis ((Along.Z, 0.0, -Along.X)), Anchor.Y, Axis (D + Lap * 2.0),
                      Anchor.O + Axis (Vec3'(X0, Y, Z0) - Lap));
   end Strap;

   procedure Loop_Rein (Y, Drop, Lean : Float) is
      --  Both loops lie on the crown of the spar, then hang at
      --  slightly different lengths with their weight to one side.
      X : constant array (1 .. 10) of Float :=
        [-0.055, 0.055, 0.074, Lean + 0.113, Lean + 0.098, Lean + 0.038,
         Lean - 0.038, Lean - 0.098, Lean - 0.113, -0.074];
      Z : constant array (X'Range) of Float :=
        [-0.058, -0.058, -0.087, 0.11 - Drop, 0.047 - Drop, -Drop, -Drop, 0.047 - Drop, 0.11 - Drop, -0.087];
      Last : Positive := X'Last;
   begin
      for J in X'Range loop
         Strap (Y, X (Last), Z (Last), X (J), Z (J));
         Last := J;
      end loop;
   end Loop_Rein;
begin
   --  Use the issued saddle's own cloth, girth and buckles. This
   --  also prepares the reins if a save starts with both riders down.
   Put_In (Saddle_Seat (Lord), Seat_At);
   if not Saddle_Arm_Made then
      Saddle_Arm_L := Many_Boxes
        ([(Lo => (-1.8, 0.0, -10.5), Size => (3.6, 0.44, 11.0), others => <>),
          --  The woven underside of the pad rests 1.35 pixels below the seat.
          (Lo => (-1.2, 0.25, -3.15), Size => (2.4, 17.94, 1.8), Round => 0.26, others => <>),
          (Lo => (-0.75, -0.6, 0.0), Size => (1.5, 1.2, 11.1), On => Chest, others => <>),
          (Lo => (-0.42, 17.6, -3.2), Size => (0.84, 0.54, 3.0), Round => 0.21, others => <>),
          (Lo => (-1.43, 0.4, -9.6), Size => (0.52, 0.24, 0.52), others => <>),
          (Lo => (0.91, 0.4, -9.6), Size => (0.52, 0.24, 0.52), others => <>),
          --  Two worn treads under the empty stirrup leathers.
          (Lo => (-8.32, 12.05, -10.97), Size => (3.24, 1.10, 0.54), Round => 0.18, others => <>),
          (Lo => (5.08, 12.05, -10.97), Size => (3.24, 1.10, 0.54), Round => 0.18, others => <>)],
         Finish'Access);
      Saddle_Arm_Made := True;
   end if;
   --  A knee from the foot of the backboard into the arm.
   Wood (Chest) := (Anchor.X, Axis ((0.0, 0.6, -0.8)), Axis ((0.0, 0.8, 0.6)),
                    Anchor.O + Axis ((0.0, 0.020, -0.465)));
   Castle.Figures.Add (Saddle_Arm_L, Wood);

   for Sd in Side loop
      declare
         Sign : constant Float := (if Sd = Left then -1.0 else 1.0);
         X : constant Float := Sign * 0.335;
      begin
         Strap (0.63, Sign * 0.298, -0.05, X, -0.395);
         Strap (0.63, X, -0.395, X - 0.076, -0.535);
         Strap (0.63, X, -0.395, X + 0.076, -0.535);
      end;
   end loop;
   Loop_Rein (0.848, 0.505, -0.012);
   Loop_Rein (0.868, 0.435, 0.021);
   Castle.Figures.Add_Rigid (Tack_L (Rein), Leather (1 .. N));
end Put_Stored_Saddle;
