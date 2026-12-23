separate (Serf_Check)
procedure Check_Hive is
   package CS renames Castle.Serfs;
   package CP renames Castle.Props;
   package CF renames Castle.Figures;
   package EQ renames Castle.Equipment;
   Ground_At : constant Vec3 := (1222.0, 1050.0, 10.0);
   Eye : constant Vec3 := Ground_At + (1.0, 2.0, 3.0);
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   function Ground (Bx, By, Bz : Integer) return Boolean is
      pragma Unreferenced (Bx, By);
   begin
      return Bz < 40;
   end Ground;
   function Length (V : Vec3) return Float is (Sqrt (Dot (V, V)));
   function Palm (F : Frames; Sd : Side) return Vec3 is
      B : Frame renames F (if Sd = Left then Hand_L else Hand_R);
   begin
      return B.O - B.Z * Px;
   end Palm;
   function Error (I : Positive; Sd : Side) return Float is
     (Length (Palm (CS.Frames_Of (I), Sd) - CS.Posed (I).Hand (Sd)));
   Test_Heights : constant array (1 .. 4) of Float := [1.48, 1.58, 1.72, 1.91];
   Worst : array (Hive_Work) of Float := [others => 0.0];
   Rim_Miss, Branch_Miss, Grip_Miss, Drip_Miss : Float := 0.0;
   Twist_Rise : Float := Float'Last;
   Paused, Clears, Pour, Visible : Boolean := True;
begin
   CS.Set_Ground_Source (Ground'Unrestricted_Access);
   for Sd in Side loop
      for Height of Test_Heights loop
         declare
            H : constant Float := (if Sd = Left then 0.0 else 0.785398);
            Fw : constant Vec3 := (Cos (H), Sin (H), 0.0);
            Base : constant Vec3 := Ground_At + Fw * 0.70 + Up * CP.Apiary_Deck_M;
            Branch : constant Vec3 := Ground_At + Fw * 0.48 + Up * 1.55;
            G : Genome := Random_Genome (Derive (4142, U64 (Height * 100.0)));
            I : Positive;
            Low : Float := Float'Last;
         begin
            CS.Clear;
            G.Height := Height;
            G.Age := 35.0;
            G.Hand := Sd;
            I := CS.Spawn_Driven (G, (Gatherer, False, False), Ground_At, H + 2.4);
            for Act in Bind_Skep .. Cut_Comb loop
               for J in 0 .. 100 loop
                  declare
                     T : constant Float := Float (J) / 100.0;
                     Spot : constant Vec3 := (if Act = Catch_Swarm then Branch else Base);
                     F : Frames;
                     P : Pose;
                     L, R : Vec3;
                  begin
                     CS.Drive (I, Ground_At, CS.Stand, Spot, Tools => (Issued => True, others => <>));
                     CS.Work_Hive (I, Act, T, Spot);
                     CS.Update ((if J = 0 and then Act = Bind_Skep then 0.0 else 1.0 / 30.0), Eye);
                     CS.Submit;
                     F := CS.Frames_Of (I);
                     P := CS.Posed (I);
                     L := Palm (F, Left);
                     R := Palm (F, Right);
                     for Hand in Side loop
                        Worst (Act) := Float'Max (Worst (Act), Error (I, Hand));
                     end loop;
                     if Act = Bind_Skep then
                        if J = 0 then
                           Paused := Paused and then P.At_Palm and then abs (P.Heading - H) < 0.002;
                           Low := Palm (F, Sd).Z;
                        elsif J = 100 then
                           Twist_Rise := Float'Min (Twist_Rise, Palm (F, Sd).Z - Low);
                        end if;
                        Visible := Visible and then CF.Box_Count >= 4;
                     elsif Act in Carry_Skep | Catch_Swarm then
                        Visible := Visible and then CF.Box_Count >= 120;
                        Rim_Miss := Float'Max (Rim_Miss, abs (Length (R - L) - 0.542));
                        if Act = Catch_Swarm and then J = 50 then
                           Branch_Miss := Float'Max (Branch_Miss, Length ((L + R) * 0.5 - (Branch - Up * 0.137)));
                        end if;
                     elsif Act = Check_Comb then
                        Visible := Visible and then CF.Box_Count = 0;
                     elsif Act = Cut_Comb and then J in 0 .. 18 | 27 .. 52 | 61 .. 98 then
                        Visible := Visible and then CF.Box_Count >= 3;
                     end if;
                  end;
               end loop;
            end loop;
            CS.Drive (I, Ground_At, CS.Stand, Base, Tools => (Issued => True, others => <>));
            CS.Update (1.0 / 30.0, Eye);
            CS.Submit;
            Clears := Clears and then not CS.Posed (I).At_Palm and then CF.Box_Count = 0;
            for J in 0 .. 1 loop
               declare
                  W : constant EQ.Hand_Work :=
                    (Kind => (if J = 0 then EQ.Carry_Food else EQ.Tip_Food), Food => EQ.Honey,
                     Target => Ground_At + Fw * 0.48 + Up * 0.775, Progress => 1.0, others => <>);
                  Jar : Frame;
               begin
                  CS.Drive (I, Ground_At, CS.Stand, W.Target, Tools => (True, EQ.Empty, W));
                  CS.Update (1.0 / 30.0, Eye);
                  CS.Submit;
                  Jar := Castle.Hand_Tools.In_Hand (CS.Frames_Of (I), H, Sd, W);
                  for Hand in Side loop
                     Grip_Miss := Float'Max (Grip_Miss, abs (Length
                       (Palm (CS.Frames_Of (I), Hand) - Jar.O) - 0.092));
                  end loop;
                  if J = 1 and then CF.Box_Count > 0 then
                     declare
                        Last : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (CF.Box_Count - 1).Bone_Index));
                        End_At : constant Vec3 :=
                          (Float (Last.Ox), Float (Last.Oy), Float (Last.Oz) + Float (Last.Zz));
                     begin
                        Pour := Pour and then Jar.Z.Z < 0.0 and then CF.Box_Count = 4;
                        Drip_Miss := Float'Max (Drip_Miss, Length (End_At - W.Target));
                     end;
                  else
                     Pour := Pour and then CF.Box_Count = 5;
                  end if;
               end;
            end loop;
         end;
      end loop;
   end loop;
   CS.Clear;
   CS.Set_Ground_Source (null);
   for Act in Bind_Skep .. Cut_Comb loop
      Check (Worst (Act) < 0.018, Act'Image & " palms, worst error " & Img (Worst (Act), 3) & " m");
   end loop;
   Check (Paused and then Visible and then Clears and then Twist_Rise > 0.40,
          "straw, smoke, comb and empty skep appear only on the job, including paused load");
   Check (Rim_Miss < 0.015 and then Branch_Miss < 0.025,
          "raised mouth grips " & Img (Rim_Miss, 3) & " m, under branch " & Img (Branch_Miss, 3) & " m");
   Check (Hive_Tilt (Cut_Comb, 0.0) = 0.0 and then Hive_Tilt (Cut_Comb, 0.52) > 0.55
          and then Hive_Tilt (Cut_Comb, 1.0) = 0.0 and then Hive_Tilt (Bind_Skep, 0.52) = 0.0,
          "only a worked hive rises on its rear edge and settles back down");
   Check (Pour and then Grip_Miss < 0.01 and then Drip_Miss < 0.12,
          "cook grips " & Img (Grip_Miss, 3) & " m, open jar pours into pot " & Img (Drip_Miss, 3) & " m from centre");
end Check_Hive;
