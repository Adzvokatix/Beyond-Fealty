separate (Serf_Check)
procedure Check_Joints is
   package CS renames Castle.Serfs;
   package CF renames Castle.Figures;
   package BV renames Castle.Bodies.Voxels;
   package VM renames Castle.Voxel_Mesh;
   package CW renames Castle.Construction;
   package EQ renames Castle.Equipment;
   use type EQ.Action;
   use type CW.Cut_Kind;
   P : constant Vec3 := (1144.0, 1044.25, 10.0);
   Eye : constant Vec3 := P + (1.0, 2.0, 3.0);
   F : Frames;
   Gaps : array (Bone) of Natural := [others => 0];
   Samples, Bad_Grip, Bad_Head, Stray : Natural := 0;
   Shape, Flush : Boolean := True;
   Linked, Joined : Boolean := True;
   Stretch : Float := 0.0;
   Loose, Taut, Leads : Natural := 0;
   Cuts : Natural := 0;
   Worst : Float := 0.0;
   Bundles : Boolean := True;
   Carried, At_Rest, Missing : Natural := 0;
   Tip_Error, Ear_Error, Rest_Error : Float := 0.0;
   Rail_Gap, Wheel_Gap, Tail_Gap, Facing : Float := 1.0;
   function Ground (Bx, By, Bz : Integer) return Boolean is
      pragma Unreferenced (Bx, By);
   begin
      return Bz < 40;
   end Ground;

   --  Reconstruct the matrices actually sent to the GPU, including
   --  the smaller head and the high-resolution hand grid.
   function Uploaded (B : Bone) return Frame is
      A : CF.GPU_Bone renames CF.Bones (Natural (CF.Vox_List (0).Bone_First) + Bone'Pos (B));
   begin
      return ((Float (A.Xx), Float (A.Xy), Float (A.Xz)),
              (Float (A.Yx), Float (A.Yy), Float (A.Yz)),
              (Float (A.Zx), Float (A.Zy), Float (A.Zz)),
              (Float (A.Ox), Float (A.Oy), Float (A.Oz)));
   end Uploaded;

   --  A joint passes if a solid cell centre of the child lies inside
   --  a solid cell of its parent, or vice versa. Exclude the second
   --  hand shape from the search even though it shares the grid.
   function Meets (A, B : Bone; Closed : Boolean) return Boolean is
      U : constant VM.Part := BV.Part_Of (A);
      V : constant VM.Part := BV.Part_Of (B);
      function Visible (Part : Bone; Z : Integer) return Boolean is
        (Part not in Hand_L | Hand_R or else (Z >= 3) = Closed);
      function Cell (D, Axis : Vec3; Offset : Integer) return Integer is
        (Integer (Float'Floor (Dot (D, Axis) / (VM.Vx * Dot (Axis, Axis)))) - Offset);
   begin
      for K in 0 .. U.Nz - 1 loop
         if Visible (A, K + U.Oz) then
            for J in 0 .. U.Ny - 1 loop
               for I in 0 .. U.Nx - 1 loop
                  if U.G (I, J, K) /= 0 then
                     declare
                        D : constant Vec3 := F (A).O - F (B).O
                          + (F (A).X * (Float (I + U.Ox) + 0.5) + F (A).Y * (Float (J + U.Oy) + 0.5)
                             + F (A).Z * (Float (K + U.Oz) + 0.5)) * VM.Vx;
                        X : constant Integer := Cell (D, F (B).X, V.Ox);
                        Y : constant Integer := Cell (D, F (B).Y, V.Oy);
                        Z : constant Integer := Cell (D, F (B).Z, V.Oz);
                     begin
                        if X in 0 .. V.Nx - 1 and then Y in 0 .. V.Ny - 1 and then Z in 0 .. V.Nz - 1
                          and then Visible (B, Z + V.Oz) and then V.G (X, Y, Z) /= 0
                        then
                           return True;
                        end if;
                     end;
                  end if;
               end loop;
            end loop;
         end if;
      end loop;
      return False;
   end Meets;

   procedure Inspect (I : Positive; Both : Boolean; Work : EQ.Hand_Work := EQ.At_Rest;
                      Spade : Boolean := False; Lead_Axis : Vec3 := (0.0, 0.0, 0.0)) is
      Rig_Frames : constant Frames := CS.Frames_Of (I);
      Dom : constant Side := CS.Dominant (I);
      Grip : constant Frame := (if Spade then CS.Shovel_Held (I, Rig_Frames)
                               elsif Work.Kind = EQ.Free then CS.Axe_Held (I, Rig_Frames)
                               else Castle.Hand_Tools.In_Hand (Rig_Frames, CS.Heading (I), Dom, Work));
      Leading : constant Boolean := Dot (Lead_Axis, Lead_Axis) > 0.0;
      Axis : constant Vec3 := (if Leading then Normalize (Lead_Axis)
                               elsif Work.Kind = EQ.Dip_Bucket then Grip.X
                               elsif Castle.Hand_Tools.Holding_Tray (Work) or else Work.Kind in EQ.Crock_Work
                               then Grip.Y else Grip.Z);
      Main : constant Bone := (if Dom = Left then Hand_L else Hand_R);
      function Closed (B : Bone) return Boolean is
        (Both or else Castle.Hand_Tools.Gathering_Stems (Work)
         or else ((Leading or else Work.Kind in EQ.Dip_Bucket | EQ.Reap_Straw) and then B = Main));
      function Length (V : Vec3) return Float is (Sqrt (Dot (V, V)));
   begin
      Samples := Samples + 1;
      for B in Bone loop
         F (B) := Uploaded (B);
         if B /= Pelvis and then not Meets (B, Parent (B), Closed (B)) and then not Meets (Parent (B), B, Closed (B)) then
            Gaps (B) := Gaps (B) + 1;
            Put_Line ("  gap " & B'Image & " " & Work.Kind'Image & " " & Dom'Image
                      & " sample" & Samples'Image & " t=" & Img (Work.Progress, 3));
         end if;
         if B in Forearm_L | Forearm_R then
            --  A row behind the pivot swings out of the sleeve when bent.
            --  Inspect occupied cells, allowing for padding in the part.
            declare
               U : constant VM.Part := BV.Part_Of (B);
            begin
               Flush := Flush and then
                 (for all K in Integer'Max (0, -U.Oz) .. U.Nz - 1 =>
                    (for all J in 0 .. U.Ny - 1 => (for all X in 0 .. U.Nx - 1 => U.G (X, J, K) = 0)));
            end;
         end if;
         if B in Hand_L | Hand_R then
            declare
               H : constant VM.Part := BV.Part_Of (B);
               Fingers : Natural := 0;
               Solid : Boolean := False;
               Centre : constant Vec3 := F (B).O + F (B).Z * (VM.Vx * (if Closed (B) then 12.0 else -6.0));
               Palm : constant Vec3 := Rig_Frames (B).O - Rig_Frames (B).Z * Px;
               Through : constant Vec3 :=
                 (if B = Main then Axis elsif Spade then Grip.X
                  elsif Castle.Hand_Tools.Gathering_Stems (Work) then Normalize (Palm - Work.Target) else Axis);
            begin
               if Closed (B) and then (abs (Dot (F (B).Y, Through) - BV.Hand_Scale) > 0.001
                  or else Length (Centre - Palm) > 0.0005)
               then
                  Bad_Grip := Bad_Grip + 1;
               end if;
               --  Count distinct digits in a cross section below the knuckles.
               for Y in 0 .. H.Ny - 1 loop
                  declare
                     Now : constant Boolean := (for some X in 0 .. H.Nx - 1 => H.G (X, Y, -14 - H.Oz) /= 0);
                  begin
                     if Now and then not Solid then
                        Fingers := Fingers + 1;
                     end if;
                     Solid := Now;
                  end;
               end loop;
               Shape := Shape and then Fingers = 4 and then abs (Length (F (B).Y) * VM.Vx * 12.0 - 0.10) < 0.0001
                 and then (for all Y in -6 .. 5 => H.G (-H.Ox, Y - H.Oy, -7 - H.Oz) /= 0)
                 and then H.G ((if B = Hand_L then 6 else -7) - H.Ox, 4 - H.Oy, -11 - H.Oz) /= 0;
            end;
         elsif B = Head and then Length (F (B).Z) not in 0.88 .. 0.94 then
            Bad_Head := Bad_Head + 1;
         end if;
      end loop;
      for K in 0 .. CF.Vox_List_Count - 1 loop
         declare
            Q : CF.GPU_Vox_Quad renames CF.Vox_List (K);
            B : constant Bone := Bone'Val (Shift_Right (Q.B, 11) and 15);
         begin
            if B in Hand_L | Hand_R and then (Natural (Shift_Right (Q.A, 12) and 63) >= 23) /= Closed (B) then
               Stray := Stray + 1;
            end if;
         end;
      end loop;
   end Inspect;

   --  Inner face at the middle of the submitted hook, after the
   --  handle, ferrule and ten segments of the curve.
   function Drawn_Edge return Vec3 is
      B : CF.GPU_Box renames CF.Boxes (12);
      A : CF.GPU_Bone renames CF.Bones (Natural (B.Bone_Index));
      O : constant Vec3 := (Float (A.Ox), Float (A.Oy), Float (A.Oz));
      X : constant Vec3 := (Float (A.Xx), Float (A.Xy), Float (A.Xz));
      Z : constant Vec3 := (Float (A.Zx), Float (A.Zy), Float (A.Zz));
   begin
      return O + X * (Px * (Float (B.Lx) + Float (B.Sx) * 0.5)) + Z * (Px * Float (B.Lz));
   end Drawn_Edge;

   --  Reconstruct the six lengths as drawn. The rope passes through
   --  the closed fist and leaves a short end on the other side.
   procedure Check_Lead (I : Positive; Halter : Vec3) is
      B : constant Bone := (if CS.Dominant (I) = Left then Hand_L else Hand_R);
      Wrist : constant Frame := CS.Frames_Of (I) (B);
      Palm : constant Vec3 := Wrist.O - Wrist.Z * Px;
      Last, Axis : Vec3 := (0.0, 0.0, 0.0);
      function Close (A, B : Vec3) return Boolean is (Dot (B - A, B - A) < 0.0005 ** 2);
   begin
      if CF.Box_Count /= 6 then
         Linked := False;
         return;
      end if;
      for K in 0 .. 5 loop
         declare
            R : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (K).Bone_Index));
            Start : constant Vec3 := (Float (R.Ox), Float (R.Oy), Float (R.Oz));
            Span : constant Vec3 := (Float (R.Zx), Float (R.Zy), Float (R.Zz));
         begin
            if K = 0 then
               Axis := Span;
               Linked := Linked and then Close (Palm, Start + Normalize (Span) * 0.10);
            else
               Linked := Linked and then Close (Start, Last);
            end if;
            Last := Start + Span;
            if K = 2 then
               declare
                  Drop : constant Float := 0.5 * (Palm.Z + Halter.Z) - Last.Z;
               begin
                  Linked := Linked and then Drop in -0.001 .. 0.141;
                  if Drop > 0.05 then
                     Loose := Loose + 1;
                  elsif abs Drop < 0.001 then
                     Taut := Taut + 1;
                  end if;
               end;
            end if;
         end;
      end loop;
      Linked := Linked and then Close (Last, Halter);
      Leads := Leads + 1;
      Inspect (I, False, Lead_Axis => Axis);
   end Check_Lead;

   --  Read the two timbers and their narrower grips back from the
   --  submitted bones. Each runs from the actual bed through a fist.
   procedure Check_Cart (I : Positive; Bed : Vec3; Turn : Float; Swing : Boolean) is
      Axis : Vec3 := (0.0, 0.0, 0.0);
      function Rod (J : Natural) return CF.GPU_Bone is
        (CF.Bones (Natural (CF.Boxes (J).Bone_Index)));
      function Length (V : Vec3) return Float is (Sqrt (Dot (V, V)));
   begin
      if CF.Box_Count /= (if Swing then 4 else 5) then
         Joined := False;
         return;
      end if;
      for Sd in Side loop
         declare
            Root : constant Vec3 := Castle.Props.Shaft_Root (Bed, Turn, (Sd = Left) xor Swing);
            Wood : constant CF.GPU_Bone := Rod (2 * Side'Pos (Sd));
            Grip : constant CF.GPU_Bone := Rod (2 * Side'Pos (Sd) + 1);
            A : constant Vec3 := (Float (Wood.Ox), Float (Wood.Oy), Float (Wood.Oz));
            B : constant Vec3 := (Float (Grip.Ox), Float (Grip.Oy), Float (Grip.Oz));
            Shaft : constant Vec3 := (Float (Wood.Zx), Float (Wood.Zy), Float (Wood.Zz));
            Tip : constant Vec3 := (Float (Grip.Zx), Float (Grip.Zy), Float (Grip.Zz));
            Wrist : constant Frame := CS.Frames_Of (I) (if Sd = Left then Hand_L else Hand_R);
            Palm : constant Vec3 := Wrist.O - Wrist.Z * Px;
         begin
            Joined := Joined and then Length (Root - A) < 0.0005 and then Length (A + Shaft - B) < 0.0005
              and then Length (Palm - B - Normalize (Tip) * 0.13) < 0.0005 and then abs (Length (Tip) - 0.21) < 0.0005
              and then Dot (Normalize (Shaft), Normalize (Tip)) > 0.999;
            Stretch := Float'Max (Stretch, abs (Length (Shaft + Tip) - 1.25));
            Axis := Normalize (Tip);
         end;
      end loop;
      if not Swing then
         declare
            Tie : constant CF.GPU_Bone := Rod (4);
            A : constant Vec3 := (Float (Tie.Ox), Float (Tie.Oy), Float (Tie.Oz));
            B : constant Vec3 := A + (Float (Tie.Zx), Float (Tie.Zy), Float (Tie.Zz));
            Fw : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
         begin
            Joined := Joined and then abs (Length (B - A) - 0.67) < 0.001
              and then Dot (CS.Posed (I).Pelvis - A, Fw) > 0.30;
         end;
      end if;
      Joined := Joined and then (if Swing then Cos (CS.Heading (I) - Turn) < -0.999
                                 else Cos (CS.Heading (I) - Turn) > 0.999);
      Inspect (I, True, Lead_Axis => Axis);
   end Check_Cart;

   --  Measure the actual rendered vessel. In both hands the ears
   --  line up with the fists. Fully released, the foot sits on the
   --  pad or the chosen ring stone, even for a shorter handler.
   procedure Check_Crock (I : Positive; W : EQ.Hand_Work; Across : Vec3; At_Tail : Boolean) is
      function Length (D : Vec3) return Float is (Sqrt (Dot (D, D)));
      Held : constant Boolean := Castle.Hand_Tools.Holding_Crock (W);
   begin
      Inspect (I, Held, W);
      if CF.Box_Count /= 16 then
         Missing := Missing + 1;
         return;
      end if;
      declare
         A : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (0).Bone_Index));
         O : constant Vec3 := (Float (A.Ox), Float (A.Oy), Float (A.Oz));
         X : constant Vec3 := (Float (A.Xx), Float (A.Xy), Float (A.Xz));
         Z : constant Vec3 := (Float (A.Zx), Float (A.Zy), Float (A.Zz));
      begin
         Tip_Error := Float'Max (Tip_Error, Length (Z - (0.0, 0.0, 1.0)));
         if W.Kind in EQ.Stow_Crock | EQ.Unload_Crock then
            declare
               Distance : constant Float := Dot (W.Tray - O, Across);
               Floor : constant Float := W.Tray.Z - 0.865;
            begin
               --  Both boards stand 1.05 m high. The end board
               --  lies 0.525 to 0.565 m aft of the pad.
               if Distance in 0.36 .. 0.70 then
                  if At_Tail then
                     Tail_Gap := Float'Min (Tail_Gap, O.Z - Floor - 1.05);
                  else
                     Rail_Gap := Float'Min (Rail_Gap, O.Z - Floor - 1.05);
                  end if;
               end if;
               if not At_Tail and then Distance in 0.42 .. 0.82 then
                  Wheel_Gap := Float'Min (Wheel_Gap, O.Z - Floor - 0.90);
               end if;
            end;
         end if;
         if Held then
            for Sd in Side loop
               declare
                  Wrist : constant Frame := CS.Frames_Of (I) (if Sd = Left then Hand_L else Hand_R);
                  Palm : constant Vec3 := Wrist.O - Wrist.Z * Px;
                  Ear : constant Vec3 := O + X * (if Sd = Left then -EQ.Crock_Half_M else EQ.Crock_Half_M)
                    + Z * EQ.Crock_Grip_M;
               begin
                  Ear_Error := Float'Max (Ear_Error, Length (Ear - Palm));
               end;
            end loop;
            Carried := Carried + 1;
         elsif (W.Kind = EQ.Unload_Crock and then W.Progress = 0.0)
           or else (W.Kind in EQ.Set_Crock | EQ.Stow_Crock and then W.Progress = 1.0)
         then
            Rest_Error := Float'Max (Rest_Error, Length (O - W.Tray));
            At_Rest := At_Rest + 1;
         end if;
      end;
   end Check_Crock;
begin
   CS.Set_Ground_Source (Ground'Unrestricted_Access);
   --  The smallest shoulders sit on either side of a head wider
   --  than the tunic. Cover both arms and the next size of tunic.
   for Height in 23 .. 26 loop
      for Hand in Side loop
         declare
            G : Genome := Random_Genome (Derive (4242, U64 (Height)), Child => True);
            I : Natural;
         begin
            CS.Clear;
            G.Height := Float (Height) * Px;
            G.Hand := Hand;
            I := CS.Spawn_Driven (G, (Gatherer, Hand = Left, False), P, 0.0);
            for T in 0 .. 24 loop
               declare
                  M : constant CS.Motion_Kind :=
                    (if T = 0 then CS.Stand elsif T <= 6 then CS.Pick elsif T <= 12 then CS.Put_Down
                     elsif T <= 18 then CS.Stir else CS.Chop);
               begin
                  CS.Drive (I, P, M, Work_Spot (I, M));
                  CS.Update ((if T = 0 then 0.0 else 0.12), Eye);
                  CS.Submit;
                  Inspect (I, False);
               end;
            end loop;
         end;
      end loop;
   end loop;

   for J in 1 .. 12 loop
      declare
         G : Genome := Random_Genome (Derive (812, U64 (J)), Elder => J mod 3 = 1);
         I : Positive;
      begin
         CS.Clear;
         G.Hand := (if J mod 2 = 0 then Left else Right);
         I := CS.Spawn_Driven (G, (Gatherer, J mod 4 < 2, False), P, 0.0);
         for T in 0 .. 24 loop
            declare
               A : constant Vec3 := P + (Float (T) * 0.08, 0.0, 0.0);
               Nose : constant Vec3 := A + (-0.70 - 0.065 * Float (T), 0.25 * Cos (Float (T)), 1.05);
            begin
               CS.Drive (I, A, CS.Walk, Nose, Lead => True);
               CS.Update ((if T = 0 then 0.0 else 0.05), Eye);
               CS.Hold_Lead (I, Nose);
               CS.Submit;
               Check_Lead (I, Nose);
            end;
         end loop;
         CS.Drive (I, P, CS.Stand, P);
         CS.Hold_Lead (I, P);
         CS.Update (0.05, Eye);
         CS.Submit;
         Linked := Linked and then CF.Box_Count = 0;
         Inspect (I, False);
         --  Face the axle and follow a semicircle on either wheel.
         --  A direct pull instead keeps the bar behind both hips.
         for Swing in Boolean loop
            CS.Clear;
            for T in 0 .. 54 loop
               declare
                  Turn : constant Float := (if not Swing then 0.78
                    else Float (T) * Ada.Numerics.Pi / (if J mod 2 = 0 then 54.0 else -54.0));
                  Fw : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
                  Cart : constant Vec3 := P + (if Swing then Vec3'(-Fw.Y, Fw.X, 0.0) * 0.4
                                              else Fw * (Float (T) * 0.06));
                  Here : constant Vec3 := Cart + Fw * (if Swing then 2.60 else 2.30);
               begin
                  if T = 0 then
                     I := CS.Spawn_Driven (G, (Gatherer, J mod 4 < 2, False), Here, 1.62);
                  end if;
                  --  While the bed pivots the earlier pull route can
                  --  briefly cut in towards the axle.
                  CS.Drive (I, (if not Swing and then T in 8 .. 12 then Here - Fw * 0.8 else Here), CS.Walk, Here);
                  CS.Hold_Shafts (I, Cart, Turn, Swing);
                  CS.Update ((if T = 0 then 0.0 else 0.1), Eye);
                  CS.Submit;
                  Check_Cart (I, Cart, Turn, Swing);
               end;
            end loop;
            CS.Drive (I, CS.Where (I), CS.Stand, CS.Where (I));
            CS.Update (0.05, Eye);
            CS.Submit;
            Joined := Joined and then CF.Box_Count = 0;
            Inspect (I, False);
         end loop;
      end;
      for Kind in CW.Cut_Kind loop
         declare
            G : Genome := Random_Genome (Derive (899, U64 (J)), Child => Kind = CW.No_Cut and then J mod 3 = 0,
                                        Elder => J mod 3 = 1);
            I : Natural;
            Mark : constant Vec3 := P + (0.68, 0.275, (if Kind = CW.Cut_Stump then 0.0 else 0.87));
         begin
            CS.Clear;
            G.Hand := (if J mod 2 = 0 then Left else Right);
            I := CS.Spawn_Driven (G, (Forester, J mod 4 < 2, False), P, 0.0);
            for T in 0 .. 16 loop
               declare
                  M : constant CS.Motion_Kind :=
                    (if Kind /= CW.No_Cut then CS.Chop
                     elsif T < 3 then CS.Stand elsif T < 10 then CS.Pick else CS.Put_Down);
               begin
                  CS.Drive (I, P, M, (if Kind /= CW.No_Cut then Mark else Work_Spot (I, M)),
                            Cutting => (Kind, Mark, Float (T) / 16.0));
                  CS.Update ((if T = 0 then 0.0 else 0.06), Eye);
                  CS.Submit;
                  if CF.Vox_List_Count = 0 then
                     raise Program_Error with "missing serf mesh";
                  end if;
                  Inspect (I, Kind /= CW.No_Cut);
               end;
            end loop;
         end;
      end loop;
      for Height in -2 .. 2 loop
         declare
            G : Genome := Random_Genome (Derive (899, U64 (J)), Elder => J mod 3 = 1);
            W : EQ.Hand_Work := (Kind => EQ.Reap_Straw, Which => EQ.Sickle, Tray => P + (0.0, 0.43, 0.0),
                                 Food => (if J mod 3 = 0 then EQ.Grain else EQ.Greens),
                                 Amount => J mod 6, others => <>);
            I : Positive;
         begin
            CS.Clear;
            G.Hand := (if J mod 2 = 0 then Left else Right);
            I := CS.Spawn_Driven (G, (Porter, J mod 4 < 2, False), P, 0.0);
            for D in 1 .. 4 loop
               W.Target := P + ((if D mod 2 = 0 then -0.225 else 0.225) * Float (D),
                                0.0, 0.125 + Float (Height) * 0.25);
               for T in 0 .. 10 loop
                  W.Progress := Float (T) / 10.0;
                  CS.Drive (I, P, CS.Pick, W.Target, Log => W.Amount > 0, Shoulder => W.Amount > 0,
                            Tools => (True, [EQ.Sickle => True, others => False], W));
                  CS.Update ((if T = 0 then 0.0 else 0.05), Eye);
                  CS.Submit;
                  Inspect (I, False, W);
                  Bundles := Bundles and then CF.Box_Count = 19 + 6 * Boolean'Pos (T >= 3) + 10 * Boolean'Pos (W.Amount > 0);
                  if T >= 3 then
                     declare
                        A : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (19).Bone_Index));
                        O : constant Vec3 := (Float (A.Ox), Float (A.Oy), Float (A.Oz));
                        Z : constant Vec3 := (Float (A.Zx), Float (A.Zy), Float (A.Zz));
                        Palm : constant Frame := CS.Frames_Of (I) (if G.Hand = Left then Hand_R else Hand_L);
                        D : constant Vec3 := O + Z - (Palm.O - Palm.Z * Px);
                     begin
                        Bundles := Bundles and then O = W.Target and then Dot (D, D) < 0.0005 ** 2;
                     end;
                  end if;
                  if T >= 8 then
                     declare
                        Delta_Edge : constant Vec3 := Drawn_Edge - W.Target;
                        Miss : constant Float := Sqrt (Dot (Delta_Edge, Delta_Edge));
                     begin
                        Cuts := Cuts + 1;
                        Worst := Float'Max (Worst, Miss);
                     end;
                  end if;
               end loop;
            end loop;
         end;
      end loop;
      for Kind in EQ.Strike_Stone .. EQ.Dip_Bucket loop
         declare
            G : Genome := Random_Genome (Derive (899, U64 (J)), Elder => J mod 3 = 1);
            Pick : constant Boolean := Kind = EQ.Strike_Stone;
            K : constant EQ.Tool := (if Pick then EQ.Pickaxe else EQ.Bucket);
            Gear : EQ.Kit := EQ.Empty;
            W : EQ.Hand_Work := (Kind => Kind, Which => K, others => <>);
            I : Natural;
         begin
            CS.Clear;
            G.Hand := (if J mod 2 = 0 then Left else Right);
            I := CS.Spawn_Driven (G, (Porter, J mod 4 < 2, False), P, 0.0);
            Gear (K) := True;
            W.Target := P + (if not Pick then (0.42, 0.12, -0.25)
                             elsif J mod 4 < 2 then (1.29, 0.10, 0.50) else (0.48, 0.14, -0.25));
            for T in 0 .. 16 loop
               W.Amount := (if Pick or else T <= 8 then 0 else 1);
               W.Progress := (if Pick then Float (T) / 16.0 else Float (T - W.Amount * 8) / 8.0);
               CS.Drive (I, P, CS.Put_Down, W.Target, Buckets => W.Amount > 0, Tools => (True, Gear, W));
               CS.Update ((if T = 0 then 0.0 else 0.06), Eye);
               CS.Submit;
               Inspect (I, Pick, W);
            end loop;
         end;
      end loop;
      declare
         G : Genome := Random_Genome (Derive (899, U64 (J)), Elder => J mod 3 = 1);
         W : EQ.Hand_Work := (Kind => EQ.Lift_Stones, Target => P + (0.47, 0.10, 0.0),
                              Tray => P + (0.38, 0.08, 0.0), Amount => J mod 4 + 1, others => <>);
         I : Natural;
      begin
         CS.Clear;
         G.Hand := (if J mod 2 = 0 then Left else Right);
         I := CS.Spawn_Driven (G, (Porter, J mod 4 < 2, False), P, 0.0);
         for T in 0 .. 32 loop
            W.Kind := (if T < 8 then EQ.Lift_Stones elsif T = 8 then EQ.Carry_Stones
                       elsif T <= 16 then EQ.Set_Stones else EQ.Lay_Stone);
            W.Progress := (if T <= 8 then Float (T) / 8.0 elsif T <= 16 then Float (T - 8) / 8.0
                           else Float (T - 16) / 16.0);
            CS.Drive (I, P, (if T = 8 then CS.Walk else CS.Put_Down), W.Target, Tools => (True, EQ.Empty, W));
            CS.Update ((if T = 0 then 0.0 else 0.06), Eye);
            CS.Submit;
            Inspect (I, Castle.Hand_Tools.Holding_Tray (W), W);
         end loop;
         for T in 0 .. 20 loop
            CS.Drive (I, P, CS.Dig, W.Target, Tools => (True, EQ.Empty, EQ.At_Rest), Dig_Phase => Float (T) / 20.0);
            CS.Update (0.05, Eye);
            CS.Submit;
            Inspect (I, True, Spade => True);
         end loop;
      end;
      declare
         G : Genome := Random_Genome (Derive (8912, U64 (J)), Elder => J mod 3 = 1);
         Angle : constant Float := Float (J) * Ada.Numerics.Pi / 4.0;
         D : constant Vec3 := (Cos (Angle), Sin (Angle), 0.0);
         Along : constant Vec3 := (D.Y, -D.X, 0.0);
         Path : constant Vec3 := Along * (if J mod 2 = 0 then -1.0 else 1.0);
         Arriving : Boolean;
         Bed : constant Vec3 := P + D * 1.02 + Along * (0.48 + 0.08 * Float ((J mod 3) - 1))
           + (0.0, 0.0, 0.25 * Float ((J mod 3) - 1));
         W : EQ.Hand_Work := (Amount => 225, others => <>);
         I : Positive;

         procedure Try_Crock (Act : EQ.Crock_Work; At_Tail : Boolean := False) is
         begin
            CS.Clear;
            Arriving := Act in EQ.Stow_Crock | EQ.Unload_Crock and then J mod 4 < 2;
            I := CS.Spawn_Driven (G, (Porter, J mod 4 < 2, False),
                                  (if Arriving then P - Path * 1.52 else P),
                                  (if Arriving then Heading_Of (Path, Angle) else Angle));
            W.Kind := Act;
            W.Tray := (case Act is
                         when EQ.Set_Crock => EQ.Crock_At_Fire (P + D, D * (-1.0)),
                         when EQ.Fill_Crock => P + D * 0.8 + (0.0, 0.0, 0.63),
                         when EQ.Carry_Crock => P + D * 3.0,
                         --  The open tail puts the worker 1.50 m behind
                         --  the cart centre, facing the shafts.
                         when others =>
                           (if At_Tail then EQ.Crock_On_Bed (P + D * 1.50 + (0.0, 0.0, Bed.Z - P.Z), D)
                            else EQ.Crock_On_Bed (Bed, Along)));
            W.Target := W.Tray + (0.0, 0.0, EQ.Crock_Grip_M);
            --  Approach along the boards, then turn into the lift.
            --  The other half start paused, already at the bed.
            if Arriving then
               declare
                  Job : constant EQ.Hand_Work := (if Act = EQ.Unload_Crock then EQ.At_Rest
                    else (Kind => EQ.Carry_Crock, Target => P, Tray => W.Tray, others => <>));
               begin
                  for T in reverse 1 .. 19 loop
                     CS.Drive (I, P - Path * (Float (T) * 0.08), CS.Walk, P, Tools => (True, EQ.Empty, Job));
                     CS.Update (0.05, Eye);
                  end loop;
               end;
            end if;
            for T in 0 .. 20 loop
               W.Progress := Float (T) / 20.0;
               if Act = EQ.Carry_Crock then
                  CS.Drive (I, P + D * (Float (T) * 0.08), CS.Walk, W.Target, Tools => (True, EQ.Empty, W));
               else
                  CS.Drive (I, P, CS.Stand, W.Target, Tools => (True, EQ.Empty, W));
               end if;
               CS.Update ((if T = 0 and then not Arriving then 0.0 else 0.05), Eye);
               CS.Submit;
               Check_Crock (I, W, D, At_Tail);
               if Act in EQ.Stow_Crock | EQ.Unload_Crock and then T >= 7 then
                  Facing := Float'Min (Facing, Cos (CS.Heading (I) - Heading_Of (W.Tray - P, Angle)));
               end if;
            end loop;
         end Try_Crock;
      begin
         G.Hand := (if J mod 2 = 0 then Left else Right);
         for Act in EQ.Crock_Work loop
            Try_Crock (Act);
         end loop;
         Try_Crock (EQ.Stow_Crock, At_Tail => True);
         Try_Crock (EQ.Unload_Crock, At_Tail => True);
      end;
   end loop;
   for B in Bone loop
      if Gaps (B) > 0 then
         Put_Line ("  gap at " & B'Image & Gaps (B)'Image);
      end if;
   end loop;
   Check ((for all N of Gaps => N = 0), "visible joints overlap in" & Samples'Image & " posed voxel bodies");
   Check (Flush, "neither forearm extends past the elbow pivot");
   Check (Shape and then Stray = 0, "10 cm palms, four fingers and opposing thumb, only the active mesh drawn"
          & Stray'Image & " stray faces");
   Check (Bad_Grip = 0, "closed grips centred and aligned to the tool," & Bad_Grip'Image & " misaligned");
   Check (Missing = 0 and then Carried > 1_200 and then Ear_Error < 0.001 and then Tip_Error < 0.001,
          "one level crock in both palms," & Carried'Image & " poses," & Missing'Image & " missing, ear error "
          & Img (Ear_Error, 5) & " m, tilt " & Img (Tip_Error, 5));
   Check (Facing > 0.99, "stockhand turns to the cart from either side and the tail, minimum alignment " & Img (Facing, 4));
   Check (Rail_Gap in 0.01 .. 0.99 and then Wheel_Gap in 0.01 .. 0.99,
          "crock clears side board by " & Img (Rail_Gap, 4) & " m and wheel by " & Img (Wheel_Gap, 4) & " m");
   Check (Tail_Gap in 0.01 .. 0.99, "crock clears the end board by " & Img (Tail_Gap, 4) & " m");
   Check (At_Rest = 60 and then Rest_Error < 0.001,
          "crock rests on the cart pad and ring stone," & At_Rest'Image & " poses, error " & Img (Rest_Error, 5) & " m");
   Check (Bundles, "one sickle, stems in the gathering hand and a single bundle after the first cut");
   Check (Cuts > 0 and then Worst < 0.001, "sickle edge at the stalk in" & Cuts'Image & " poses, at most "
          & Img (Worst, 4) & " m off");
   Check (Bad_Head = 0, "head, hair and headwear scaled together at the neck");
   Check (Joined and then Stretch < 0.001, "both shafts meet the moving hands and release, maximum length error "
          & Img (Stretch, 4) & " m");
   Check (Linked and then Leads = 300 and then Loose > 0 and then Taut > 0,
          "lead through either palm to the halter until released in" & Leads'Image & " poses,"
          & Loose'Image & " slack and" & Taut'Image & " taut");
   CS.Clear;
   CS.Set_Ground_Source (null);
end Check_Joints;
