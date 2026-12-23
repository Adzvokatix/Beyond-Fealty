separate (Serf_Check)
procedure Check_Scaffold is
   use Castle.Construction;
   package CS renames Castle.Serfs;
   package CF renames Castle.Figures;
   package EQ renames Castle.Equipment;
   Base : constant Vec3 := (832.0, 848.0, 10.0);
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Eye : constant Vec3 := Base + (1.0, 2.0, 3.0);
   N : constant := 24;
   Stages : array (1 .. N) of Scaffold;
   Hands : array (1 .. N) of Side;
   Issued : constant CS.Tool_View := (True, [EQ.Builders_Roll => True, others => False], EQ.At_Rest);
   Paused : array (1 .. N) of Frames;
   Missed, Through, Turned, Clipped, Exposed : Natural := 0;
   Slip, Error_M, Replay : Float := 0.0;
   Stowed : Natural := 0;

   function Length (V : Vec3) return Float is (Sqrt (Dot (V, V)));

   function Grip_Height (J : Positive; S : Scaffold; Opening : Float) return Float is
      R : constant Rig := CS.Rig_Of (J);
   begin
      return Float'Min (R.Hip - 0.135 + R.Joint (Chest).Z + R.Joint (Upper_Arm_L).Z,
                        Scaffold_Height (S, Opening) + Scaffold_Grip_M - 0.05);
   end Grip_Height;

   --  Measure the boxes actually submitted. Include the soles,
   --  handholds, ends of the sliding stays and raised boards.
   function Fits (S : Scaffold; Opening : Float; Wing : Scaffold_Side := 0) return Boolean is
      Low : Float := Float'Last;
      High : Float := Float'First;
      Floor : constant Float := S.Base.Z + Scaffold_Lift (Opening);
      Axis : constant Vec3 := Scaffold_Across (S) * Float (Wing);
      Far_Edge : Float := 0.0;
      Grounded : Natural := 0;
   begin
      CF.Begin_Frame;
      Castle.Props.Show_Scaffold (S, Opening, Wing);
      for K in 0 .. CF.Box_Count - 1 loop
         declare
            B : CF.GPU_Box renames CF.Boxes (K);
            F : CF.GPU_Bone renames CF.Bones (Natural (B.Bone_Index));
            Vertical : constant Vec3 := (Float (F.Xz), Float (F.Yz), Float (F.Zz));
            Start : constant Float := Float (F.Oz) + Px * Dot (Vertical, (Float (B.Lx), Float (B.Ly), Float (B.Lz)));
            X : constant Float := Vertical.X * Float (B.Sx) * Px;
            Y : constant Float := Vertical.Y * Float (B.Sy) * Px;
            Z : constant Float := Vertical.Z * Float (B.Sz) * Px;
            Bottom : constant Float := Start + Float'Min (0.0, X) + Float'Min (0.0, Y) + Float'Min (0.0, Z);
            Top : constant Float := Start + Float'Max (0.0, X) + Float'Max (0.0, Y) + Float'Max (0.0, Z);
         begin
            Low := Float'Min (Low, Bottom);
            High := Float'Max (High, Top);
            if Wing /= 0 and then Opening = 1.0 then
               declare
                  Centre : constant Float := Dot ((Float (F.Ox), Float (F.Oy), Float (F.Oz)) - S.Base, Axis);
                  Along : constant Float := Dot ((Float (F.Yx), Float (F.Yy), Float (F.Yz)), Axis);
               begin
                  if abs (Bottom - Floor) < 0.002 and then Centre > Scaffold_Half_M then
                     Grounded := Grounded + 1;
                  end if;
                  if abs (Top - Scaffold_Top (S).Z) < 0.002 then
                     Far_Edge := Float'Max (Far_Edge, Centre + 0.5 * abs Along * Float (B.Sy) * Px);
                  end if;
               end;
            end if;
         end;
      end loop;
      return CF.Box_Count > 0 and then abs (Low - Floor) < 0.002
        and then (Wing = 0 or else Opening < 1.0 or else
                    (Grounded = 3 and then abs (Far_Edge - Scaffold_Span_M - Scaffold_Half_M) < 0.002))
        and then abs (High - Floor - Scaffold_Height (S, Opening) - Scaffold_Grip_M) < 0.002
        and then (Opening > 0.0 or else High < Base.Z + 2.0);
   end Fits;

   function Wall (S : Scaffold) return Stroke is
     (Press_Daub, Scaffold_Top (S) + S.Forward * 0.68 + Up * 0.875, 0.59, 0);

   procedure Sample (U, Dt : Float; Fresh : Boolean := False) is
   begin
      for J in Stages'Range loop
         declare
            S : Scaffold renames Stages (J);
            P : constant Vec3 := Scaffold_At (S, U);
         begin
            --  Even a stale work request must leave both hands free.
            CS.Drive (J, P, CS.Pick, Wall (S).Target, Building => (if Fresh then At_Rest else Wall (S)), Tools => Issued);
            CS.Perch (J, P.Z - Base.Z);
            --  A stale offset must never pull a climber off the rails.
            CS.On_Scaffold (J, S, U, Offset => (if U < 1.0 then Scaffold_Span_M else 0.0));
         end;
      end loop;
      CS.Update (Dt, Eye);
      CS.Submit;
      if Fresh then
         Stowed := CF.Box_Count;
      elsif U < 1.0 then
         Exposed := Exposed + Boolean'Pos (CF.Box_Count /= Stowed);
      else
         Exposed := Exposed + Boolean'Pos (CF.Box_Count <= Stowed);
      end if;

      for J in Stages'Range loop
         declare
            F : constant Frames := CS.Frames_Of (J);
            S : Scaffold renames Stages (J);
            Rt : constant Vec3 := (S.Forward.Y, -S.Forward.X, 0.0);
            Level : constant Float := Float (S.Rungs) * Scaffold_Rise_M;
            Boots, Rails : Natural := 0;
         begin
            if Fresh then
               Paused (J) := F;
            elsif U = 0.50 then
               for B in Bone loop
                  Replay := Float'Max (Replay, Length (F (B).O - Paused (J) (B).O));
               end loop;
            end if;
            Turned := Turned + Boolean'Pos (Dot (F (Pelvis).Y, S.Forward) < 0.80);
            for Sd in Side loop
               declare
                  Sign : constant Float := (if Sd = Left then -1.0 else 1.0);
                  Foot : Frame renames F (if Sd = Left then Foot_L else Foot_R);
                  Palm : constant Vec3 := Place (F (if Sd = Left then Hand_L else Hand_R), (0.0, 0.0, -1.0));
                  Sole : constant Vec3 := Place (Foot, (0.0, 0.0, -2.0)) - Base;
                  X : constant Float := Dot (Sole, S.Forward);
                  Toe : constant Float := X + 0.175;
                  Height : constant Float := Scaffold_Rise_M * Float'Rounding (Sole.Z / Scaffold_Rise_M);
                  Planted : constant Boolean :=
                    (abs (X + 0.15 - Scaffold_Edge_M) < 0.002 and then abs (Sole.Z - Height) < 0.002
                     and then Height < Level - 0.01)
                    or else (X - 0.075 >= Scaffold_Edge_M and then Toe <= 2.0 * Scaffold_Deck_M - Scaffold_Edge_M
                             and then abs (Sole.Z - Level) < 0.002);
                  Held : constant Boolean :=
                    abs (Dot (Palm - Base, S.Forward) - Scaffold_Edge_M) < 0.002
                    and then abs (Dot (Palm - Base, Rt) - Sign * Scaffold_Rail_M) < 0.002
                    and then Palm.Z - Base.Z in 0.0 .. Level + 0.84;
               begin
                  Boots := Boots + Boolean'Pos (Planted);
                  Rails := Rails + Boolean'Pos (Held);
                  Clipped := Clipped + Boolean'Pos (In_Head (CS.Rig_Of (J), F, Palm) >= 0.0);
                  if Sole.Z - Level in -0.14 .. -0.002 and then Toe > Scaffold_Edge_M - 0.0275 then
                     Through := Through + 1;
                  end if;
                  if U = 1.0 then
                     Slip := Float'Max (Slip, abs (Sole.Z - Level));
                  end if;
               end;
            end loop;
            --  Release the two top handholds only when both soles
            --  are on the deck. Otherwise keep three points of contact.
            if (Boots < 2 or else U * Float (S.Rungs + 1) < Float (S.Rungs) + 0.65)
              and then Boots + Rails < 3
            then
               Missed := Missed + 1;
            end if;
            if U = 1.0 then
               declare
                  G : constant Castle.Wrights.Grip := Castle.Wrights.Held (F, CS.Heading (J), Hands (J), Wall (S));
               begin
                  Error_M := Float'Max (Error_M, Length (G.Tool.O - Wall (S).Target));
               end;
            end if;
         end;
      end loop;
   end Sample;

   function Spawn (Phase : Float) return Boolean is
   begin
      CS.Clear;
      for J in Stages'Range loop
         declare
            G : Genome := Random_Genome (Derive (3171, U64 (J)));
            A : constant Float := Float ((J - 1) mod 8) * 0.785398163;
         begin
            Stages (J) := (Base, (Cos (A), Sin (A), 0.0), 1 + (J - 1) mod 12);
            G.Height := (if J <= 12 then 1.50 else 1.90);
            G.Sex := (if J mod 2 = 0 then Female else Male);
            G.Hand := (if J mod 3 = 0 then Left else Right);
            Hands (J) := G.Hand;
            if CS.Spawn_Driven (G, (Forester, False, False), Scaffold_At (Stages (J), Phase), A + 1.0) /= J then
               Check (False, "missing scaffold worker" & J'Image);
               return False;
            end if;
         end;
      end loop;
      return True;
   end Spawn;

   procedure Set_And_Pack is
      --  Sample ended at the foot of the ladder. Match those exact
      --  contacts before climbing and after the return to ground.
      Ready : array (1 .. N) of Frames;
      Boots, Rails, Peg, Jump, Resume : Float := 0.0;
      Drop : Float := Float'Last;
      Clear : Boolean := True;

      procedure Frame_At (Opening, Dt : Float) is
      begin
         for J in Stages'Range loop
            CS.Drive (J, Base, CS.Pick, Wall (Stages (J)).Target, Building => Wall (Stages (J)), Tools => Issued);
            CS.Perch (J, 0.0);
            CS.On_Scaffold (J, Stages (J), 0.0, Opening);
         end loop;
         CS.Update (Dt, Eye);
         CS.Submit;
         Clear := Clear and then CF.Box_Count = Stowed;
         for J in Stages'Range loop
            declare
               F : constant Frames := CS.Frames_Of (J);
               S : Scaffold renames Stages (J);
               Rt : constant Vec3 := (S.Forward.Y, -S.Forward.X, 0.0);
            begin
               if Dt = 0.0 then
                  Paused (J) := F;
               elsif Opening = 0.77 then
                  for B in Bone loop
                     Resume := Float'Max (Resume, Length (F (B).O - Paused (J) (B).O));
                  end loop;
               end if;
               if Opening >= 0.9999 then
                  for B in Bone loop
                     Jump := Float'Max (Jump, Length (F (B).O - Ready (J) (B).O));
                  end loop;
               elsif Opening in 0.73 .. 0.81 then
                  Drop := Float'Min (Drop, Ready (J) (Pelvis).O.Z - F (Pelvis).O.Z);
               end if;
               for Sd in Side loop
                  declare
                     Sign : constant Float := (if Sd = Left then -1.0 else 1.0);
                     Foot : constant Bone := (if Sd = Left then Foot_L else Foot_R);
                     Hand : constant Bone := (if Sd = Left then Hand_L else Hand_R);
                     Palm : constant Vec3 := Place (F (Hand), (0.0, 0.0, -1.0));
                     High : constant Float := Grip_Height (J, S, Opening);
                     Post : constant Vec3 := Base + Rt * (Sign * Scaffold_Rail_M) + Up * Scaffold_Lift (Opening);
                  begin
                     Boots := Float'Max (Boots, Length (F (Foot).O - Ready (J) (Foot).O));
                     Clear := Clear and then In_Head (CS.Rig_Of (J), F, Palm) < 0.0;
                     if Sd /= Hands (J) or else Opening <= 0.54 then
                        Rails := Float'Max (Rails, Length (Palm - (Post + S.Forward * Scaffold_Front (Opening) + Up * High)));
                     elsif Opening in 0.73 .. 0.81 then
                        Peg := Float'Max (Peg, Length (Palm - (Post + S.Forward * Scaffold_Pin_Y (Opening) + Up * Scaffold_Pin_Z)));
                     end if;
                  end;
               end loop;
            end;
         end loop;
      end Frame_At;
   begin
      for J in Ready'Range loop
         Ready (J) := CS.Frames_Of (J);
      end loop;
      if not Spawn (0.0) then
         return;
      end if;
      Frame_At (0.77, 0.0);
      for T in 0 .. 200 loop
         Frame_At (Float (100 - abs (T - 100)) / 100.0, 1.0 / 30.0);
         if T = 99 or else T = 100 then
            Frame_At (0.9999, 1.0 / 30.0);
         end if;
      end loop;
      Check (Clear and then Rails < 0.002 and then Peg < 0.002 and then Boots < 0.002 and then Drop > 0.17,
             "set and pack, rail error " & Img (Rails, 4) & " m, peg " & Img (Peg, 4) & " m, boots "
             & Img (Boots, 4) & " m, kneel " & Img (Drop, 3) & " m, hands clear " & Clear'Image);
      Check (Resume < 0.002 and then Jump < 0.002,
             "paused mid-pin " & Img (Resume, 4) & " m, transition to first rung " & Img (Jump, 4) & " m");
      --  Once packed, a new job on the ground can use both hands.
      for J in Stages'Range loop
         declare
            Mark : constant Vec3 := Base + Stages (J).Forward * 0.68 + Up * 0.875;
         begin
            CS.Drive (J, Base, CS.Pick, Mark, Building => (Press_Daub, Mark, 0.59, 0), Tools => Issued);
            CS.Perch (J, 0.0);
            CS.On_Scaffold (J, No_Scaffold, 0.0, 0.0);
         end;
      end loop;
      CS.Update (1.0 / 30.0, Eye);
      CS.Submit;
      Check (CF.Box_Count > Stowed, "daub returns to the hands after packing the bay");
   end Set_And_Pack;

   procedure Transport is
      Joined : array (1 .. N) of Frames;
      Error, Jump, Resume : Float := 0.0;
      Low, High : Float := 0.0;
      Steps : Flags := [others => False];
      Tools_Away, Clear, Shape : Boolean := True;

      procedure Carry (Held, Stride, D, Dt : Float; Compare : Boolean := False) is
      begin
         for J in Stages'Range loop
            declare
               S : Scaffold renames Stages (J);
               P : constant Vec3 := Base + S.Forward * D;
            begin
               CS.Drive (J, P, CS.Pick, Wall (S).Target, Building => Wall (S), Tools => Issued);
               CS.Perch (J, 0.0);
               CS.Carry_Scaffold (J, S.Forward, Held, Stride);
            end;
         end loop;
         CS.Update (Dt, Eye);
         CS.Submit;
         Tools_Away := Tools_Away and then CF.Box_Count = Stowed;
         for J in Stages'Range loop
            declare
               S : constant Scaffold := CS.Scaffold_In_Hand (J);
               F : constant Frames := CS.Frames_Of (J);
               Rt : constant Vec3 := Cross (S.Forward, Up);
               Lift : constant Float := S.Base.Z + Scaffold_Lift (0.0) - Base.Z;
            begin
               Shape := Shape and then S.Rungs = 3 and then S.Forward = Stages (J).Forward
                 and then (Held > 0.0 or else abs Lift < 0.002) and then Fits (S, 0.0);
               if Dt = 0.0 then
                  Paused (J) := F;
               elsif Held = 0.60 then
                  for B in Bone loop
                     Resume := Float'Max (Resume, Length (F (B).O - Paused (J) (B).O));
                  end loop;
               end if;
               if Compare then
                  Joined (J) := F;
               elsif Stride = 1.0 then
                  Low := Float'Min (Low, Lift);
                  High := Float'Max (High, Lift);
               end if;
               for Sd in Side loop
                  declare
                     Sign : constant Float := (if Sd = Left then -1.0 else 1.0);
                     Foot : Frame renames F (if Sd = Left then Foot_L else Foot_R);
                     Palm : constant Vec3 := Place (F (if Sd = Left then Hand_L else Hand_R), (0.0, 0.0, -1.0));
                     Rail : constant Vec3 := S.Base + Rt * (Sign * Scaffold_Rail_M) + S.Forward * Scaffold_Front (0.0)
                       + Up * (Scaffold_Lift (0.0) + Grip_Height (J, S, 0.0));
                  begin
                     if Stride = 1.0 and then Place (Foot, (0.0, 0.0, -2.0)).Z > Base.Z + 0.03 then
                        Steps (Sd) := True;
                     end if;
                     if Held >= 0.28 then
                        Error := Float'Max (Error, Length (Palm - Rail));
                     end if;
                     Clear := Clear and then In_Head (CS.Rig_Of (J), F, Palm) < 0.0;
                  end;
               end loop;
            end;
         end loop;
      end Carry;
   begin
      if not Spawn (0.0) then
         return;
      end if;
      Low := Float'Last;
      Carry (0.60, 0.0, 0.0, 0.0);
      for T in 0 .. 30 loop
         Carry (Float (T) / 30.0, 0.0, 0.0, 1.0 / 30.0);
      end loop;
      for T in 1 .. 90 loop
         Carry (1.0, Float'Min (1.0, Float (Integer'Min (T, 90 - T)) / 15.0), Float (T) / 25.0,
                1.0 / 30.0, Compare => T = 90);
      end loop;
      --  The carrier hands the very same frame to the setting pose,
      --  for a low wall as well as a twelve-rise gable.
      for J in Stages'Range loop
         declare
            S : Scaffold := Stages (J);
         begin
            S.Base := Base + S.Forward * 3.6;
            CS.Drive (J, S.Base, CS.Stand, S.Base, Tools => Issued);
            CS.On_Scaffold (J, S, 0.0, 0.0);
            for K in 0 .. 100 loop
               Shape := Shape and then Fits (S, Float (K) / 100.0);
            end loop;
         end;
      end loop;
      CS.Update (1.0 / 30.0, Eye);
      CS.Submit;
      for J in Stages'Range loop
         for B in Bone loop
            Jump := Float'Max (Jump, Length (CS.Frames_Of (J) (B).O - Joined (J) (B).O));
         end loop;
      end loop;
      for T in reverse 0 .. 90 loop
         Carry (1.0, Float'Min (1.0, Float (Integer'Min (T, 90 - T)) / 15.0), Float (T) / 25.0, 1.0 / 30.0);
      end loop;
      for T in reverse 0 .. 30 loop
         Carry (Float (T) / 30.0, 0.0, 0.0, 1.0 / 30.0);
      end loop;
      Check (Steps (Left) and then Steps (Right) and then Low > 0.0 and then High - Low > 0.005 and then Shape,
             "folded frame clears the ground and lintel, both feet step, lift " & Img (Low, 4) & " to " & Img (High, 4));
      Check (Tools_Away and then Clear and then Error < 0.002 and then Jump < 0.002 and then Resume < 0.002,
             "carry both ways, empty hands on posts " & Img (Error, 4) & " m, join " & Img (Jump, 4)
             & " m, paused pickup " & Img (Resume, 4) & " m");
   end Transport;

   procedure Cross_Deck is
      Shape, Stowed_Work, Contact : Boolean := True;
      Boots : array (Side) of Boolean := [others => False];
      Error, Face : Float := 0.0;

      procedure Step (Offset : Float; Walking : Boolean) is
         function Job (S : Scaffold) return Stroke is
           (Wall (S) with delta Target => Wall (S).Target + Scaffold_Across (S) * Offset);
      begin
         for J in Stages'Range loop
            declare
               S : Scaffold renames Stages (J);
               P : constant Vec3 := Scaffold_Top (S) + Scaffold_Across (S) * Offset;
            begin
               CS.Drive (J, P, CS.Pick, Job (S).Target, Building => Job (S), Tools => Issued);
               CS.Perch (J, P.Z - Base.Z);
               CS.On_Scaffold (J, S, 1.0, Offset => Offset, Walking => Walking);
            end;
         end loop;
         CS.Update (1.0 / 32.0, Eye);
         CS.Submit;
         Stowed_Work := Stowed_Work and then (if Walking then CF.Box_Count = Stowed else CF.Box_Count > Stowed);
         for J in Stages'Range loop
            declare
               F : constant Frames := CS.Frames_Of (J);
               S : Scaffold renames Stages (J);
               Planted : Natural := 0;
            begin
               for Sd in Side loop
                  declare
                     Foot : Frame renames F (if Sd = Left then Foot_L else Foot_R);
                     Palm : constant Vec3 := Place (F (if Sd = Left then Hand_L else Hand_R), (0.0, 0.0, -1.0));
                     Sole : constant Vec3 := Place (Foot, (0.0, 0.0, -2.0)) - Scaffold_Top (S);
                     X : constant Float := Dot (Sole, Scaffold_Across (S)) + (if Sd = Left then 0.095 else -0.095);
                     Mark : constant Float := Float'Rounding (X / Scaffold_Step_M) * Scaffold_Step_M;
                  begin
                     Boots (Sd) := Boots (Sd) or else Sole.Z > 0.025;
                     if abs Sole.Z < 0.002 and then abs (X - Mark) < 0.002 then
                        Planted := Planted + 1;
                     end if;
                     Contact := Contact and then Sole.Z > -0.002 and then In_Head (CS.Rig_Of (J), F, Palm) < 0.0;
                     Error := Float'Max (Error, abs (Dot (Sole, S.Forward) + 0.055));
                     if Offset = 0.0 or else not Walking then
                        Error := Float'Max (Error, abs (X - Offset));
                     end if;
                  end;
               end loop;
               Contact := Contact and then Planted >= (if Walking and Offset /= 0.0 then 1 else 2);
               if not Walking then
                  declare
                     G : constant Castle.Wrights.Grip := Castle.Wrights.Held (F, CS.Heading (J), Hands (J), Job (S));
                  begin
                     Face := Float'Max (Face, Length (G.Tool.O - Job (S).Target));
                  end;
               end if;
            end;
         end loop;
      end Step;

      Last : constant := Scaffold_Steps * 16;
   begin
      if not Spawn (1.0) then
         return;
      end if;
      for Wing in Scaffold_Side loop
         if Wing /= 0 then
            for S of Stages loop
               for T in 0 .. 20 loop
                  Shape := Shape and then Fits (S, Float (T) / 20.0, Wing);
               end loop;
            end loop;
            for T in 0 .. 2 * Last loop
               Step (Float (Wing * (Last - abs (Last - T))) * Scaffold_Step_M / 16.0, Walking => T /= Last);
            end loop;
         end if;
      end loop;
      Check (Shape and then Contact and then Boots (Left) and then Boots (Right) and then Error < 0.002,
             "side decks, supported" & Shape'Image & ", planted" & Contact'Image & ", drift " & Img (Error, 4) & " m");
      Check (Stowed_Work and then Face < 0.025, "empty hands both ways, daub at both ends " & Img (Face, 4) & " m");
   end Cross_Deck;
begin
   if not Spawn (0.50) then
      return;
   end if;
   Sample (0.50, 0.0, Fresh => True);
   for T in 0 .. 416 loop
      Sample (Float (208 - abs (T - 208)) / 208.0, 1.0 / 30.0);
   end loop;
   Check (Missed = 0 and then Through = 0 and then Turned = 0 and then Clipped = 0,
          "scaffold up and down, missed supports" & Missed'Image & ", through deck" & Through'Image
          & ", facing away" & Turned'Image & ", palms in head" & Clipped'Image);
   Check (Slip < 0.002 and then Error_M < 0.025 and then Stowed > 0 and then Exposed = 0 and then Replay < 0.002,
          "on the boards, slip " & Img (Slip, 4) & " m, daub face " & Img (Error_M, 4)
          & " m, loose work in transit" & Exposed'Image & ", paused climb " & Img (Replay, 4) & " m");
   Set_And_Pack;
   Transport;
   Cross_Deck;
   CS.Clear;
end Check_Scaffold;
