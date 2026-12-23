separate (Castle.Serfs)
procedure Move_Freight (S : in out Serf) is
   P : Pose renames S.P;
   function Ease (A, B : Float) return Float is
     (Smooth (Clamp ((S.Rail_Phase - A) / (B - A), 0.0, 1.0)));
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Fw : constant Vec3 := (Cos (P.Heading), Sin (P.Heading), 0.0);
   Rt : constant Vec3 := (Fw.Y, -Fw.X, 0.0);
   Off : constant Side := Other (S.G.Hand);
   Sign : constant Float := Out_Of (Off);
   Grounded : constant Boolean := S.Handling_Pack and then S.Board_Z < 0.0;
   Lift : constant Float := Ease (0.10, 0.56);
   Reach : constant Float := Ease (0.32, 0.60) - Ease (0.76, 0.99);
   Slide : constant Float := Ease (0.62, 0.90);
   Lower : constant Float := (if Grounded then Ease (0.55, 0.84) else Ease (0.81, 0.99));
   Both : constant Float := Ease (0.12, 0.46);
   Release : constant Float := (if S.Handling_Pack then Ease (0.94, 1.0) else Ease (0.73, 0.99));
   Low : constant Float := Clamp ((S.Target.Z + S.R.Height * 0.72 - S.Clear_Z) / 0.42, 0.0, 1.0);
   --  Sweep the forward end away from the face, keeping the middle
   --  of the log outside the shoulder as it turns across the chest.
   Angle : constant Float := 0.5 * Pi * Lift;
   Axis : constant Vec3 := Fw * Cos (Angle) - Rt * (Sign * Sin (Angle));
   Outward : constant Vec3 := Rt * (Sign * Cos (Angle)) + Fw * Sin (Angle);
   Bed : Frame renames S.On_Bed;
   Shoulder, Base, Front : Vec3;
   Parcel : constant Boolean := S.Grip_Half = Castle.Props.Sack_Half_M;
   --  Sweep the parcel's broad side outside the cheek before turning
   --  the short end over the board. Keep the original shoulder seat.
   Swing : constant Float :=
     (if Parcel then 0.043 * Sin (Pi * Lift) + 0.022 * Lift
      elsif S.Handling_Pack then 0.06 * Sin (Pi * Lift) else 0.0);
   On_Rail : constant Float := (if S.Handling_Pack then 0.45 else 0.395 + 0.075 * Low);
begin
   P.At_Palm := True;
   P.Lean := 0.025 + 0.08 * Reach * Low;
   P.Bend := 0.025 * Reach * Low;
   P.Twist := 0.12 * Sign * Sin (Pi * Lift);
   P.Look_Pitch := 0.03 + 0.11 * Lift * Low;
   P.Look_Yaw := 0.0;
   P.Pelvis.Z := P.Pelvis.Z - 0.17 * Reach * Low;
   if Grounded then
      --  Bend the knees while turning. Only lean over the bundle
      --  once the high edge has passed beneath the chin.
      P.Lean := 0.025 + 0.51 * Ease (0.70, 0.98);
      P.Bend := 0.14 * Ease (0.76, 0.98);
      P.Look_Pitch := 0.21 * Ease (0.40, 0.90);
      P.Pelvis.Z := P.Pelvis.Z + 0.17 * Reach * Low - 0.29 * Lift - 0.12 * Slide;
   end if;
   Shoulder := Shoulder_Base (S, Chest_Frame (S.R, P), S.Grip_Half);
   Front := Flat (Shoulder - P.Pelvis);
   Base := P.Pelvis + Outward * ((1.0 - Lift) * Dot (Front, Rt) * Sign + Lift * On_Rail + Swing)
     + Fw * (Dot (Front, Fw) * (1.0 - Lift));
   Base.Z := Shoulder.Z + (S.Clear_Z + 0.020 - Shoulder.Z) * Lift + 0.12 * Sin (Pi * Lift);
   --  A high bundle leaves the hands with an upward push. Keep
   --  both palms in reach until release, even on the low side of a
   --  step. The piece rises clear before crossing the first stack.
   declare
      Chest_F : constant Frame := Chest_Frame (S.R, P);
      Span : constant Float := (S.R.Upper_Arm + S.R.Forearm + Px) * 0.96;
      Top : Float := Base.Z;
   begin
      for Sd in Side loop
         declare
            J : constant Vec3 := S.R.Joint (Upper_Of (Sd));
            Root : constant Vec3 := Chest_F.O + Chest_F.X * J.X + Chest_F.Y * J.Y + Chest_F.Z * J.Z;
            Goal : constant Vec3 := Base + Axis * (if Sd = Off then -0.19 else 0.19);
            D : constant Vec3 := Flat (Goal - Root);
         begin
            Top := Float'Min (Top, Root.Z + Sqrt (Float'Max (0.0, Span ** 2 - Dot (D, D))) + Px);
         end;
      end loop;
      Base.Z := Base.Z + (Top - Base.Z) * Both * (1.0 - Ease (0.55, 0.65));
   end;
   --  The forward end can already be over the board when the
   --  worker stands a step downhill, before turning the log across.
   Base.Z := Float'Max (Base.Z, S.Board_Z + 0.02);
   declare
      --  Keep the near end under the palms, then push the piece
      --  across the rail and let it settle in its actual stack.
      Dir : constant Vec3 := (if Dot (Axis, Bed.X) < 0.0 then Bed.X * (-1.0) else Bed.X);
      Along : constant Vec3 := Normalize (Axis + (Dir - Axis) * Slide);
      To_Bed : constant Vec3 := Bed.O - Base;
      Roll : constant Float :=
        (if S.Grip_Half = Castle.Props.Log_Half_M and then abs Dot (Axis, Bed.X) > 0.9
         then -2.0 * Pi * Float'Rounding (Dot (To_Bed, Cross (Up, Along)) / (2.0 * Pi * S.Grip_Half)) * Slide
         else 0.0);
      Y : constant Vec3 := Cross (Up, Along) * Cos (Roll) + Up * Sin (Roll);
      Z : constant Vec3 := Cross (Along, Y);
      Size : constant Float := Bed.Z.Z;
      Width : constant Float :=
        (if S.Grip_Half = Castle.Props.Sheaf_Half_M then Size * (1.0 - 0.10 * Slide)
         elsif Parcel then 1.0 - (1.0 - Castle.Props.Packed_Width) * Slide
         else 1.0);
      Grip : constant Vec3 := Base + Flat (To_Bed) * (0.18 * Slide);
   begin
      S.Bundle := (Along, Y * Width, Z * Size, Base + Flat (To_Bed) * Slide + Up * (To_Bed.Z * Lower)
                   + (Up - Z) * (S.Grip_Half * Size));
      for Sd in Side loop
         declare
            Rest : constant Vec3 := P.Pelvis + Rt * (Out_Of (Sd) * 0.28) + Fw * 0.23 + Up * 0.03;
            Hold : constant Float := (if Sd = Off then 1.0 - Release else Both * (1.0 - Release));
            Offset : constant Float := (if Sd = Off then 0.18 - 0.37 * Both else 0.19);
            --  Keep reaching for the ties until the roll is resting.
            Palm : constant Vec3 :=
              (if S.Handling_Pack then S.Bundle.O + Axis * Offset - Up * Px
               else Grip + Axis * Offset - Up * Px);
         begin
            P.Reach (Sd) := True;
            P.Elbows (Sd) := 0.9;
            P.Pole_At (Sd) := (0.0, 0.0, 0.0);
            P.Hand (Sd) := Rest + (Palm - Rest) * Hold;
         end;
      end loop;
   end;
end Move_Freight;
