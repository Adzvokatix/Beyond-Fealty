separate (Serf_Check)
procedure Check_Clearance (Trace : Boolean := False) is
   Voxel_Looks : constant Boolean := Castle.Bodies.Voxels.Voxel_People;

   --  Show_Body raises the head onto the neck and scales its mesh.
   --  Apply the scale to the boxes so In_Head still has unit axes.
   --  The rigid skeleton is also measured for comparison.
   procedure Fit_Head (R : in out Rig; Fr : in out Frames) is
   begin
      Fr (Head).O := Fr (Head).O + Fr (Chest).Z * Neck_Rise;
      for K in 1 .. R.Count loop
         if R.Boxes (K).On = Head then
            R.Boxes (K).Lo := R.Boxes (K).Lo * Head_Scale;
            R.Boxes (K).Size := R.Boxes (K).Size * Head_Scale;
         end if;
      end loop;
   end Fit_Head;

   --  Reject boxes that lie wholly outside the head in at least one
   --  direction. Only nearby hands and loads need the half-pixel grid.
   function Contact (R : Rig; Fr : Frames; F : Frame; A : Box) return Float is
      H : Frame renames Fr (Head);
      Half : constant Vec3 := A.Size * 0.5;
      D : constant Vec3 := Place (F, A.Lo + Half) - H.O;
      Centre : constant Vec3 := (Dot (D, H.X) / Px, Dot (D, H.Y) / Px, Dot (D, H.Z) / Px);
      function Span (Axis : Vec3) return Float is
        (abs Dot (F.X, Axis) * Half.X + abs Dot (F.Y, Axis) * Half.Y + abs Dot (F.Z, Axis) * Half.Z);
      Reach : constant Vec3 := (Span (H.X), Span (H.Y), Span (H.Z));
      Lo : constant Vec3 := Centre - Reach;
      Hi : constant Vec3 := Centre + Reach;
      function Near (B : Box) return Boolean is
        (B.On = Head and then not B.Cutout
         and then Hi.X >= B.Lo.X and then Lo.X <= B.Lo.X + B.Size.X
         and then Hi.Y >= B.Lo.Y and then Lo.Y <= B.Lo.Y + B.Size.Y
         and then Hi.Z >= B.Lo.Z and then Lo.Z <= B.Lo.Z + B.Size.Z);
      Best : Float := -1.0;
   begin
      if (for some K in 1 .. R.Count => Near (R.Boxes (K))) then
         declare
            Nx : constant Positive := Positive (Float'Ceiling (2.0 * A.Size.X));
            Ny : constant Positive := Positive (Float'Ceiling (2.0 * A.Size.Y));
            Nz : constant Positive := Positive (Float'Ceiling (2.0 * A.Size.Z));
         begin
            for X in 0 .. Nx loop
               for Y in 0 .. Ny loop
                  for Z in 0 .. Nz loop
                     Best := Float'Max (Best, In_Head (R, Fr, Place (F,
                       (A.Lo.X + A.Size.X * Float (X) / Float (Nx),
                        A.Lo.Y + A.Size.Y * Float (Y) / Float (Ny),
                        A.Lo.Z + A.Size.Z * Float (Z) / Float (Nz)))));
                  end loop;
               end loop;
            end loop;
         end;
      end if;
      return Best;
   end Contact;
