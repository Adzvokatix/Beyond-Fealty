with Castle.Fish_Stock;
with Castle.Piles;

separate (Serf_Check)
procedure Check_Rail is
   package CS renames Castle.Serfs;
   package CP renames Castle.Props;
   use type CP.Freight_Kind;
   function Ground (Bx, By, Bz : Integer) return Boolean is
      pragma Unreferenced (Bx, By);
   begin
      return Bz < 40;
   end Ground;
   function Length (V : Vec3) return Float is (Sqrt (Dot (V, V)));
   Feet : constant Vec3 := (1140.0, 1040.0, 10.0);
   Eye : constant Vec3 := Feet + (3.0, 1.0, 2.0);
   N : constant := 48;
   type Sample is record
      Slot : CP.Bed_Place;
      Across, Previous : Vec3;
      Hand : Side;
      Board : Float;
   end record;
   Row : array (1 .. N) of Sample;
   Miss, Head_In, Jump, Gap, Below, Width : Float := 0.0;
   Poses, Grips : Natural := 0;
   Board_In : Float := 0.0;

   procedure Trays (Stow : Boolean) is
      package HT renames Castle.Hand_Tools;
      package EQ renames Castle.Equipment;
      package CF renames Castle.Figures;
      type Places is array (1 .. 4) of Vec3;
      type Handful is record
         Bed : CP.Stone_Places (1 .. 4);
         Work : EQ.Hand_Work;
         Across : Vec3;
         Previous : Places;
      end record;
      Group : array (1 .. N) of Handful;
      Ordered : Boolean := True;
      Items, Seen, Gripped : Natural := 0;
      Gap, Overlap, Through, Step, Error : Float := 0.0;
   begin
      CS.Clear;
      for J in Group'Range loop
         declare
            R : Handful renames Group (J);
            G : Genome := Random_Genome (Derive (293, U64 (J)), Elder => J mod 6 = 0);
            A : constant Float := 0.7853982 * Float ((J - 1) mod 8);
            D : constant Vec3 := (Cos (A), Sin (A), 0.0);
            Rise : constant Float := Float (J mod 3 - 1) * 0.25;
            Kit : constant Boolean := J mod 4 < 2;
            Load : constant Positive := (J - 1) mod 4 + 1;
            Total : constant Positive := (if J = N then 64 else J + (J - 1) / 4);
            Cart : Vec3;
            I : Positive;
         begin
            G.Hand := (if J mod 2 = 0 then Left else Right);
            I := CS.Spawn_Driven (G, (Forester, J mod 4 < 2, False), Feet, A + 1.4);
            R.Across := (-D.Y, D.X, 0.0) * (if (J - 1) mod 32 < 16 then 1.0 else -1.0);
            Cart := Feet + R.Across * 1.02 + D * (if Kit then 0.34 else 0.0) + (0.0, 0.0, Rise);
            R.Bed (1 .. Load) := CP.Stones_On_Bed (Cart, A, [CP.Fieldstones => Total, others => 0], Load,
                                                   Kit, False, R.Across);
            --  Looking over the tray, the two left stones must land
            --  to the left of the two right ones on either side.
            for L in 1 .. Load loop
               for H in 1 .. Load loop
                  if CP.Stone_In_Tray (L).X < CP.Stone_In_Tray (H).X then
                     Ordered := Ordered and then Dot (R.Bed (H).Rest.O - R.Bed (L).Rest.O,
                                                       (R.Across.Y, -R.Across.X, 0.0)) >= -0.001;
                  end if;
               end loop;
            end loop;
            R.Work := (Kind => (if Stow then EQ.Stow_Stones else EQ.Unload_Stones), Amount => Load,
                       Target => Cart + (0.0, 0.0, CP.Cart_Side_M), others => <>);
            if I /= J then
               raise Program_Error;
            end if;
         end;
      end loop;
      for T in 0 .. 50 loop
         for J in Group'Range loop
            declare
               R : Handful renames Group (J);
               W : EQ.Hand_Work renames R.Work;
            begin
               W.Progress := Float (T) / 50.0;
               CS.Drive (J, Feet, CS.Walk, Feet + R.Across, Tools => (True, EQ.Empty, EQ.At_Rest));
               CS.Work_With_Tray (J, R.Across, W.Target.Z, W.Progress, Stow, R.Bed (1 .. W.Amount));
               Items := Items + W.Amount;
            end;
         end loop;
         CS.Update ((if T = 0 then 0.0 else 1.0 / 60.0), Eye);
         CS.Submit;
         for K in 0 .. CF.Box_Count - 1 loop
            if Natural (CF.Boxes (K).Layer) + 1 = CP.Stone then
               Seen := Seen + 1;
            end if;
         end loop;
         for J in Group'Range loop
            declare
               R : Handful renames Group (J);
               W : EQ.Hand_Work renames R.Work;
               Bones : constant Frames := CS.Frames_Of (J);
               Held : constant Frame := HT.In_Hand (Bones, CS.Heading (J), CS.Dominant (J), W);
               Z : constant Float := W.Target.Z;
               procedure Probe (P : Vec3) is
               begin
                  Overlap := Float'Max (Overlap, In_Head (CS.Rig_Of (J), Bones, P) * Px);
               end Probe;
               function On_Board (Point : Vec3; Radius : Float) return Boolean is
                 (abs (Dot (Point - Feet, R.Across) - 0.49) <= 0.02 + Radius);
            begin
               for Sd in Side loop
                  declare
                     H : Frame renames Bones (if Sd = Left then Hand_L else Hand_R);
                     Palm : constant Vec3 := H.O - H.Z * Px;
                     Handle : constant Vec3 := Held.O + Held.X * (if Sd = Left then -CP.Tray_Half else CP.Tray_Half);
                  begin
                     Gap := Float'Max (Gap, Length (Palm - Handle));
                     Gripped := Gripped + 1;
                  end;
               end loop;
               for X in -2 .. 2 loop
                  for Y in -2 .. 2 loop
                     declare
                        P : constant Vec3 := Held.O - Held.Z * CP.Tray_Grip + Held.X * (Float (X) * 0.115)
                          + Held.Y * (Float (Y) * 0.085);
                     begin
                        if On_Board (P, 0.055) then
                           Through := Float'Max (Through, Z - P.Z);
                        end if;
                        for H in 0 .. 2 loop
                           Probe (P + Held.Z * (Float (H) * 0.075));
                        end loop;
                     end;
                  end loop;
               end loop;
               for K in 1 .. W.Amount loop
                  declare
                     B : CP.Bed_Place renames R.Bed (K);
                     F : constant Frame := HT.Stone_At_Rail (Held, B.Rest, B.Clear_Z, W, K);
                  begin
                     if T = (if Stow then 50 else 0) then
                        Error := Float'Max (Error, Length (F.O - B.Rest.O));
                     end if;
                     if T > 0 then
                        Step := Float'Max (Step, Length (F.O - R.Previous (K)));
                     end if;
                     R.Previous (K) := F.O;
                     for X in -1 .. 1 loop
                        for Y in -1 .. 1 loop
                           Probe (F.O + F.X * (Float (X) * 0.10) + F.Y * (Float (Y) * 0.075) + F.Z * 0.15);
                        end loop;
                     end loop;
                     if On_Board (F.O, 0.10) then
                        Through := Float'Max (Through, Z - F.O.Z);
                     end if;
                  end;
               end loop;
            end;
         end loop;
      end loop;
      Check (Ordered and then Items = Seen and then Error < 0.001 and then Step < 0.20,
             "cart" & Seen'Image & " of" & Items'Image & " loose stones, bed error " & Img (Error, 4)
             & ", largest step " & Img (Step, 4));
      Check (Gap < 0.015 and then Through < 0.001 and then Overlap = 0.0,
             "tray" & Gripped'Image & " grips, miss " & Img (Gap, 4) & ", head overlap " & Img (Overlap, 4)
             & ", board overlap " & Img (Through, 4));
   end Trays;

   --  One or two whole fish between the palms and a cart's bed. No cart is
   --  drawn here: the frame has to hold each of them once at every step.
   procedure Whole_Fish (Stow : Boolean) is
      package HT renames Castle.Hand_Tools;
      package EQ renames Castle.Equipment;
      package CF renames Castle.Figures;
      package FS renames Castle.Fish_Stock;
      use type CF.Bone_Array;
      type Points_Of is array (1 .. 2) of Vec3;
      type Handful is record
         Across, Cart : Vec3;
         Count : Positive;
         Rest : FS.Resting (1 .. 2);     --  by their numbers in the load, as the game gives them
         Previous : Points_Of;
         Palms : Points;
      end record;
      Group : array (1 .. N) of Handful;
      Look : Unsigned_32;
      Total : Natural := 0;
      Once : Boolean := True;
      Miss, Overlap, Step, Swing, Error : Float := 0.0;
      Room : Float := Float'Last;

      --  The one further over the bed goes first.
      function In_Turn (R : Handful) return FS.Resting is
        (if R.Count = 2 and then Dot (R.Rest (1).O - R.Rest (2).O, R.Across) < 0.0
         then [R.Rest (2), R.Rest (1)] else R.Rest (1 .. R.Count));
   begin
      CS.Clear;
      for J in Group'Range loop
         declare
            R : Handful renames Group (J);
            G : Genome := Random_Genome (Derive (299, U64 (J)), Elder => J mod 6 = 0);
            A : constant Float := 0.7853982 * Float ((J - 1) mod 8);
            D : constant Vec3 := (Cos (A), Sin (A), 0.0);
            Kit : constant Boolean := J mod 4 < 2;
            Number : constant Positive := 2 + (J * 7) mod 19;
         begin
            --  The shortest and the tallest arms meet carts on both sides
            --  of a quarter-metre step as well.
            G.Height := (case J mod 5 is when 0 => 1.45, when 1 => 1.92, when others => G.Height);
            G.Hand := (if J mod 2 = 0 then Left else Right);
            if CS.Spawn_Driven (G, (Forester, J mod 4 < 2, False), Feet, A + 1.4) /= J then
               raise Program_Error;
            end if;
            R.Across := (-D.Y, D.X, 0.0) * (if (J - 1) mod 32 < 16 then 1.0 else -1.0);
            R.Cart := Feet + R.Across * 1.02 + D * (if Kit then 0.34 else 0.0)
              + (0.0, 0.0, Float (J mod 3 - 1) * 0.25);
            R.Count := 1 + (J / 2) mod 2;
            for K in 1 .. R.Count loop
               R.Rest (K) := FS.On_Cart (R.Cart, A, Number - R.Count + K, Front_Full => Kit, Has_Pad => J mod 7 < 2);
            end loop;
            Total := Total + R.Count;
         end;
      end loop;
      CF.Begin_Frame;
      FS.Put (Feet, 0.0, 1);
      Look := CF.Boxes (0).Layer;
      for T in 0 .. 60 loop
         declare
            Phase : constant Float := Float (T) / 60.0;
            Aboard : constant Float := (if Stow then Phase else 1.0 - Phase);
            Seen : CF.Bone_Array (1 .. 2 * N);
            Found : Natural := 0;
         begin
            for J in Group'Range loop
               declare
                  R : Handful renames Group (J);
               begin
                  CS.Drive (J, Feet, CS.Walk, Feet + R.Across, Tools => (True, EQ.Empty, EQ.At_Rest));
                  CS.Work_With_Fish (J, R.Across, R.Cart, Phase, Stow, R.Rest (1 .. R.Count));
               end;
            end loop;
            CS.Update ((if T = 0 then 0.0 else 1.0 / 60.0), Eye);
            CS.Submit;
            for K in 0 .. CF.Box_Count - 1 loop
               if CF.Boxes (K).Layer = Look
                 and then (K = 0 or else CF.Boxes (K).Bone_Index /= CF.Boxes (K - 1).Bone_Index)
               then
                  Found := Found + 1;
                  if Found in Seen'Range then
                     Seen (Found) := CF.Bones (Natural (CF.Boxes (K).Bone_Index));
                  end if;
               end if;
            end loop;
            Once := Once and then Found = Total;
            Found := 0;
            for J in Group'Range loop
               declare
                  R : Handful renames Group (J);
                  Places : constant FS.Resting := In_Turn (R);
                  Bones : constant Frames := CS.Frames_Of (J);
                  Board : constant Float := R.Cart.Z + CP.Cart_Side_M;
               begin
                  for Sd in Side loop
                     declare
                        H : Frame renames Bones (if Sd = Left then Hand_L else Hand_R);
                        Palm : constant Vec3 := H.O - H.Z * Px;
                     begin
                        --  (past this the hands have let go and come away)
                        if Aboard < 0.78 then
                           Miss := Float'Max (Miss, Length (Palm - CS.Posed (J).Hand (Sd)));
                        end if;
                        if T > 0 then
                           Swing := Float'Max (Swing, Length (Palm - R.Palms (Sd)));
                        end if;
                        R.Palms (Sd) := Palm;
                     end;
                  end loop;
                  CF.Begin_Frame;
                  FS.Pass (HT.In_Hand (Bones, CS.Heading (J), CS.Dominant (J),
                                       HT.Over_Side (Feet, R.Across, R.Cart, Aboard)),
                           Places, Board, Aboard);
                  for K in 1 .. R.Count loop
                     declare
                        B : CF.GPU_Bone renames CF.Bones (K - 1);
                        X : constant Vec3 := (Float (B.Xx), Float (B.Xy), Float (B.Xz));
                        Y : constant Vec3 := (Float (B.Yx), Float (B.Yy), Float (B.Yz));
                        Z : constant Vec3 := (Float (B.Zx), Float (B.Zy), Float (B.Zz));
                        O : constant Vec3 := (Float (B.Ox), Float (B.Oy), Float (B.Oz));
                        --  Half of what it takes up along a line: a fish is
                        --  32 by 13 by 5 cm with its fins.
                        function Half (Way : Vec3) return Float is
                          (0.065 * abs Dot (X, Way) + 0.025 * abs Dot (Y, Way) + 0.16 * abs Dot (Z, Way));
                        Forward : constant Float := Dot (O - Feet, R.Across);
                     begin
                        Found := Found + 1;
                        Once := Once and then Found in Seen'Range
                          and then Seen (Found .. Found) = CF.Bones (K - 1 .. K - 1);
                        if T > 0 then
                           Step := Float'Max (Step, Length (O - R.Previous (K)));
                        end if;
                        R.Previous (K) := O;
                        if Aboard = 1.0 then
                           Error := Float'Max (Error, Length (O - Places (K).O));
                        end if;
                        --  The side board is 47 to 51 cm ahead of the feet.
                        if Forward + Half (R.Across) > 0.47 and then Forward - Half (R.Across) < 0.51 then
                           Room := Float'Min (Room, O.Z - Half ((0.0, 0.0, 1.0)) - Board);
                        end if;
                        for L in -2 .. 2 loop
                           for W in -1 .. 1 loop
                              Overlap := Float'Max
                                (Overlap, In_Head (CS.Rig_Of (J), Bones,
                                                   O + Z * (0.08 * Float (L)) + X * (0.06 * Float (W))) * Px);
                           end loop;
                        end loop;
                     end;
                  end loop;
               end;
            end loop;
         end;
      end loop;
      Check (Once and then Error < 0.001 and then Step < 0.10,
             "whole fish" & Total'Image & " each once in every frame, bed error " & Img (Error, 4)
             & ", largest step " & Img (Step, 4));
      Check (Miss < 0.015 and then Room > 0.03 and then Overlap = 0.0 and then Swing < 0.15,
             "whole fish in the palms, miss " & Img (Miss, 4) & ", over the side board " & Img (Room, 4)
             & ", head overlap " & Img (Overlap, 4) & ", largest step of a hand " & Img (Swing, 4));
   end Whole_Fish;

   procedure Stacks (Stow, Straw : Boolean; Site : Boolean := False) is
      package P renames Castle.Piles;
      Name : constant String := (if Site then "site " else "") & (if Straw then "sheaf" else "log");
      Radius : constant Float := (if Straw then CP.Sheaf_Half_M else CP.Log_Half_M);
      Half : constant Float := (if Straw then 0.40 else 0.50);
      type Lift is record
         Rest : Frame;
         Bed : P.Bed;
         Total, Amount : Positive;
         Direction, Previous : Vec3;
      end record;
      Samples : array (1 .. (if Site then 80 else 2 * N + 60)) of Lift;
      Missed, Grip, Overlap, Step, Clip, Surface, Slip, Crown : Float := 0.0;
      Held : Natural := 0;
   begin
      CS.Clear;
      for J in Samples'Range loop
         declare
            G : Genome := Random_Genome (Derive (297, U64 (J)), Elder => J mod 5 = 0);
            A : constant Float := 0.7853982 * Float ((J - 1) mod 8);
            --  Include both ends, partial rows, bays shortened by posts,
            --  a narrow bay and the limits of the approach tolerance.
            --  Extend the same grip checks to short site stacks.
            Bed : constant Castle.Piles.Bed :=
              (if Site then P.By_Door (Feet, (Cos (A), Sin (A), 0.0), (-Sin (A), Cos (A), 0.0),
                                           1.0, 4.25, (if Straw then P.Sheaves else P.Logs))
               else (Feet, A, (if J in 41 .. 126 then 0.74 else 1.0),
                     (if J in 127 .. 144 then 0.65 else 1.0), J > 40));
            Slot : constant Positive := (if Site then (J - 1) / 8 + 1
                                         elsif J > 96 then 49 + (J - 97) mod 12
                                         elsif Bed.Sheltered then 1 + (J - 41) mod 48 else 1 + (J - 1) mod 20);
            R : Lift renames Samples (J);
            I : Positive;
         begin
            if J >= 145 or else (Site and then J > 40) then
               G.Height := (if J mod 3 = 0 then 1.40 elsif J mod 3 = 1 then 1.92 else 1.50);
            end if;
            G.Hand := (if (J - 1) mod 4 < 2 then Left else Right);
            I := CS.Spawn_Driven (G, (Forester, J mod 2 = 0, False), Feet, A + 0.9);
            R.Bed := Bed;
            R.Total := (if Site then 1 + (J - 1) mod 40
                        elsif J <= 40 then J else 1 + (J * 17 + 11) mod 120);
            R.Amount := Positive'Min (R.Total, 1 + (J / 5) mod 6);
            R.Rest := (if Straw then P.Untie (Bed, R.Total, R.Amount, 6, 1.0).Moving
                       else P.Place (Bed, P.Logs, Slot));
            R.Direction := Normalize (R.Rest.X) * (if J mod 2 = 0 then 1.0 else -1.0);
            if Straw then
               R.Bed.Centre := R.Bed.Centre + (Feet - P.Stand (P.Upright (R.Rest), Feet.Z, R.Direction, G.Hand))
                 + R.Direction * (0.035 * Float (J mod 3 - 1))
                 + (R.Direction.Y, -R.Direction.X, 0.0) * (Float ((J / 3) mod 3 - 1) * 0.14);
            elsif R.Rest.O.Z - Feet.Z > Castle.Piles.High_M then
               R.Rest.O := R.Rest.O + (Feet - Castle.Piles.Stand (R.Rest, Feet.Z, R.Direction, G.Hand))
                 + R.Direction * (Float (J mod 3 - 1) * 0.04)
                 + (R.Direction.Y, -R.Direction.X, 0.0) * (Float ((J / 2) mod 3 - 1) * 0.02)
                 + (0.0, 0.0, 0.055 * Float ((J / 4) mod 3 - 1));
            else
               R.Rest.O := (Feet.X, Feet.Y, R.Rest.O.Z)
                 + R.Direction * (0.78 + 0.06 * Float (I mod 3 - 1))
                 + (R.Direction.Y, -R.Direction.X, 0.0) * (Float ((J / 3) mod 3 - 1) * 0.14);
            end if;
         end;
      end loop;
      for T in 0 .. 60 loop
         declare
            Phase : constant Float := Float (T) / 60.0;
            Done : constant Float := (if Stow then Phase else 1.0 - Phase);
         begin
            for J in Samples'Range loop
               CS.Drive (J, Feet, CS.Walk, Feet + Samples (J).Direction, Log => Stow, Shoulder => Stow);
               if Straw then
                  declare
                     L : Lift renames Samples (J);
                  begin
                     L.Rest := P.Untie (L.Bed, L.Total, L.Amount, 6, Done).Moving;
                  end;
               end if;
               CS.Work_At_Pile (J, Samples (J).Rest, Phase, Stow,
                                (if Straw then Float (Samples (J).Amount) / 6.0 else 1.0));
            end loop;
            CS.Update ((if T = 0 then 0.0 else 1.0 / 60.0), Eye);
            for J in Samples'Range loop
               declare
                  R : Lift renames Samples (J);
                  F : constant Frame := CS.Rail_Load (J);
                  B : constant Vec3 := F.O + F.Z * Radius;
                  Bottom : constant Float := R.Rest.O.Z - Radius * R.Rest.Y.Z;
                  Extent : constant Float := Half * abs F.X.Z + Radius * Sqrt (F.Y.Z ** 2 + F.Z.Z ** 2);
                  Bones : Frames;
                  A : constant Pose := CS.Posed (J);
                  G : constant Rig := CS.Rig_Of (J);
               begin
                  Solve (G, A, Bones);
                  if T > 0 then
                     Step := Float'Max (Step, Length (R.Previous - B));
                  end if;
                  R.Previous := B;
                  if Done = 0.0 and then Straw then
                     Missed := Float'Max (Missed, abs (Length (F.Y) ** 2 - Float (R.Amount) / 6.0));
                     Missed := Float'Max (Missed, abs (Length (F.Z) ** 2 - Float (R.Amount) / 6.0));
                  elsif Done = 1.0 then
                     Missed := Float'Max (Missed, Length (F.O - R.Rest.O));
                     Missed := Float'Max (Missed, abs (Length (F.X) - Length (R.Rest.X)));
                     Missed := Float'Max (Missed, abs Dot (F.X, R.Rest.Y));
                     if Straw then
                        Missed := Float'Max (Missed, Length (F.X - R.Rest.X));
                        Missed := Float'Max (Missed, Length (F.Z - R.Rest.Z));
                     end if;
                  end if;
                  if Done in 0.29 .. 0.85 then
                     for Sd in Side loop
                        declare
                           H : Frame renames Bones (if Sd = Left then Hand_L else Hand_R);
                           Palm : constant Vec3 := H.O - H.Z * Px;
                           D : constant Vec3 := Palm - B;
                           X : constant Float := abs Dot (D, Normalize (F.X)) - Half * Length (F.X);
                           Y : constant Float := abs Dot (D, Normalize (F.Y)) - Radius * Length (F.Y);
                           Z : constant Float := abs Dot (D, Normalize (F.Z)) - Radius * Length (F.Z);
                        begin
                           Grip := Float'Max (Grip, Length (Palm - A.Hand (Sd)));
                           Surface := Float'Max (Surface, abs (Float'Max (X, Float'Max (Y, Z)) - Px));
                           Slip := Float'Max (Slip, Length (Bones (if Sd = Left then Foot_L else Foot_R).O - A.Foot (Sd)));
                           Held := Held + 1;
                        end;
                     end loop;
                  end if;
                  if R.Bed.Sheltered then
                     declare
                        H : Frame renames Bones (Head);
                     begin
                        for K in 1 .. G.Count loop
                           declare
                              Bx : Box renames G.Boxes (K);
                           begin
                              if Bx.On = Head and then not Bx.Cutout then
                                 Crown := Float'Max (Crown, H.O.Z - Feet.Z + Px *
                                   (Dot (Bx.Lo, (H.X.Z, H.Y.Z, H.Z.Z))
                                    + Float'Max (0.0, H.X.Z * Bx.Size.X)
                                    + Float'Max (0.0, H.Y.Z * Bx.Size.Y)
                                    + Float'Max (0.0, H.Z.Z * Bx.Size.Z)));
                              end if;
                           end;
                        end loop;
                     end;
                  end if;
                  if R.Rest.O.Z - Feet.Z <= Castle.Piles.High_M
                    or else Dot (R.Rest.O - F.O, R.Direction) < 0.5 * (Length (F.X) + Length (R.Rest.X))
                  then
                     Clip := Float'Max (Clip, Bottom - (B.Z - Extent));
                  end if;
                  Clip := Float'Max (Clip, B.Z + Extent - (Feet.Z + 2.0));
                  for K in -5 .. 5 loop
                     for Face in 0 .. 7 loop
                        declare
                           Angle : constant Float := Float (Face) * 0.7853982;
                           Q : constant Vec3 := B + F.X * (Float (K) * 0.192 * Half)
                             + (F.Y * Cos (Angle) + F.Z * Sin (Angle)) * Radius;
                        begin
                           Overlap := Float'Max (Overlap, In_Head (G, Bones, Q) * Px);
                        end;
                     end loop;
                  end loop;
               end;
            end loop;
         end;
      end loop;
      if not Site then
         Check (Crown in 1.90 .. 2.0, "under the eave, highest head " & Img (Crown, 4));
      end if;
      Check (Missed < 0.001 and then Clip < 0.001 and then Step < 0.15 and then Slip < 0.002,
             Name & " stack error " & Img (Missed, 4) & ", below course " & Img (Clip, 4)
             & ", largest step " & Img (Step, 4) & ", boot slip " & Img (Slip, 4));
      Check (Held > 0 and then Grip < 0.015 and then Surface < 0.025 and then Overlap = 0.0,
             Name & " stack" & Held'Image & " grips, miss " & Img (Grip, 4) & ", surface " & Img (Surface, 4)
             & ", head overlap " & Img (Overlap, 4));
      if Stow then
         --  The last fifth of a quick set-down and the first empty
         --  step. Sample the body at 40 Hz across the change of job.
         declare
            Previous : array (Samples'Range) of Frames;
            Hip, Head_Step, Wrist, Low : Float := 0.0;
         begin
            for T in -5 .. 42 loop
               for J in Samples'Range loop
                  declare
                     L : Lift renames Samples (J);
                     D : Vec3 renames L.Direction;
                     V : constant Vec3 := (if J mod 3 = 0 then D * (-1.0)
                                           elsif J mod 3 = 1 then (D.Y, -D.X, 0.0) else (0.0, 0.0, 0.0));
                     Phase : constant Float := 1.0 + Float (T) * 0.0375;
                  begin
                     if T <= 0 then
                        CS.Drive (J, Feet, CS.Stand, Feet + D, Log => True, Shoulder => True);
                        if Straw then
                           L.Rest := P.Untie (L.Bed, L.Total, L.Amount, 6, Phase).Moving;
                        end if;
                        CS.Work_At_Pile (J, L.Rest, Phase, True, (if Straw then Float (L.Amount) / 6.0 else 1.0));
                     else
                        CS.Drive (J, Feet + V * (Float (T) * 0.03), CS.Walk, Feet + V);
                     end if;
                  end;
               end loop;
               CS.Update (1.0 / 40.0, Eye);
               for J in Samples'Range loop
                  declare
                     F : Frames;
                     Last : Frames renames Previous (J);
                     G : constant Rig := CS.Rig_Of (J);
                  begin
                     Solve (G, CS.Posed (J), F);
                     if T > -5 then
                        Hip := Float'Max (Hip, Length (F (Pelvis).O - Last (Pelvis).O));
                        Head_Step := Float'Max (Head_Step, Length (F (Head).O - Last (Head).O));
                        for Sd in Side loop
                           declare
                              H : constant Bone := (if Sd = Left then Hand_L else Hand_R);
                           begin
                              Wrist := Float'Max (Wrist, Length (F (H).O - Last (H).O));
                           end;
                        end loop;
                        if T = 24 then
                           Low := Float'Max (Low, Feet.Z + G.Hip - F (Pelvis).O.Z);
                        end if;
                     end if;
                     Last := F;
                  end;
               end loop;
            end loop;
            Check (Hip < 0.085 and then Head_Step < 0.15 and then Wrist < 0.19 and then Low < 0.10,
                   Name & " release, hip " & Img (Hip, 4) & " m, head " & Img (Head_Step, 4)
                   & " m, wrist " & Img (Wrist, 4) & " m per frame, still low " & Img (Low, 4));
         end;
      end if;
   end Stacks;

   procedure Racks (Stow : Boolean) is
      package WR renames Castle.Workrooms;
      type Lift is record
         Across, Base, Previous : Vec3;
         Lip : Float;
         Inside : Boolean;
         Slot : WR.Shelf;
         Hand : Side;
      end record;
      Samples : array (1 .. N) of Lift;
      Seen, Held : Natural := 0;
      Error, Grip, Overlap, Step, Clip, Surface, Board, Slip : Float := 0.0;
   begin
      CS.Clear;
      for J in Samples'Range loop
         declare
            G : Genome := Random_Genome (Derive (294, U64 (J)), Elder => J mod 6 = 0);
            A : constant Float := 0.7853982 * Float ((J - 1) mod 8);
            D : constant Vec3 := (Cos (A), Sin (A), 0.0);
            Along : constant Vec3 := (D.Y, -D.X, 0.0);
            Slot : constant WR.Shelf := 1 + ((J - 1) / 2) mod 2;
            R : Lift renames Samples (J);
            I : Positive;
         begin
            G.Hand := (if J mod 2 = 0 then Left else Right);
            I := CS.Spawn_Driven (G, (Forester, J mod 4 < 2, False), Feet, A + 1.4);
            R.Hand := G.Hand;
            R.Across := D;
            R.Slot := Slot;
            R.Inside := (I - 1) / 8 mod 3 = 0;
            if R.Inside then
               declare
                  P : WR.Plan := (Feet, Along, D, 2.0);
               begin
                  P.Origin := P.Origin + (Feet - WR.Stance (P, Castle.Equipment.Fit_Log_Rack));
                  R.Base := WR.Log_Base (P, Slot);
                  R.Lip := 0.06;
               end;
            else
               declare
                  P : WR.Store_Plan := (WR.Right_Wall, Feet, Along * (-1.0), D * (-1.0), 2.50);
                  Shift : constant Float := (if (J - 1) / 8 mod 3 = 1 then -0.17 else 0.17);
               begin
                  P.Root := P.Root + D * (if J > 24 then 1.23 else 1.35) + Along * Shift;
                  R.Base := WR.Log_Base (P, Slot);
                  R.Lip := (if Slot = 1 then 0.0 else 0.08);
               end;
            end if;
         end;
      end loop;
      for T in 0 .. 60 loop
         declare
            Phase : constant Float := Float (T) / 60.0;
            Done : constant Float := (if Stow then Phase else 1.0 - Phase);
         begin
            for J in Samples'Range loop
               declare
                  R : Lift renames Samples (J);
               begin
                  CS.Drive (J, Feet, CS.Walk, Feet + R.Across, Log => Stow, Shoulder => Stow);
                  CS.Work_At_Rack (J, R.Across, R.Base, not R.Inside, R.Slot, Phase, Stow);
               end;
            end loop;
            CS.Update ((if T = 0 then 0.0 else 1.0 / 60.0), Eye);
            for J in Samples'Range loop
               declare
                  R : Lift renames Samples (J);
                  F : constant Frame := CS.Rail_Load (J);
                  B : constant Vec3 := F.O + F.Z * CP.Log_Half_M;
                  Bones : Frames;
                  Pose_At : constant Pose := CS.Posed (J);
                  Body_Rig : constant Rig := CS.Rig_Of (J);
               begin
                  Solve (Body_Rig, Pose_At, Bones);
                  Seen := Seen + 1;
                  if T > 0 then
                     Step := Float'Max (Step, Length (R.Previous - B));
                  end if;
                  R.Previous := B;
                  if Done = 1.0 then
                     Error := Float'Max (Error, Length (F.O - R.Base));
                     Error := Float'Max (Error, abs Dot (F.X, R.Across));
                  end if;
                  if Done in 0.40 .. 0.85 then
                     for Sd in Side loop
                        Slip := Float'Max (Slip,
                          Length (Bones (if Sd = Left then Foot_L else Foot_R).O - Pose_At.Foot (Sd)));
                     end loop;
                     for Sd in Side loop
                        declare
                           H : Frame renames Bones (if Sd = Left then Hand_L else Hand_R);
                           Palm : constant Vec3 := H.O - H.Z * Px;
                           End_Of : constant Float := (if Sd = R.Hand then 0.19 else -0.19);
                           Depth : constant Float := abs Dot (Palm - B, R.Across);
                           Height : constant Float := abs (Palm.Z - B.Z);
                        begin
                           Grip := Float'Max (Grip, Length (Palm - Pose_At.Hand (Sd)));
                           Grip := Float'Max (Grip, abs (Dot (Palm - B, F.X) - End_Of));
                           Surface := Float'Max (Surface, abs (Float'Max (Depth, Height) - 0.14));
                           Held := Held + 1;
                        end;
                     end loop;
                  end if;
                  if R.Inside then
                     --  Sample the front edge and upper face of the
                     --  fixed board over the top log, including the hood.
                     for K in -6 .. 6 loop
                        for D in 0 .. 4 loop
                           for Z in 0 .. 2 loop
                              declare
                                 Q : constant Vec3 := Feet + R.Across * (0.53 + Float (D) * 0.05)
                                   + (R.Across.Y, -R.Across.X, 0.0) * (Float (K) * 0.05)
                                   + (0.0, 0.0, 1.0 + 0.0375 * Float (Z));
                              begin
                                 Board := Float'Max (Board, In_Head (Body_Rig, Bones, Q) * Px);
                              end;
                           end loop;
                        end loop;
                     end loop;
                  end if;
                  if Done in 0.68 .. 0.85 then
                     Clip := Float'Max (Clip, abs (F.O.Z - R.Base.Z - R.Lip));
                  end if;
                  for K in -5 .. 5 loop
                     for Side_Of in 0 .. 7 loop
                        declare
                           A : constant Float := Float (Side_Of) * 0.7853982;
                           Q : constant Vec3 := B + F.X * (Float (K) * 0.09)
                             + (F.Y * Cos (A) + F.Z * Sin (A)) * CP.Log_Half_M;
                        begin
                           Overlap := Float'Max (Overlap, In_Head (Body_Rig, Bones, Q) * Px);
                        end;
                     end loop;
                  end loop;
               end;
            end loop;
         end;
      end loop;
      Check (Error < 0.001 and then Clip < 0.001 and then Step < 0.15 and then Slip < 0.002, "rack" & Seen'Image
             & " poses, shelf error " & Img (Error, 4) & ", slide error " & Img (Clip, 4)
             & ", largest step " & Img (Step, 4) & ", boot slip " & Img (Slip, 4));
      Check (Held > 0 and then Grip < 0.015 and then Surface < 0.025 and then Overlap = 0.0 and then Board = 0.0, "rack" & Held'Image
             & " grips, miss " & Img (Grip, 4) & ", surface " & Img (Surface, 4)
             & ", head overlap " & Img (Overlap, 4) & ", top board " & Img (Board, 4));
   end Racks;

   procedure Camp_Loads is
      use Castle.Caravan;
      type Setting is record
         Rest, Across, Last : Vec3;
         Kind : Camp_Load;
         Angle, Cart_Z : Float;
      end record;
      Group : array (1 .. 42) of Setting;
      Error, Contact, Step, Overlap : Float := 0.0;
      Count : Natural := 0;
   begin
      for Stow in Boolean loop
         CS.Clear;
         for J in Group'Range loop
            declare
               G : Genome := Random_Genome (Derive (291, U64 (J)));
               A : constant Float := Float (J mod 8) * 0.7853982;
               Along : constant Vec3 := (Cos (A), Sin (A), 0.0);
               Across : constant Vec3 := Cross ((0.0, 0.0, 1.0), Along) * (if J <= 21 then 1.0 else -1.0);
               Kind : constant Camp_Load := Camp_Load'Val (((J - 1) / 7) mod 3);
               K : constant Positive := 1 + (J - 1) mod 7;
               Slot : constant Positive := (if Kind /= Blankets then K else 4 * K - (if K > 5 then 4 else 3));
               At_Deck : constant Vec3 := Packed_At ((0.0, 0.0, 0.0), A, Kind, Slot);
               Cart : constant Vec3 := Feet + Across * 1.04 - Along * Dot (Along, At_Deck)
                 + (0.0, 0.0, Float (J mod 3 - 1) * 0.25);
               Where : constant Vec3 := (if Stow then Feet + Across * 0.67 else Cart + At_Deck);
               I : Positive;
            begin
               G.Hand := (if J mod 2 = 0 then Left else Right);
               I := CS.Spawn_Driven (G, (Forester, J mod 4 < 2, False), Feet, A);
               Group (I) := (Where, Across, Feet, Kind, (if Stow then A else Packed_Turn (A, Kind, Slot)),
                             (if Stow then -1.0 else Cart.Z));
               if Kind = Blankets then
                  for N in 1 .. (if K = 5 then 2 else 3) loop
                     Error := Float'Max (Error, Length (Packed_At (Cart, A, Kind, Slot + N)
                       - Cart - At_Deck - (0.0, 0.0, Roll_M * Float (N))));
                  end loop;
               end if;
            end;
         end loop;
         for T in 0 .. 60 loop
            declare
               Phase : constant Float := Float (T) / 60.0;
               Done : constant Float := (if Stow then Phase else 1.0 - Phase);
            begin
               for J in Group'Range loop
                  declare
                     R : Setting renames Group (J);
                  begin
                     CS.Drive (J, Feet, CS.Stand, R.Rest, Log => True, Shoulder => True, Grip_Half => Grip (R.Kind));
                     CS.Work_With_Pack (J, R.Across, R.Rest, R.Angle, Grip (R.Kind), Phase, Stow, R.Cart_Z);
                  end;
               end loop;
               CS.Update ((if T = 0 then 0.0 else 1.0 / 30.0), Eye);
               for J in Group'Range loop
                  declare
                     R : Setting renames Group (J);
                     B : constant Frame := CS.Rail_Load (J);
                     P : constant Pose := CS.Posed (J);
                     Rg : constant Rig := CS.Rig_Of (J);
                     F : Frames;
                     Wide : constant Float := Grip (R.Kind);
                     Span : constant Float :=
                       (case R.Kind is when Fly => 0.395, when Poles => 1.24, when Blankets => 0.32);
                     Height : constant Float :=
                       (case R.Kind is when Fly => 0.37, when Poles => 0.125, when Blankets => 4.0 * Roll_M);
                  begin
                     if Done = 1.0 then
                        Error := Float'Max (Error, Length (B.O - R.Rest));
                     end if;
                     if T > 0 then
                        Step := Float'Max (Step, Length (B.O - R.Last));
                     end if;
                     R.Last := B.O;
                     Solve (Rg, P, F);
                     if Done in 0.46 .. 0.55 then
                        for Sd in Side loop
                           declare
                              H : Frame renames F (if Sd = Left then Hand_L else Hand_R);
                              Palm : constant Vec3 := H.O - H.Z * Px;
                           begin
                              Contact := Float'Max (Contact, Length (Palm - B.O
                                - B.X * (if (Sd = Left) = (J mod 2 = 0) then 0.19 else -0.19)
                                + (0.0, 0.0, Px)));
                              Count := Count + 1;
                           end;
                        end loop;
                     end if;
                     for X in -9 .. 9 loop
                        for Y in -1 .. 1 loop
                           for Z in 0 .. 3 loop
                              Overlap := Float'Max (Overlap, In_Head (Rg, F, B.O
                                + B.X * (Float (X) * Span / 9.0) + B.Y * (Float (Y) * Wide)
                                + B.Z * (Float (Z) * Height / 3.0)) * Px);
                           end loop;
                        end loop;
                     end loop;
                  end;
               end loop;
            end;
         end loop;
      end loop;
      Check (Error < 0.001 and then Step < 0.16 and then Count > 0 and then Contact < 0.015 and then Overlap = 0.0,
             "camp kit" & Count'Image & " grips, error " & Img (Error, 4) & ", step " & Img (Step, 4)
             & ", miss " & Img (Contact, 4) & ", head overlap " & Img (Overlap, 4));
   end Camp_Loads;

   procedure Pass (Kind : CP.Freight_Kind; Stow : Boolean; Short_Tie : Boolean := False) is
      function Share (J : Positive) return Float is
        (if Short_Tie then Float (J mod 5 + 1) / 6.0 else 1.0);
      Half : constant Float :=
        (if Kind = CP.Timber then CP.Log_Half_M elsif Kind in CP.Sack_Load then CP.Sack_Half_M else CP.Sheaf_Half_M);
   begin
      CS.Clear;
      for J in Row'Range loop
         declare
            G : Genome := Random_Genome (Derive (292, U64 (J)), Elder => J mod 6 = 0);
            A : constant Float := 0.7853982 * Float ((J - 1) mod 8);
            D : constant Vec3 := (Cos (A), Sin (A), 0.0);
            Across : constant Vec3 := (-D.Y, D.X, 0.0) * (if (J - 1) mod 32 < 16 then 1.0 else -1.0);
            Rise : constant Float := Float (J mod 3 - 1) * 0.25;
            Kit : constant Boolean := J mod 4 < 2;
            Cargo : CP.Cart_Freight := CP.Empty_Bed;
            Back : constant Float :=
              (if not Kit then 0.0 elsif Kind = CP.Timber and then Stow and then J mod 8 < 2 then 0.17 else 0.34);
            Cart : constant Vec3 := Feet + Across * 1.02 + D * Back + (0.0, 0.0, Rise);
            I : Positive;
         begin
            G.Hand := (if J mod 2 = 0 then Left else Right);
            I := CS.Spawn_Driven (G, (Forester, J mod 4 < 2, False), Feet, A + 1.4);
            if Kind = CP.Bread_Load then
               Cargo := [CP.Garden_Load => 1, CP.Sowing_Load => 2, CP.Bread_Load => 1 + (J - 1) mod 6, others => 0];
            else
               Cargo (Kind) := 1 + (J - 1) mod 16;
            end if;
            Row (I) := (CP.On_Bed (Cart, A, Cargo, Kind, Kit, False, Across, Share (J)),
                        Across, Feet, G.Hand, Cart.Z + 1.05);
         end;
      end loop;
      for T in 0 .. 40 loop
         declare
            Phase : constant Float := Float (T) / 40.0;
            Done : constant Float := (if Stow then Phase else 1.0 - Phase);
         begin
            for J in Row'Range loop
               CS.Drive (J, Feet, CS.Walk, Feet + Row (J).Across, Log => Stow, Shoulder => Stow);
               CS.Work_At_Rail (J, Row (J).Across, Row (J).Slot.Rest, Row (J).Board,
                                Row (J).Slot.Clear_Z, Half, Phase, Stow);
            end loop;
            CS.Update ((if T = 0 then 0.0 else 1.0 / 60.0), Eye);
            for J in Row'Range loop
               declare
                  R : Sample renames Row (J);
                  F : constant Frame := CS.Rail_Load (J);
                  B : constant Vec3 := F.O + F.Z * Half;
                  Radius : constant Float :=
                    (if Kind in CP.Sack_Load then Half * Length (F.Y) else Half * Sqrt (Share (J)));
                  Bones : Frames;
                  Body_Rig : constant Rig := CS.Rig_Of (J);
               begin
                  Solve (Body_Rig, CS.Posed (J), Bones);
                  Poses := Poses + 1;
                  Width := Float'Max (Width, abs (Length (F.Z) ** 2 - Share (J)));
                  if T > 0 then
                     Jump := Float'Max (Jump, Length (R.Previous - B));
                  end if;
                  R.Previous := B;
                  if Done = 1.0 then
                     Miss := Float'Max (Miss, Length (F.O - R.Slot.Rest.O));
                     Miss := Float'Max (Miss, 1.0 - abs Dot (F.X, R.Slot.Rest.X));
                     Width := Float'Max
                       (Width, abs (Length (F.Y) - (if Kind = CP.Timber then 1.0
                                                   elsif Kind in CP.Sack_Load then CP.Packed_Width
                                                   else 0.90 * Sqrt (Share (J)))));
                  end if;
                  --  The handler is 1.02 m off centre. A bundle must
                  --  clear the side board while passing the first 55 cm
                  --  of the cart, and the stacks once across the rail.
                  declare
                     Forward : constant Float := Dot (B - Feet, R.Across);
                     Extent : constant Float := Radius + abs Dot (F.X, R.Across)
                       * (if Kind = CP.Timber then 0.50 elsif Kind in CP.Sack_Load then 0.35 else 0.40);
                  begin
                     if Forward + Extent >= 0.47 and then Forward - Extent <= 0.51 then
                        Board_In := Float'Max (Board_In, R.Board - (B.Z - Radius));
                     end if;
                     if Forward >= 0.55 and then Done <= 0.81 then
                        Below := Float'Max (Below, R.Slot.Clear_Z - (B.Z - Radius));
                     end if;
                  end;
                  if Done in 0.45 .. 0.55 then
                     for Sd in Side loop
                        declare
                           H : Frame renames Bones (if Sd = Left then Hand_L else Hand_R);
                           Palm : constant Vec3 := H.O - H.Z * Px;
                           Expected : constant Vec3 := F.O + F.X * (if Sd = R.Hand then 0.19 else -0.19)
                             - (0.0, 0.0, Px);
                        begin
                           Gap := Float'Max (Gap, Length (Palm - Expected));
                           Grips := Grips + 1;
                        end;
                     end loop;
                  end if;
                  if Done < 0.60 then
                     for K in -5 .. 5 loop
                        for Side_Of in 0 .. 7 loop
                           declare
                              A : constant Float := Float (Side_Of) * 0.7853982;
                              Q : constant Vec3 := B + F.X * (Float (K) * (if Kind = CP.Timber then 0.09 elsif Kind in CP.Sack_Load then 0.06 else 0.07))
                                + (F.Y * Cos (A) + F.Z * Sin (A)) * Half;
                           begin
                              Head_In := Float'Max (Head_In, In_Head (Body_Rig, Bones, Q) * Px);
                           end;
                        end loop;
                     end loop;
                  end if;
               end;
            end loop;
         end;
      end loop;
   end Pass;
