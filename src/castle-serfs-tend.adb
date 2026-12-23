--  The keeper's work follows the colony's progress. Keep feet on the
--  walker's real footing while aiming both palms at the straw.
separate (Castle.Serfs)
procedure Tend (S : in out Serf) is
   package CP renames Castle.Props;
   P : Pose renames S.P;
   V : Hive_Visit renames S.Hive;
   T : constant Float := V.Phase;
   Dom : constant Side := S.G.Hand;
   Off : constant Side := Other (Dom);
   Angle : constant Float :=
     (if V.Action = Carry_Skep then P.Heading else Heading_Of (V.Base - S.Target, P.Heading));
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Fw : constant Vec3 := (Cos (Angle), Sin (Angle), 0.0);
   Rt : constant Vec3 := Cross (Fw, Up);
   Outward : constant Vec3 := Rt * Out_Of (Dom);
   Radius : constant Float := CP.Skep_Radius_M;
   function Rise (A, B : Float) return Float is (Smooth (Clamp ((T - A) / (B - A), 0.0, 1.0)));
   function Mix (A, B : Vec3; U : Float) return Vec3 is (A + (B - A) * U);
begin
   V.Held := Free_Hand;
   P.At_Palm := True;
   P.Reach := [others => True];
   P.Grip := [others => 0.0];
   for Sd in Side loop
      P.Pole_At (Sd) := Rt * (Out_Of (Sd) * 0.92) - Up - Fw * 0.32;
   end loop;
   if V.Action /= Carry_Skep then
      P.Twist := 0.0;
      P.Tilt := 0.0;
      P.Bend := 0.0;
      P.Look_Yaw := 0.0;
   end if;

   case V.Action is
      when No_Hive_Work =>
         null;
      when Bind_Skep =>
         --  The unfinished basket turns on the board as the new course
         --  grows. Brace it with the off hand and pull the next twist of
         --  straw across the near lip, dipping and tightening on each pass.
         declare
            A : constant Float := 2.0 * Pi * T * 22.0;
            Pull : constant Float := 0.5 - 0.5 * Cos (A);
            Top : constant Float := CP.Skep_Top (T);
            R : constant Float := CP.Skep_Radius (T);
            Below : constant Float := CP.Skep_Radius (T - 0.09);
            Low : constant Float := Clamp ((S.R.Height - 1.24 - Top) * 1.8, 0.0, 1.0);
         begin
            P.Pelvis := P.Pelvis + Fw * 0.052 - Up * (0.012 + 0.10 * Low);
            P.Lean := 0.18 + 0.18 * Low + 0.04 * Pull;
            P.Bend := 0.07 * Low;
            P.Look_Pitch := 0.05 + 0.20 * Low;
            P.Look_Yaw := -Out_Of (Dom) * (0.04 + 0.10 * Pull);
            V.Tip := V.Base - Fw * R + Up * Top;
            P.Hand (Off) := V.Base - Fw * (Below * 0.88 + 0.032) - Outward * (Below * 0.51)
              + Up * Float'Max (0.06, Top - 0.045);
            P.Hand (Dom) := V.Tip + Outward * (0.069 + 0.126 * Pull)
              - Fw * (0.048 + 0.035 * Pull) + Up * (0.053 + 0.043 * Sin (A));
         end;
      when Carry_Skep | Catch_Swarm =>
         --  Mouth up, supported at both sides of the first course. Lift
         --  it under the branch, give the rim two short shakes and settle.
         declare
            Lift : constant Float :=
              (if V.Action = Carry_Skep then 0.0 else Rise (0.06, 0.43) - Rise (0.71, 0.96));
            Shake : constant Float := (Rise (0.40, 0.47) - Rise (0.63, 0.70)) * Sin (T * 16.0 * Pi);
            Centre : Vec3;
         begin
            P.Lean := 0.055 + 0.04 * Lift;
            P.Bend := 0.0;
            P.Look_Pitch := 0.11 - 0.29 * Lift;
            Centre := P.Pelvis + Fw * 0.46 + Up * (S.R.Joint (Chest).Z + S.R.Joint (Upper_Arm_L).Z - 0.135);
            if V.Action = Catch_Swarm then
               Centre := Mix (Centre, V.Base - Up * 0.137, Lift) + Fw * (0.019 * Shake);
            end if;
            for Sd in Side loop
               P.Hand (Sd) := Centre + (Rt * 0.271 + Up * (0.02 * Shake)) * Out_Of (Sd);
            end loop;
         end;
      when Check_Comb | Cut_Comb =>
         --  Hinge on the back course. Smoke the entrance before tipping
         --  the skep. One hand supports the front edge throughout the cut.
         declare
            A : constant Float := Hive_Tilt (V.Action, T);
            X : constant Vec3 := Up * Sin (A) - Fw * Cos (A);
            Z : constant Vec3 := Up * Cos (A) + Fw * Sin (A);
            Pivot : constant Vec3 := V.Base + Fw * Radius;
            Mouth : constant Vec3 := Pivot + X * (2.0 * Radius);
            Low : constant Float := Clamp ((S.R.Height - 1.29 - (Mouth.Z - V.Base.Z)) * 2.1, 0.0, 1.0);
            Lift : constant Float := (if V.Action = Cut_Comb then Rise (0.55, 0.75) else 0.0);
            Rest, Grip : Vec3;
         begin
            P.Pelvis := P.Pelvis - Up * (0.012 + 0.18 * Low) + Fw * 0.048;
            P.Lean := 0.20 + 0.17 * Low - Lift * 0.13;
            P.Look_Pitch := 0.25 + 0.12 * Low - Lift * 0.09;
            P.Look_Yaw := -Out_Of (Dom) * (0.07 + Lift * 0.32);
            Rest := P.Pelvis + Outward * 0.30 + Fw * 0.15 + Up * 0.11;
            P.Hand (Off) := Pivot + X * (1.90 * Radius) + Z * 0.063 - Outward * 0.14;
            if V.Action = Cut_Comb and then T < 0.20 then
               V.Held := Smoking;
               V.Tip := Mouth - Fw * 0.052 + Up * 0.069 + Outward * (0.045 * Sin (T * 18.0 * Pi));
               Grip := V.Tip + Outward * 0.135 - Fw * 0.112 + Up * 0.052;
               P.Hand (Dom) := Mix (Grip, Rest, Rise (0.13, 0.20));
            elsif V.Action = Cut_Comb and then T < 0.54 then
               V.Held := (if T < 0.23 then Free_Hand else Slicing);
               V.Tip := Mouth + Fw * 0.109 - Up * 0.119 + Outward * (0.056 * Sin (T * 24.0 * Pi));
               Grip := V.Tip + Outward * 0.109 - Fw * 0.20;
               P.Hand (Dom) := Mix (Rest, Grip, Rise (0.23, 0.41) - Rise (0.49, 0.54));
            else
               Grip := Mouth + Outward * 0.084 - Fw * 0.05 - Up * 0.094;
               if V.Action = Cut_Comb then
                  --  Draw the cleared piece out sideways before raising it.
                  V.Held := (if T >= 0.59 then Showing_Comb else Free_Hand);
                  P.Hand (Dom) := Mix (Rest, Grip, Rise (0.54, 0.59));
                  P.Hand (Dom) := Mix (P.Hand (Dom), P.Pelvis + Fw * 0.363 + Outward * 0.31
                    + Up * (0.38 - 0.23 * Rise (0.88, 1.0)), Lift);
               else
                  --  Steady the newly housed swarm with both hands,
                  --  then check the entrance before settling it.
                  P.Hand (Dom) := Mix (P.Hand (Off) + Outward * 0.28,
                    Grip + Outward * (0.046 * Sin (T * 15.0 * Pi)), Rise (0.25, 0.46) - Rise (0.64, 0.78));
               end if;
            end if;
         end;
   end case;
end Tend;
