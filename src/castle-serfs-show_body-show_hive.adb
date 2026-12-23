separate (Castle.Serfs.Show_Body)
procedure Show_Hive is
   package CP renames Castle.Props;
   V : Hive_Visit renames S.Hive;
   T : constant Float := V.Phase;
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Palm : constant Vec3 := Palm_Of (F, Dom);
   Fw : constant Vec3 := (Cos (H), Sin (H), 0.0);
   Rt : constant Vec3 := Cross (Fw, Up);
   Detailed : constant Boolean := Reference_Body and then Serf_Detail and then S.Vox > 0;
begin
   case V.Action is
      when No_Hive_Work =>
         null;
      when Bind_Skep =>
         declare
            Tip : constant Vec3 := Turned (S, V.Tip);
            Axis : constant Vec3 := Normalize (Palm - Tip);
            Tail : constant Vec3 := Palm + Axis * 0.097;
         begin
            CP.Put_Stretched (CP.Keeper_Tool (CP.Straw_Rope), Tip, Tail);
            CP.Put_Stretched (CP.Keeper_Tool (CP.Straw_Rope), Tail, Tail + Axis * 0.09 - Up * 0.065);
            if Detailed then
               Grasp (Dom, Axis);
               Grasp (Off, Rt);
            end if;
         end;
      when Carry_Skep | Catch_Swarm =>
         declare
            L : constant Vec3 := Palm_Of (F, Left);
            R : constant Vec3 := Palm_Of (F, Right);
            X : constant Vec3 := Normalize (Cross (R - L, Up));
            Y : constant Vec3 := Normalize (L - R);
            Z : constant Vec3 := Cross (X, Y);
         begin
            CP.Put_Skep ((X, Y, Z, (L + R) * 0.5 - Z * 0.026));
            if Detailed then
               Both (X);
            end if;
         end;
      when Check_Comb | Cut_Comb =>
         if Detailed then
            Grasp (Off, Rt);
         end if;
         if V.Held in Smoking | Slicing then
            declare
               Z : constant Vec3 := Normalize (Turned (S, V.Tip) - Palm);
               X : constant Vec3 := Normalize (Cross (Z, Up));
               Grip : constant Frame := (X, Cross (Z, X), Z, Palm);
            begin
               if Detailed then
                  Grasp (Dom, Z);
               end if;
               if V.Held = Smoking then
                  CP.Put_In (CP.Keeper_Tool (CP.Smoke_Twist), Grip);
                  for Puff in 0 .. 3 loop
                     declare
                        Age : constant Float := T * 8.0 + Float (Puff) * 0.25;
                        U : constant Float := Age - Float'Floor (Age);
                        Width : constant Float := 0.27 + 0.28 * U;
                        Point : constant Vec3 := Grip.O + Z * 0.184 + Up * (0.32 * U)
                          - Fw * (0.071 * U) + Rt * (0.032 * Sin (Age * 8.0));
                     begin
                        CP.Put_Scaled (CP.Smoke_Bit (CP.Smoke_Shade (1.0 + 2.0 * U)),
                                       Point, H, Width, Width * 1.10, 0.0);
                     end;
                  end loop;
               else
                  CP.Put_In (CP.Keeper_Tool (CP.Comb_Knife), Grip);
               end if;
            end;
         elsif V.Held = Showing_Comb then
            declare
               A : constant Float := 1.45 * Smooth (Clamp ((T - 0.59) / 0.15, 0.0, 1.0));
               Z : constant Vec3 := Fw * Cos (A) + Up * Sin (A);
            begin
               CP.Put_In (CP.Keeper_Tool (CP.Honeycomb), (Rt, Cross (Z, Rt), Z, Palm));
               if Detailed then
                  Grasp (Dom, Rt);
               end if;
            end;
         end if;
   end case;
end Show_Hive;
