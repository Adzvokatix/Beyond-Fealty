separate (Castle.Serfs)
procedure Assemble_Parcel (S : in out Serf) is
   P : Pose renames S.P;
   Bar : Frame renames S.On_Bed;
   Before : constant Pose := P;
   Height : constant Float := Bar.O.Z - S.Target.Z;
   Low : constant Float := Clamp ((1.17 - Height) / 1.01, 0.0, 1.0);
   Spread : constant Float := 0.11 + 0.065 * (1.0 - Smooth (Clamp (S.Rail_Phase / 0.66, 0.0, 1.0)));
begin
   --  Bend the knees to get both hands on the low bar. Stand up with
   --  the rising frame so the forehead stays behind the iron hooks.
   P.At_Palm := True;
   P.Heading := Heading_Of (Bar.Y, P.Heading);
   P.Pelvis := S.Target + Bar.Z * (S.R.Hip * (1.0 - 0.66 * Low)) + Bar.Y * (0.11 * Low);
   P.Lean := 0.19 + 0.44 * Low;
   P.Bend := 0.17 + 0.13 * Low;
   P.Tilt := 0.0;
   P.Twist := 0.0;
   P.Look_Pitch := 0.05 + 0.15 * Low;
   P.Look_Yaw := 0.0;
   for Sd in Side loop
      P.Hand (Sd) := Bar.O + Bar.X * (Out_Of (Sd) * Spread);
      P.Reach (Sd) := True;
      P.Elbows (Sd) := 0.8;
      P.Pole_At (Sd) := (0.0, 0.0, 0.0);
   end loop;
   Let_Go (S, Before.Pelvis);
   if S.Rail_Phase < Take_Bar then
      --  Blend the last lowering posture into the kneel. The same
      --  release handles the reverse change once the rack stands.
      P := Before;
      S.After_Load.Left := S.Rail_Phase / Take_Bar;
      Leave_Load (S, 0.0);
   end if;
end Assemble_Parcel;
