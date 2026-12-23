separate (Serf_Check)
procedure Check_Spade is
   package CS renames Castle.Serfs;
   package CF renames Castle.Figures;
   package EQ renames Castle.Equipment;
   P : constant Vec3 := (832.0, 848.0, 10.0);
   Eye : constant Vec3 := P + (1.0, 2.0, 3.0);
   Hand : constant array (Side) of Bone := [Left => Hand_L, Right => Hand_R];
   Shovel : constant EQ.Kit := [EQ.Shovel => True, others => False];
   Step : Integer;
   function Ground (Bx, By, Bz : Integer) return Boolean is
      pragma Unreferenced (By);
   begin
      return Bz < 40 + (if Bx >= 3330 then Step else 0);
   end Ground;
   function Length (V : Vec3) return Float is (Sqrt (Dot (V, V)));
   function Reach (J : Positive) return Float is (if J mod 4 < 2 then CS.Dig_Reach else CS.Dig_Reach_Most);
   Grip, Miss, Spread : Float := 0.0;
   Hits, Frames_Seen, Wrong : Natural := 0;
   --  A spade has six boxes. A spadeful of earth adds three at its
   --  own origin so it can leave the tool during the throw.
   function Soil_Centre return Vec3 is
      B : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (6).Bone_Index));
   begin
      return (Float (B.Ox), Float (B.Oy), Float (B.Oz));
   end Soil_Centre;
