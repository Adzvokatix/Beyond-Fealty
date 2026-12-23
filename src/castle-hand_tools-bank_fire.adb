--  Work from the room side. The free hand lifts the cover by the
--  handle while the other eases the split under its front lip.
separate (Castle.Hand_Tools)
procedure Bank_Fire (R : Rig; P : in out Pose; Dom : Side; Work : Hand_Work) is
   package CP renames Castle.Props;
   T : constant Float := Work.Progress;
   Y : constant Vec3 := Normalize (Work.Tray);
   X : constant Vec3 := Cross (Y, Up);
   Base : constant Frame := (X, Y, Up, Work.Target);
   Lid : constant Frame := CP.Hearth_Cover_At (Base, T);
   Off : constant Side := Other (Dom);
   Outward : constant Vec3 := X * (-Sign (Dom));
   Down : constant Float := Ease (T / 0.16) - Ease ((T - 0.85) / 0.15);
   Push : constant Float := Ease ((T - 0.40) / (CP.Hearth_Fed - 0.40));
   Draw_Back : constant Float := Ease ((T - CP.Hearth_Fed) / 0.13);
   Near : constant Vec3 := Base.O + Y * 0.35 + Outward * 0.20 + Up * 0.17;
   Set : constant Vec3 := Base.O + Y * CP.Hearth_Fuel_At.Y + Up * CP.Hearth_Fuel_At.Z + Outward * Fuel_Grip;
   Handle : constant Vec3 := Lid.O + Lid.Z * CP.Hearth_Handle_M - Outward * 0.055;
   Offset : constant Vec3 := P.Pelvis - Base.O;
   Lateral : constant Float := Dot (Offset, X);
   Aisle : constant Boolean := abs Lateral > 0.15;
   Axis : constant Vec3 := (if Aisle then Normalize ((Offset.X, Offset.Y, 0.0)) else Y);
   Clear : constant Vec3 := (if Aisle then Axis * 0.605 + X * (if Lateral < 0.0 then -0.12 else 0.12)
                             else Y * 0.665);
   function Mix (A, B : Vec3; U : Float) return Vec3 is (A + (B - A) * U);
begin
   --  From the side, keep the hips over the stance and tuck the
   --  near elbow against the ribs as the other reaches round the lid.
   --  The handle and final fuel position stay in the hearth frame.
   if Aisle then
      P.Heading := Heading_Of (Axis * (-1.0), P.Heading);
   end if;
   P.Pelvis := Mix (P.Pelvis, Base.O + Clear, Down);
   P.Pelvis.Z := Base.O.Z + R.Hip + (0.39 - R.Hip) * Down;
   P.Lean := 1.09 * Down;
   P.Bend := 0.25 * Down;
   P.Tilt := 0.0;
   P.Twist := 0.0;
   P.Look_Yaw := 0.0;
   P.Look_Pitch := 0.36 - 0.25 * Down;
   P.At_Palm := True;
   P.Reach := [others => True];
   P.Grip := [others => 0.0];
   for Sd in Side loop
      P.Pole_At (Sd) :=
        (if Sign (Sd) * Lateral > 0.15 then Axis * 1.25 - Up
         else X * (-Sign (Sd) * 0.95) - Up + Y * 0.32);
   end loop;
   P.Hand (Off) := Mix (P.Pelvis - Outward * 0.26 - Y * 0.20, Handle, Down);
   P.Hand (Dom) := Mix (P.Pelvis + Outward * 0.28 - Y * 0.25 + Up * (0.26 * (1.0 - Draw_Back)),
                        Mix (Near, Set, Push - Draw_Back), Down);
end Bank_Fire;