begin
   CS.Set_Ground_Source (Ground'Unrestricted_Access);
   Camp_Loads;
   for Loading in Boolean loop
      Pass (CP.Timber, Loading);
      Pass (CP.Bread_Load, Loading);
      Pass (CP.Bundled_Straw, Loading);
      Pass (CP.Bundled_Straw, Loading, Short_Tie => True);
      Trays (Loading);
      Whole_Fish (Loading);
      Racks (Loading);
      Stacks (Loading, Straw => False);
      Stacks (Loading, Straw => True);
      Stacks (Loading, Straw => False, Site => True);
      Stacks (Loading, Straw => True, Site => True);
   end loop;
   CS.Set_Ground_Source (null);
   CS.Clear;
   Check (Miss < 0.002 and then Width < 0.001 and then Below < 0.001 and then Board_In < 0.001,
          "rail" & Poses'Image & " poses, bed error " & Img (Miss, 4) & ", below clearance " & Img (Below, 4)
          & ", board overlap " & Img (Board_In, 4));
   Check (Gap < 0.015 and then Grips > 0 and then Head_In = 0.0 and then Jump < 0.15,
          "rail" & Grips'Image & " grips, miss " & Img (Gap, 4) & ", head overlap " & Img (Head_In, 4)
          & ", largest step " & Img (Jump, 4));
end Check_Rail;
