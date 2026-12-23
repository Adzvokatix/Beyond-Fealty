--  Fit a home before a family or a carpenter moves in. Work in
--  blocks about the first post. All of these sites turn together.
with Ada.Numerics;
with Ada.Numerics.Elementary_Functions;
with Ada.Text_IO; use Ada.Text_IO;
with Castle.Arable;
with Castle.Bodies;
with Castle.Cloth;
with Castle.Buildings; use Castle.Buildings;
with Castle.Domestic; use Castle.Domestic;
with Castle.Figures;
with Castle.Hash;
with Castle.Math; use Castle.Math;
with Castle.Pallets;
with Castle.Piles;
with Castle.Poses;
with Castle.Props;
with Castle.Workrooms;
with Castle.Nav;
with Test_World;

procedure Home_Check is
   package WR renames Castle.Workrooms;
   Seen : array (Bay_End) of Boolean := [others => False];
   Count : Natural := 0;

   procedure Require (Pass : Boolean; Why : String) is
   begin
      if not Pass then
         raise Program_Error with Why;
      end if;
   end Require;

   --  Enter a finished workshop from just inside its own door.
   --  The map can report Found for an unreachable point by substituting
   --  a neighbouring cell centre. Require the actual place to kneel.
   procedure Check_Hearth_Access is
      package N renames Castle.Nav;
      use type N.Outcome;
      Blocked : Natural := 0;
      procedure Visit (F : House; O : Vec3) is
         P : constant Plan := Layout (F);
         function Q (A, B : Float) return Vec3 is
            X, Y : Float;
         begin
            Fore_Turn (F, A, B, X, Y);
            return O + (0.25 * X, 0.25 * Y, 0.0);
         end Q;
         U : constant Vec3 := Normalize (Q (1.0, 0.0) - Q (0.0, 0.0));
         V : constant Vec3 := Normalize (Q (0.0, 1.0) - Q (0.0, 0.0));
         Room : constant WR.Plan :=
           (Q (Float (F.W - 4), Float (F.D - 1) * 0.55), V, U * (-1.0), Float (F.D - 1) * 0.45 * 0.25 - 0.125);
         Fire : constant Vec3 := Q (P.Hearth.U, P.Hearth.V);
         Aim : constant Vec3 := Fire + V * 0.70;
         Goal : constant Vec3 := Workshop_Stance (Fire, Room);
         Entry_U : constant Float := Pivot_U (F);
         Table : constant Vec3 := Q (P.Table.U, P.Table.V);
         X : constant Vec3 := U * 0.60;
         Y : constant Vec3 := V * 0.30;
         D : N.Drawn_House;
         R : N.Route;
      begin
         D.Ground_Kept := True;
         D.Box := (O.X, O.Y, O.X, O.Y);
         D.Solid_From := 1;
         D.Walls := 1;
         D.Wall (1) := [Table - X - Y, Table + X - Y, Table + X + Y, Table - X + Y];
         for J in WR.Fitting loop
            D.Walls := D.Walls + 1;
            D.Wall (D.Walls) := WR.Footprint (Room, J);
         end loop;
         N.Set_Drawn ([1 => D]);
         --  The short, left-door plan (e.g. Design (34)) originally
         --  snapped to another cell on every straight placement.
         if F.W = 25 and F.D = 20 and F.Openings (1).Offset = 2 and F.Turn = 0 then
            R := N.Plan (Q (Entry_U, 2.5), Aim, Refuse => True);
            Require (R.Result = N.Found and then R.N > 1
                     and then Dot (R.Pts (R.N).P - Aim, R.Pts (R.N).P - Aim) > 0.22 ** 2,
                     "missing blocked hearth control");
            Blocked := Blocked + 1;
         end if;
         R := N.Plan (Q (Entry_U, 2.5), Goal, Refuse => True);
         Require (R.Result = N.Found and then R.N > 1 and then R.Pts (R.N).P = Goal,
                  "missed workshop hearth" & F.W'Image & F.D'Image & F.Openings (1).Offset'Image & F.Turn'Image);
         Require (Dot (Goal - Fire, Goal - Fire) in 0.50 ** 2 .. 0.82 ** 2, "out of reach of cover");
      end Visit;
      F : House;
      Tried : array (Min_Width_B .. Max_Width_B, 1 .. Max_Depth_B, 1 .. Max_Width_B) of Boolean :=
        [others => [others => [others => False]]];
   begin
      Test_World.Meadow;
      Test_World.Attach;
      for K in 0 .. 1_535 loop
         F := Design (Castle.Hash.U64 (K));
         if not Tried (F.W, F.D, F.Openings (1).Offset) then
            Tried (F.W, F.D, F.Openings (1).Offset) := True;
            F.Uy := 0;
            F.Vy := 1;
            for T in -1 .. 1 loop
               F.Turn := T;
               for I in 0 .. 1 loop
                  for J in 0 .. 1 loop
                     Visit (F, (32.125 + 0.25 * Float (I), 32.125 + 0.25 * Float (J), Test_World.Ground_M));
                  end loop;
               end loop;
            end loop;
         end if;
      end loop;
      Require (Blocked = 4, "missing hearth parities");
      N.Set_Drawn ([]);
   end Check_Hearth_Access;

   --  Build the same skins as the game without opening a window.
   --  This also exercises the fixed sheet and figure box limits.
   procedure Check_Fittings is
      use Castle.Figures;
      use type F32, U32;
      Px : constant := Castle.Bodies.Px;
      Start : constant Natural := Looks_Used;
      Finished : Natural;
      Head_Roll, Support : Boolean := False;
   begin
      Begin_Frame;
      Castle.Props.Put (Castle.Props.Pallet, (0.0, 0.0, 0.0), 0.0);
      Finished := Box_Count;
      Require (Finished in 2 .. 15 and then Figure_Count = 1, "pallet exceeds drawing budget");
      for B of Boxes (0 .. Box_Count - 1) loop
         Require (B.Lx >= -19.0 and then B.Lx + B.Sx <= 19.0
                  and then B.Ly >= -8.0 and then B.Ly + B.Sy <= 8.0
                  and then B.Lz >= 0.0 and then B.Lz + B.Sz <= 2.77, "straw outside bed");
         if B.Lx <= 0.0 and then B.Lx + B.Sx >= 0.0 and then B.Ly <= 0.0 and then B.Ly + B.Sy >= 0.0 then
            Require (B.Lz + B.Sz <= Castle.Props.Pallet_Height_M / Px + 0.01, "straw through sleeper");
            Support := Support or B.Lz + B.Sz >= Castle.Props.Pallet_Height_M / Px - 0.01;
         elsif B.Lx + B.Sx < -10.0 and then B.Lz + B.Sz > 2.5 then
            Head_Roll := True;
         end if;
      end loop;
      Require (Head_Roll and Support, "missing head roll or bed support");
      --  Replacing the moving pieces must not shift any laid straw.
      Castle.Props.Put (Castle.Props.Pallet_Body, (0.0, 0.0, 0.0), 0.0);
      Require (Box_Count = 2 * Finished - 1, "wrong straw mat before the head roll");
      for K in 1 .. Finished - 1 loop
         declare
            B : GPU_Box renames Boxes (K);
            M : GPU_Box renames Boxes (Finished + K - 1);
         begin
            Require (M.Lx = B.Lx and M.Ly = B.Ly and M.Lz = B.Lz and M.Sx = B.Sx and M.Sy = B.Sy
                     and M.Sz = B.Sz and M.Round = B.Round, "straw moves at handoff");
         end;
      end loop;
      Castle.Props.Put (Castle.Props.Pallet_Roll, (0.0, 0.0, 0.0), 0.0);
      Require (Box_Count = 2 * Finished and Figure_Count = 3, "extra moving straw");
      declare
         R : GPU_Box renames Boxes (Box_Count - 1);
         B : GPU_Box renames Boxes (0);
      begin
         Require (R.Lx = -2.5 and R.Lz = -2.5 and R.Sx = 5.0 and R.Sz = 5.0
                  and R.Ly = -6.5 and R.Sy = 13.0 and R.Round >= 2.0
                  and (R.Dims and 255) >= 15, "wrong roll axis, radius or end detail");
         Require (abs (B.Lx - (1.2 * R.Lx - 15.6)) < 0.001 and B.Ly = R.Ly and B.Sy = R.Sy
                  and abs (B.Lz - (0.228 * R.Lz + 2.19)) < 0.001
                  and abs (B.Sx - 1.2 * R.Sx) < 0.001 and abs (B.Sz - 0.228 * R.Sz) < 0.001,
                  "settled roll misses the bolster");
      end;
      Require (Looks_Used = Start + 3, "extra pallet skins");
   end Check_Fittings;

   --  Follow the moving straw all the way from the first tie to
   --  the fixed headrest. Include an off-centre worker and a workshop
   --  where the pallet slides away from its standing mark.
   procedure Check_Unrolling is
      use Castle.Pallets, Ada.Numerics.Elementary_Functions;
      Feet : constant Vec3 := (8.5, 26.25, 4.0);
      function Close (A, B : Vec3) return Boolean is (Dot (A - B, A - B) < 0.000001);
   begin
      for Way in 0 .. 7 loop
         for Side in -1 .. 1 loop
            for Load in 1 .. 2 loop
               declare
                  Angle : constant Float := Float (Way) * Ada.Numerics.Pi / 4.0;
                  Axis : constant Vec3 := (Cos (Angle), Sin (Angle), 0.0);
                  Tuck : constant Float := 0.25 * Float (Side + 1);
                  Share : constant Float := Float (Load) / 6.0;
                  Bed : constant Castle.Poses.Frame := Rest (Feet, Feet + Axis, Tuck);
                  Worker : constant Vec3 := Feet + Bed.Y * (0.42 * Float (Side));
                  Mark : constant Vec3 := Reach (Worker, Bed);
                  Last : Float := 0.0;
               begin
                  Require (Close (Bed.O, Feet - Axis * (1.05 - Tuck)), "lost workshop tuck");
                  Require (Dot (Mark - Worker, Mark - Worker) in 0.54 ** 2 .. 0.65 ** 2, "pallet out of reach");
                  for Step in 45 .. 100 loop
                     declare
                        Open : constant Castle.Pallets.Opening := Unroll (Bed, Mark, Share, Float (Step) / 100.0);
                        Width : constant Float := Dot (Open.Mat.X, Axis);
                     begin
                        Require (Width >= Last - 0.0001 and Width <= 1.0001
                                 and Close (Open.Mat.O + Open.Mat.X * 0.95, Bed.O + Axis * 0.95),
                                 "moving foot or retreating mat");
                        Last := Width;
                        if Step = 45 then
                           Require (not Open.Laid and Close (Open.Roll.O, Mark + Bed.Z * (0.125 * Sqrt (Share))),
                                    "untying away from the sheaf");
                        elsif Step = 100 then
                           Require (Open.Laid and Close (Open.Mat.O, Bed.O) and Close (Open.Mat.X, Axis)
                                    and Close (Open.Roll.O, Bed.O - Axis * 0.78 + Bed.Z * 0.1095)
                                    and Close (Open.Roll.X, Axis * 1.2) and Close (Open.Roll.Z, Bed.Z * 0.228),
                                    "rolled pillow misses its settled position");
                        end if;
                     end;
                  end loop;
               end;
            end loop;
         end loop;
      end loop;
   end Check_Unrolling;

   procedure Check_Fields is
      use Castle.Figures;
      package A renames Castle.Arable;
      package P renames Castle.Props;
      Plots : P.Field_List (1 .. 6);
      First, Base, Slots : Natural;
      Stems : array (Plots'Range) of Natural := [others => 0];
      Left, Right : array (Plots'Range) of Boolean := [others => False];
      function Ground (Q : Vec3) return Float is (Q.Z);
   begin
      for I in Plots'Range loop
         Plots (I) := ((Centre => (30.0, 8.0 * Float (I), 4.0), Bays => 9,
                        Bed => (Turned => 252, Crop => A.Corn, Sown => 9,
                                When_Sown => [others => 1], others => <>), others => <>), True);
      end loop;
      Begin_Frame;
      P.Put_Fields (Plots (1 .. 1), 26, Ground'Access);
      Require (Bone_Count = 252 * 15 and then Box_Count = 252 * 42, "uncrowded field lost stems or clods");
      declare
         Before : constant Natural := Looks_Used;
      begin
         Begin_Frame;
         P.Put_Fields (Plots (1 .. 1), 25, Ground'Access);
         Require (Looks_Used = Before + 1 and then Bone_Count = 252 * 15 and then Box_Count = 252 * 42,
                  "grain turns colour before harvest without losing a row");
         Begin_Frame;
         P.Put_Fields (Plots (1 .. 1), 10, Ground'Access);
         Require (Looks_Used = Before + 2 and then Bone_Count = 252 * 15,
                  "young blades are distinct from turning and ripe grain");
      end;
      Begin_Frame;
      for I in 1 .. 128 loop
         P.Put (P.Pallet, (Float (I), 0.0, 0.0), 0.0);
      end loop;
      First := Bone_Count;
      Base := Box_Count;
      Slots := Max_Figures - Figure_Count;
      P.Put_Fields (Plots, 26, Ground'Access);
      Require (Bone_Count = First + Slots * 9 and then Box_Count = Base + Slots * 27,
               "clods crowd out grain in a busy frame");
      for B of Bones (First .. Bone_Count - 1) loop
         declare
            I : constant Positive := Integer (Float (B.Oy) / 8.0);
         begin
            Stems (I) := Stems (I) + 1;
            Left (I) := Left (I) or Float (B.Ox) < 13.0;
            Right (I) := Right (I) or Float (B.Ox) > 47.0;
         end;
      end loop;
      Require ((for all I in Plots'Range => Left (I) and then Right (I)
                and then abs (Stems (I) - Slots * 9 / Plots'Length) <= 9),
               "all six ripe strips must reach both headlands");
      for I in 1 .. 2 loop
         declare
            S : A.Strip renames Plots (I).Land;
         begin
            S.Way := I;
            S.Bed.Crop := A.Roots;
            S.Bed.When_Sown (9) := 24;
            S.Bed.Reaped := 57;
            Plots (I).Near := I = 1;
            Require (P.Field_Range_2 (S, A.Point (S, 117.9, 0.0)) < 100.0 ** 2
                     and then P.Field_Range_2 (S, A.Point (S, -118.1, 0.0)) > 100.0 ** 2
                     and then P.Field_Range_2 (S, A.Point (S, 0.0, 103.6)) > 100.0 ** 2,
                     "field visibility must follow the turned rectangle");
         end;
      end loop;
      Begin_Frame;
      P.Put_Fields (Plots (1 .. 2), 26, Ground'Access);
      Require (Bone_Count = 3 * 195 + 3 * 252 and then Box_Count = 27 * 195 + 6 * 252,
               "green, ripe and harvested sections must keep their own density");
   end Check_Fields;

   procedure Check_Cloak is
      use Castle.Figures;
      use type U32;
      Start : constant Natural := Looks_Used;
      C : Castle.Cloth.Cloth_Id := Castle.Cloth.New_Cloth (0.8, 1.0);
      Layer : array (Boolean) of U32;
      Centres : array (0 .. 29) of Vec3;
   begin
      Castle.Cloth.Lay (C, (0.0, 0.0, 0.1), (0.8, 0.0, 0.0), (0.0, 1.0, 0.0));
      for Inside in Boolean loop
         Begin_Frame;
         Castle.Props.Put_Cloth (C, (0.40, 0.30, 0.22), Radians => Ada.Numerics.Pi / 4.0, Inside_Up => Inside);
         Require (Box_Count = Centres'Length, "extra panels on a sleeping cloak");
         Layer (Inside) := Boxes (0).Layer;
         for J in Centres'Range loop
            declare
               B : GPU_Box renames Boxes (J);
               F : GPU_Bone renames Bones (Natural (B.Bone_Index));
               Mid : constant Vec3 := Vec3'(Float (F.Ox), Float (F.Oy), Float (F.Oz))
                 + (Vec3'(Float (F.Xx), Float (F.Xy), Float (F.Xz)) * Float (B.Sx)
                    + Vec3'(Float (F.Yx), Float (F.Yy), Float (F.Yz)) * Float (B.Sy)
                    + Vec3'(Float (F.Zx), Float (F.Zy), Float (F.Zz)) * Float (B.Sz)) * (Castle.Bodies.Px * 0.5);
            begin
               if Inside then
                  Require ((for some P of Centres => Dot (P - Mid, P - Mid) < 0.000_000_1),
                           "turning the wool moved a panel off its cloth");
               else
                  Centres (J) := Mid;
               end if;
            end;
         end loop;
      end loop;
      Require (Layer (True) /= Layer (False) and then Looks_Used = Start + 2, "wrong cloak face or extra skins");
      Castle.Cloth.Free (C);
   end Check_Cloak;

   procedure Check_Hearth is
      use Castle.Figures;
      use Castle.Props;
      use type F32, U32, Castle.Poses.Frame;
      Px : constant := Castle.Bodies.Px;
      K : constant := 0.707_106_78;
      Base : constant Castle.Poses.Frame :=
        ((K, K, 0.0), (-K, K, 0.0), (0.0, 0.0, 1.0), (3.0, 2.0, 5.0));
      Start : constant Natural := Looks_Used;
      Holes, Rim : array (Hearth_State) of Natural := [others => 0];
   begin
      Require (Hearth_At (0.0) = Hearth_Cold and Hearth_At (0.01) = Hearth_Banked
               and Hearth_At (2.0) = Hearth_Banked and Hearth_At (2.01) = Hearth_Heating
               and Hearth_At (0.0, Hearth_Fed - 0.01) = Hearth_Cold and Hearth_At (0.0, Hearth_Fed) = Hearth_Heating,
               "warmth before the fuel or wrong banking threshold");
      for Heat in Hearth_State loop
         Begin_Frame;
         Put_Hearth (Base, Heat);
         Require (Box_Count > 1, "missing hearth");
         if Heat = Hearth_Cold then
            Require (Looks_Used = Start + 1 and Hearth_Strength (Heat) = 0.0, "cold hearth loaded fire");
         end if;
         for B of Boxes (0 .. Box_Count - 1) loop
            Require (B.Lx >= -Hearth_X / Px and then B.Lx + B.Sx <= Hearth_X / Px
                     and then B.Ly >= -Hearth_Y / Px and then B.Ly + B.Sy <= Hearth_Y / Px,
                     "hearth exceeds reserved space");
            Require (B.Lz >= 0.0 and then B.Lz + B.Sz < 0.25 / Px, "hearth taller than one step");
            if (B.Dims and 2 ** 25) /= 0 then
               Require (Heat /= Hearth_Cold and then B.Lz + B.Sz <= 2.0, "cold or open fire");
               if B.Lz > 1.0 then
                  Holes (Heat) := Holes (Heat) + 1;
               elsif abs B.Lx > 5.0 or else abs B.Ly > 4.0 then
                  Rim (Heat) := Rim (Heat) + 1;
               end if;
            end if;
         end loop;
      end loop;
      Require (Holes (Hearth_Heating) > Holes (Hearth_Banked) and Holes (Hearth_Banked) > 0
               and Rim (Hearth_Heating) > Rim (Hearth_Banked) and Rim (Hearth_Banked) > 0
               and Hearth_Strength (Hearth_Heating) > Hearth_Strength (Hearth_Banked)
               and Hearth_Strength (Hearth_Banked) > 0.0, "banked embers indistinguishable from hot");
      --  The same joint the hand reaches for, even on a diagonal street.
      Require (Hearth_Cover_At (Base, 0.0) = Base and Hearth_Cover_At (Base, 1.0) = Base, "lid left open");
      Begin_Frame;
      Put_Hearth (Base, Hearth_Heating, Hearth_Fed);
      declare
         Cover : constant Castle.Poses.Frame := Hearth_Cover_At (Base, Hearth_Fed);
         Handle : constant Vec3 := Cover.O + Cover.Z * Hearth_Handle_M;
         Found : Boolean := False;
      begin
         for B of Boxes (0 .. Box_Count - 1) loop
            if B.Lz > 3.0 then
               declare
                  F : GPU_Bone renames Bones (Natural (B.Bone_Index));
                  Grip : constant Float := Float (B.Lz + 0.5 * B.Sz) * Px;
                  D : constant Vec3 := (Float (F.Ox), Float (F.Oy), Float (F.Oz))
                    + (Float (F.Zx), Float (F.Zy), Float (F.Zz)) * Grip - Handle;
               begin
                  Found := Dot (D, D) < 0.000_001;
               end;
            elsif B.Lz = 0.0 then
               Require (Bones (Natural (B.Bone_Index)).Oz = F32 (Base.O.Z), "lifting the hearth with its lid");
            elsif (B.Dims and 2 ** 25) /= 0 and then (B.Lz > 1.0 or abs B.Lx > 5.0 or abs B.Ly > 4.0) then
               Require (Bones (Natural (B.Bone_Index)).Oz > F32 (Base.O.Z + 0.10), "glint hanging in midair");
            end if;
         end loop;
         Require (Found and Handle.Z > Base.O.Z + Hearth_Handle_M + 0.10, "unreachable handle");
      end;
      Require (Looks_Used = Start + 3, "extra skin for a tending pose");
   end Check_Hearth;

   procedure Check_Apiary is
      use Castle.Figures;
      use type F32;
      package P renames Castle.Props;
      K : constant := 0.707_106_78;
      Yard : constant Castle.Poses.Frame :=
        ((K, K, 0.0), (-K, K, 0.0), (0.0, 0.0, 1.0), (30.0, 11.0, 7.0));
      Signs : constant array (1 .. 2) of F32 := [0.0, 1.0];
      Feet, Partial, Done, Active : Natural;
      Scout : GPU_Bone;
      First : constant Natural := Looks_Used;

      procedure Set_Out (Raising, Weaving : Float; Skeps, Occupied : Natural;
                         Tilt : Float := 0.0; Flying : Boolean := False; Seconds : Float := 0.0;
                         Missing : Natural := 0) is
      begin
         Begin_Frame;
         P.Put_Apiary (Yard, Raising, Weaving, Skeps, Occupied, 1, Tilt, Flying, Seconds, Missing);
      end Set_Out;
   begin
      Set_Out (0.0, 0.0, 0, 0);
      Feet := Box_Count;
      Set_Out (1.0, 0.5, 0, 0);
      Partial := Box_Count;
      Set_Out (1.0, 0.0, 2, 2);
      Done := Box_Count;
      Require (Feet > 0 and Feet < Partial and Partial < Done, "apiary construction stages");
      Require (P.Skep_Top (0.0) = 0.0 and P.Skep_Top (1.0) = P.Skep_Height_M
               and P.Skep_Radius (1.0) < P.Skep_Radius (0.1), "woven crown profile");
      --  Every corner of every solid part stays inside the two reserved
      --  cells even when the orchard is diagonal. Bees may fly beyond.
      for B of Boxes (0 .. Box_Count - 1) loop
         declare
            F : GPU_Bone renames Bones (Natural (B.Bone_Index));
         begin
            for I of Signs loop
               for J of Signs loop
                  for L of Signs loop
                     declare
                        U : constant F32 := (B.Lx + B.Sx * I) * Castle.Bodies.Px;
                        V : constant F32 := (B.Ly + B.Sy * J) * Castle.Bodies.Px;
                        W : constant F32 := (B.Lz + B.Sz * L) * Castle.Bodies.Px;
                        D : constant Vec3 :=
                          (Float (F.Ox + U * F.Xx + V * F.Yx + W * F.Zx),
                           Float (F.Oy + U * F.Xy + V * F.Yy + W * F.Zy),
                           Float (F.Oz + U * F.Xz + V * F.Yz + W * F.Zz)) - Yard.O;
                     begin
                        Require (abs Dot (D, Yard.X) <= 0.5 and abs Dot (D, Yard.Y) <= 1.0
                                 and D.Z in -0.001 .. P.Apiary_Deck_M + P.Skep_Height_M + 0.005,
                                 "apiary outside reserved places");
                     end;
                  end loop;
               end loop;
            end loop;
         end;
      end loop;
      for Missing in 1 .. 2 loop
         Set_Out (1.0, 0.0, 2, 0, Missing => Missing);
         Require (Box_Count < Done and Box_Count > Partial, "skep carried and on bench at once");
         for F of Bones (0 .. Bone_Count - 1) loop
            if Float (F.Oz) > Yard.O.Z + P.Apiary_Deck_M + 0.10 then
               declare
                  D : constant Vec3 := (Float (F.Ox), Float (F.Oy), Float (F.Oz)) - Yard.O;
               begin
                  Require ((Dot (D, Yard.Y) > 0.0) = (Missing = 1), "carried skep removed from wrong seat");
               end;
            end if;
         end loop;
      end loop;
      Set_Out (1.0, 0.0, 2, 0, Flying => True);
      Require (Box_Count = Done, "bees at an empty skep");
      Set_Out (1.0, 0.0, 2, 1, Flying => True);
      Active := Box_Count;
      Scout := Bones (Bone_Count - 1);
      Set_Out (1.0, 0.0, 2, 1, Flying => True, Seconds => 0.25);
      Require (Active > Done and Box_Count = Active and Scout /= Bones (Bone_Count - 1), "no flight at occupied skep");
      Set_Out (1.0, 0.0, 2, 2, Tilt => 0.58, Flying => True);
      Require (Box_Count - Done = 2 * (Active - Done)
               and (for some F of Bones (0 .. Bone_Count - 1) => Float (F.Oz) > Yard.O.Z + 1.46),
               "second colony or skep lift missing");
      Begin_Frame;
      P.Put_Swarm (Yard.O, 0.0);
      Require (Box_Count > 3, "no swarm or scouts");
      Begin_Frame;
      P.Put_Hive_Boards (Yard);
      Require (Box_Count = 6 and then
               (for all F of Bones (0 .. Bone_Count - 1) => Float (F.Oz) - Yard.O.Z in 0.0 .. Castle.Piles.Hive_Boards_M),
               "hive stores stand on four dry boards across two battens");
      Require (P.Honey_Jar /= P.Wax_Cakes and P.Honey_Jar (False) /= P.Honey_Jar, "sealed and open apiary goods");
      Require (Looks_Used - First <= 8, "apiary consumes extra skins per pose");
      for Honey in Boolean loop
         for J in 1 .. 9 loop
            declare
               function Place (N : Positive) return Vec3 is
                 (Castle.Piles.Hive_Offset (N, Ada.Numerics.Pi / 4.0, Honey));
               A : constant Vec3 := Place (J);
            begin
               Require (abs Dot (A, Yard.X) <= 0.33 and abs Dot (A, Yard.Y) <= 0.33
                        and A.Z = Castle.Piles.Hive_Boards_M, "jar or wax overhangs the boards");
               for L in 1 .. J - 1 loop
                  Require (Dot (A - Place (L), A - Place (L)) > 0.225 ** 2, "overlapping goods on the boards");
               end loop;
               Require (abs (Place (J + 9).Z - A.Z - (if Honey then 0.215 else 0.117)) < 0.0001,
                        "gap between tiers of apiary produce");
            end;
         end loop;
      end loop;
   end Check_Apiary;

   --  Load the most worn state first. The small forkful and every
   --  bay share one skin. Check the upward and reverse faces of the
   --  centre swath on that skin, including its actual painted colour.
   procedure Check_Litter is
      use Castle.Figures;
      use type F32, U32;
      Start : constant Natural := Looks_Used;
      Skin : Skin_Access;
      L : Look_Id;
      Found : Boolean;
      Fresh, Dirty : Natural := 0;
   begin
      Begin_Frame;
      Castle.Props.Spread_Litter (((0.10, 0.0, 0.0), (0.0, 0.10, 0.0), (0.0, 0.0, 1.08), (0.0, 0.0, 0.0)), Wear => 5);
      Require (Looks_Used = Start + 1 and Figure_Count = 1 and Box_Count = 28, "wrong forkful of spent straw");
      for B of Boxes (0 .. Box_Count - 1) loop
         declare
            F : GPU_Bone renames Bones (Natural (B.Bone_Index));
            X : constant F32 := F32'Max (abs B.Lx, abs (B.Lx + B.Sx)) * Castle.Bodies.Px;
            Y : constant F32 := F32'Max (abs B.Ly, abs (B.Ly + B.Sy)) * Castle.Bodies.Px;
            Z : constant F32 := F.Oz + F.Zz * B.Sz * Castle.Bodies.Px;
         begin
            Require (abs F.Ox + X * abs F.Xx + Y * abs F.Yx <= 0.115
                     and then abs F.Oy + X * abs F.Xy + Y * abs F.Yy <= 0.115
                     and then F.Oz in -0.0001 .. 0.08 and then Z in -0.0001 .. 0.08,
                     "spent straw overhangs the shovel");
         end;
      end loop;
      loop
         Next_Upload (L, Skin, Found);
         Require (Found, "missing litter skin");
         exit when Natural (Boxes (3).Layer and 255) + 1 = L;
      end loop;
      declare
         B : GPU_Box renames Boxes (3);
         W : constant Natural := Natural (B.Dims and 255);
         D : constant Natural := Natural (B.Dims / 256 and 255);
         U : constant Natural := Natural (B.Net mod 65_536) + D;
         V : constant Natural := Natural (B.Net / 65_536);
      begin
         for X in U .. U + W - 1 loop
            for Y in V .. V + D - 1 loop
               Fresh := Fresh + Natural (Skin (Y, X) and 255);
               Dirty := Dirty + Natural (Skin (Y, X + W) and 255);
            end loop;
         end loop;
         Require (Dirty * 10 < Fresh * 9, "trampled face should be darker than fresh straw");
      end;
   end Check_Litter;

   procedure Check_Muck is
      use Castle.Figures;
      use type F32;
      Start : constant Natural := Looks_Used;
      --  Half-widths and crown above the ground in body pixels.
      procedure Measure (L : Look_Id; X, Y, Z : F32; Limit : Positive) is
         Bottom : F32;
         Top, Width, Depth : F32 := 0.0;
      begin
         Begin_Frame;
         Castle.Props.Put (L, (0.0, 0.0, 0.0), 0.0);
         Require (Figure_Count = 1 and then Box_Count in 1 .. Limit, "muck prop exceeds drawing budget");
         Bottom := Boxes (0).Lz;
         for B of Boxes (0 .. Box_Count - 1) loop
            Width := F32'Max (Width, F32'Max (abs B.Lx, abs (B.Lx + B.Sx)));
            Depth := F32'Max (Depth, F32'Max (abs B.Ly, abs (B.Ly + B.Sy)));
            Bottom := F32'Min (Bottom, B.Lz);
            Top := F32'Max (Top, B.Lz + B.Sz);
         end loop;
         Require (Bottom = 0.0 and then abs (Top - Z) < 0.001
                  and then abs (Width - X) < 0.001 and then abs (Depth - Y) < 0.001,
                  "muck prop misses its ground plane or footprint");
      end Measure;
   begin
      Measure (Castle.Props.Muck_Heap (1), 7.65, 5.4, 5.7, 18);
      Measure (Castle.Props.Muck_Heap (2), 9.75, 6.9, 7.95, 18);
      Measure (Castle.Props.Muck_Heap (4), 12.0, 8.4, 11.1, 18);
      Measure (Castle.Props.Muck_Heap (8), 15.0, 10.0, 15.0, 18);
      Measure (Castle.Props.Muck_Clump, 2.0, 2.2, 1.8, 5);
      Require (Castle.Props.Muck_Heap (Positive'Last) = Castle.Props.Muck_Heap (8)
               and then Looks_Used = Start + 5, "muck skins should be shared");
      Begin_Frame;
      Add_Rigid (Castle.Props.Muck_Clump, [1 .. 5 => (O => (0.0, 0.0, 0.0), others => <>)]);
      Require (Figure_Count = 1 and then Bone_Count = 5, "field dressing needs five clumps per figure");
   end Check_Muck;

   procedure Check_Stalls (Count : Natural; Turn : Float; Wear : Natural; Dirty : Boolean; Extra : Natural := 0) is
      use Castle.Figures;
      use type F32;
      Front : constant Vec3 := (10.0, 21.0, 3.25);
      Pivot : constant Vec3 := (10.5, 20.0, 3.25);
      Up : constant Vec3 := (0.0, 0.0, 1.0);
      Pitch : constant := Float (Stall_B) * 0.25;
      Back : constant Vec3 := Front + (0.0, Pitch * Float (Count + Extra + 1), 0.0);
      Signs : constant array (1 .. 2) of F32 := [0.0, 1.0];
      Start : constant Natural := Looks_Used;
      Dark : array (1 .. Count) of Natural := [others => 0];
      function Nights (K : Positive) return Natural is
        (if K mod 2 = 1 or else Wear = 0 then Wear else 6 - Wear);
   begin
      Begin_Frame;
      if Wear = 0 and not Dirty then
         Castle.Props.Put_Stall_Straw (Front, Back, Pivot, Turn, Count);
      else
         for K in 1 .. Count loop
            Castle.Props.Put_Stall_Bed (Front, Back, Pivot, Turn, K, Nights (K), Dirty);
         end loop;
      end if;
      Require (Looks_Used = Start and Figure_Count = Count and Box_Count = Count * 28, "extra skin or missing stall bedding");
      for B of Boxes (0 .. Box_Count - 1) loop
         declare
            F : GPU_Bone renames Bones (Natural (B.Bone_Index));
            K : constant Natural := 1 + Natural (B.Bone_Index) / Bones_Each;
            Other : constant F32 := F.Oz + F.Zz * B.Sz * Castle.Bodies.Px;
         begin
            Dark (K) := Dark (K) + Boolean'Pos (F.Zz < 0.0);
            Require (B.Lz = 0.0 and then F32'Min (F.Oz, Other) >= F32 (Front.Z) - 0.0001
                     and then F32'Max (F.Oz, Other) <= F32 (Front.Z) + 0.08, "straw below floor or over hooves");
            for I of Signs loop
               for J of Signs loop
                  declare
                     U : constant F32 := (B.Lx + I * B.Sx) * Castle.Bodies.Px;
                     V : constant F32 := (B.Ly + J * B.Sy) * Castle.Bodies.Px;
                     World : constant Vec3 :=
                       (Float (F.Ox + U * F.Xx + V * F.Yx), Float (F.Oy + U * F.Xy + V * F.Yy), Float (F.Oz));
                     Local : constant Vec3 := Pivot + Castle.Poses.Rotate (World - Pivot, Up, -Turn) - Front;
                  begin
                     Require (abs Local.X < 1.20 and then abs (Local.Y - Pitch * (Float (K) + 0.5)) < 1.20,
                              "straw in entry, partition or doorway");
                  end;
               end loop;
            end loop;
         end;
      end loop;
      for K in 1 .. Count loop
         declare
            Centre : GPU_Bone renames Bones ((K - 1) * Bones_Each + 3);
            Surface : constant F32 :=
              Centre.Oz + F32'Max (0.0, Centre.Zz) * Boxes ((K - 1) * 28 + 3).Sz * Castle.Bodies.Px;
         begin
            Require (Dark (K) = (Nights (K) + 1) / 2 + (if Dirty then 2 else 0)
                     and then (Centre.Zz < 0.0) = Dirty, "mucking must clear the centre and leave old stains");
            Require (abs (abs Centre.Zz - (1.0 - 0.11 * F32 (Nights (K)))) < 0.0001,
                     "only new straw restores the depth of a bed");
            --  The shovel removes all three clumps even on night
            --  five, when the central swath is at its thinnest.
            for B of Boxes (K * 28 - 3 .. K * 28 - 1) loop
               declare
                  F : GPU_Bone renames Bones (Natural (B.Bone_Index));
                  Top : constant F32 := F.Oz + F.Zz * B.Sz * Castle.Bodies.Px;
               begin
                  Require ((if Dirty then Top > Surface + 0.01 else Top < Surface - 0.003),
                           "raised muck does not match the completed shovel stroke");
               end;
            end loop;
         end;
      end loop;
   end Check_Stalls;

   --  Reserve the whole workshop, even before its enclosure and rack
   --  arrive. In a long room the family can lie across the house.
   procedure Check_Workshop (F : House) is
      Row : constant Sleeping_Row := Workshop_Row (F);
      Back : constant Float := Float (F.D - 1) * 0.25;
      Bench : constant Float := Float (F.W - 4) * 0.25;
      Screen : constant Float := Bench - WR.Screen - WR.Half_Post;
      Previous : Castle.Domestic.Site := (0.0, 0.0);
      --  Half the nominal pallet length and width, including its
      --  head roll and ties, with one metre wide shelves on 1 and 3.
      X : constant Float := (if Row.Along_Left then 0.95 else 0.40);
      Y : constant Float := (if Row.Along_Left then 0.40 else 0.95);
      Mid : constant Float := 1.05 - Row.Tuck_M;
   begin
      for K in 1 .. 4 loop
         declare
            S : constant Castle.Domestic.Site := Standing_Place (Row, K);
            U : constant Float := S.U * 0.25;
            V : constant Float := S.V * 0.25;
            C : constant Castle.Domestic.Site := (if Row.Along_Left then (U + Mid, V) else (U, V - Mid));
         begin
            Require (U < Screen - 0.36 and then V > 1.54 and then abs (U - Bench) > 0.70,
                     "sleeping mark in the screen, at the stool or on the bench");
            Require (C.U - X > 0.125 and then C.U + X < Screen and then C.V - Y > 1.54 and then C.V + Y < Back - 0.125,
                     "workshop mat crosses the wall, trestle aisle or partition");
            Require (K = 1 or else abs (C.U - Previous.U) > 2.0 * X or else abs (C.V - Previous.V) > 2.0 * Y,
                     "overlapping family pallets");
            if K in 1 | 3 then
               Require ((if Row.Along_Left then U = 1.0 and then V + 0.5 < Back - 0.125
                         else V = Back - 1.0 and then U - 0.5 > 0.125 and then U + 0.5 < Screen),
                        "shelf cannot reach the wall or crosses another fitting");
            end if;
            Previous := C;
         end;
      end loop;
   end Check_Workshop;

   procedure Check (F : House) is
      P : constant Plan := Layout (F);
      Door : Opening renames F.Openings (1);
      Jamb : constant Float := Float (Door.Offset) - 0.5;
      Side : constant Float := Float (F.W - 1);
      Back : constant Float := Float (F.D - 1);
      Table_X : constant := 0.60 * 4.0;
      X : constant := Hearth_X * 4.0;
      Y : constant := Hearth_Y * 4.0;
      Signs : constant array (1 .. 2) of Float := [-1.0, 1.0];
      --  Pallets begin two metres in front of the sleeper's feet.
      Head : constant Float := Back - 4.0 - 8.0;
      Jamb_V : constant Float := Back * 0.55 + 4.0 * (WR.Front - WR.Half_Post);
   begin
      if not F.Lumber_Camp then
         Check_Workshop (F);
      end if;
      Seen (F.Bay) := True;
      Count := Count + 1;
      --  Loaded games still need their original table and meal targets.
      Require (P.Table.V = 2.0 and then
                 P.Table.U = (if Door.Offset < 8 then Side - 9.5
                              elsif F.Bay = Left_Bay then 8.25 else 4.25), "table moved");
      Require (P.Hearth.U + X <= Jamb - 0.5
               or else P.Hearth.U - X >= Jamb + Float (Door.Width) + 0.5, "hearth in doorway");
      Require (abs (P.Hearth.U - P.Table.U) + 0.001 >= X + Table_X + 1.5,
               "hearth too close to trestle");
      Require (Inside_Frame (F, P.Hearth.U, P.Hearth.V + 4.0 * Castle.Props.Hearth_Spill_M,
                             0.5 - 4.0 * Castle.Props.Hearth_Reach_M), "light spills past an outer wall");
      Require (P.Hearth.V + Y < Jamb_V, "hearth in workshop passage");
      Require (P.Hearth.V + Y <= Head - 2.0, "hearth too close to bedding");
      for A of Signs loop
         for B of Signs loop
            Require (Inside_Frame (F, P.Hearth.U + A * X, P.Hearth.V + B * Y, -1.0),
                     "hearth touches timber or splayed wall");
         end loop;
      end loop;
   end Check;
begin
   Check_Hearth_Access;
   Check_Fittings;
   Check_Unrolling;
   Check_Cloak;
   Check_Hearth;
   Check_Apiary;
   Check_Fields;
   Check_Litter;
   Check_Muck;
   for Bays in 0 .. Max_Stalls loop
      for Turn in -1 .. 1 loop
         for Wear in 0 .. 5 loop
            for Dirty in Boolean loop
               Check_Stalls (Bays, Float (Turn) * Ada.Numerics.Pi / 4.0, Wear, Dirty);
               if Bays = 2 then
                  Check_Stalls (Bays, Float (Turn) * Ada.Numerics.Pi / 4.0, Wear, Dirty, Extra => 3);
               end if;
            end loop;
         end loop;
      end loop;
   end loop;
   --  Exercise every ordinary width at each depth and all door
   --  positions, plus both possible diagonal returns at lumber camps.
   for K in 0 .. 1_535 loop
      Check (Design (Castle.Hash.U64 (K)));
      Check (Design (Castle.Hash.U64 (K), Lumber_Camp => True));
      Check (Design (Castle.Hash.U64 (K), Lumber_Camp => True, With_Bay => True));
   end loop;
   Require ((for all B of Seen => B), "missing bay");
   Put_Line ("home_check passed" & Count'Image & " home plans, apiary, all stall counts and turns");
end Home_Check;