begin
   --  This check reads bone boxes. Mesh contacts use Check_Joints.
   Castle.Bodies.Voxels.Voxel_People := False;
   --  Count a person once per motion at a depth of a quarter of a
   --  body pixel. Report the older unscaled rigs for comparison.
   Put_Line ("hands at work:");
   declare
      use type Castle.Serfs.Motion_Kind;
      N_Row : constant := 60;
      type Count_Of is array (Castle.Serfs.Motion_Kind) of Natural;
      type Depth_Of is array (Castle.Serfs.Motion_Kind) of Float;
      --  (Axe_Grip, John, 2026-11-24, evening: "the opposite arm holds the base of the axe handle, the
      --  main hand holds the center of the axe") chopping, from the third second on: serf-frames whose
      --  hands' places are not the off hand's at the haft's end and the dominant one's further up it,
      --  out from the shoulders' middle, Grip_Least to Grip_Apart from it; how far apart they were, and in
      --  how many the dominant hand slid down; and, as each Row is run, the hand-frames whose wrist the
      --  arm left over a centimetre short of its place, and the most
      Grip_N, Grip_Wrong, Grip_Slid : Natural := 0;
      Apart_Lo : Float := 1.0;
      Apart_Hi : Float := 0.0;
      Chop_Short : Natural := 0;
      Chop_Most  : Float := 0.0;
      --  (Loaded: standing alone, with a load on the shoulder, the other hand steadying it)
      procedure Row (Into : out Count_Of; Deepest : out Depth_Of;
                     Loaded : Boolean := False; Drawn : Boolean := False) is
      begin
         Into := [others => 0];
         Deepest := [others => 0.0];
         Chop_Short := 0;
         Chop_Most := 0.0;
         for M in Castle.Serfs.Motion_Kind loop
            if M not in Castle.Serfs.Walk | Castle.Serfs.Lie | Castle.Serfs.Sleep
              and then (not Loaded or else M = Castle.Serfs.Stand)
            then
               Castle.Serfs.Clear;
               Castle.Serfs.Spawn_Lineup (N_Row, (0.0, 30.0, 10.0), 0.0, 4242, False);
               declare
                  Hit : array (1 .. N_Row) of Boolean := [others => False];
               begin
                  for F in 1 .. 90 loop
                     for I in 1 .. Castle.Serfs.Count loop
                        declare
                           P  : constant Vec3 := Castle.Serfs.Where (I);
                        begin
                           Castle.Serfs.Drive (I, P, M, Work_Spot (I, M), Log => Loaded, Shoulder => Loaded);
                        end;
                     end loop;
                     Castle.Serfs.Update (1.0 / 30.0, (0.0, -20.0, 30.0));
                     if F > 30 then
                        for I in 1 .. Castle.Serfs.Count loop
                           declare
                              R  : Rig := Castle.Serfs.Rig_Of (I);
                              Fr : Frames;
                           begin
                              Solve (R, Castle.Serfs.Posed (I), Fr);
                              if Drawn then
                                 Fit_Head (R, Fr);
                              end if;
                              if M = Castle.Serfs.Chop then
                                 declare
                                    Pz  : constant Pose := Castle.Serfs.Posed (I);
                                    Hb  : constant array (Side) of Bone := [Left => Hand_L, Right => Hand_R];
                                    Dom : constant Side := Castle.Serfs.Dominant (I);
                                    Off : constant Side := (if Dom = Left then Right else Left);
                                    Sh  : constant Vec3 := Pz.Pelvis + (0.0, 0.0, 0.3 * R.Height);
                                    Gap : constant Vec3 := Pz.Hand (Dom) - Pz.Hand (Off);
                                    Apart : constant Float := Sqrt (Dot (Gap, Gap));
                                 begin
                                    for Sd in Side loop
                                       declare
                                          Miss_V : constant Vec3 := Fr (Hb (Sd)).O - Pz.Hand (Sd);
                                          Miss   : constant Float := Sqrt (Dot (Miss_V, Miss_V));
                                       begin
                                          if Miss > 0.01 then
                                             Chop_Short := Chop_Short + 1;
                                          end if;
                                          Chop_Most := Float'Max (Chop_Most, Miss);
                                       end;
                                    end loop;
                                    if Drawn and then Castle.Serfs.Axe_Grip and then Castle.Serfs.Clear_Of_Head and then Reference_Body
                                      and then F > 60
                                    then
                                       Grip_N := Grip_N + 1;
                                       Apart_Lo := Float'Min (Apart_Lo, Apart);
                                       Apart_Hi := Float'Max (Apart_Hi, Apart);
                                       if Apart < Castle.Serfs.Grip_Apart - 0.01 then
                                          Grip_Slid := Grip_Slid + 1;
                                       end if;
                                       if Dot (Gap, Pz.Hand (Off) - Sh) <= 0.0
                                         or else Apart < Castle.Serfs.Grip_Least - 0.01
                                         or else Apart > Castle.Serfs.Grip_Apart + 0.01
                                       then
                                          Grip_Wrong := Grip_Wrong + 1;
                                       end if;
                                    end if;
                                 end;
                              end if;
                              for K in 1 .. R.Count loop
                                 if R.Boxes (K).On in Hand_L | Hand_R | Forearm_L | Forearm_R then
                                    declare
                                       A : Box renames R.Boxes (K);
                                       Depth : constant Float := Contact (R, Fr, Fr (A.On), A);
                                    begin
                                       if Depth >= 0.25 then
                                          if Trace and then Drawn and then not Hit (I)
                                          then
                                             Put_Line ("  contact " & M'Image & I'Image & " frame" & F'Image
                                                       & " " & A.On'Image & " height " & Img (R.Height, 2)
                                                       & " pitch " & Img (Castle.Serfs.Posed (I).Look_Pitch, 2));
                                          end if;
                                          Hit (I) := True;
                                          Deepest (M) := Float'Max (Deepest (M), Depth);
                                       end if;
                                    end;
                                 end if;
                              end loop;
                           end;
                        end loop;
                     end if;
                  end loop;
                  for I in Hit'Range loop
                     Into (M) := Into (M) + (if Hit (I) then 1 else 0);
                  end loop;
               end;
            end if;
         end loop;
         Castle.Serfs.Clear;
      end Row;
      Rigid_In, New_In, Old_In : Count_Of;
      Rigid_D, New_D, Old_D : Depth_Of;
      Main_In : Count_Of;
      Main_D  : Depth_Of;
      Worst : Natural := 0;
      Said_Rigid, Said_New, Said_Main, Said_Old : Unbounded_String;
      procedure Say (Into : in out Unbounded_String; N : Count_Of; D : Depth_Of; M : Castle.Serfs.Motion_Kind) is
      begin
         Append (Into, " " & Ada.Characters.Handling.To_Lower (M'Image) & " " & Img (N (M))
                 & (if N (M) > 0 then " (" & Img (D (M), 1) & " px)" else ""));
      end Say;
      New_Short, Main_Short : Natural := 0;
      New_Most, Main_Most   : Float := 0.0;
   begin
      Row (Rigid_In, Rigid_D);
      Row (New_In, New_D, Drawn => True);
      New_Short := Chop_Short;
      New_Most := Chop_Most;
      Castle.Serfs.Set_As_It_Was (True);      --  (main's poses on the reference body, 2026-11-24)
      Row (Main_In, Main_D);
      Main_Short := Chop_Short;
      Main_Most := Chop_Most;
      Castle.Serfs.Set_As_It_Was (False);
      Reference_Body := False;
      Row (Old_In, Old_D);
      Reference_Body := True;
      for M in Castle.Serfs.Motion_Kind loop
         if M not in Castle.Serfs.Walk | Castle.Serfs.Lie | Castle.Serfs.Sleep then
            Worst := Natural'Max (Worst, New_In (M));
            Say (Said_Rigid, Rigid_In, Rigid_D, M);
            Say (Said_New, New_In, New_D, M);
            Say (Said_Main, Main_In, Main_D, M);
            Say (Said_Old, Old_In, Old_D, M);
         end if;
      end loop;
      Check (Worst = 0, "of " & Img (Natural'(N_Row))
                & " serfs at each work, how many put a hand or a forearm into their own head (the deepest):"
                & To_String (Said_New));
      Put_Line ("        skeleton before the neck rise and head scale:" & To_String (Said_Rigid));
      Put_Line ("        main's poses (every switch of 2026-11-24 off):" & To_String (Said_Main));
      Put_Line ("        the body as it was:" & To_String (Said_Old));
      Check (Rigid_In (Castle.Serfs.Dig) = 0, "digging also clears the unscaled head");
      Check (Grip_N > 0 and then Grip_Wrong = 0,
             "chopping, the off hand at the axe's end and the dominant one up the haft, out from the shoulders: "
             & Img (Grip_Wrong) & " of " & Img (Grip_N) & " serf-frames otherwise; " & Img (100.0 * Apart_Lo, 0)
             & " to " & Img (100.0 * Apart_Hi, 0) & " cm apart, slid down from " & Img (100.0 * Castle.Serfs.Grip_Apart, 0)
             & " in " & Img (Grip_Slid) & "; hands left over a centimetre short of their places, " & Img (New_Short)
             & " hand-frames of " & Img (Natural'(2 * N_Row * 60)) & " (the most " & Img (100.0 * New_Most, 0) & " cm); main's chop "
             & Img (Main_Short) & " (" & Img (100.0 * Main_Most, 0) & " cm)");
      Row (New_In, New_D, Loaded => True, Drawn => True);
      Castle.Serfs.Set_As_It_Was (True);
      Row (Main_In, Main_D, Loaded => True);
      Castle.Serfs.Set_As_It_Was (False);
      Check (New_In (Castle.Serfs.Stand) = 0, "standing with a load on the shoulder, the other hand steadying it: "
                & Img (New_In (Castle.Serfs.Stand))
                & (if New_In (Castle.Serfs.Stand) > 0 then " (" & Img (New_D (Castle.Serfs.Stand), 1) & " px)" else "")
                & "; main's " & Img (Main_In (Castle.Serfs.Stand))
                & (if Main_In (Castle.Serfs.Stand) > 0 then " (" & Img (Main_D (Castle.Serfs.Stand), 1) & " px)" else ""));
   end;

   --  Check each deer as built, with the legs reaching the same
   --  grasp as in the game. Include the hair hanging below the neck.
   Put_Line ("a deer across the shoulders:");
   declare
      N_Row : constant := 60;
      type Count_Of is array (Castle.Deer.Class) of Natural;
      type Depth_Of is array (Castle.Deer.Class) of Float;
      Unheld : Natural := 0;
      procedure Row (Into : out Count_Of; Deepest : out Depth_Of; Drawn, Paused : Boolean := False) is
         DR   : Rig;
         Skin : constant Skin_Access := new Skin_Pixels;
      begin
         Into := [others => 0];
         Deepest := [others => 0.0];
         for C in Castle.Deer.Class loop
            Castle.Deer.Build (C, False, DR, Skin.all);
            Castle.Serfs.Clear;
            Castle.Serfs.Spawn_Lineup (N_Row, (0.0, 30.0, 10.0), 0.0, 4242, False);
            for F in 1 .. (if Paused then 1 else 60) loop
               for I in 1 .. Castle.Serfs.Count loop
                  Castle.Serfs.Drive (I, Castle.Serfs.Where (I), Castle.Serfs.Stand, Work_Spot (I, Castle.Serfs.Stand),
                                      Log => True, Across => True);
               end loop;
               Castle.Serfs.Update ((if Paused then 0.0 else 1.0 / 30.0), (0.0, -20.0, 30.0));
            end loop;
            for I in 1 .. Castle.Serfs.Count loop
               declare
                  R   : Rig := Castle.Serfs.Rig_Of (I);
                  Fr, Df : Frames;
                  Ok  : Castle.Deer.Leg_Flags;
                  Hit : Boolean := False;
               begin
                  Solve (R, Castle.Serfs.Posed (I), Fr);
                  if Drawn then
                     Fit_Head (R, Fr);
                  end if;
                  Castle.Deer.Solve (Castle.Deer.Dims_Of (C), Castle.Serfs.Deer_Across (I, C), Df, Ok);
                  if Paused then
                     for Sd in Side loop
                        declare
                           Arm : constant Bone := (if Sd = Left then Upper_Arm_L else Upper_Arm_R);
                           D : constant Vec3 := Castle.Serfs.Hand_At (I, Sd) - Fr (Arm).O;
                        begin
                           if not Castle.Serfs.Posed (I).Reach (Sd) or else Dot (D, D) > 0.34 ** 2
                             or else Dot (D, Fr (Chest).X) * (if Sd = Left then -1.0 else 1.0) < 0.06
                           then
                              Unheld := Unheld + 1;
                           end if;
                        end;
                     end loop;
                  end if;
                  for K in 1 .. DR.Count loop
                     declare
                        A : Box renames DR.Boxes (K);
                        Depth : constant Float := Contact (R, Fr, Df (A.On), A);
                     begin
                        if Depth >= 0.25 then
                           if Trace and then Drawn and then not Hit then
                              Put_Line ("  contact " & C'Image & I'Image & " " & A.On'Image);
                           end if;
                           Hit := True;
                           Deepest (C) := Float'Max (Deepest (C), Depth);
                        end if;
                     end;
                  end loop;
                  Into (C) := Into (C) + (if Hit then 1 else 0);
               end;
            end loop;
         end loop;
         Castle.Serfs.Clear;
      end Row;
      Rigid_In, Now_In, Main_In, Paused_In : Count_Of;
      Rigid_D, Now_D, Main_D, Paused_D : Depth_Of;
      Worst : Natural := 0;
      Said_Now, Said_Main : Unbounded_String;
   begin
      Row (Rigid_In, Rigid_D);
      Row (Now_In, Now_D, Drawn => True);
      Row (Paused_In, Paused_D, Drawn => True, Paused => True);
      Check (Unheld = 0 and then (for all N of Paused_In => N = 0),
             "paused deer carriers, hands out of position" & Unheld'Image & ", all heads clear");
      Castle.Serfs.Set_As_It_Was (True);
      Castle.Deer.Legs_Fore_Aft := False;   --  (main's deer's legs: on since 2026-11-28)
      Row (Main_In, Main_D);
      Castle.Deer.Legs_Fore_Aft := True;
      Castle.Serfs.Set_As_It_Was (False);
      for C in Castle.Deer.Class loop
         Worst := Natural'Max (Worst, Now_In (C));
         if Rigid_In (C) > 0 then
            Put_Line ("        skeleton before the neck rise and head scale: " & C'Image & Rigid_In (C)'Image
                      & " (" & Img (Rigid_D (C), 1) & " px)");
         end if;
         Append (Said_Now, " " & Ada.Characters.Handling.To_Lower (C'Image) & " " & Img (Now_In (C))
                 & (if Now_In (C) > 0 then " (" & Img (Now_D (C), 1) & " px)" else ""));
         Append (Said_Main, " " & Ada.Characters.Handling.To_Lower (C'Image) & " " & Img (Main_In (C))
                 & (if Main_In (C) > 0 then " (" & Img (Main_D (C), 1) & " px)" else ""));
      end loop;
      Check (Worst = 0 and then (for all N of Rigid_In => N = 0), "of " & Img (Natural'(N_Row))
                & " serfs carrying a deer of each class, how many have it in their head (the deepest):"
                & To_String (Said_Now));
      Put_Line ("        main's (every switch of 2026-11-24 off, the deer's legs as they were):" & To_String (Said_Main));
   end;
   Castle.Bodies.Voxels.Voxel_People := Voxel_Looks;
end Check_Clearance;
