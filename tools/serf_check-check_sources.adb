separate (Serf_Check)
procedure Check_Sources is
   package CS renames Castle.Serfs;
   package CF renames Castle.Figures;
   package EQ renames Castle.Equipment;
   package HT renames Castle.Hand_Tools;
   use type EQ.Action;
   function Ground (Bx, By, Bz : Integer) return Boolean is
      pragma Unreferenced (Bx, By);
   begin
      return Bz < 40;
   end Ground;
   function Length (V : Vec3) return Float is (Sqrt (Dot (V, V)));
   Hand : constant array (Side) of Bone := [Hand_L, Hand_R];
   --  Measure the last iron point and the upper edge of the forward
   --  stave in the submitted model as well as the hand pose.
   function Drawn_Point (Stone : Boolean) return Vec3 is
      B : CF.GPU_Box renames CF.Boxes (if Stone then 3 else 8);
      Axis : CF.GPU_Bone renames CF.Bones (Natural (B.Bone_Index));
      O : constant Vec3 := (Float (Axis.Ox), Float (Axis.Oy), Float (Axis.Oz));
      Y : constant Vec3 := (Float (Axis.Yx), Float (Axis.Yy), Float (Axis.Yz));
      Z : constant Vec3 := (Float (Axis.Zx), Float (Axis.Zy), Float (Axis.Zz));
   begin
      return O + Y * (Px * (Float (B.Ly) + Float (B.Sy)))
        + Z * (Px * (Float (B.Lz) + Float (B.Sz) * (if Stone then 0.5 else 1.0)));
   end Drawn_Point;
   P : constant Vec3 := (1222.0, 1050.0, 10.0);
   Eye : constant Vec3 := P + (1.0, 2.0, 3.0);
   Jobs : array (1 .. 24) of EQ.Hand_Work;
   --  Near and far targets by layer, sampled over 41 days on seed 1.
   type Measures is array (1 .. 12) of Float;
   High : constant Measures := [-0.25, 0.0, 0.25, 0.5, 0.75, -0.25, 0.0, 0.25, 0.5, 0.75, 0.25, 0.5];
   Away : constant Measures := [0.45, 0.22, 0.22, 0.48, 1.03, 1.06, 1.18, 1.29, 1.36, 1.23, 0.72, 0.88];