begin
   CS.Set_Ground_Source (Ground'Unrestricted_Access);
   for Level in -2 .. 2 loop
      Step := Level;
      CS.Clear;
      for J in 1 .. 24 loop
         declare
            G : Genome := Random_Genome (Derive (892, U64 (J)), Elder => J mod 5 = 0);
            I : Natural;
         begin
            G.Hand := (if J mod 2 = 0 then Left else Right);
            I := CS.Spawn_Driven (G, (Forester, J mod 4 < 2, False), P, 1.4);
            CS.Drive (I, P, CS.Dig, P + (Reach (I), 0.0, 0.0), Tools => (True, Shovel, EQ.At_Rest),
                      Dig_Phase => 0.28);
         end;
      end loop;
      for T in 0 .. 51 loop
         if T > 0 then
            for J in 1 .. 24 loop
               CS.Drive (J, P, CS.Dig, P + (Reach (J), 0.0, 0.0), Tools => (True, Shovel, EQ.At_Rest),
                         Dig_Phase => Float (T - 1) / 50.0);
            end loop;
         end if;
         CS.Update ((if T = 0 then 0.0 else 0.04), Eye);
         CS.Submit;
         if T in 0 | 15 .. 34 | 39 then
            if CF.Box_Count /= 24 * 9 then
               Wrong := Wrong + 1;
            else
               declare
                  Tool : constant Frame := CS.Shovel_Held (1, CS.Frames_Of (1));
                  D : constant Float := Length (Soil_Centre - Tool.O - Tool.Y * 0.059 - Tool.Z * 0.13);
               begin
                  if (if T = 39 then D < 0.04 else D > 0.001) then
                     Wrong := Wrong + 1;
                  end if;
               end;
            end if;
         elsif T in 1 .. 14 | 51 and then CF.Box_Count /= 24 * 6 then
            Wrong := Wrong + 1;
         end if;
         for J in 1 .. 24 loop
            declare
               R : constant Rig := CS.Rig_Of (J);
               F : constant Frames := CS.Frames_Of (J);
               Tool : constant Frame := CS.Shovel_Held (J, F);
               Dom : constant Side := CS.Dominant (J);
               Off : constant Side := (if Dom = Left then Right else Left);
               function Palm (Sd : Side) return Vec3 is (F (Hand (Sd)).O - F (Hand (Sd)).Z * Px);
               Bar : constant Vec3 := Tool.O + Tool.Z * Castle.Props.Shovel_Bar_M;
               Apart : constant Float := Dot (Bar - Palm (Dom), Tool.Z);
               Hit : Boolean := False;
            begin
               Frames_Seen := Frames_Seen + 1;
               Grip := Float'Max (Grip, Length (Palm (Off) - Bar));
               Grip := Float'Max (Grip, Length (Palm (Dom) - (Bar - Tool.Z * Apart)));
               Spread := Float'Max (Spread, Float'Max (CS.Dig_Apart_Least - Apart,
                                                        Apart - (Castle.Props.Shovel_Bar_M - CS.Dig_Low)));
               if T in 0 | 15 then
                  declare
                     Rise : constant Float := Float'Min (CS.Dig_Rise, Float'Max (-CS.Dig_Rise, Float (Level) * 0.25));
                     Mark : constant Vec3 := P + (Reach (J) + 0.02, (if Dom = Left then CS.Dig_Aside else -CS.Dig_Aside),
                                                   Rise - 0.07);
                     D : constant Float := Length (Mark - Tool.O);
                  begin
                     Miss := Float'Max (Miss, D);
                  end;
               end if;
               for K in 1 .. R.Count loop
                  declare
                     B : Box renames R.Boxes (K);
                  begin
                     if B.On in Hand_L | Hand_R | Forearm_L | Forearm_R then
                        for X in 0 .. 2 loop
                           for Y in 0 .. 2 loop
                              for Z in 0 .. 4 loop
                                 if In_Head (R, F, Place (F (B.On), B.Lo + (B.Size.X * Float (X) / 2.0,
                                                                            B.Size.Y * Float (Y) / 2.0,
                                                                            B.Size.Z * Float (Z) / 4.0))) >= 0.25 then
                                    Hit := True;
                                 end if;
                              end loop;
                           end loop;
                        end loop;
                     end if;
                  end;
               end loop;
               if Hit or else In_Head (R, F, Bar) > -0.4 then
                  if Hits = 0 then
                     Put_Line ("  contact " & Level'Image & T'Image & J'Image);
                  end if;
                  Hits := Hits + 1;
               end if;
            end;
         end loop;
      end loop;
   end loop;
   Check (Grip < 0.001 and then Spread < 0.001 and then Hits = 0 and then Miss < 0.005,
          "spade" & Frames_Seen'Image & " poses, edge " & Img (Miss, 4) & " m, grip "
          & Img (Grip, 4) & " m, spread " & Img (Spread, 4) & " m, head contacts" & Hits'Image);
   for J in 1 .. 24 loop
      CS.Drive (J, P, CS.Pick, P + (0.4, 0.0, 0.0), Tools => (True, EQ.Empty, EQ.At_Rest));
   end loop;
   CS.Update (0.05, Eye);
   CS.Submit;
   Check (Wrong = 0 and then CF.Box_Count = 0,
          "soil on the blade then airborne, wrong frames" & Wrong'Image & ", boxes left on a new task" & CF.Box_Count'Image);
   Step := 0;
   declare
      Lowest : Float := Float'Last;
      Held : Float := 0.0;
      Extra : Natural := 0;
   begin
      for T in 0 .. 48 loop
         for J in 1 .. 24 loop
            CS.Drive (J, P + (Float (T) * 0.04, 0.0, 0.0), CS.Walk, P + (3.0, 0.0, 0.0),
                      Tools => (True, Shovel, EQ.At_Rest));
         end loop;
         CS.Update (0.04, Eye);
         CS.Submit;
         Extra := Extra + Boolean'Pos (CF.Box_Count /= 24 * 6);
         for J in 1 .. 24 loop
            declare
               F : constant Frames := CS.Frames_Of (J);
               Tool : constant Frame := CS.Shovel_Held (J, F);
               D : Frame renames F (Hand (CS.Dominant (J)));
               Palm : constant Vec3 := D.O - D.Z * Px;
            begin
               Held := Float'Max (Held, Length (Tool.O + Tool.Z * Castle.Props.Shovel_Carry_M - Palm));
               Lowest := Float'Min (Lowest, Tool.O.Z - abs Tool.X.Z * 0.103 - P.Z);
            end;
         end loop;
      end loop;
      Check (Held < 0.001 and then Lowest > 0.0 and then Extra = 0,
             "one shovel on the walk, grip error " & Img (Held, 4) & " m, blade above ground "
             & Img (Lowest, 3) & " m, wrong counts" & Extra'Image);
      for J in 1 .. 24 loop
         CS.Drive (J, P, CS.Put_Down, P + (0.6, 0.0, EQ.Rack_Z),
                   Tools => (True, Shovel, (Kind => EQ.Return_Tool, Which => EQ.Shovel,
                                           Target => P + (0.6, 0.0, EQ.Rack_Z), Progress => 0.75, others => <>)));
      end loop;
      CS.Update (0.05, Eye);
      CS.Submit;
      Check (CF.Box_Count = 24 * 6, "no second shovel on the belt during the return");
   end;
   --  A stall is raked along the boards, then the clump is lowered
   --  to one side. No airborne clod. Include the paused first frame.
   CS.Clear;
   declare
      Count : constant := 16;
      Edge, Hands, Head_Overlap, Gap, Missed : Float := 0.0;
      High, Sideways : Float := Float'Last;
      Bad : Natural := 0;
      function Forward (J : Positive) return Vec3 is
         Yaw : constant Float := Float ((J - 1) mod 8) * 0.785398163;
      begin
         return (Cos (Yaw), Sin (Yaw), 0.0);
      end Forward;
   begin
      for J in 1 .. Count loop
         declare
            G : Genome := Random_Genome (Derive (4242, U64 (J)), Elder => J mod 5 = 0);
         begin
            G.Hand := (if J <= 8 then Left else Right);
            G.Height := 1.50 + 0.20 * Float (J mod 3);
            if CS.Spawn_Driven (G, (Gatherer, J mod 2 = 0, False), P, 0.0) /= J then
               raise Program_Error;
            end if;
         end;
      end loop;
      for K in -1 .. 100 loop
         declare
            T : constant Integer := (if K < 0 then 55 else K);
            --  Six shovel boxes and, while loaded, seven swaths + 21 straws.
            Loaded : constant Boolean := T in 21 .. 81;
            Pieces : constant Natural := (if Loaded then 34 else 6);
         begin
            for J in 1 .. Count loop
               CS.Drive (J, P, CS.Dig, P + Forward (J) * (0.60 + 0.05 * Float ((J / 3) mod 3)), Tools => (True, Shovel, EQ.At_Rest),
                         Muck_Stall => Float (T) / 100.0);
            end loop;
            CS.Update ((if K < 0 then 0.0 else 0.04), Eye);
            CS.Submit;
            if CF.Box_Count /= Count * Pieces then
               Bad := Bad + 1;
            end if;
            for J in 1 .. Count loop
               declare
                  F : constant Frames := CS.Frames_Of (J);
                  Tool : constant Frame := CS.Shovel_Held (J, F);
                  Dom : constant Side := CS.Dominant (J);
                  Off : constant Side := (if Dom = Left then Right else Left);
                  function Palm (Sd : Side) return Vec3 is (F (Hand (Sd)).O - F (Hand (Sd)).Z * Px);
                  Bar : constant Vec3 := Tool.O + Tool.Z * Castle.Props.Shovel_Bar_M;
                  Apart : constant Float := Dot (Bar - Palm (Dom), Tool.Z);
                  Outward : constant Vec3 := Cross (Forward (J), (0.0, 0.0, 1.0))
                    * (if Dom = Left then -1.0 else 1.0);
               begin
                  Hands := Float'Max (Hands, Float'Max (Length (Palm (Off) - Bar),
                                                         Length (Palm (Dom) - (Bar - Tool.Z * Apart))));
                  Gap := Float'Max (Gap, Float'Max (CS.Dig_Apart_Least - Apart,
                                                    Apart - (Castle.Props.Shovel_Bar_M - CS.Dig_Low)));
                  declare
                     R : constant Rig := CS.Rig_Of (J);
                     Contact : constant Float := Float'Max (
                       Float'Max (In_Head (R, F, Bar - Tool.X * 0.08), In_Head (R, F, Bar + Tool.X * 0.08)),
                       Float'Max (In_Head (R, F, F (Hand (Off)).O), In_Head (R, F, Palm (Dom))));
                  begin
                     Head_Overlap := Float'Max (Head_Overlap, Contact + 0.35);
                  end;
                  if T in 20 .. 38 | 72 .. 82 then
                     Edge := Float'Max (Edge, abs (Tool.O.Z - P.Z - 0.02));
                  elsif T = 55 then
                     High := Float'Min (High, Tool.O.Z - P.Z);
                  end if;
                  if T = 72 then
                     Sideways := Float'Min (Sideways, Dot (Tool.O - P, Outward));
                  end if;
                  if Loaded and then Count * Pieces = CF.Box_Count then
                     --  Check the bottom of each swath against the blade.
                     for N in (J - 1) * Pieces + 6 .. (J - 1) * Pieces + 12 loop
                        declare
                           B : CF.GPU_Box renames CF.Boxes (N);
                           O : CF.GPU_Bone renames CF.Bones (Natural (B.Bone_Index));
                           Base : constant Vec3 := (Float (O.Ox), Float (O.Oy), Float (O.Oz));
                           Z : constant Vec3 := (Float (O.Zx), Float (O.Zy), Float (O.Zz));
                           Depth : constant Float := Dot (Tool.Y, Base - Tool.O)
                             + Float'Min (0.0, Dot (Tool.Y, Z) * Float (B.Sz) * Px);
                        begin
                           Missed := Float'Max (Missed, abs (Depth - 0.012));
                        end;
                     end loop;
                  end if;
               end;
            end loop;
         end;
      end loop;
      Check (Hands < 0.001 and then Gap < 0.001 and then Head_Overlap = 0.0 and then Edge < 0.005,
             "mucking, grip " & Img (Hands, 4) & " m, spread " & Img (Gap, 4) & " m, head "
             & Img (Head_Overlap, 4) & " px, skim error " & Img (Edge, 4) & " m");
      Check (Missed < 0.001 and then High > 0.35 and then Sideways > 0.70 and then Bad = 0,
             "mucking, clump to blade " & Img (Missed, 4) & " m, lift " & Img (High, 3)
             & " m, sideways " & Img (Sideways, 3) & " m, wrong counts" & Bad'Image);
      for J in 1 .. Count loop
         CS.Drive (J, P, CS.Dig, P + Forward (J) * 0.65, Tools => (True, EQ.Empty, EQ.At_Rest),
                   Muck_Stall => 0.55);
      end loop;
      CS.Update (0.04, Eye);
      CS.Submit;
      Check (CF.Box_Count = 0, "no shovel or moving litter without an issued shovel");
   end;
   CS.Clear;
   for N in 0 .. EQ.Opening (EQ.Shovel) loop
      CF.Begin_Frame;
      Castle.Props.Put_Tool_Rack (((1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0), P),
                                  [EQ.Shovel => N, EQ.Builders_Roll => 6, others => 0]);
      Check (CF.Figure_Count = 1 + 6 + N, "room for" & N'Image & " shovels beside six mallets");
   end loop;
   CS.Set_Ground_Source (null);
end Check_Spade;
