separate (Castle.Serfs)
procedure Fit_Rack (S : in out Serf) is
   P : Pose renames S.P;
   R : Frame renames S.On_Bed;
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Fw : constant Vec3 := (Cos (P.Heading), Sin (P.Heading), 0.0);
   Rt : constant Vec3 := (Fw.Y, -Fw.X, 0.0);
   T : constant Float := S.Rail_Phase;
   function Ease (A, B : Float) return Float is
     (Smooth (Clamp ((T - A) / (B - A), 0.0, 1.0)));
   --  Kneel over the two halves and work the joint. Take the low
   --  rail as the rack tilts, then steady the top before letting go.
   Down : constant Float := Ease (0.06, 0.38);
   Fit : constant Float := Ease (0.50, 0.64);
   Reach : constant Float := Ease (0.0, 0.08);
   Middle : constant Vec3 := R.O + R.X * Clamp (Dot (S.Target - R.O, R.X), -0.86, 0.86);
   High : constant Float := 1.0 - Ease (0.10, 0.24);
   --  Approaching the back of the rack reverses the order of
   --  the hands as well as the face of the rail they can touch.
   Across : constant Float := (if Dot (Rt, R.X) < 0.0 then -1.0 else 1.0);
   Rail : constant Vec3 := Middle + R.Z * (0.32 + 0.555 * High) - R.Y * (Across * 0.065);
   Join : constant Vec3 := Middle + Cross (Up, R.X) * 0.015;
begin
   P.At_Palm := True;
   P.Pelvis.Z := P.Pelvis.Z - 0.41 * Down;
   P.Lean := 0.31 + 0.59 * Down;
   P.Bend := 0.06 + 0.26 * Down;
   P.Twist := 0.07 * Fit * Sin (10.0 * Pi * T);
   P.Look_Pitch := 0.18 + 0.24 * Down;
   P.Look_Yaw := 0.0;
   for Sd in Side loop
      declare
         Side_M : constant Float := Out_Of (Sd) * 0.19;
         Rest : constant Vec3 := P.Pelvis + Rt * Side_M + Fw * 0.16;
         Peg : constant Vec3 := Join + Up * (if Sd = S.G.Hand then 0.10 * Sin (10.0 * Pi * T) ** 2 else 0.0);
         Grip : constant Vec3 := Rail + (Peg - Rail) * Fit + R.X * (Across * Side_M);
      begin
         P.Reach (Sd) := True;
         P.Hand (Sd) := Rest + (Grip - Rest) * Reach;
         P.Elbows (Sd) := 0.8;
         P.Pole_At (Sd) := (0.0, 0.0, 0.0);
      end;
   end loop;
end Fit_Rack;
