separate (Serf_Check)
procedure Check_Riding is
   use Castle.Cloth;
   package CS renames Castle.Serfs;
   Misses, Hits, Boots : Natural := 0;
   function Ground (Bx, By, Bz : Integer) return Boolean is
      pragma Unreferenced (Bx, By);
   begin
      return Bz < 40;
   end Ground;

   --  Drive the two household roles through the same saddle and dismount
   --  checks as the line-up. No rigid sword between a hip and the saddle.
   procedure Add_Riders is
      Good : Boolean := True;
      G : Genome := Random_Genome (815);
      Plain, Styled : Rig;
   begin
      for Sex in Sex_Kind loop
         G.Sex := Sex;
         for J in Lord .. Cleric loop
            declare
               I : constant Natural := CS.Spawn_Driven (G, (J, False, True), (800.0, 850.0, 10.0), 0.0);
               Wool : constant RGB := CS.Cloak_Of (I);
            begin
               for Winter in Boolean loop
                  for Off in reverse Boolean loop
                     if Winter or else not Off then
                        CS.Restyle (I, (J, Winter, Off));
                     end if;
                     Styled := CS.Rig_Of (I);
                     Build (G, (Idle, Winter, Off), Plain, Skin_A.all);
                     Good := Good and then Styled.Count = Plain.Count and then Styled.Joint = Plain.Joint
                       and then Styled.Cloak = Wool;
                     Build (G, (J, Winter, Off), Plain, Skin_B.all, Sword => False);
                     Good := Good and then Styled = Plain and then Skin_B.all /= Skin_A.all;
                  end loop;
               end loop;
            end;
         end loop;
         Good := Good and then CS.Cloak_Of (CS.Count) /= CS.Cloak_Of (CS.Count - 1);
      end loop;
      Check (Good, "lord and priest keep distinct wool and the same joints through sleep and winter, no sword");
   end Add_Riders;

   procedure Birthday is
      Here : constant Vec3 := (800.0, 850.0, 10.0);
      Young : constant Genome := Random_Genome (815, At_Age => 8.0);
      Adult : constant Genome := Random_Genome (815, At_Age => Working_Age);
      Dress : constant Outfit := (Gatherer, False, True);
      I : constant Natural := CS.Spawn_Driven (Young, (Idle, False, True), Here, 0.0);
      Fresh : Rig;
   begin
      CS.Drive (I, Here, CS.Stand, Here);
      CS.Update (1.0 / 30.0, Here);
      declare
         Before : constant Pose := CS.Posed (I);
         Old_Height : constant Float := CS.Height_Of (I);
      begin
         CS.Restyle (I, Dress, Adult);
         Build (Adult, Dress, Fresh, Skin_A.all, Sword => False);
         Check (CS.Age_Of (I) = Working_Age and then CS.Height_Of (I) > Old_Height
                and then CS.Rig_Of (I) = Fresh and then CS.Posed (I) = Before
                and then Young.Sex = Adult.Sex and then Young.Hand = CS.Dominant (I),
                "a birthday fits the new worker in place with the same rig as a reload");
      end;
      for N in 1 .. 45 loop
         CS.Drive (I, Here, CS.Stand, Here);
         CS.Update (1.0 / 30.0, Here);
      end loop;
      Check ((for all Sd in Side => abs (CS.Posed (I).Foot (Sd).Z - Here.Z) < 0.12),
             "both feet stay planted while the new worker stands taller");
   end Birthday;

   procedure Exchange is
      A : constant Vec3 := (800.0, 850.0, 10.0);
      B : constant Vec3 := A + (0.75, 0.75, 0.0);
      To_B : constant Vec3 := Normalize (B - A);
      Eye : constant Vec3 := A + (2.0, 1.0, 2.0);
      Speaker : constant Natural := CS.Spawn_Driven (Random_Genome (815), (Cleric, False, True), A, -1.4);
      Listener : constant Natural := CS.Spawn_Driven (Random_Genome (816), (Lord, True, True), B, 1.0);
      Dom : constant Side := CS.Dominant (Speaker);
      Hand : constant Bone := (if Dom = Left then Hand_L else Hand_R);
      F, G : Frames;
      Facing, Clear : Boolean := True;
      Forward, Nod : Float := 0.0;
   begin
      for N in 0 .. 90 loop
         CS.Drive (Speaker, A, CS.Stand, A);
         CS.Drive (Listener, B, CS.Stand, B);
         if N > 0 then
            CS.Converse (Speaker, B, True, Float (N) / 90.0);
            CS.Converse (Listener, A, False, Float (N) / 90.0);
         end if;
         CS.Update (1.0 / 30.0, Eye);
         Solve (CS.Rig_Of (Speaker), CS.Posed (Speaker), F);
         Solve (CS.Rig_Of (Listener), CS.Posed (Listener), G);
         if N >= 36 then
            Facing := Facing and then Dot (F (Head).Y, To_B) > 0.95 and then Dot (G (Head).Y, To_B) < -0.95;
         end if;
         if N >= 50 then
            Nod := Float'Max (Nod, CS.Posed (Listener).Look_Pitch);
         end if;
         Forward := Float'Max (Forward, Dot (F (Hand).O - F (Chest).O, To_B));
         Clear := Clear and then Dot (G (Chest).O - F (Hand).O, To_B) > 0.35
           and then F (Hand).O.Z < F (Head).O.Z - 0.10;
      end loop;
      Check (Facing and Clear and Forward > 0.30 and Nod > 0.10 and CS.Posed (Speaker).Elbow (Dom) < 0.5,
             "exchange facing each other, wrist forward " & Img (Forward, 3) & " m, answering nod " & Img (Nod, 3));
      CS.Converse (Speaker, B, True, 0.5);
      CS.Update (1.0 / 30.0, Eye);
      CS.Drive (Speaker, A, CS.Stand, A);
      for N in 1 .. 10 loop
         CS.Update (1.0 / 30.0, Eye);
      end loop;
      Check (CS.Posed (Speaker).Elbow (Dom) < 0.5, "an interrupted exchange releases the speaking hand");
      CS.Clear;
      declare
         I : constant Natural := CS.Spawn_Driven (Random_Genome (815), (Cleric, False, True), A, -1.4);
      begin
         CS.Drive (I, A, CS.Stand, A);
         CS.Converse (I, B + (0.0, 0.0, 0.25), True, 0.5);
         CS.Update (0.0, Eye);
         Solve (CS.Rig_Of (I), CS.Posed (I), F);
         Check (Dot (F (Chest).Y, To_B) > 0.99 and then CS.Posed (I).Look_Pitch < -0.15
                and then CS.Posed (I).Elbow (Dom) > 1.0,
                "a paused exchange opens facing uphill with the hand already raised");
      end;
   end Exchange;

   procedure Stored_Saddles is
      package CF renames Castle.Figures;
      Cloth : array (Boolean) of Unsigned_32;
      Clear, Joined, Same : Boolean := True;
      Base : Frame;

      --  Inspect submitted boxes in the supporting face's frame, both
      --  for a full-size stall and for a shorter fitting on a turned cart.
      function Local (J : Natural; X, Y, Z : Float) return Vec3 is
         F : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (J).Bone_Index));
         P : constant Vec3 := Vec3'(Float (F.Ox), Float (F.Oy), Float (F.Oz)) - Base.O
           + Vec3'(Float (F.Xx), Float (F.Xy), Float (F.Xz)) * X
           + Vec3'(Float (F.Yx), Float (F.Yy), Float (F.Yz)) * Y
           + Vec3'(Float (F.Zx), Float (F.Zy), Float (F.Zz)) * Z;
      begin
         return (Dot (P, Base.X) / Dot (Base.X, Base.X), Dot (P, Base.Y) / Dot (Base.Y, Base.Y),
                 Dot (P, Base.Z) / Dot (Base.Z, Base.Z));
      end Local;

      function Corner (J, K : Natural) return Vec3 is
         B : CF.GPU_Box renames CF.Boxes (J);
      begin
         return Local (J, (Float (B.Lx) + Float (K mod 2) * Float (B.Sx)) * Px,
                       (Float (B.Ly) + Float ((K / 2) mod 2) * Float (B.Sy)) * Px,
                       (Float (B.Lz) + Float (K / 4) * Float (B.Sz)) * Px);
      end Corner;
   begin
      for Turned in Boolean loop
         declare
            C : constant Float := Sqrt (0.5);
         begin
            Base := (if Turned then ((C, C, 0.0), (-C * 0.80, C * 0.80, 0.0), (0.0, 0.0, 0.9), (800.0, 850.0, 1.4))
                     else (O => (800.0, 850.0, 1.35), others => <>));
         end;
         for Is_Lord in Boolean loop
            CF.Begin_Frame;
            Castle.Props.Put_Stored_Saddle (Base, Is_Lord);
            --  Saddle, bracket, both stirrups and two closed leather loops.
            if CF.Box_Count /= 11 + 8 + 6 + 20 or else CF.Figure_Count > 4 then
               Check (False, "all parts of the stored saddle fit in four figures");
               return;
            end if;
            Cloth (Is_Lord) := CF.Boxes (0).Layer;
            Joined := Joined and then abs (Corner (0, 0).Z - Corner (12, 4).Z) < 0.001
              and then abs Corner (11, 0).Y < 0.001;
            for J in 0 .. CF.Box_Count - 1 loop
               for K in 0 .. 7 loop
                  declare
                     P : constant Vec3 := Corner (J, K);
                  begin
                     Clear := Clear and then abs P.X <= 0.44 and then P.Y in -0.0001 .. 0.91
                       and then P.Z in -0.69 .. 0.14;
                  end;
               end loop;
            end loop;
            for Ring in 0 .. 1 loop
               --  Both ends of each arch meet their tread.
               for J in 0 .. 1 loop
                  declare
                     Lo : constant Vec3 := Corner (17 + Ring, 0);
                     Hi : constant Vec3 := Corner (17 + Ring, 7);
                     P  : constant Vec3 := Local (20 + Ring * 3 + J, 0.0, 0.0, 1.0);
                  begin
                     Joined := Joined and then P.X in Lo.X .. Hi.X and then P.Y in Lo.Y .. Hi.Y and then P.Z in Lo.Z .. Hi.Z;
                  end;
               end loop;
               for K in 0 .. 9 loop
                  declare
                     First : constant Natural := CF.Box_Count - 20 + Ring * 10;
                     Last : constant Vec3 := Local (First + K, 0.0, 0.0, 1.0);
                     Next : constant Vec3 := Local (First + (K + 1) mod 10, 0.0, 0.0, 0.0);
                  begin
                     Joined := Joined and then Dot (Last - Next, Last - Next) < 0.007 ** 2;
                  end;
               end loop;
            end loop;
            CF.Begin_Frame;
            Castle.Props.Put_Saddle (Base, Base, [others => Base], False, Is_Lord, 1.0);
            Same := Same and then CF.Boxes (0).Layer = Cloth (Is_Lord);
         end loop;
         Same := Same and then Cloth (False) /= Cloth (True);
      end loop;
      CF.Begin_Frame;
      Check (Same, "each stored saddle has the same distinct cloth as on its mount");
      Check (Joined and then Clear, "the saddle rests on the arm, stirrups meet the treads and closed reins clear the wall");
   end Stored_Saddles;
