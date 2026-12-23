separate (Castle.Serfs)
procedure Chop_Pose (S : in out Serf) is
   P : Pose renames S.P;
   R : Rig renames S.R;
   Dom : constant Side := S.G.Hand;
   Off : constant Side := Other (Dom);
   Sign : constant Float := Out_Of (Dom);
   Stump : constant Boolean := S.Cutting.Kind = CW.Cut_Stump;
   Ph : constant Float := S.Cutting.Progress;
   --  Ease the axe back, accelerate into the cut and hold through
   --  contact. Both the turn and the two grips use this same phase.
   Rise : constant Float :=
     (if Ph < Axe_Wound then Smooth (Ph / Axe_Wound)
      elsif Ph < Axe_Contact then 1.0 - ((Ph - Axe_Wound) / (Axe_Contact - Axe_Wound)) ** 2
      else 0.0);
   Weight : constant Float := Smooth (Clamp (S1.Value (S.Work_W), 0.0, 1.0));
   Mark : constant Vec3 := S.Cutting.Mark;
   Fw : constant Vec3 := (Cos (P.Heading), Sin (P.Heading), 0.0);
   Outward : constant Vec3 := (Fw.Y * Sign, -Fw.X * Sign, 0.0);
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   function Direction (Lift : Float) return Vec3 is
      Turn : constant Float := (if Stump then 0.14 + 0.72 * Lift else 0.53 + 1.51 * Lift);
      Pitch : constant Float := (if Stump then -0.70 + 1.43 * Lift else -0.22 + 0.49 * Lift);
   begin
      return (Fw * Cos (Turn) + Outward * Sin (Turn)) * Cos (Pitch) + Up * Sin (Pitch);
   end Direction;
   --  Work back from the cutting edge to the palm at the butt.
   At_Hit : constant Vec3 := Direction (0.0);
   Hit : constant Vec3 := Mark - At_Hit * (Castle.Props.Axe_Head_M - Px)
     - Axe_Face (At_Hit, Dom, S.Cutting.Kind) * Castle.Props.Axe_Bit_M;
   Haft : constant Vec3 := Direction (Rise);
   --  The stump can be level with the cutter's boots or stand proud
   --  of them. A high stump calls for less of a crouch.
   Low : constant Float :=
     (if Stump then 0.11 + (1.0 - Rise) * Clamp (0.25 - (Mark.Z - S.Target.Z), 0.04, 0.33)
      else 0.055 - 0.025 * Rise);
   Chest_At : Frame;
   function Shoulder (Sd : Side) return Vec3 is
      J : constant Vec3 := R.Joint (Upper_Of (Sd));
   begin
      return Chest_At.O + Chest_At.X * J.X + Chest_At.Y * J.Y + Chest_At.Z * J.Z;
   end Shoulder;
   Span : constant Float := Grip_Reach * (R.Upper_Arm + R.Forearm + Px);
   function In_Reach (From, To : Vec3) return Vec3 is
      D : constant Vec3 := To - From;
   begin
      return (if Dot (D, D) <= Span ** 2 then To else From + Normalize (D) * Span);
   end In_Reach;
begin
   --  A low lateral stroke at a standing tree. Sink at the knees and
   --  turn the edge down when taking out a stump. Boots stay planted.
   P.Pelvis.Z := P.Pelvis.Z + Weight * (S.Target.Z + R.Hip - Low - P.Pelvis.Z);
   P.Lean := P.Lean + Weight * ((if Stump then 0.45 else 0.14) * (1.0 - Rise) - P.Lean);
   P.Bend := P.Bend + Weight * ((if Stump then 0.33 else 0.12) * (1.0 - Rise) - P.Bend);
   P.Twist := P.Twist + Weight * (Sign * (Chop_Follow - (Chop_Follow + Chop_Turn) * Rise) - P.Twist);
   P.Look_Yaw := -P.Twist;
   P.Look_Pitch := (if Stump then 0.39 else Chop_Look);
   Chest_At := Chest_Frame (R, P);
   declare
      Back : constant Vec3 := P.Pelvis + Outward * (0.17 * R.Height)
        + Fw * (0.09 * R.Height) + Up * (0.22 * R.Height);
      Grip : Vec3 := Hit + (Back - Hit) * Rise + Outward * (0.085 * Sin (Pi * Rise));
      Apart : Float := Grip_Apart;
   begin
      --  Slide the leading hand down the haft before moving the whole
      --  tool. At the limits of reach both palms stay on one line.
      Grip := In_Reach (Shoulder (Off), Grip);
      declare
         D : constant Vec3 := Grip - Shoulder (Dom);
         B : constant Float := Dot (Haft, D);
      begin
         Apart := Clamp (Sqrt (Float'Max (0.0, B * B + Span * Span - Dot (D, D))) - B, Grip_Least, Grip_Apart);
      end;
      Grip := In_Reach (Shoulder (Dom), Grip + Haft * Apart) - Haft * Apart;
      P.At_Palm := True;
      P.Reach := [others => True];
      P.Grip := [others => 0.0];
      P.Elbows := [others => 1.0];
      P.Pole_At := [others => (0.0, 0.0, 0.0)];
      P.Hand (Off) := Grip;
      P.Hand (Dom) := Grip + Haft * Apart;
   end;
end Chop_Pose;