begin
   CS.Set_Ground_Source (Ground'Unrestricted_Access);
   for Kind in EQ.Strike_Stone .. EQ.Dip_Bucket loop
      declare
         Stone : constant Boolean := Kind = EQ.Strike_Stone;
         Tool : constant EQ.Tool := (if Stone then EQ.Pickaxe else EQ.Bucket);
         Gear : EQ.Kit := EQ.Empty;
         Miss, Slip, Model : Float := 0.0;
         Lift : array (Jobs'Range) of Float := [others => 0.0];
         Touch, Extras : Natural := 0;
      begin
         CS.Clear;
         Gear (Tool) := True;
         for J in Jobs'Range loop
            declare
               G : Genome := Random_Genome (Derive (8188, U64 (J)), Elder => J mod 5 = 0);
               A : constant Float := 0.7853982 * Float (J / 3);
               K : constant Positive := (J + 1) / 2;
               D : constant Float := (if Stone then Away (K) else 0.34 + 0.05 * Float (J mod 4));
               Z : constant Float := (if Stone then High (K) else 0.125 * Float ((J / 3) mod 4 - 2));
               I : Natural;
            begin
               G.Hand := (if J mod 2 = 0 then Left else Right);
               I := CS.Spawn_Driven (G, (Porter, J mod 4 < 2, False), P, A + 1.2);
               Jobs (I) := (Kind => Kind, Target => P + (Cos (A) * D, Sin (A) * D, Z), Which => Tool, others => <>);
            end;
         end loop;
         for T in 0 .. 60 loop
            for J in Jobs'Range loop
               Jobs (J).Progress := (if T = 0 then 0.95 elsif Stone then Float (T) / 60.0
                                     elsif T <= 30 then Float (T) / 30.0 else Float (T - 30) / 30.0);
               Jobs (J).Amount := (if not Stone and T > 30 then 1 else 0);
               CS.Drive (J, P, CS.Put_Down, Jobs (J).Target, Buckets => Jobs (J).Amount > 0,
                         Tools => (True, Gear, Jobs (J)));
            end loop;
            CS.Update ((if T = 0 then 0.0 else 1.0 / 40.0), Eye);
            CS.Submit;
            for J in Jobs'Range loop
               declare
                  F : constant Frames := CS.Frames_Of (J);
                  Dom : constant Side := CS.Dominant (J);
                  Off : constant Side := (if Dom = Left then Right else Left);
                  function Palm (Sd : Side) return Vec3 is (F (Hand (Sd)).O - F (Hand (Sd)).Z * Px);
                  W : EQ.Hand_Work renames Jobs (J);
                  G : constant Frame := HT.In_Hand (F, CS.Heading (J), Dom, W);
                  Mark : constant Vec3 := (if Stone then HT.Pick_Point (G) else G.O + G.Y * 0.10 - G.Z * 0.08);
                  --  The low edge should be three centimetres under the surface.
                  Hit : constant Float := Length (Mark - W.Target + (0.0, 0.0, (if Stone then 0.0 else 0.03)));
                  R : constant Rig := CS.Rig_Of (J);
               begin
                  if (if Stone then W.Progress >= 0.88 else T in 0 | 28 .. 30) then
                     if Hit > 0.005 and then T = 0 then
                        Put_Line ("  miss " & Kind'Image & J'Image & T'Image & " height " & Img (R.Height, 2)
                                  & " error " & Img (Hit, 3));
                     end if;
                     Miss := Float'Max (Miss, Hit);
                  end if;
                  if Stone then
                     declare
                        Spread : constant Float := Dot (Palm (Dom) - Palm (Off), G.Z);
                     begin
                        for K in 1 .. 5 loop
                           if In_Head (R, F, G.O + G.Z * (0.10 * Float (K))) > -0.45 then
                              Touch := Touch + 1;
                           end if;
                        end loop;
                        if In_Head (R, F, Mark - G.Y * (2.0 * Castle.Props.Pick_Point_M)) > -0.3 then
                           Touch := Touch + 1;
                        end if;
                        Slip := Float'Max (Slip, Float'Max (0.1 - Spread, Spread - 0.24));
                     end;
                  end if;
                  if Stone then
                     Lift (J) := Float'Max (Lift (J), Mark.Z - W.Target.Z);
                  elsif T = 60 then
                     Lift (J) := G.O.Z - Castle.Props.Bail_M - W.Target.Z;
                  end if;
                  if In_Head (R, F, Palm (Dom)) > -0.3 or else In_Head (R, F, Palm (Off)) > -0.3
                    or else In_Head (R, F, Mark) > -0.3
                  then
                     Touch := Touch + 1;
                  end if;
                  CF.Begin_Frame;
                  HT.Show (F, CS.Heading (J), Dom, W, Gear, False, W.Amount > 0);
                  if CF.Figure_Count /= (if Stone then 2 else 1)
                    or else CF.Box_Count /= (if Stone then 19 else 20) + W.Amount
                  then
                     Extras := Extras + 1;
                  else
                     Model := Float'Max (Model, Length (Drawn_Point (Stone) - Mark));
                  end if;
                  if T = 0 then
                     CF.Begin_Frame;
                     HT.Show (F, CS.Heading (J), Dom, W, EQ.Empty, False, False);
                     if CF.Figure_Count /= 0 then
                        Extras := Extras + 1;
                     end if;
                  end if;
               end;
            end loop;
         end loop;
         Check (Miss < 0.005 and then Model < 0.001 and then (for all H of Lift => H > (if Stone then 0.42 else 0.10))
                and then Slip < 0.001
                and then Touch = 0 and then Extras = 0, Kind'Image & " 24 bodies, miss " & Img (Miss, 4)
                & " m, model " & Img (Model, 4) & " m, grip " & Img (Slip, 4)
                & " m, head contacts" & Touch'Image & ", wrong count" & Extras'Image);
      end;
   end loop;
   --  Move a full tray from the worker's feet to storage and reach
   --  for stock that is still on the pile. Measure both actual grips.
   declare
      Miss, Ground_Miss : Float := 0.0;
      Errors : Natural := 0;
   begin
      for T in 0 .. 50 loop
         for J in Jobs'Range loop
            declare
               A : constant Float := 0.7853982 * Float (J / 3);
               D : constant Float := 0.40 + 0.05 * Float (J mod 4);
               Z : constant Float := (if T <= 20 then 0.0 else 0.15 * Float (J mod 8));
               W : EQ.Hand_Work renames Jobs (J);
            begin
               W := (Kind => (if T <= 10 or else T > 40 then EQ.Lift_Stones
                              elsif T <= 20 then EQ.Carry_Stones else EQ.Set_Stones),
                     Progress => (if T <= 10 then Float (T) / 10.0 elsif T <= 20 then 1.0
                                  elsif T <= 40 then Float (T - 20) / 20.0 else Float (T - 40) / 10.0),
                     Amount => (if T > 40 then 0 else J mod 4 + 1),
                     Target => P + (Cos (A) * D, Sin (A) * D, Z), others => <>);
               CS.Drive (J, P, (if W.Kind = EQ.Carry_Stones then CS.Walk else CS.Put_Down), W.Target,
                         Tools => (True, EQ.Empty, W));
            end;
         end loop;
         CS.Update (1.0 / 40.0, Eye);
         CS.Submit;
         for J in Jobs'Range loop
            declare
               F : constant Frames := CS.Frames_Of (J);
               W : EQ.Hand_Work renames Jobs (J);
            begin
               CF.Begin_Frame;
               HT.Show (F, CS.Heading (J), CS.Dominant (J), W, EQ.Empty, False, False);
               if CF.Figure_Count /= 1 or else CF.Box_Count /= 15 + W.Amount then
                  Errors := Errors + 1;
               else
                  for Sd in Side loop
                     declare
                        H : CF.GPU_Box renames CF.Boxes (if Sd = Left then 10 else 14);
                        B : CF.GPU_Bone renames CF.Bones (Natural (H.Bone_Index));
                        O : constant Vec3 := (Float (B.Ox), Float (B.Oy), Float (B.Oz));
                        X : constant Vec3 := (Float (B.Xx), Float (B.Xy), Float (B.Xz));
                        Z : constant Vec3 := (Float (B.Zx), Float (B.Zy), Float (B.Zz));
                        Handle : constant Vec3 := O + X * (Px * (Float (H.Lx) + 0.5 * Float (H.Sx)))
                          + Z * (Px * (Float (H.Lz) + 0.5 * Float (H.Sz)));
                        Palm : constant Vec3 := F (Hand (Sd)).O - F (Hand (Sd)).Z * Px;
                     begin
                        Miss := Float'Max (Miss, Length (Palm - Handle));
                        if T in 0 | 40 | 50 then
                           Ground_Miss := Float'Max (Ground_Miss, Length (O - W.Target));
                        end if;
                     end;
                  end loop;
               end if;
            end;
         end loop;
      end loop;
      Check (Miss < 0.001 and then Ground_Miss < 0.01 and then Errors = 0,
             "stone tray handles " & Img (Miss, 4) & " m, placement " & Img (Ground_Miss, 4)
             & " m, wrong count" & Errors'Image);
   end;
   --  Set the load down, take exactly one stone and leave the rest in
   --  the tray. Check the drawn stone at the handoff and at the wall.
   declare
      Errors, Head_Hits : Natural := 0;
      Miss, Grip, Lay : Float := 0.0;
   begin
      for T in 0 .. 50 loop
         for J in Jobs'Range loop
            declare
               A : constant Float := 0.7853982 * Float (J / 3);
               Fw : constant Vec3 := (Cos (A), Sin (A), 0.0);
               W : EQ.Hand_Work renames Jobs (J);
            begin
               W := (Kind => EQ.Lay_Stone, Progress => Float (T) / 50.0, Amount => J mod 4 + 1,
                     Tray => P + Fw * 0.38, Target => P + Fw * 0.64 + (0.0, 0.0, 0.25 * Float ((J / 4) mod 3)),
                     others => <>);
               CS.Drive (J, P, CS.Pick, W.Target, Tools => (True, EQ.Empty, W));
            end;
         end loop;
         CS.Update (1.0 / 40.0, Eye);
         CS.Submit;
         for J in Jobs'Range loop
            declare
               F : constant Frames := CS.Frames_Of (J);
               W : EQ.Hand_Work renames Jobs (J);
               Out_Of_Tray : constant Boolean := W.Progress >= HT.Taken;
               H : constant Float := CS.Heading (J);
            begin
               CF.Begin_Frame;
               HT.Show (F, H, CS.Dominant (J), W, EQ.Empty, False, False);
               if CF.Figure_Count /= 1 + Boolean'Pos (Out_Of_Tray) or else CF.Box_Count /= 15 + W.Amount then
                  Errors := Errors + 1;
               elsif Out_Of_Tray then
                  declare
                     B : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (CF.Box_Count - 1).Bone_Index));
                     O : constant Vec3 := (Float (B.Ox), Float (B.Oy), Float (B.Oz));
                     X : constant Vec3 := (Float (B.Xx), Float (B.Xy), Float (B.Xz));
                     Z : constant Vec3 := (Float (B.Zx), Float (B.Zy), Float (B.Zz));
                     C : constant Vec3 := Castle.Props.Stone_In_Tray (W.Amount);
                     Fw : constant Vec3 := (Cos (H), Sin (H), 0.0);
                     Up : constant Vec3 := (0.0, 0.0, 1.0);
                  begin
                     for Sd in Side loop
                        declare
                           Palm : constant Vec3 := F (Hand (Sd)).O - F (Hand (Sd)).Z * Px;
                        begin
                           Grip := Float'Max (Grip, Length (O + Z * 0.075 + X * (if Sd = Right then 0.10 else -0.10) - Palm));
                        end;
                     end loop;
                     if (for some I in -1 .. 1 =>
                           (for some K in -1 .. 1 =>
                              In_Head (CS.Rig_Of (J), F, O + Z * 0.15 + X * (Float (I) * 0.10)
                                       + Cross (Z, X) * (Float (K) * 0.075)) > -0.5))
                     then
                        Head_Hits := Head_Hits + 1;
                     end if;
                     if W.Progress = HT.Taken then
                        Miss := Float'Max (Miss, Length (O + Z * 0.075 - W.Tray - Cross (Fw, Up) * C.X
                                                        - Fw * C.Y - Up * C.Z));
                     elsif W.Progress >= 0.94 then
                        Lay := Float'Max (Lay, Length (O - W.Target));
                     end if;
                  end;
               end if;
            end;
         end loop;
      end loop;
      Check (Errors = 0 and then Head_Hits = 0 and then Miss < 0.005 and then Grip < 0.005 and then Lay < 0.005,
             "one stone at the wall, pickup " & Img (Miss, 4) & " m, grip " & Img (Grip, 4)
             & " m, placement " & Img (Lay, 4) & " m, head contacts" & Head_Hits'Image & ", wrong count" & Errors'Image);
   end;
   --  The stockhand releases both handles together. The first empty
   --  step must not spring from the bottom course to full height.
   declare
      Previous : array (Jobs'Range) of Frames;
      Hip, Crown, Wrist, Rise : Float := 0.0;
   begin
      for T in -10 .. 42 loop
         for J in Jobs'Range loop
            declare
               A : constant Float := 0.7853982 * Float (J / 3);
               Fw : constant Vec3 := (Cos (A), Sin (A), 0.0);
               V : constant Vec3 := (if J mod 3 = 0 then Fw * (-1.0)
                                     elsif J mod 3 = 1 then (Fw.Y, -Fw.X, 0.0) else (0.0, 0.0, 0.0));
               To_Pile : constant Vec3 := P + Fw * 0.52 + (0.0, 0.0, Float (J mod 4) * 0.15);
            begin
               if T <= 0 then
                  Jobs (J) := (Kind => EQ.Set_Stones, Progress => Float (10 + T) / 10.0, Target => To_Pile,
                               Amount => 4, others => <>);
                  CS.Drive (J, P, CS.Stand, To_Pile, Tools => (True, EQ.Empty, Jobs (J)));
               else
                  CS.Drive (J, P + V * (Float (T) * 0.03), CS.Walk, P + V);
               end if;
            end;
         end loop;
         CS.Update (1.0 / 40.0, Eye);
         CS.Submit;
         for J in Jobs'Range loop
            declare
               F : constant Frames := CS.Frames_Of (J);
               L : Frames renames Previous (J);
            begin
               if T > 0 then
                  Hip := Float'Max (Hip, abs (F (Pelvis).O.Z - L (Pelvis).O.Z));
                  Crown := Float'Max (Crown, Length (F (Head).O - L (Head).O));
                  for H of Hand loop
                     Wrist := Float'Max (Wrist, Length (F (H).O - L (H).O));
                  end loop;
                  if T = 22 then
                     Rise := Float'Max (Rise, P.Z + CS.Rig_Of (J).Hip - F (Pelvis).O.Z);
                  end if;
               end if;
               L := F;
            end;
         end loop;
      end loop;
      Check (Hip < 0.065 and then Crown < 0.15 and then Wrist < 0.19 and then Rise < 0.10,
             "leaving a tray, hip " & Img (Hip, 4) & " m, head " & Img (Crown, 4)
             & " m, wrist " & Img (Wrist, 4) & " m per frame, still low " & Img (Rise, 4));
   end;
   CS.Clear;
   CS.Set_Ground_Source (null);
end Check_Sources;
