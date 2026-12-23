separate (Castle.Serfs)
procedure Dig_Pose (S : in out Serf) is
   R : Rig renames S.R;
   Dom : constant Side := S.G.Hand;
   Off : constant Side := Other (Dom);
   Sign : constant Float := Out_Of (Dom);
   Fw : constant Vec3 := (Cos (S.P.Heading), Sin (S.P.Heading), 0.0);
   Outward : constant Vec3 := (Fw.Y, -Fw.X, 0.0) * Sign;
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Clearing : constant Boolean := S.Muck_Stall >= 0.0;
   Hauling : constant Boolean := S.Dressing = Lift_Bedding;
   Tipping : constant Boolean := S.Dressing = Tip_Heap;
   Spreading : constant Boolean := S.Dressing = Cast_Muck;
   T : constant Float := (if Clearing then S.Muck_Stall
                          elsif S.Dig_Phase >= 0.0 then S.Dig_Phase
                          else S.Clock / Dig_Period - Float'Floor (S.Clock / Dig_Period));
   Base : constant Vec3 := Flat (S3.Value (S.Root)) + Up * S.Ground;
   Reach : constant Float := Clamp (Dot (S.Spot - Base, Fw), Dig_Reach, Dig_Reach_Most);
   --  Sample the ground where the iron enters, to the working side
   --  of the body. A patch centre can be well beyond the worker.
   At_Edge : constant Vec3 := Base + Fw * Reach + Outward * Dig_Aside;
   Hill : constant Float := (if Clearing or else S.Dressing in Carry_Muck | Tip_Heap then 0.0
                             elsif S.Dressing = Recover_Muck then Clamp (S.Spot.Z - S.Ground, -Dig_Rise, Dig_Rise)
                             else Clamp (Ground_At (At_Edge.X, At_Edge.Y, S.Ground) - S.Ground, -Dig_Rise, Dig_Rise));

   procedure Stroke (Phase : Float; P : in out Pose; Blade : out Frame) is
      function Ease (A, B : Float) return Float is (Smooth (Clamp ((Phase - A) / (B - A), 0.0, 1.0)));
      --  Bring the load across the waist. The final lift and the
      --  first stroke in the field share the walking grip.
      Held : constant Float :=
        (case S.Dressing is
            when No_Dressing => 0.0,
            when Fill_Spade | Recover_Muck => Ease (0.32, 0.82),
            when Lift_Bedding => Ease (0.42, 0.86),
            when Carry_Muck | Tip_Heap => 1.0,
            when Cast_Muck => 1.0 - Ease (0.04, 0.47));
      Flick : constant Float := (if Spreading then Ease (0.43, 0.73) - Ease (0.78, 1.0) else 0.0);
      --  Bring the blade up above the rim before turning in to the heap.
      Rise : constant Float := (if Tipping then Ease (0.03, 0.38) else 0.0);
      Tip : constant Float := (if Tipping then Ease (0.44, 0.82) else 0.0);
      Retreat : constant Float := (if Tipping then Ease (0.78, 1.0) else 0.0);
      --  Push through the mat along the boards. Only a sweep that
      --  ends here lowers the worn straw at the side of the stall.
      Back : constant Float := (if Hauling then 0.0 else Ease ((if Clearing then 0.83 else 0.76), 1.0));
      Slide : constant Float := Ease (0.17, 0.37) - Back;
      --  Arc the handle round the knees on the way back to centre.
      Arc : constant Float := (if Clearing then Sin (Pi * Back) else 0.0);
      Lift : constant Float := (if Hauling then Ease (0.38, 0.55)
                                elsif Clearing then Ease (0.38, 0.55) - Ease (0.59, 0.72)
                                else Ease (0.32, 0.60) - Back);
      Press : constant Float := (if Clearing then Ease (0.0, 0.18) - Lift - Back
                                 else Ease (0.0, 0.28) - Ease (0.32, 0.58));
      Cast : constant Float := (if Hauling then 0.0 elsif Clearing then Ease (0.45, 0.70) else Ease (0.55, 0.76)) - Back;
      Edge : Vec3 :=
        (if Spreading then At_Edge + Fw * (0.28 * Flick - 0.10) + Outward * (0.18 + 0.11 * Flick)
           + Up * (Hill + 0.20 + 0.11 * Flick)
         elsif Clearing then Base + Fw * (Reach - 0.14 + 0.28 * Slide - 0.38 * Cast + 0.22 * Arc)
           + Outward * (0.15 + 0.08 * Slide + 0.59 * Cast)
           + Up * (0.02 + 0.18 * (1.0 - Press) + 0.24 * Lift)
         else At_Edge + Up * (Hill + 0.13 - 0.20 * Press + 0.22 * Lift + 0.22 * Cast)
           + Fw * (0.02 * Press - 0.04 * Lift + 0.10 * Cast) + Outward * (0.07 * Lift + 0.49 * Cast));
      Far : constant Float := (Reach - Dig_Reach) / (Dig_Reach_Most - Dig_Reach);
      Low : constant Float := (if Clearing then 0.08 + 0.14 * Press
                               else Clamp (0.075 + 0.085 * Press - 0.04 * Lift - 0.58 * Hill, 0.01, 0.39));
      Chest_At : Frame;
      function Shoulder (Sd : Side) return Vec3 is
         J : constant Vec3 := R.Joint (Upper_Of (Sd));
      begin
         return Chest_At.O + Chest_At.X * J.X + Chest_At.Y * J.Y + Chest_At.Z * J.Z;
      end Shoulder;
      Span : constant Float := Grip_Reach * (R.Upper_Arm + R.Forearm + Px);
      Bar : constant Float := Castle.Props.Shovel_Bar_M;
      Hip : constant Vec3 := (if Tipping then P.Pelvis + (Base + Up * (R.Hip - 0.05) - P.Pelvis) * Rise
                              else P.Pelvis);
   begin
      --  Bend the knees under the downstroke, then open the shoulders
      --  towards the throw. Keep the T grip below and ahead of the chin.
      P.Pelvis := Base + Up * (R.Hip - Low) + Fw * (0.075 * Far);
      P.Lean := Clamp (0.225 + (if Clearing then 0.02 else 0.09) * Press
                         + 0.095 * Far - 0.12 * Lift - 0.28 * Hill, 0.05, 0.65);
      P.Bend := 0.13 + 0.09 * Press;
      P.Twist := -Sign * (0.10 + (if Clearing then 0.79 else 0.46) * Cast);
      P.Tilt := 0.0;
      P.Look_Pitch := 0.33 - 0.15 * Lift;
      P.Look_Yaw := -P.Twist * 0.65;
      if Held > 0.0 then
         --  The walking stepper keeps its own sway and height over
         --  rising ground. Neither planting nor lifting moves a foot.
         P.Pelvis := P.Pelvis + (Hip - P.Pelvis) * Held;
         P.Lean := P.Lean + (0.12 - P.Lean) * Held;
         P.Bend := P.Bend + (0.06 - P.Bend) * Held;
         P.Twist := P.Twist + (-Sign * 0.12 - P.Twist) * Held;
         P.Look_Pitch := P.Look_Pitch + (0.13 - P.Look_Pitch) * Held;
         if Tipping then
            P.Lean := P.Lean + 0.11 * (Tip - Retreat);
            P.Twist := P.Twist + Sign * (0.17 * Tip - 0.13 * Rise);
            P.Look_Pitch := P.Look_Pitch + 0.18 * Tip;
         end if;
         P.Look_Yaw := -P.Twist * 0.65;
      end if;
      Chest_At := Chest_Frame (R, P);
      declare
         Guide : constant Vec3 :=
           (if Spreading then P.Pelvis + Fw * (0.34 + 0.13 * Flick) - Outward * 0.13 + Up * 0.10
            elsif Clearing then P.Pelvis + Fw * (0.54 - 0.08 * Cast + 0.12 * Arc)
              + Outward * (-0.08 + 0.40 * Cast) + Up * (0.13 - 0.08 * Lift)
            else P.Pelvis + Fw * (0.51 + 0.045 * Far - 0.12 * Lift)
              + Outward * (-0.13 + 0.16 * Cast + 0.04 * Hill) + Up * (0.17 - 0.17 * Lift));
         Axis : Vec3 := Normalize (Guide - Edge);
         Grip : Vec3;
         A : constant Vec3 := Shoulder (Off);
         B : constant Vec3 := Shoulder (Dom);
         Gap : Float;
      begin
         if S.Dressing = Recover_Muck and then Press > 0.0 then
            --  Aim the face of the blade under a single dropped clod.
            --  Its centre is the target, unlike a dig into a broad bank.
            declare
               Way : constant Vec3 := Normalize (Guide - S.Spot);
               Rest : constant Vec3 := On_Blade (Spade_At ((0.0, 0.0, 0.0), Way)).O;
            begin
               Axis := Normalize (Axis + (Way - Axis) * Press);
               Edge := Edge + (S.Spot - Rest - Edge) * Press;
            end;
         end if;
         if Held > 0.0 then
            declare
               Level : Vec3 := Normalize (Up * 0.25 - Fw * 0.64 - Outward * 0.72);
               Crutch : Vec3 := Hip + Fw * 0.30 - Outward * 0.16 + Up * 0.21;
            begin
               if Tipping then
                  declare
                     High : constant Float := Clamp (S.Spot.Z - S.Ground, 0.0, 1.0);
                  begin
                     Level := Normalize (Up * (0.25 - (0.11 + 0.16 * High) * Rise + 0.20 * Retreat)
                                         - Fw * (0.64 + 0.10 * Tip - 0.22 * Retreat)
                                         - Outward * (0.72 - 0.18 * Tip + 0.30 * Retreat));
                     Crutch := Crutch + Fw * (0.11 * Tip - 0.05 * Rise - 0.16 * Retreat)
                       - Outward * (0.12 * Tip - 0.10 * Retreat) + Up * (0.08 * Rise - 0.10 * Retreat);
                  end;
               end if;
               Axis := Normalize (Axis + (Level - Axis) * Held);
               Edge := Edge + (Crutch - Level * Bar - Edge) * Held;
            end;
         end if;
         Grip := Edge + Axis * Bar;
         if Len (Grip - A) > Span then
            Grip := A + Normalize (Grip - A) * Span;
            Axis := Normalize (Grip - Edge);
            Grip := Edge + Axis * Bar;
         end if;
         --  Let the lower hand slide up the wood at the bottom of the
         --  stroke. Keep both wrists on one rigid handle at full stretch.
         declare
            D : constant Vec3 := Grip - B;
            Along : constant Float := Dot (Axis, D);
            Disc : constant Float := Along ** 2 + Span ** 2 - Dot (D, D);
         begin
            Gap := Clamp (Along + Sqrt (Float'Max (0.0, Disc)), Dig_Apart_Least, Bar - Dig_Low);
         end;
         if Len (Grip - Axis * Gap - B) > Span then
            Grip := B + Normalize (Grip - Axis * Gap - B) * Span + Axis * Gap;
         end if;
         if Len (Grip - A) > Span then
            Grip := A + Normalize (Grip - A) * Span;
         end if;
         P.At_Palm := True;
         P.Reach := [others => True];
         P.Grip := [others => 0.0];
         P.Elbows := [others => 1.0];
         P.Pole_At := [others => (0.0, 0.0, 0.0)];
         P.Hand (Off) := Grip;
         P.Hand (Dom) := Grip - Axis * Gap;
         Blade := Spade_At (Grip - Axis * Bar, Axis);
      end;
   end Stroke;

   Cast_Off : constant Float := (if Tipping then Heap_Release elsif Spreading then Muck_Release else 0.67);
   Tool : Frame;
begin
   Stroke (T, S.P, Tool);
   S.Dig_Dir := Tool.Z;
   S.Has_Soil := (if Spreading or else Tipping then T > Cast_Off
                  else S.Dressing = No_Dressing and then not Clearing and then T >= 0.28);
   if S.Has_Soil then
      --  Reconstruct the release from the work clock. No earlier
      --  frame is required when the player opens a save mid-throw.
      if T > Cast_Off then
         declare
            Release : Pose := S.P;
         begin
            Stroke (Cast_Off, Release, Tool);
         end;
      end if;
      if Spreading or else Tipping then
         S.Soil := On_Blade (Tool);
      else
         S.Soil := Tool;
         S.Soil.O := Tool.O + Tool.Y * 0.059 + Tool.Z * 0.13;
      end if;
      if Tipping then
         --  The short toss ends on the crown, even on a stepped pen.
         --  At a normal work rate its flight takes 0.46 seconds.
         declare
            U : constant Float := (T - Cast_Off) / (1.0 - Cast_Off);
         begin
            S.Soil.O := S.Soil.O + (S.Spot - S.Soil.O) * U + Up * (4.905 * 0.46 ** 2 * U * (1.0 - U));
            S.Soil.Y := Rotate (S.Soil.Y, S.Soil.X, -U * Arcsin (Clamp (S.Soil.Y.Z, -1.0, 1.0)));
            S.Soil.Z := Cross (S.Soil.X, S.Soil.Y);
         end;
      elsif T > Cast_Off then
         declare
            Seconds : constant Float := (T - Cast_Off) * Dig_Period;
            O : Vec3 renames S.Soil.O;
         begin
            if Spreading then
               --  Throw into the furrow ahead, clear of the next row.
               O := O + (Fw * 0.96 + Outward * 0.23) * Seconds + Up * (0.48 * Seconds - 4.905 * Seconds ** 2);
            else
               O := O + (Outward * 1.25 + Fw * 0.23) * Seconds
                 + Up * (0.84 * Seconds - 4.905 * Seconds ** 2);
            end if;
            S.Soil.Y := Rotate (S.Soil.Y, S.Soil.X, -4.0 * Seconds);
            S.Soil.Z := Cross (S.Soil.X, S.Soil.Y);
            S.Has_Soil := O.Z > Ground_At (O.X, O.Y, S.Ground);
         end;
      end if;
   end if;
end Dig_Pose;