begin
   Stored_Saddles;
   CS.Set_Ground_Source (Ground'Unrestricted_Access);
   CS.Clear;
   CS.Spawn_Lineup (12, (800.0, 850.0, 10.0), 0.0, 405, False);
   Add_Riders;
   for I in 1 .. CS.Count loop
      declare
         K : constant Float := CS.Height_Of (I) / 1.7;
         C : Cloth_Id := New_Cloth (0.8 * K, K);
         Top : Row_Points;
      begin
         for N in 0 .. 90 loop
            declare
               A : constant Float := Float (N) / 25.0;
               Down : constant Float := Float'Max (0.0, Float (N - 42) / 48.0);
               Hip : constant Frame := (X => (Sin (A), -Cos (A), 0.0), Y => (Cos (A), Sin (A), 0.0),
                                        O => (800.0 + Sin (A), 850.0 - Cos (A), 11.0 + 0.03 * Sin (A * 8.0)), others => <>);
               B : constant Frame := Castle.Riding.Saddle (Hip);
               F : Frames;
               function Local (P : Vec3; Base : Frame := B) return Vec3 is
                 (Dot (P - Base.O, Base.X), Dot (P - Base.O, Base.Y), Dot (P - Base.O, Base.Z));
            begin
               CS.Ride (I, B, B.O - B.Z * 1.32 - B.X * (0.78 * Down), Down);
               Solve (CS.Rig_Of (I), CS.Posed (I), F);
               for U in 1 .. Nu loop
                  declare
                     T : constant Float := Float (U - 1) / Float (Nu - 1);
                  begin
                     Top (U) := F (Upper_Arm_L).O * (1.0 - T) + F (Upper_Arm_R).O * T
                       - B.Y * ((0.07 + 0.06 * Sin (Ada.Numerics.Pi * T)) * K) + B.Z * (0.03 * K);
                  end;
               end loop;
               if N > 0 then
                  Pin (C, Top);
                  Step (C, 1.0 / 30.0, [], 10.0);
               end if;
               Drape (C, Castle.Riding.Folds (Top, B, K, Down), (if N = 0 then 0.0 else 0.019));
               if Point (C, 1, 1) /= Top (1)
                 or else (Down = 0.0 and then (Local (Point (C, 3, Nv)).Y > -0.55
                          or else Local (Point (C, 3, Nv)).Z not in -0.06 .. 0.015))
                 or else (N = 90 and then Local (Point (C, 3, Nv)).X > -0.4)
               then
                  Misses := Misses + 1;
               end if;
               --  Test the panel interiors too. Clear particles alone
               --  can still straddle a raised piece of the saddle.
               for U in 1 .. Nu - 1 loop
                  for J in 1 .. Nv - 1 loop
                     for S in 0 .. 8 loop
                        declare
                           T : constant Float := Float (S mod 3) * 0.5;
                           V : constant Float := Float (S / 3) * 0.5;
                           X : constant Vec3 := (Point (C, U, J) * (1.0 - T) + Point (C, U + 1, J) * T) * (1.0 - V)
                             + (Point (C, U, J + 1) * (1.0 - T) + Point (C, U + 1, J + 1) * T) * V;
                           P : constant Vec3 := Local (X);
                           Boot : constant Vec3 := Local (X, F (Foot_R));
                        begin
                           if (abs P.X < 0.222 and then P.Y in -0.30 .. -0.21 and then P.Z < 0.13)
                             or else (abs P.X < 0.20 and then P.Y in -0.72 .. -0.43 and then P.Z < -0.065)
                           then
                              Hits := Hits + 1;
                           end if;
                           if abs Boot.X < 0.05 and then Boot.Y in -0.075 .. 0.175 and then Boot.Z in -0.10 .. 0.0 then
                              Boots := Boots + 1;
                           end if;
                        end;
                     end loop;
                  end loop;
               end loop;
            end;
         end loop;
         Free (C);
      end;
   end loop;
   CS.Clear;
   Exchange;
   CS.Clear;
   Birthday;
   CS.Clear;
   CS.Set_Ground_Source (null);
   Check (Misses = 0 and Hits = 0 and Boots = 0, "riding and sliding down, missed folds" & Misses'Image
          & ", saddle or rump contacts" & Hits'Image & ", boot contacts" & Boots'Image);
end Check_Riding;
