separate (Castle.Hand_Tools)
procedure Work_Source (R : Rig; P : in out Pose; Dom : Side; Work : Hand_Work) is
   Off : constant Side := Other (Dom);
   Fw : constant Vec3 := (Cos (P.Heading), Sin (P.Heading), 0.0);
   Outward : constant Vec3 := (Fw.Y, -Fw.X, 0.0) * Sign (Dom);
   Floor : constant Float := Float'Min (P.Foot (Left).Z, P.Foot (Right).Z) - R.Ankle;
   High : constant Float := Work.Target.Z - Floor;
   T : constant Float := Work.Progress;

   procedure Stance (Low, Lean, Bend, Twist : Float) is
   begin
      P.Pelvis.Z := Floor + R.Hip - Low;
      P.Lean := Lean;
      P.Bend := Bend;
      P.Twist := Twist * Sign (Dom);
      P.Look_Yaw := -P.Twist;
      P.Look_Pitch := 0.40 - Lean * 0.32;
   end Stance;

   procedure Strike is
      --  Draw up beside the head, then drive the point down. Let it
      --  stay in the stone until Step_Fetch actually removes the block.
      Rise : constant Float :=
        (if T < 0.53 then Ease ((if Work.Amount = 0 then 0.19 + 0.81 * T / 0.53 else T / 0.53))
         elsif T < 0.88 then 1.0 - ((T - 0.53) / 0.35) ** 2
         else 0.0);
      Down : constant Float := 1.0 - Rise;
      Reach : constant Float := Dot (Work.Target - P.Pelvis, Fw);
      Long : constant Float := Ease ((Reach - 0.74) / 0.60);
      Low : constant Float := Ease ((0.85 - High) / 0.85);
      Below : constant Float := Ease (-High / 0.25);
      Pitch : constant Float := Float'Max (-1.28, Float'Min (0.54, High - 1.08 + 0.70 * (Reach - 0.72)));
      function Direction (Lift : Float) return Vec3 is
         Angle : constant Float := Pitch + (0.95 - Pitch) * Lift;
         Turn : constant Float := 0.12 + 0.48 * Lift;
      begin
         return (Fw * Cos (Turn) + Outward * Sin (Turn)) * Cos (Angle) + Up * Sin (Angle);
      end Direction;
      Axis : constant Vec3 := Direction (Rise);
      Impact : constant Vec3 := Direction (0.0);
      End_Grip : constant Vec3 := Work.Target - Impact * Castle.Props.Pick_Eye_M
        - Leading_Point (Impact) * Castle.Props.Pick_Point_M;
      Grip, Raised : Vec3;
   begin
      --  Work low with the arms between the knees at a near block.
      --  Shift the hips over the lead foot for the far edge of the rock.
      P.Pelvis := P.Pelvis + Fw * (0.14 * Long * Down);
      Stance (0.035 + Down * (0.18 * Low + (0.15 + 0.08 * Low) * Long
                              + 0.23 * Below * (1.0 - 0.45 * Long)),
              Down * (0.16 + 0.23 * Low + 0.38 * Long + 0.34 * Below),
              Down * (0.08 + 0.16 * Low), 0.12 - 0.51 * Rise);
      Raised := P.Pelvis + Outward * 0.16 + Fw * 0.28 + Up * (0.22 * R.Height);
      Grip := End_Grip + (Raised - End_Grip) * Rise;
      --  Slide the leading hand toward the butt as the arm extends.
      P.Hand (Off) := Grip;
      P.Hand (Dom) := Grip + Axis * (0.23 - 0.115 * Float'Max (Long, Below) * Down);
   end Strike;

   procedure Reap is
      --  Gather the standing stems above the cutting hand, then draw
      --  the hook through them. Keep the edge in the grass until the
      --  colony removes the tuft and credits the cut.
      Drawn : constant Float := Ease ((T - 0.16) / 0.64);
      Low : constant Float := Ease ((0.65 - High) / 0.60);
      Reach : constant Float := Dot (Work.Target - P.Pelvis, Fw);
      Far : constant Float := Ease ((Reach - 0.54) / 0.42);
      Below : constant Float := Ease ((0.125 - High) / 0.50);
      Grip : constant Frame := Hook_At ((0.0, 0.0, 0.0), P.Heading, Dom, T);
      Above : constant Vec3 := Work.Target + Up * 0.25;
   begin
      P.Pelvis := P.Pelvis + Fw * (0.14 * Far);
      Stance (0.11 + 0.23 * Low + 0.075 * Drawn + 0.24 * Below, 0.38 + 0.32 * Low + 0.15 * Far + 0.22 * Below,
              0.12 + 0.15 * Low, 0.14 - 0.31 * Drawn);
      P.Hand (Dom) := Work.Target - Sickle_Edge (Grip)
        + (Outward * 0.29 + Up * 0.24) * (1.0 - Drawn);
      P.Hand (Off) := Above - Outward * (0.045 + 0.12 * (1.0 - Ease (T / 0.32)))
        - Fw * (0.08 * Drawn);
   end Reap;

   procedure Draw is
      Down : constant Float := Depth (Work);
      Angle : constant Float := Tip (Work);
      Rest, Low : Vec3;
   begin
      Stance (Down * Float'Min (0.52, Float'Max (0.25, 0.46 - High * 0.55)),
              0.10 + 0.76 * Down, 0.28 * Down, 0.16 * Down);
      Rest := P.Pelvis + Fw * 0.20 + Outward * 0.29 - Up * 0.06;
      --  The low edge of the open rim passes just under the surface.
      --  Keep the other hand clear of the pail, braced above the knee.
      Low := Work.Target + Up * (0.08 * Cos (Angle) + 0.10 * Sin (Angle) - 0.03)
        + Fw * (0.08 * Sin (Angle) - 0.10 * Cos (Angle));
      P.Hand (Dom) := Rest + (Low - Rest) * Down;
      P.Hand (Off) := P.Pelvis + Fw * 0.25 - Outward * 0.21 - Up * 0.07;
   end Draw;
begin
   P.Reach := [others => True];
   P.Elbows := [others => 1.0];
   P.Pole_At := [others => (0.0, 0.0, 0.0)];
   P.Grip := [others => 0.0];
   P.At_Palm := True;
   if Work.Kind = Strike_Stone then
      Strike;
   elsif Work.Kind = Reap_Straw then
      Reap;
   else
      Draw;
   end if;
end Work_Source;
