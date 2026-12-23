--  Serfs without a window: thousands of generated people fit their skins,
--  build the same every time, are mirror images left and right (but for
--  what is meant not to be), stand on their feet at the height they were
--  given, and the two-bone IK lands where it is asked to.
--  ./bin/debug/serf_check --riding-only   (cloak over the cantle and hindquarters)
--  ./bin/debug/serf_check --sleep-only    (sleep and wake on straw, indoors and at camp)
--  ./bin/debug/serf_check --hive-only     (keeper's skep, harvest and cook's jar)
--  ./bin/debug/serf_check --hearth-only   (banking the covered hearth)
--  ./bin/debug/serf_check --joints-only   (rendered contacts, hands and heads)
--  ./bin/debug/serf_check --turns-only    (workbench approaches, banks and steps)
--  ./bin/debug/serf_check --clearance-only (hands, forearms and loads near the head)
--  ./bin/debug/serf_check --spade-only     (earthwork strokes and head clearance)
--  ./bin/debug/serf_check --axe-only       (tree and stump impacts)
--  ./bin/debug/serf_check --load-grip-only   (carried loads and packed carts)
--  ./bin/debug/serf_check --building-tools-only   (mallet, thatching paddle and ladder)
--  ./bin/debug/serf_check [--png FILE]   (FILE: a sheet of skins to look at)
--  ./bin/debug/serf_check --voxels FILE [N [JOB [winter]]]   (one serf as voxel parts, to draw outside the game)

with Ada.Text_IO;      use Ada.Text_IO;
with Ada.Command_Line; use Ada.Command_Line;
with Interfaces;       use Interfaces;
with Castle.Bodies;    use Castle.Bodies;
with Castle.Bodies.Voxels;
with Castle.Voxel_Mesh;
with Castle.Poses;     use Castle.Poses;
with Castle.Serfs;
with Castle.Cloth;
with Castle.Caravan;
with Castle.Canvas;
with Castle.Riding;
with Castle.Props;
with Castle.Construction;
with Castle.Equipment;
with Castle.Workrooms;
with Castle.Hand_Tools;
with Castle.Figures;
with Castle.Wrights;
with Castle.Deer;
with Castle.Nav;
with Castle.Noise;
with Castle.Water;
with Castle.Blocks;
with Castle.Dims;
with Castle.Math;      use Castle.Math;
with Castle.Hash;      use Castle.Hash;
with Castle.PNG;
with Castle.Text;      use Castle.Text;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Characters.Handling;
with Ada.Real_Time;
with Ada.Unchecked_Conversion;

procedure Serf_Check is
   Failed : Natural := 0;

   procedure Check (Ok : Boolean; What : String) is
   begin
      Put_Line ((if Ok then "  ok    " else "  FAIL  ") & What);
      if not Ok then
         Failed := Failed + 1;
      end if;
   end Check;

   --  Where a serf of a row works at motion M, as the colony would give it a spot.
   function Work_Spot (I : Positive; M : Castle.Serfs.Motion_Kind) return Vec3 is
      P  : constant Vec3 := Castle.Serfs.Where (I);
      H  : constant Float := Castle.Serfs.Heading (I);
      Fw : constant Vec3 := (Cos (H), Sin (H), 0.0);
   begin
      return (case M is
                 when Castle.Serfs.Pick => P + Fw * 0.5 + (0.0, 0.0, 0.5),
                 when Castle.Serfs.Put_Down => P + Fw * 0.5,
                 when Castle.Serfs.Chop => P + Fw * 0.9 + (0.0, 0.0, 0.7),
                 when Castle.Serfs.Stir => P + Fw * 0.6 + (0.0, 0.0, 0.3),
                 when Castle.Serfs.Dig => P + Fw * 0.6,
                 when others => P + Fw * 3.0 + (0.0, 0.0, 0.7));
   end Work_Spot;

   --  "The poses as they were", below: what main gave on 2bf95c0 (2026-11-24).
   Poses_Reference_Body : constant U64 := 15707571155406488503;
   Poses_Old_Body       : constant U64 := 1548158037283397244;
   Bodies_Reference_Body : constant U64 := 4142628070914440062;
   Bodies_Old_Body       : constant U64 := 11734294365775946024;

   type Skin_Access is access Skin_Pixels;
   Skin_A : constant Skin_Access := new Skin_Pixels;
   Skin_B : constant Skin_Access := new Skin_Pixels;

   --  Measure the closed hand as drawn (two pixels across, two from the
   --  wrist to its end). A save can start in mid-stride with a full load.
   procedure Check_Riding is separate;
   procedure Check_Freight is separate;
   procedure Check_Piles is separate;

   procedure Check_Load_Grip is
      function Ground (Bx, By, Bz : Integer) return Boolean is
         pragma Unreferenced (Bx, By);
      begin
         return Bz < 40;
      end Ground;
      N : constant := 60;
      type Cargo is (Timber, Thatch, Stool, Sacking);
      Halves : constant array (Cargo) of Float :=
        [Castle.Props.Log_Half_M, Castle.Props.Sheaf_Half_M, Castle.Props.Stool_Half_M, Castle.Props.Sack_Half_M];
      type Counts is record
         First, Walking, Handling, No_Lift, Total : Natural := 0;
         Left_Hand, Right_Hand : Boolean := False;
         Gap, Depth : Float := 0.0;
      end record;
      function Row (Kind : Cargo; Enabled : Boolean) return Counts is
         C : Counts;
         Half : constant Float := Halves (Kind);
         Start : array (1 .. N) of Vec3;
         High, Low : array (1 .. N) of Float;
      begin
         Castle.Serfs.Load_Grip := Enabled;
         for Winter in Boolean loop
            Castle.Serfs.Clear;
            Castle.Serfs.Spawn_Lineup (N, (828.75, 841.82, 10.0), (if Winter then -0.79 else 1.57), 4242, Winter);
            for I in Start'Range loop
               Start (I) := Castle.Serfs.Where (I);
            end loop;
            for T in 0 .. 120 loop
               for I in Start'Range loop
                  declare
                     P : constant Vec3 := Start (I) + (0.04, 0.04, 0.0) * Float (Natural'Min (T, 60));
                  begin
                     Castle.Serfs.Drive (I, P, (if T <= 60 then Castle.Serfs.Walk
                                                elsif T <= 90 then Castle.Serfs.Put_Down else Castle.Serfs.Stand),
                                         P + (0.36, 0.36, 0.0), Log => True, Shoulder => True, Grip_Half => Half);
                  end;
               end loop;
               Castle.Serfs.Update (1.0 / 30.0, (828.0, 842.0, 15.0));
               for I in Start'Range loop
                  declare
                     Fr : Frames;
                     Base : constant Vec3 :=
                       (if Kind = Stool then Castle.Serfs.Log_Rest (I, Half, Castle.Props.Stool_Half_Length)
                        elsif Kind = Sacking then Castle.Serfs.Log_Rest (I, Half, Castle.Props.Sack_Half_Length)
                        else Castle.Serfs.Log_Rest (I, Half));
                     H : constant Float := Castle.Serfs.Heading (I);
                     Fw : constant Vec3 := (Cos (H), Sin (H), 0.0);
                     Rt : constant Vec3 := (Fw.Y, -Fw.X, 0.0);
                  begin
                     Solve (Castle.Serfs.Rig_Of (I), Castle.Serfs.Posed (I), Fr);
                     declare
                        L : constant Boolean := Dot (Base - Fr (Chest).O, Rt) < 0.0;
                        Hand : constant Frame := Fr (if L then Hand_L else Hand_R);
                        Palm : constant Vec3 := Hand.O - Hand.Z * Px;
                        Top : constant Float := Palm.Z + Px * (abs Hand.X.Z + abs Hand.Y.Z + abs Hand.Z.Z);
                     begin
                        C.Total := C.Total + 1;
                        C.Left_Hand := C.Left_Hand or L;
                        C.Right_Hand := C.Right_Hand or not L;
                        C.Gap := Float'Max (C.Gap, Base.Z - Top);
                        C.Depth := Float'Max (C.Depth, Top - Base.Z);
                        --  Contact alone would also pass with the arm fixed
                        --  in place. The load must go down and come back up.
                        if T = 60 then
                           High (I) := Base.Z;
                        elsif T = 90 then
                           Low (I) := Base.Z;
                        elsif T = 120 and then Float'Min (Base.Z, High (I)) - Low (I) < 0.15 then
                           C.No_Lift := C.No_Lift + 1;
                        end if;
                        if abs Dot (Palm - Base, Rt) > Half - Px + 0.001
                          or else abs Dot (Palm - Base, Fw) >
                            (if Kind = Stool then Castle.Props.Stool_Half_Length - Px + 0.001
                             elsif Kind = Sacking then Castle.Props.Sack_Half_Length - Px + 0.001 else 0.34)
                          or else Top - Base.Z not in -0.001 .. 0.025
                          or else (T <= 60 and then Dot (Palm - Base, Fw) < 0.05)
                        then
                           if T = 0 then
                              C.First := C.First + 1;
                           elsif T <= 60 then
                              C.Walking := C.Walking + 1;
                           else
                              C.Handling := C.Handling + 1;
                           end if;
                        end if;
                     end;
                  end;
               end loop;
            end loop;
         end loop;
         Castle.Serfs.Clear;
         return C;
      end Row;
   begin
      Put_Line ("a hand under timber, thatch, a stool and a sack:");
      Castle.Serfs.Set_Ground_Source (Ground'Unrestricted_Access);
      for Kind in Cargo loop
         declare
            Was : constant Counts := Row (Kind, False);
            Now : constant Counts := Row (Kind, True);
         begin
            Check (Was.First > 0 and then Was.Walking > 0 and then Was.Handling > 0 and then Now.Total = 2 * N * 121
                   and then Now.Left_Hand and then Now.Right_Hand and then Now.First + Now.Walking + Now.Handling = 0
                   and then Now.No_Lift = 0,
                   Kind'Image & " missed grips on spawning" & Now.First'Image & ", walking" & Now.Walking'Image
                   & ", handling" & Now.Handling'Image & " of" & Now.Total'Image & " frames (was" & Was.First'Image
                   & "," & Was.Walking'Image & "," & Was.Handling'Image
                   & "), missed lifts" & Now.No_Lift'Image & ", gap " & Img (Now.Gap * 1000.0, 1)
                   & " mm, overlap " & Img (Now.Depth * 1000.0, 1) & " mm");
         end;
      end loop;
      Castle.Serfs.Set_Ground_Source (null);
      Check_Freight;
      Check_Piles;
   end Check_Load_Grip;

   --  How far W (world) lies inside the deepest box of the head Fr (Head) carries, body pixels
   --  (negative: outside them all)
   function In_Head (R : Rig; Fr : Frames; W : Vec3) return Float is
      Hf   : constant Frame := Fr (Head);
      D    : constant Vec3 := W - Hf.O;
      L    : constant Vec3 := (Dot (D, Hf.X) / Px, Dot (D, Hf.Y) / Px, Dot (D, Hf.Z) / Px);
      Best : Float := -1.0;
   begin
      for J in 1 .. R.Count loop
         if R.Boxes (J).On = Head and then not R.Boxes (J).Cutout then
            declare
               B2 : constant Box := R.Boxes (J);
            begin
               Best := Float'Max (Best,
                 Float'Min (Float'Min (Float'Min (L.X - B2.Lo.X, B2.Lo.X + B2.Size.X - L.X),
                                       Float'Min (L.Y - B2.Lo.Y, B2.Lo.Y + B2.Size.Y - L.Y)),
                            Float'Min (L.Z - B2.Lo.Z, B2.Lo.Z + B2.Size.Z - L.Z)));
            end;
         end if;
      end loop;
      return Best;
   end In_Head;

   procedure Check_Rail is separate;

   --  Inspect the frames sent to Figures, including any house turn and
   --  the lift to the ladder. The first frame can start mid-stroke.
   procedure Check_Bench is
      package CF renames Castle.Figures;
      package EQ renames Castle.Equipment;
      use type EQ.Project;
      S : constant Float := Sqrt (0.5);
      Base : constant Frame := ((S, S, 0.0), (-S, S, 0.0), (0.0, 0.0, 1.0), (832.0, 848.0, 10.0));
      Bare : Natural;
      Layers : array (EQ.Product) of Unsigned_32;
      --  Check the submitted geometry on a diagonal square. Keep
      --  uprights out of the sleeping places, even at the short tent.
      procedure Check_Canvas is
         function Corner (J, K : Natural) return Vec3 is
            B : CF.GPU_Box renames CF.Boxes (J);
            F : CF.GPU_Bone renames CF.Bones (Natural (B.Bone_Index));
            X : constant Vec3 := (Float (F.Xx), Float (F.Xy), Float (F.Xz));
            Y : constant Vec3 := (Float (F.Yx), Float (F.Yy), Float (F.Yz));
            Z : constant Vec3 := (Float (F.Zx), Float (F.Zy), Float (F.Zz));
            O : constant Vec3 := (Float (F.Ox), Float (F.Oy), Float (F.Oz));
         begin
            return O - Base.O +
              (X * (Float (B.Lx) + Float (K mod 2) * Float (B.Sx))
               + Y * (Float (B.Ly) + Float ((K / 2) mod 2) * Float (B.Sy))
               + Z * (Float (B.Lz) + Float (K / 4) * Float (B.Sz))) * Px;
         end Corner;
      begin
         for Mark in 1 .. 7 loop
            declare
               Places : constant Positive := (if Mark = 3 then 3 else 4);
               W : constant Float := Float (Places) * 0.915;
               Posts : Natural;
               Low : Float := Float'Last;
               Peak : Float := 0.0;
               Gap : Float := Float'Last;
               function Downhill (X, Y, Near_Z : Float) return Float is
                 (Near_Z - (if X + Y > Base.O.X + Base.O.Y then 0.50 else 0.0));
               procedure Draw (Open : Boolean; Rolls : Natural := 0; Outside : Boolean := False;
                               Raising : Float := 1.0; Folding : Float := 0.0;
                               Rolled : Castle.Canvas.Bed_Rolls := [others => False]) is
               begin
                  CF.Begin_Frame;
                  Castle.Props.Put_Tent (Base, W, 2.14, Mark, Cleared => Open, Packed => Rolls,
                                         Outside => Outside, Ground => Downhill'Access, Raising => Raising,
                                         Folding => Folding, Rolled => Rolled);
               end Draw;
            begin
               Draw (True);
               Posts := CF.Box_Count;
               for J in 0 .. Posts - 1 loop
                  for K in 0 .. 7 loop
                     Gap := Float'Min (Gap, abs Dot (Corner (J, K), Base.Y) - (W - 0.915) * 0.5);
                  end loop;
               end loop;
               Check (Posts = 20 and then Gap > 0.35, "four posts clear the outer sleepers at pitch" & Mark'Image);
               Draw (False, Raising => 0.24);
               Check (CF.Box_Count = Posts, "only the four poles while the frame rises");
               Draw (False, Raising => 0.71);
               declare
                  With_Roll : constant Natural := CF.Box_Count;
               begin
                  Draw (False, Raising => 0.91);
                  Check (With_Roll > Posts and then CF.Box_Count = With_Roll - 5 + 48,
                         "canvas roll and hauling line give way to the sixteen cloth panels");
               end;
               Draw (False);
               --  Each sloping panel carries a coloured hem and binding.
               for J in CF.Box_Count - 48 .. CF.Box_Count - 1 loop
                  for K in 0 .. 7 loop
                     Low := Float'Min (Low, Corner (J, K).Z);
                     Peak := Float'Max (Peak, Corner (J, K).Z);
                  end loop;
               end loop;
               Check (Low > 1.79 and then Peak > 2.5 and then Peak < Castle.Props.Tent_Ridge_M + 0.02,
                      "the canvas clears a standing worker at pitch" & Mark'Image);
               Draw (False, Outside => True);
               declare
                  Clear : Boolean := True;
                  Back, Sides, Pegs, Low_Posts : Natural := 0;
               begin
                  for J in 0 .. CF.Box_Count - 1 loop
                     for K in 0 .. 7 loop
                        declare
                           P : constant Vec3 := Corner (J, K);
                           X : constant Float := Dot (P, Base.X);
                           Y : constant Float := abs Dot (P, Base.Y);
                        begin
                           if P.Z < 1.76 then
                              Clear := Clear and then (X > 0.99 or else Y > W * 0.5 - 0.13);
                              if X > 0.99 and then Y < 0.5 and then P.Z < -0.49 then
                                 Back := Back + 1;
                              elsif Y > W * 0.5 - 0.04 and then abs X < 0.4 and then P.Z < -0.49 then
                                 Sides := Sides + 1;
                              elsif Y > W * 0.5 + 0.20 and then P.Z < Downhill (P.X + Base.O.X, P.Y + Base.O.Y, 0.0) then
                                 Pegs := Pegs + 1;
                              elsif J < Posts and then P.Z < -0.50 then
                                 Low_Posts := Low_Posts + 1;
                              end if;
                           end if;
                        end;
                     end loop;
                  end loop;
                  Check (Clear and then Back > 0 and then Sides > 0 and then Pegs >= 16 and then Low_Posts = 8,
                         "a clear entrance, two low posts, curtains and four planted pegs at pitch" & Mark'Image);
               end;
               Draw (False, Places);
               Check (CF.Figure_Count = Places + 1 and then CF.Box_Count = 5 + 3 * Places,
                      "a tied roll for each pallet beside one folded tent" & Mark'Image);
               declare
                  Taken : Castle.Canvas.Bed_Rolls := [others => False];
               begin
                  for J in 1 .. Places loop
                     Taken (J) := True;
                     Draw (False, Folding => Castle.Canvas.Rolled_At (J, Places), Rolled => Taken);
                     Check (CF.Box_Count = 5 + 3 * J, "each tied bed joins the kit once");
                  end loop;
                  Draw (False, Folding => 1.0, Rolled => Taken);
                  Check (CF.Box_Count = 5 + 3 * Places, "all rolls under one binding");
                  Taken (2) := False;
                  Draw (False, Folding => 1.0, Rolled => Taken);
                  Check (CF.Box_Count = 5 + 3 * (Places - 1), "one open pallet before the roof goes back up");
               end;
            end;
         end loop;
      end Check_Canvas;

      procedure Check_Baggage is
         use Castle.Caravan;
         Left : Stacks := Full_Rack;
         Steps : Natural := 0;
         function Aboard return Natural is
         begin
            CF.Begin_Frame;
            Castle.Props.Put_Packs (Base.O, 0.78, True, False, Left, Secured => False);
            return CF.Box_Count;
         end Aboard;
         Last : Natural := Aboard;
      begin
         for Kind in Camp_Load loop
            CF.Begin_Frame;
            Castle.Props.Put_Pack (Base.O, 0.78, Kind);
            declare
               Boxes : constant Natural := CF.Box_Count;
            begin
               while Left (Kind) > 0 loop
                  Left (Kind) := Left (Kind) - 1;
                  declare
                     Count : constant Natural := Aboard;
                  begin
                     if Boxes /= 0 and then Count + Boxes = Last then
                        Steps := Steps + 1;
                     end if;
                     Last := Count;
                  end;
               end loop;
            end;
         end loop;
         Check (Steps = 41 and then Last = 16, "all rolls and sets of poles leave only two racks on the long cart");
      end Check_Baggage;

      --  Read the grids and extra batches that go to both shaders.
      --  Every outer margin needs its own strip on a rounded piece.
      procedure Check_Thatch (Expected : Natural; Detail : String) is
         Seen, Extra : Natural := 0;
         Sound : Boolean := True;
      begin
         for K in 0 .. CF.Box_Count - 1 loop
            declare
               B : CF.GPU_Box renames CF.Boxes (K);
               function Cuts (Bit : Natural) return Natural is (Natural (Shift_Right (B.Layer, Bit) and 31));
               X : constant Natural := Cuts (8);
               Y : constant Natural := Cuts (13);
               Z : constant Natural := Cuts (18);
               Edge : constant Natural := (if Float (B.Round) > 0.001 then 2 else 0);
               Cells : constant Natural := 2 * (X * Y + Y * Z + Z * X);
            begin
               if B.Layer >= 256 then
                  Seen := Seen + 1;
                  Sound := Sound and then X > Edge and then Y > Edge and then Z > Edge
                    and then Float (B.Sx) <= 5.0 * Float (X - Edge)
                    and then Float (B.Sy) <= 5.0 * Float (Y - Edge)
                    and then Float (B.Sz) <= 5.0 * Float (Z - Edge);
                  for Page in 1 .. (Cells - 1) / 54 loop
                     declare
                        C : CF.GPU_Box renames CF.Boxes (CF.Boxes'Last - Extra);
                     begin
                        Extra := Extra + 1;
                        Sound := Sound and then C.Layer = (B.Layer or Shift_Left (Unsigned_32 (Page), 23))
                          and then C.Bone_Index = B.Bone_Index and then C.Net = B.Net and then C.Dims = B.Dims;
                     end;
                  end loop;
               end if;
            end;
         end loop;
         Check (Sound and then Seen = Expected and then CF.Draw_Box_Count = CF.Box_Count + Extra
                and then CF.Draw_Box_Count <= CF.Figure_Count * Max_Boxes, Detail);
      end Check_Thatch;

      procedure Draw (Standing : Boolean; Logs : Natural; Order : EQ.Project; In_Hand : Boolean := False) is
      begin
         CF.Begin_Frame;
         Castle.Props.Put_Bench (Base, Standing, Logs, Order, In_Hand);
      end Draw;
      --  Compare the boxes sent to the renderer in rack coordinates.
      --  Ignore the small pegs, which pass through the grips, and
      --  allow parts of the same tool to meet. Allow 1 mm for rounding.
      procedure Check_Rack_Clearance is
         type Bounds is record
            Owner : Natural;
            Lo, Hi : Vec3;
         end record;
         Parts : array (0 .. CF.Box_Count - 1) of Bounds;
         Crossings : Natural := 0;
         function Span (J : Natural) return Bounds is
            B : CF.GPU_Box renames CF.Boxes (J);
            K : constant Natural := Natural (B.Bone_Index);
            F : CF.GPU_Bone renames CF.Bones (K);
            X : constant Vec3 := (Float (F.Xx), Float (F.Xy), Float (F.Xz));
            Y : constant Vec3 := (Float (F.Yx), Float (F.Yy), Float (F.Yz));
            Z : constant Vec3 := (Float (F.Zx), Float (F.Zy), Float (F.Zz));
            O : constant Vec3 := (Float (F.Ox), Float (F.Oy), Float (F.Oz));
            C : constant Vec3 := O - Base.O
              + (X * (Float (B.Lx) + 0.5 * Float (B.Sx)) + Y * (Float (B.Ly) + 0.5 * Float (B.Sy))
                 + Z * (Float (B.Lz) + 0.5 * Float (B.Sz))) * Px;
            Mid : constant Vec3 := (Dot (C, Base.X), Dot (C, Base.Y), Dot (C, Base.Z));
            function Half (Axis : Vec3) return Float is
              (0.5 * Px * (abs Dot (Axis, X) * Float (B.Sx) + abs Dot (Axis, Y) * Float (B.Sy)
                           + abs Dot (Axis, Z) * Float (B.Sz)));
            D : constant Vec3 := (Half (Base.X), Half (Base.Y), Half (Base.Z));
         begin
            return (K / (1 + Bone'Pos (Bone'Last)), Mid - D, Mid + D);
         end Span;
         function Clash (A, B : Bounds) return Boolean is
           (A.Owner /= B.Owner and then A.Hi.X > B.Lo.X + 0.001 and then B.Hi.X > A.Lo.X + 0.001
            and then A.Hi.Y > B.Lo.Y + 0.001 and then B.Hi.Y > A.Lo.Y + 0.001
            and then A.Hi.Z > B.Lo.Z + 0.001 and then B.Hi.Z > A.Lo.Z + 0.001);
      begin
         for J in Parts'Range loop
            Parts (J) := Span (J);
            for K in 0 .. J - 1 loop
               if (Parts (K).Owner /= 0 or else Parts (K).Hi.X - Parts (K).Lo.X > 0.4
                   or else Parts (K).Hi.Z - Parts (K).Lo.Z > 0.4)
                 and then Clash (Parts (K), Parts (J))
               then
                  Crossings := Crossings + 1;
                  Put_Line ("  rack figures" & Parts (K).Owner'Image & " and" & Parts (J).Owner'Image
                            & " intersect at boxes" & K'Image & " and" & J'Image);
               end if;
            end loop;
         end loop;
         Check (Crossings = 0, "tools clear the boards and one another, overlaps" & Crossings'Image);
      end Check_Rack_Clearance;
   begin
      Check_Canvas;
      Check_Baggage;
      for Kind in Castle.Props.Windrow .. Castle.Props.Dry_Grass loop
         CF.Begin_Frame;
         Castle.Props.Put_Hay (Base, Kind, 1);
         Check (CF.Figure_Count = 1 and then CF.Box_Count in 1 .. Max_Boxes,
                "each loose row fits one figure, " & Kind'Image & CF.Box_Count'Image & " boxes");
      end loop;
      CF.Begin_Frame;
      Castle.Props.Put_Hay (Base, Castle.Props.Under_Cap, 2);
      Check_Thatch (4, "both slopes and drip edges of the hay cap bend together");
      declare
         use type EQ.Tool;
         Stock : EQ.Counts := [others => 0];
         Full : Natural := 1;
         function Tools (T : EQ.Tool; N : Natural) return Natural is (if T = EQ.Bow then 2 * N else N);
      begin
         for T in EQ.Tool loop
            for N in 0 .. (if T = EQ.Ladle then 3 else EQ.Opening (T)) loop
               Stock (T) := N;
               CF.Begin_Frame;
               Castle.Props.Put_Tool_Rack (Base, Stock);
               Check (CF.Figure_Count = 1 + Tools (T, N), T'Image & " on the rack" & N'Image);
            end loop;
            Stock (T) := 0;
            Full := Full + Tools (T, EQ.Opening (T));
         end loop;
         CF.Begin_Frame;
         Castle.Props.Put_Tool_Rack (Base, EQ.Opening);
         Check (CF.Figure_Count = Full, "every opening tool and quiver fits on the turned rack");
         CF.Begin_Frame;
         Stock := EQ.Opening;
         Stock (EQ.Ladle) := 3;
         Castle.Props.Put_Tool_Rack (Base, Stock);
         Check (CF.Figure_Count = Full + 2, "two carved ladles beside the camp ladle");
         Check_Rack_Clearance;
      end;
      for Hooks in 0 .. EQ.Opening (EQ.Sickle) loop
         CF.Begin_Frame;
         Castle.Props.Put_Tool_Rack (Base, [EQ.Sickle => Hooks, EQ.Shovel => 6, EQ.Builders_Roll => 6, others => 0]);
         Check (CF.Figure_Count = 13 + Hooks, "room for" & Hooks'Image & " sickles beside the shovels and mallets");
      end loop;
      for Rolls in 0 .. EQ.Opening (EQ.Builders_Roll) loop
         CF.Begin_Frame;
         Castle.Props.Put_Tool_Rack (Base, [EQ.Builders_Roll => Rolls, others => 0]);
         Check (CF.Figure_Count = 1 + Rolls, "each spare mallet hangs on its own peg");
      end loop;
      CF.Begin_Frame;
      Castle.Props.Put_In (Castle.Props.Joiners_Sign, Base);
      declare
         B : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (0).Bone_Index));
         Fits : Boolean := CF.Box_Count > 0;
      begin
         for K in 0 .. CF.Box_Count - 1 loop
            declare
               Part : CF.GPU_Box renames CF.Boxes (K);
            begin
               Fits := Fits and then Float (Part.Lx) * Px >= -0.25
                 and then (Float (Part.Lx) + Float (Part.Sx)) * Px <= 0.25
                 and then Float (Part.Ly) + Float (Part.Sy) <= 0.0;
            end;
         end loop;
         Check (Fits and then abs (Float (B.Xy) - S) < 0.001 and then abs (Float (B.Yx) + S) < 0.001,
                "the mallet sign fits a turned jamb without crossing the doorway");
      end;
      Draw (False, 4, EQ.Workbench);
      Check (CF.Figure_Count = 4, "four staged logs before the bench stands");
      Draw (True, 0, EQ.No_Project);
      Bare := CF.Box_Count;
      for P in EQ.Product loop
         Draw (True, 1, P);
         declare
            Part : CF.GPU_Box renames CF.Boxes (Bare);
            F : CF.GPU_Bone renames CF.Bones (Natural (Part.Bone_Index));
         begin
            Layers (P) := Part.Layer;
            Check (CF.Figure_Count = 2 and then CF.Box_Count > Bare
                   and then abs (Float (F.Oz) - Base.O.Z - 0.80) < 0.001
                   and then abs (Float (F.Xy) - S) < 0.001 and then abs (Float (F.Yx) + S) < 0.001,
                   P'Image & " uses the first log on the turned bench top");
         end;
         Draw (True, 2, P);
         declare
            Last : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (CF.Box_Count - 1).Bone_Index));
         begin
            Check (CF.Figure_Count = 3 and then CF.Boxes (Bare).Layer = Layers (P)
                   and then abs (Float (Last.Oz) - Base.O.Z - 0.20) < 0.001,
                   P'Image & " leaves the second log on the shelf");
         end;
         declare
            Whole : constant Natural := CF.Box_Count;
         begin
            Draw (True, 2, P, In_Hand => True);
            Check (CF.Figure_Count = 3 and then CF.Box_Count in Bare + 2 .. Whole - 1,
                   P'Image & " lifts the piece and keeps the offcuts or other parts on the bench");
         end;
         Draw (True, 0, P);
         Check (CF.Figure_Count = 1 and then CF.Box_Count = Bare, P'Image & " clears the bench on completion");
      end loop;
      Check ((for all P in EQ.Product => (for all Q in EQ.Product => (if P /= Q then Layers (P) /= Layers (Q)))),
             "the three orders have distinct unfinished pieces");
      Draw (True, 2, EQ.No_Project);
      Check (CF.Figure_Count = 3 and then CF.Box_Count = Bare + 2, "cancelled order shows two recoverable logs");
      --  The same 45-degree frame carries the uprights, work and roof.
      --  Count the loose log or sheaf once, then its paid piece in place.
      declare
         Counts : array (EQ.Shed_Stage) of Natural;
         Bundle : Natural;
      begin
         CF.Begin_Frame;
         Castle.Props.Put_In (Castle.Props.Sheaf, Base);
         Bundle := CF.Box_Count;
         Check (CF.Figure_Count = 1 and then Bundle > 1, "one bound sheaf with visible stalks");
         for Stage in EQ.Shed_Stage loop
            CF.Begin_Frame;
            Castle.Props.Put_Shed (Base, Stage, 0, EQ.Next_Piece (Stage));
            Counts (Stage) := CF.Box_Count;
         end loop;
         Check (Counts (EQ.Bare) = 0 and then Counts (EQ.Frame_Log) = 1 and then Counts (EQ.Framed) > 1
                and then Counts (EQ.Trestle_Log) = Counts (EQ.Framed) + 1
                and then Counts (EQ.Equipped) > Counts (EQ.Trestle_Log)
                and then Counts (EQ.Roof_Straw) = Counts (EQ.Equipped) + Bundle
                and then Counts (EQ.Covered) = Counts (EQ.Equipped) + 1,
                "shed deliveries become the frame, trestle and thatch in turn");
         Check_Thatch (1, "the open canopy has a dressed surface");
         declare
            Top : CF.GPU_Box renames CF.Boxes (Counts (EQ.Covered) - 1);
            Roof : CF.GPU_Bone renames CF.Bones (Natural (Top.Bone_Index));
            Eave : constant Float := Float (Roof.Oz) - Base.O.Z + Px *
              (Float (Roof.Zz) * Float (Top.Sz) + Float (Roof.Yz) * Float (Top.Ly));
         begin
            Check (abs (Float (Roof.Xy) - S) < 0.001 and then Float (Roof.Yz) > 0.9
                   and then Float (Roof.Zz) < -0.30 and then Eave > 1.90,
                   "turned canopy sheds rain away from the house and clears the worker");
         end;
         CF.Begin_Frame;
         Castle.Props.Put_Shed (Base, EQ.Covered, 2, EQ.Make_Bucket);
         declare
            First : CF.GPU_Box renames CF.Boxes (Counts (EQ.Covered));
            Stock : CF.GPU_Bone renames CF.Bones (Natural (First.Bone_Index));
         begin
            Check (First.Layer = Layers (EQ.Make_Bucket) and then abs (Float (Stock.Oz) - Base.O.Z - 0.80) < 0.001
                   and then abs (Float (Stock.Xy) - S) < 0.001,
                   "the trestle holds the bucket staves on its own turned top");
         end;
         CF.Begin_Frame;
         Castle.Props.Put_Shed (Base, EQ.Covered, 1, EQ.No_Project, Cutaway => True);
         Check (CF.Figure_Count = 2 and then CF.Box_Count < Counts (EQ.Covered),
                "clearing the front wall leaves the trestle and its log visible");
         declare
            Inside : constant Natural := CF.Box_Count;
         begin
            CF.Begin_Frame;
            Castle.Props.Put_Shed (Base, EQ.Covered, 1, EQ.No_Project, Cutaway => True, Room => EQ.Enclosed, Eave => 2.50);
            Check (CF.Box_Count = Inside, "the cutaway takes both valleys and the shutters with their frame");
            CF.Begin_Frame;
            Castle.Props.Put_Shed (Base, EQ.Covered, 0, EQ.Hang_Shutters, Room => EQ.Shutter_Log, Eave => 2.25);
            Check (CF.Box_Count = Counts (EQ.Covered) + 1,
                   "the open cover and its last loose log stay until the shutters are fitted");
         end;
      end;
      declare
         package WR renames Castle.Workrooms;
         P : WR.Store_Plan := (WR.Left_Wall, Base.O, Base.X, Base.Y, 2.25);
         Counts : array (WR.Store_Stage) of Natural;
         Clear : Boolean := True;
         Sites : Natural := 0;
      begin
         for Stage in WR.Store_Stage loop
            CF.Begin_Frame;
            Castle.Props.Put_Timber_Store (P, (P.Wall, Stage, 0));
            Counts (Stage) := CF.Box_Count;
         end loop;
         Check (Counts (WR.Planned) = 0 and then Counts (WR.Frame_Log) = 1 and then Counts (WR.Framed) > 1
                and then Counts (WR.Roof_Straw) > Counts (WR.Framed) and then Counts (WR.Covered) > Counts (WR.Framed),
                "the timber store has one frame log and a separate thatching delivery");
         Check_Thatch (2, "the timber store mat and drip edge both bend");
         declare
            Mat : CF.GPU_Box renames CF.Boxes (Counts (WR.Framed));
            B : CF.GPU_Bone renames CF.Bones (Natural (Mat.Bone_Index));
            Down : constant Vec3 := (Float (B.Zx), Float (B.Zy), Float (B.Zz));
         begin
            Check (abs (Float (B.Oz) - P.Root.Z - P.Height + 0.05) < 0.001 and then Down.Z < -0.35
                   and then Dot (Down, P.Outward) > 0.88 and then abs (Dot (Down, P.Along)) < 0.001
                   and then abs (Float (Mat.Sx) * Px - 2.0 * WR.Half_Span) < 0.001,
                   "the full strip of thatch falls away from the workshop eave");
         end;
         for Cut in Boolean loop
            for Logs in EQ.Rack_Count loop
               CF.Begin_Frame;
               Castle.Props.Put_Timber_Store (P, (P.Wall, WR.Covered, Logs), Cutaway => Cut);
               if Logs = 0 then
                  Bare := CF.Box_Count;
               end if;
               Clear := Clear and then CF.Box_Count = Bare + Logs and then (Bare < Counts (WR.Covered)) = Cut;
            end loop;
         end loop;
         Check (Clear, "each long log shows on the rack, even with the roof cut away");
         Clear := True;
         for Turn in 1 .. 8 loop
            P.Along := Normalize (P.Along + P.Outward);
            P.Outward := Cross (Base.Z, P.Along);
            for I in 0 .. 3 loop
               for J in 0 .. 3 loop
                  P.Root := Base.O + (0.125 * Float (I), 0.125 * Float (J), 0.0);
                  declare
                     A : constant Vec3 := WR.Approach (P);
                     X : constant Float := Float'Floor (A.X * 2.0) * 0.5;
                     Y : constant Float := Float'Floor (A.Y * 2.0) * 0.5;
                     Reach : constant Vec3 := WR.Stock (P) - A;
                  begin
                     if A.Z >= 0.0 then
                        Sites := Sites + 1;
                        Clear := Clear and then Dot (Reach, Reach) <= 0.90 ** 2
                          and then Dot (A - P.Root, P.Outward) >= 1.229
                          and then not Castle.Nav.Overlap (WR.Footprint (P),
                            [(X, Y, 0.0), (X + 0.5, Y, 0.0), (X + 0.5, Y + 0.5, 0.0), (X, Y + 0.5, 0.0)]);
                     end if;
                  end;
               end loop;
            end loop;
         end loop;
         Check (Clear and then Sites >= 96, "whole cells within reach at the timber store on eight frontages");
      end;
      declare
         package WR renames Castle.Workrooms;
         P : constant WR.Plan := (Base.O, Base.X, Base.Y, 1.90);
         Counts : array (EQ.Room_Stage) of Natural;
         Closed : Natural;
      begin
         for Stage in EQ.Room_Stage loop
            CF.Begin_Frame;
            Castle.Props.Put_Workroom (P, Stage, 0);
            Counts (Stage) := CF.Box_Count;
         end loop;
         Check (Counts (EQ.Requested) = 0 and then Counts (EQ.Screen_Log) = 1
                and then Counts (EQ.Screened) > Counts (EQ.Screen_Log)
                and then Counts (EQ.Passage_Log) = Counts (EQ.Screened) + 1
                and then Counts (EQ.Partitioned) > Counts (EQ.Passage_Log)
                and then Counts (EQ.Rack_Log) = Counts (EQ.Partitioned) + 1
                and then Counts (EQ.Racked) > Counts (EQ.Rack_Log),
                "each workroom fitting uses its own delivery and leaves the older pieces in place");
         CF.Begin_Frame;
         Castle.Props.Put_Workroom (P, EQ.Enclosed, 2);
         declare
            First : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (CF.Box_Count - 2).Bone_Index));
            Last : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (CF.Box_Count - 1).Bone_Index));
            Shelf : constant Vec3 := WR.Target (P, EQ.Fit_Log_Rack);
         begin
            Check (CF.Box_Count = Counts (EQ.Enclosed) + 2 and then abs (Float (First.Ox) - Shelf.X) < 0.001
                   and then abs (Float (First.Oy) - Shelf.Y) < 0.001
                   and then abs (Float (Last.Oz - First.Oz) - 0.45) < 0.001,
                   "two real logs sit on separate shelves on a 45 degree street");
         end;
         CF.Begin_Frame;
         Castle.Props.Put_Workroom (P, EQ.Enclosed, 1, Cut_Screen => True);
         Check (CF.Box_Count < Counts (EQ.Enclosed) and then CF.Box_Count > Counts (EQ.Screened),
                "lowering the near partition keeps the rack and removes the crossing lintel");
         CF.Begin_Frame;
         Castle.Props.Put_Shed (Base, EQ.Covered, 0, EQ.No_Project);
         Bare := CF.Box_Count - 1;  --  first roof box after the trestle
         CF.Begin_Frame;
         Castle.Props.Put_Shed (Base, EQ.Covered, 0, EQ.No_Project, Room => EQ.Enclosed);
         Closed := CF.Box_Count;
         Check_Thatch (6, "both hips meet the dressed apron under their rolls");
         for J in 0 .. 1 loop
            declare
               Piece : CF.GPU_Box renames CF.Boxes (Bare + 3 + J * 2);
               Hip : CF.GPU_Bone renames CF.Bones (Natural (Piece.Bone_Index));
               Axis : constant Vec3 := (Float (Hip.Zx), Float (Hip.Zy), Float (Hip.Zz));
               Along : constant Float := Dot (Axis, Base.X);
               Fall : constant Float := -Dot (Axis, Base.Y);
            begin
               Check (abs (abs Along - Fall) < 0.001 and then Fall > 0.65
                      and then (if J = 0 then Along > 0.0 else Along < 0.0)
                      and then abs (Axis.Z + 0.36 * Fall) < 0.001,
                      "hip" & J'Image & " joins both slopes at 45 degrees on a turned street");
            end;
         end loop;
         CF.Begin_Frame;
         Castle.Props.Put_Shed (Base, EQ.Covered, 2, EQ.Make_Bucket, Room => EQ.Enclosed);
         Check (CF.Box_Count > Closed, "folded shutters leave room for the actual bucket and its second log");
         --  At an eave the two mats turn back up the house slope.
         --  Reconstruct the actual top surface, including the taper
         --  applied by the figure shader, in the trestle's local frame.
         for Rows in 9 .. 11 loop
            declare
               Eave : constant Float := 0.25 * Float (Rows);
               Wings : Natural := 0;
               Left, Right : Boolean := False;
               Fits : Boolean := True;
               function Surface (J : Natural; U, T : Float) return Vec3 is
                  B : CF.GPU_Box renames CF.Boxes (J);
                  F : CF.GPU_Bone renames CF.Bones (Natural (B.Bone_Index));
                  X : constant Vec3 := (Float (F.Xx), Float (F.Xy), Float (F.Xz));
                  Y : constant Vec3 := (Float (F.Yx), Float (F.Yy), Float (F.Yz));
                  Z : constant Vec3 := (Float (F.Zx), Float (F.Zy), Float (F.Zz));
                  O : constant Vec3 := (Float (F.Ox), Float (F.Oy), Float (F.Oz));
                  Scale : constant Float := 1.0 + T * Float (B.Taper);
                  P : constant Vec3 := O - Base.O +
                    (X * (Float (B.Lx) + (0.5 + (U - 0.5) * Scale) * Float (B.Sx))
                     + Y * (Float (B.Ly) + (0.5 + 0.5 * Scale) * Float (B.Sy))
                     + Z * (Float (B.Lz) + T * Float (B.Sz))) * Px;
               begin
                  return (Dot (P, Base.X), Dot (P, Base.Y), P.Z);
               end Surface;
            begin
               CF.Begin_Frame;
               Castle.Props.Put_Shed (Base, EQ.Covered, 0, EQ.No_Project, Room => EQ.Enclosed, Eave => Eave);
               Check_Thatch (7, "both wings, returns, valleys and ridge use the thatch grid");
               for J in 1 .. CF.Box_Count - 2 loop
                  if Float (CF.Boxes (J).Taper) = -1.0 then
                     declare
                        Tip : constant Vec3 := Surface (J, 0.5, 1.0);
                        Start : constant Float := (if Tip.X < 0.0 then 1.0 else 0.0);
                        Edge : constant Vec3 := Surface (J - 1, Start, 1.0);
                        Seam : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (J + 1).Bone_Index));
                        Axis : constant Vec3 := (Float (Seam.Zx), Float (Seam.Zy), Float (Seam.Zz));
                        Run : constant Float := 3.125 - Eave;
                     begin
                        Wings := Wings + 1;
                        Left := Left or Tip.X < 0.0;
                        Right := Right or Tip.X > 0.0;
                        Fits := Fits and then abs Edge.X in 0.94 .. 1.0 and then Edge.Y in -0.76 .. -0.70
                          and then Edge.Z > 2.10 and then abs (Dot (Axis, Base.Y) + Run) < 0.001
                          and then abs (Axis.Z + Run) < 0.001 and then Dot (Axis, Base.X) * Tip.X > 0.0
                          and then abs (abs Dot (Axis, Base.X) - Run) < 0.001;
                        for K in 0 .. 8 loop
                           declare
                              T : constant Float := Float (K) / 8.0;
                              Front : constant Vec3 := Surface (J, Start, T);
                              Back : constant Vec3 := Surface (J, 1.0 - Start, T);
                              Mat : constant Vec3 := Surface (J - 1, 1.0 - Start, abs (Front.X / Edge.X));
                           begin
                              Fits := Fits and then Mat.Y - Front.Y in 0.02 .. 0.04
                                and then Mat.Z - Front.Z in 0.005 .. 0.007
                                and then abs (Back.Z + abs Back.X - 3.119) < 0.001
                                and then Eave + Back.Y + 0.025 - Back.Z in 0.14 .. 0.16;
                           end;
                        end loop;
                     end;
                  end if;
               end loop;
               Check (Wings = 2 and then Left and then Right and then Fits,
                      "two dressed valleys lap both roofs on a turned shop with" & Rows'Image & " wall courses");
            end;
         end loop;
      end;
      CF.Begin_Frame;
      Castle.Props.Put_In (Castle.Props.Thatch_Tile, Base);
      for Inner in Boolean loop
         Castle.Props.Put_In (Castle.Props.Thatch_Roll (Inner), Base);
      end loop;
      Check_Thatch (3, "the stockyard cover and both lapped edge rolls bend together");
      CF.Begin_Frame;
      Check_Thatch (0, "no roof geometry carries over to a cleared frame");
      --  All eight corners of each box in the actual rendered frame.
      --  The binding must fit the palm, the table its navigation rectangle,
      --  and the stowed stool the space between the trestles.
      for Step in 0 .. 12 loop
         declare
            Width, Length, Height : Float := 0.0;
            Low : Float := Float'Last;
         begin
            CF.Begin_Frame;
            if Step = 12 then
               Castle.Props.Put_Tool_Shelf (Base);
            elsif Step = 11 then
               Castle.Props.Put_Stool (Base);
            else
               Castle.Props.Put_Table (Base, Float (Step) * 0.10);
            end if;
            for K in 0 .. CF.Box_Count - 1 loop
               declare
                  B : CF.GPU_Box renames CF.Boxes (K);
                  F : CF.GPU_Bone renames CF.Bones (Natural (B.Bone_Index));
                  O : constant Vec3 := (Float (F.Ox), Float (F.Oy), Float (F.Oz));
                  X : constant Vec3 := (Float (F.Xx), Float (F.Xy), Float (F.Xz));
                  Y : constant Vec3 := (Float (F.Yx), Float (F.Yy), Float (F.Yz));
                  Z : constant Vec3 := (Float (F.Zx), Float (F.Zy), Float (F.Zz));
                  Point : Vec3;
               begin
                  for Corner in 0 .. 7 loop
                     Point := O - Base.O
                       + X * (Px * (Float (B.Lx) + Float (B.Sx) * Float (Corner mod 2)))
                       + Y * (Px * (Float (B.Ly) + Float (B.Sy) * Float (Corner / 2 mod 2)))
                       + Z * (Px * (Float (B.Lz) + Float (B.Sz) * Float (Corner / 4)));
                     Width := Float'Max (Width, abs Dot (Point, Base.Y));
                     Length := Float'Max (Length, abs Dot (Point, Base.X));
                     Height := Float'Max (Height, Point.Z);
                     Low := Float'Min (Low, Point.Z);
                  end loop;
               end;
            end loop;
            if Step = 12 then
               Check (abs (Width + EQ.Shelf_Reach - 0.875) < 0.001 and then abs (Length - 0.50) < 0.001
                      and then abs (Low + Castle.Props.Table_Half_M) < 0.001 and then Height < 0.17,
                      "the shelf reaches the turned back wall and fits the carrier's palm");
            else
               Check (abs Low < 0.001 and then Height <= 1.05 and then Width < 0.301
                      and then (if Step = 0 then Width <= Castle.Props.Table_Half_M and then CF.Figure_Count = 12
                                elsif Step = 10 then abs (Width - 0.298) < 0.001 and then abs (Length - 0.60) < 0.001
                                  and then abs (Height - 0.773) < 0.001 and then CF.Figure_Count = 10
                                elsif Step = 11 then abs (Length - Castle.Props.Stool_Half_Length) < 0.001
                                  and then Width <= 0.18
                                  and then Height in 0.35 .. 0.37 and then CF.Figure_Count = 4),
                      (if Step = 11 then "the three-legged stool fits beneath the table and touches the floor"
                       else "table assembly" & Step'Image & " fits the turned house and touches the floor"));
            end if;
         end;
      end loop;
      CF.Begin_Frame;
   end Check_Bench;

   procedure Check_Joints is separate;
   procedure Check_Turns is separate;
   procedure Check_Clearance (Trace : Boolean := False) is separate;
   procedure Check_Spade is separate;

   procedure Check_Axes is
      use Castle.Construction;
      package CS renames Castle.Serfs;
      N : constant := 24;
      P : constant Vec3 := (1144.0, 1044.25, 10.0);
      Eye : constant Vec3 := P + (1.0, 2.0, 3.0);
      Hands : constant array (Side) of Bone := [Hand_L, Hand_R];
      function Ground (Bx, By, Bz : Integer) return Boolean is
         pragma Unreferenced (Bx, By);
      begin
         return Bz < 40;
      end Ground;
      function Length (V : Vec3) return Float is (Sqrt (Dot (V, V)));
      function Palm (F : Frames; Sd : Side) return Vec3 is
        (F (Hands (Sd)).O - F (Hands (Sd)).Z * Px);
      Marks, Before : array (1 .. N) of Vec3;
   begin
      CS.Set_Ground_Source (Ground'Unrestricted_Access);
      for Kind in Fell_Tree .. Cut_Kind'Last loop
         declare
            Miss, Slip, Hit_Slip, Lift, Backwards : Float := 0.0;
            Touch, Samples : Natural := 0;
         begin
            CS.Clear;
            for J in Marks'Range loop
               declare
                  G : Genome := Random_Genome (Derive (3855, U64 (J)), Elder => J mod 6 = 0);
                  Angle : constant Float := 0.7853982 * Float (J / 3);
                  D : constant Float := 0.54 + Float (J mod 5) * 0.085;
                  Z : constant Float := (if Kind = Cut_Stump then (if J mod 3 = 0 then 0.0 else 0.25)
                                         else 0.55 * G.Height);
                  I : Natural;
               begin
                  G.Hand := (if J mod 2 = 0 then Left else Right);
                  I := CS.Spawn_Driven (G, (Forester, J mod 4 < 2, False), P, Angle + 1.4);
                  Marks (I) := P + (D * Cos (Angle), D * Sin (Angle), Z);
               end;
            end loop;
            for T in 0 .. 60 loop
               declare
                  Progress : constant Float := (if T = 0 then CS.Axe_Contact else Float (T) / 60.0);
               begin
                  for J in Marks'Range loop
                     CS.Drive (J, P, (if T = 60 then CS.Stand else CS.Chop), Marks (J),
                               Cutting => (Kind, Marks (J), Progress));
                  end loop;
                  CS.Update ((if T = 0 then 0.0 else 1.0 / 40.0), Eye);
                  CS.Submit;
                  for J in Marks'Range loop
                     declare
                        F : constant Frames := CS.Frames_Of (J);
                        A : constant Frame := CS.Axe_Held (J, F);
                        Bit : constant Vec3 := CS.Axe_Bit (A);
                        Hit : constant Float := Length (Bit - Marks (J));
                        Dom : constant Side := CS.Dominant (J);
                        Off : constant Side := (if Dom = Left then Right else Left);
                        Span : constant Float := Dot (Palm (F, Dom) - Palm (F, Off), A.Z);
                        Err : constant Float := Length (A.O + A.Z * Px - Palm (F, Off))
                          + Float'Max (0.0, Float'Max (CS.Grip_Least - Span, Span - CS.Grip_Apart));
                        R : constant Rig := CS.Rig_Of (J);
                     begin
                        if Progress >= CS.Axe_Contact then
                           if Hit > 0.005 and then Hit > Miss then
                              Put_Line ("  miss " & Kind'Image & J'Image & T'Image & " reach "
                                        & Img (Length (Marks (J) - P), 2) & " height " & Img (R.Height, 2)
                                        & " error " & Img (Hit, 3));
                           end if;
                           Miss := Float'Max (Miss, Hit);
                           Hit_Slip := Float'Max (Hit_Slip, Err);
                        elsif T = 33 then
                           Lift := Lift + Hit;
                        end if;
                        if T in 36 .. 47 then
                           Backwards := Float'Min (Backwards, Dot (Bit - Before (J), A.Y));
                        end if;
                        Before (J) := Bit;
                        Slip := Float'Max (Slip, Err);
                        if In_Head (R, F, Bit) > -0.4 or else In_Head (R, F, A.O) > -0.4
                          or else In_Head (R, F, A.O + A.Z * Castle.Props.Axe_Head_M) > -0.8
                          or else In_Head (R, F, Palm (F, Dom)) > -0.4
                        then
                           if Touch < 5 or else Touch mod 15 = 0 then
                              Put_Line ("  contact" & J'Image & T'Image & " bit " & Img (In_Head (R, F, Bit), 2)
                                        & " handle " & Img (In_Head (R, F, A.O), 2)
                                        & " head " & Img (In_Head (R, F, A.O + A.Z * Castle.Props.Axe_Head_M), 2)
                                        & " grip " & Img (In_Head (R, F, Palm (F, Dom)), 2));
                           end if;
                           Touch := Touch + 1;
                        end if;
                        Samples := Samples + 1;
                     end;
                  end loop;
               end;
            end loop;
            Check (Miss < 0.012, Kind'Image & " worst miss at impact, including paused and final frames "
                   & Img (Miss, 4) & " m");
            Check (Slip < 0.006, "both hands hold the haft in" & Samples'Image & " poses, worst slip "
                   & Img (Slip, 4) & " m, at impact " & Img (Hit_Slip, 4));
            Check (Touch = 0, "axe and hands clear of the head, contacts" & Touch'Image);
            Check (Lift > 0.5 * Float (N) and then Backwards > -0.008,
                   "blade leads the stroke, mean travel " & Img (Lift / Float (N), 2)
                   & " m, worst reversal " & Img (Backwards, 3));
         end;
      end loop;
      CS.Clear;
      CS.Set_Ground_Source (null);
   end Check_Axes;

   procedure Check_Cups is
      package CS renames Castle.Serfs;
      P : constant Vec3 := (832.0, 848.0, 10.0);
      Eye : constant Vec3 := P + (1.0, 2.0, 3.0);
      function Ground (Bx, By, Bz : Integer) return Boolean is
         pragma Unreferenced (Bx, By);
      begin
         return Bz < 40;
      end Ground;
      function Length (V : Vec3) return Float is (Sqrt (Dot (V, V)));
   begin
      CS.Set_Ground_Source (Ground'Unrestricted_Access);
      --  Drive the actual cask pose, including the first paused frame.
      --  Both hands should cup the wood and the rim should reach the lip.
      for Age in 1 .. 3 loop
         declare
            package CF renames Castle.Figures;
            G : Genome := Random_Genome (Derive (4242, U64 (Age)), Child => Age < 3);
            I : Positive;
            Spot : constant Vec3 := P + (0.56, 0.0, 0.0);
            Error, Rise, Tilt : Float := 0.0;
            Miss : Float := Float'Last;
            Bottom, Top : Float := 0.0;
            Paused : Boolean := False;
         begin
            CS.Clear;
            G.Age := (case Age is when 1 => 6.0, when 2 => 14.0, when others => 37.0);
            G.Height := (case Age is when 1 => 1.15, when 2 => 1.49, when others => 1.90);
            I := CS.Spawn_Driven (G, (Gatherer, False, False), P, 1.8);
            for T in 0 .. 72 loop
               CS.Drive (I, P, CS.Eat, Spot, Drink_Phase => (if T = 0 then 0.60 else Float (T) / 72.0));
               CS.Update ((if T = 0 then 0.0 else 1.0 / 30.0), Eye);
               if T = 0 or else T in 14 .. 64 then
                  CS.Submit;
                  declare
                     F : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (CF.Box_Count - 1).Bone_Index));
                     Grip : constant Vec3 := (Float (F.Ox), Float (F.Oy), Float (F.Oz));
                     Y : constant Vec3 := (Float (F.Yx), Float (F.Yy), Float (F.Yz));
                     Z : constant Vec3 := (Float (F.Zx), Float (F.Zy), Float (F.Zz));
                     Lip : constant Vec3 := Grip + Z * 0.06 - Y * 0.07;
                     Bones : constant Frames := CS.Frames_Of (I);
                     Hb : constant Box := CS.Rig_Of (I).Boxes (3);
                     Mouth : constant Vec3 := Place (Bones (Head),
                       (Hb.Lo.X + 0.5 * Hb.Size.X, Hb.Lo.Y + Hb.Size.Y, Hb.Lo.Z + CS.Mouth_Up_Px));
                  begin
                     for Hand in Side loop
                        declare
                           Wrist : Frame renames Bones ((if Hand = Left then Hand_L else Hand_R));
                        begin
                           Error := Float'Max (Error, abs (Length (Wrist.O - Wrist.Z * Px - Grip) - 0.087));
                        end;
                     end loop;
                     if T = 0 then
                        Paused := Y.Z > 0.5 and then Length (Lip - Mouth) < 0.065;
                     elsif T in 39 .. 46 then
                        Miss := Float'Min (Miss, Length (Lip - Mouth));
                        Tilt := Float'Max (Tilt, Y.Z);
                     elsif T = 14 then
                        Bottom := Grip.Z;
                     end if;
                     if T > 0 then
                        Top := Float'Max (Top, Grip.Z);
                     end if;
                  end;
               end if;
            end loop;
            Rise := Top - Bottom;
            Check (Error < 0.018 and then Rise > 0.06 and then Tilt > 0.55 and then Miss < 0.065 and then Paused,
                   "drinking at age" & Integer'Image (Integer (G.Age)) & ", grip error " & Img (Error, 3)
                   & " m, lip " & Img (Miss, 3) & " m, rise " & Img (Rise, 3) & " m, tilt " & Img (Tilt, 2)
                   & ", loaded " & Paused'Image);
         end;
      end loop;
      CS.Clear;
      CS.Set_Ground_Source (null);
   end Check_Cups;

   procedure Check_Beds is separate;
   procedure Check_Bedding is separate;
   procedure Check_Scaffold is separate;

   procedure Check_Building_Tools is
      use Castle.Construction;
      package CS renames Castle.Serfs;
      package CW renames Castle.Wrights;
      Wall : Integer := 0;
      function Ground (Bx, By, Bz : Integer) return Boolean is
         pragma Unreferenced (By);
      begin
         return Bz < 40 or else (Wall /= 0 and then Bx = Wall);
      end Ground;
      function Length (V : Vec3) return Float is (Sqrt (Dot (V, V)));
      Feet : constant array (Side) of Bone := [Foot_L, Foot_R];
      N : constant := 24;
      P : constant Vec3 := (832.0, 848.0, 10.0);
      Eye : constant Vec3 := P + (1.0, 2.0, 3.0);
      Peak : constant array (Operation) of Float :=
        [No_Work => 0.0, Set_Post | Seat_Staves => 0.35, Fit_Joint => 0.7 / 3.0,
         Lay_Thatch => 0.21, Dress_Thatch => 0.42, Hollow_Bowl => 0.14, Fit_Handle => 0.70, Fit_Rung => 0.07,
         Take_From_Rests => 1.0, Raise_Gable => 0.70 / 12.0,
         Mix_Daub => 0.125, Press_Daub => 0.59, Dismantling => 0.38, Floor_Work => 0.80];
   begin
      Check_Bench;
      Check_Bedding;
      Check_Axes;
      Check_Spade;
      Check_Joints;
      CS.Set_Ground_Source (Ground'Unrestricted_Access);
      CS.Building_Tools := True;
      Check_Scaffold;
      --  Start paused with the shovel already loaded, then follow a
      --  complete trip from stall to heap or heap to furrow. Check the
      --  submitted clump against the actual blade and both solved palms.
      declare
         package CF renames Castle.Figures;
         package EQ renames Castle.Equipment;
         Kit : constant EQ.Kit := [EQ.Shovel => True, others => False];
         Count : constant := 8;
         Clump : Natural;
         type Source is (Field, Stall, Loose);
         function Top (J : Positive) return Vec3 is
           ((if J mod 2 = 0 then 0.85 else 1.08), 0.0,
            (case J mod 4 is when 0 => 0.0, when 1 => 0.285, when 2 => 0.555, when others => 0.75));
         function Turned (J : Positive; D : Vec3) return Vec3 is
            A : constant Float := Float (J - 1) * 0.785398163;
         begin
            return P + (Cos (A) * D.X - Sin (A) * D.Y, Sin (A) * D.X + Cos (A) * D.Y, D.Z);
         end Turned;
         procedure Trip (Kind : Source) is
            Heap : constant Boolean := Kind /= Field;
            Grip, Edge, Miss : Float := 0.0;
            Low, Away : Float := Float'Last;
            Last, Cast_From : array (1 .. Count) of Vec3 := [others => P];
            Jump, Landing : Float := 0.0;
            Wrong : Natural := 0;
         begin
            CS.Clear;
            for J in 1 .. Count loop
               declare
                  G : Genome := Random_Genome (Derive (892, U64 (J)));
               begin
                  G.Hand := (if J <= Count / 2 then Left else Right);
                  G.Height := 1.50 + 0.20 * Float (J mod 3);
                  if CS.Spawn_Driven (G, (Gatherer, False, False), P, 0.0) /= J then
                     raise Program_Error;
                  end if;
                  CS.Turn_About (J, P, Float (J - 1) * 0.785398163);
               end;
            end loop;
            for T in -1 .. 142 loop
               declare
                  Walking : constant Boolean := T = -1 or else T in 51 .. 90;
                  Sweep : constant Boolean := Kind = Stall and then T in 0 .. 50;
                  Here : constant Vec3 := P + (0.04 * Castle.Noise.Clamp (Float (T - 50), 0.0, 40.0), 0.0, 0.0);
                  Phase : constant Float := (if Walking then -1.0 elsif T > 90 then Float (T - 91) / 50.0
                                             else Float (T) / 50.0);
                  Full : constant Boolean := T = -1 or else T in (if Sweep then 19 else 14) .. (if Heap then 127 else 121);
                  Airborne : constant Boolean := (if Heap then T in 128 .. 141 else T = 125);
                  Pieces : constant Natural := 6 + (if Full or else Airborne or else (Sweep and T in 11 .. 18) then Clump else 0);
               begin
                  for J in 1 .. Count loop
                     CS.Drive (J, Here, (if Walking or T = 142 then CS.Walk else CS.Dig),
                               Here + (if Heap and then T >= 91 then Top (J) else (0.70, 0.0, 0.0)),
                               Tools => (True, Kit, EQ.At_Rest), Muck_Stall => (if Sweep then Phase else -1.0));
                     if T /= 142 then
                        CS.Dress_Field (J, Phase, Loaded => Walking or else T > 90, Heap => Heap);
                     end if;
                  end loop;
                  CS.Update ((if T = -1 then 0.0 else 0.04), Eye);
                  CS.Submit;
                  if (Heap or else T <= 121 or else T in 125 | 141 .. 142) and then CF.Box_Count /= Count * Pieces then
                     Wrong := Wrong + 1;
                  end if;
                  for J in 1 .. Count loop
                     declare
                        F : constant Frames := CS.Frames_Of (J);
                        B : constant Frame := CS.Shovel_Held (J, F);
                        Bar : constant Vec3 := B.O + B.Z * Castle.Props.Shovel_Bar_M;
                        Dom : constant Side := CS.Dominant (J);
                        Palm : constant Vec3 := Place (F (if Dom = Left then Hand_L else Hand_R), (0.0, 0.0, -1.0));
                        Off : constant Vec3 := Place (F (if Dom = Left then Hand_R else Hand_L), (0.0, 0.0, -1.0));
                        Gap : constant Float := Castle.Noise.Clamp
                          (Dot (Bar - Palm, B.Z), CS.Dig_Apart_Least, Castle.Props.Shovel_Bar_M - CS.Dig_Low);
                     begin
                        if T /= 142 then
                           Grip := Float'Max (Grip, Float'Max (Length (Off - Bar), Length (Palm - Bar + B.Z * Gap)));
                        end if;
                        if T = 14 and then Kind /= Loose then
                           Edge := Float'Max (Edge, abs (B.O.Z - P.Z - (if Sweep then 0.02 else -0.07)));
                        elsif Walking then
                           Low := Float'Min (Low, B.O.Z - P.Z);
                           if B.Y.Z < 0.92 then
                              Wrong := Wrong + 1;
                           end if;
                        end if;
                        if (Full or else Airborne) and then CF.Box_Count = Count * Pieces then
                           declare
                              O : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes ((J - 1) * Pieces + 6).Bone_Index));
                              Load : constant Vec3 := (Float (O.Ox), Float (O.Oy), Float (O.Oz));
                              Gap_M : constant Float := Length (Load - B.O - B.Y * 0.012 - B.Z * 0.125);
                           begin
                              if Full then
                                 Miss := Float'Max (Miss, Gap_M);
                              elsif not Heap or else T = 134 then
                                 Away := Float'Min (Away, Gap_M);
                              end if;
                              if T in 51 | 91 or else (Heap and then T = 128) then
                                 Jump := Float'Max (Jump, Length (Load - Last (J)));
                              end if;
                              Last (J) := Load;
                              if Kind = Loose and then T = 14 then
                                 Edge := Float'Max (Edge, Length (Load - Turned (J, (0.70, 0.0, 0.0))));
                              elsif Heap and then T = 127 then
                                 Cast_From (J) := Load;
                              elsif Heap and then T = 134 then
                                 --  Above the chord at mid-flight.
                                 if Load.Z < (Cast_From (J).Z + P.Z + Top (J).Z) * 0.5 + 0.20 then
                                    Wrong := Wrong + 1;
                                 end if;
                              elsif Heap and then T = 141 then
                                 Landing := Float'Max (Landing, Length (Load - Turned (J, Top (J) + (1.60, 0.0, 0.0))));
                              end if;
                           end;
                        end if;
                     end;
                  end loop;
               end;
            end loop;
            Check (Wrong = 0 and then Grip < 0.001 and then Edge < 0.005 and then Miss < 0.001
                   and then Low > 0.30 and then Away > 0.04 and then Landing < 0.002 and then Jump < 0.15,
                   Kind'Image & " shovel, grip " & Img (Grip, 4) & " m, pickup " & Img (Edge, 3) & " m, load error "
                   & Img (Miss, 4) & " m, carried above " & Img (Low, 3) & " m, cast " & Img (Away, 3)
                   & " m, jump " & Img (Jump, 3) & " m, landing " & Img (Landing, 3) & " m, wrong loads or tilt" & Wrong'Image);
            CS.Clear;
         end Trip;
      begin
         CF.Begin_Frame;
         Castle.Props.Put (Castle.Props.Muck_Clump, P, 0.0);
         Clump := CF.Box_Count;
         for Kind in Source loop
            Trip (Kind);
         end loop;
      end;
      --  A paused load just before the handover. In the next frame
      --  the bed takes the straw. Try either end of
      --  the binding first and both straight and turned rooms.
      declare
         Count : constant := 8;
         Share : constant := 1.0 / 6.0;
         Contact : constant Vec3 := P + (0.62, 0.0, 0.0);
         function Angle (J : Positive) return Float is (Float (J - 1) * 0.785398163);
         function Axis (J : Positive) return Vec3 is
           (case J mod 3 is
               when 0 => (1.0, 0.0, 0.0),
               when 1 => (0.0, -1.0, 0.0),
               when others => (0.0, 1.0, 0.0));
         Loaded : Natural := 0;
         Miss, Reach : Float := 0.0;
         Aligned, Single : Boolean := True;
      begin
         CS.Clear;
         for J in 1 .. Count loop
            declare
               G : Genome := Random_Genome (Derive (4242, U64 (J)));
            begin
               G.Hand := (if J <= Count / 2 then Left else Right);
               G.Height := 1.50 + 0.20 * Float (J mod 3);
               Check (CS.Spawn_Driven (G, (Gatherer, False, False), P, 0.0) = J, "pallet maker" & J'Image);
               CS.Turn_About (J, P, Angle (J));
            end;
         end loop;
         for T in 44 .. 100 loop
            for J in 1 .. Count loop
               CS.Drive (J, P, CS.Stand, Contact, Log => True, Shoulder => True,
                         Grip_Half => Castle.Props.Sheaf_Half_M, Tools => (Issued => True, others => <>));
               CS.Lay_Pallet (J, Float (T) / 100.0, Share, Contact, Axis (J));
            end loop;
            CS.Update ((if T = 44 then 0.0 else 0.04), Eye);
            CS.Submit;
            if T = 44 then
               Loaded := Castle.Figures.Figure_Count;
            else
               Single := Single and then Loaded = Castle.Figures.Figure_Count + Count;
            end if;
            if T in 44 | 45 | 60 | 94 then
               for J in 1 .. Count loop
                  declare
                     Forward : constant Vec3 := (Cos (Angle (J)), Sin (Angle (J)), 0.0);
                     Across : constant Vec3 := (-Forward.Y, Forward.X, 0.0);
                     Floor : constant Vec3 := P + Forward * 0.62;
                     B : constant Frame := CS.Rail_Load (J);
                     F : constant Frames := CS.Frames_Of (J);
                  begin
                     if T <= 45 then
                        Miss := Float'Max (Miss, Length (Place (B, (0.0, -2.5, 2.5)) - Floor));
                        Aligned := Aligned and then abs Dot (B.X, Forward * Axis (J).X + Across * Axis (J).Y) > 0.999;
                     else
                        for Sd in Side loop
                           declare
                              Palm : constant Vec3 := Place (F (if Sd = Left then Hand_L else Hand_R), (0.0, 0.0, -1.0));
                              Goal : constant Vec3 := Floor + Forward * (if T = 60 then 0.105 else 0.055)
                                + (if Sd = Left then Across else Across * (-1.0)) * (if T = 60 then 0.105 else 0.30)
                                + (0.0, 0.0, 0.14);
                           begin
                              Reach := Float'Max (Reach, Length (Palm - Goal));
                           end;
                        end loop;
                     end if;
                  end;
               end loop;
            end if;
         end loop;
         Check (Single and then Aligned and then Miss < 0.005 and then Reach < 0.005,
                "pallet handover, one tie " & Single'Image & ", across " & Aligned'Image
                & ", ground error " & Img (Miss, 3) & " m, palm error " & Img (Reach, 3) & " m");
         CS.Clear;
      end;
      --  The same four eaves on a square and a turned house. Stop
      --  slightly off centre. Both rails must clear the fullest fringe
      --  under the working hand, right up to the top of the eave.
      declare
         Clear, Aligned, Clock : Boolean := True;
         Min_Gap : Float := Float'Last;
      begin
         for J in 0 .. 7 loop
            for K in 1 .. 3 loop
               declare
                  A : constant Float := 0.7853982 * Float (J);
                  Outward : constant Vec3 := (Cos (A), Sin (A), 0.0);
                  Along : constant Vec3 := (-Outward.Y, Outward.X, 0.0);
                  H : constant Float := (case K is when 1 => 1.9, when 2 => 2.25, when others => 2.50);
                  Q : constant Vec3 := P - Outward * 0.625 + Along * 0.11 + (0.0, 0.0, H);
                  Seat : constant Castle.Props.Ladder_Seat := Castle.Props.Seat_Ladder (P, Q, Outward, Q.Z);
                  Axis : constant Vec3 := Normalize (Seat.Top - P);
                  Level : constant Vec3 := P + Axis * (H / Axis.Z);
                  Gap : constant Float := Dot (Level - Q, Outward) - 0.2375 - 0.03 / Axis.Z;
               begin
                  Min_Gap := Float'Min (Min_Gap, Gap);
                  Clear := Clear and then Gap > 0.035 and then Seat.Brace in 0.0 .. 2.0 * Half_Ladder_M
                    and then abs (Seat.Brace * Axis.Z - H + 0.17) < 0.001;
                  Aligned := Aligned and then abs Dot (Along, Axis) < 0.001 and then Dot (Outward, Axis) < 0.0;
                  Clock := Clock and then Work_Rung (P, Seat.Top) = Work_Rung (P, Q);
               end;
            end loop;
         end loop;
         Check (Clear and then Aligned and then Clock,
                "eave spacers square both rails without moving the work rung, clearance" & Min_Gap'Image & " m");
         declare
            Outside : constant Vec3 := (-1.0, 0.0, 0.0);
            Short : constant Vec3 := P + (0.80, 0.0, 1.04);
            Far : constant Vec3 := P + (2.30, 0.0, 3.80);
         begin
            Check (Castle.Props.Seat_Ladder (P, Short, Outside, P.Z).Brace = 0.0
                   and then Castle.Props.Seat_Ladder (P, Far, Outside, Far.Z).Brace = 0.0,
                   "no eave bearer above the ladder or below its foot");
         end;
      end;
      --  Sample the real solved bones, including the first frame after
      --  spawning halfway up. At most one hand or foot may leave a rung.
      declare
         Palm : constant array (Side) of Bone := [Hand_L, Hand_R];
         package CF renames Castle.Figures;
         Worst_Boot, Worst_Hand : Float := 0.0;
         Contacts, Through_Deck, Boards : Natural := 0;
         function Fitting (I : Positive) return Castle.Props.Ladder_Seat is
            A : constant Float := 0.7853982 * Float (I / 3);
            H : constant Float := (if I mod 3 = 0 then 1.9 else 2.5);
         begin
            if I mod 2 = 0 then
               return Castle.Props.Seat_Ladder
                 (P, P + (0.625 * Cos (A), 0.625 * Sin (A), H), (-Cos (A), -Sin (A), 0.0), P.Z + H);
            end if;
            return (P + (0.8 * Cos (A), 0.8 * Sin (A), H), 0.0);
         end Fitting;
         function Top (I : Positive) return Vec3 is (Fitting (I).Top);
      begin
         for J in 1 .. N loop
            CF.Begin_Frame;
            Castle.Props.Put_Ladder (P, Top (J), Staged => True, Brace => Fitting (J).Brace);
            for K in 0 .. CF.Box_Count - 1 loop
               declare
                  B : CF.GPU_Box renames CF.Boxes (K);
                  F : CF.GPU_Bone renames CF.Bones (Natural (B.Bone_Index));
                  R : constant Frame := Castle.Props.Ladder_Rung (P, Top (J));
               begin
                  if abs (Float (B.Sx) * Px - 2.0 * Stage_Half_M) < 0.001
                    and then abs (Float (F.Oz) + (Float (B.Lz) + Float (B.Sz)) * Px - R.O.Z) < 0.001
                    and then Float (F.Zz) > 0.999
                  then
                     Boards := Boards + 1;
                  end if;
               end;
            end loop;
         end loop;
         Check (Boards = N * 2, "two working planks stay level with each ladder's work rung");
         CS.Clear;
         for J in 1 .. N loop
            declare
               I : constant Natural := CS.Spawn_Driven
                 (Random_Genome (Derive (4242, U64 (J)), Elder => J mod 5 = 0), (Forester, False, False), P, 0.0);
            begin
               if I /= J then
                  Check (False, "missing climber" & J'Image);
                  return;
               end if;
            end;
         end loop;
         for T in 0 .. 168 loop
            declare
               U : constant Float := Float (abs ((T + 42) mod 168 - 84)) / 84.0;
            begin
               for J in 1 .. N loop
                  CS.Drive (J, P, CS.Stand, Top (J));
                  CS.Perch (J, 1.43 * U, P, Top (J), U);
               end loop;
               CS.Update ((if T = 0 then 0.0 else 1.0 / 30.0), Eye);
               CS.Submit;
               for J in 1 .. N loop
                  declare
                     F : constant Frames := CS.Frames_Of (J);
                     Eave : constant Vec3 := Top (J);
                     Stage : constant Frame := Castle.Props.Ladder_Rung (P, Eave);
                     Rt : constant Vec3 := Stage.X;
                     Supported : Natural := 0;
                     Best_Boot, Best_Hand : Float := Float'Last;
                  begin
                     for Sd in Side loop
                        declare
                           Sign : constant Float := (if Sd = Left then -1.0 else 1.0);
                           Toe : constant Vec3 := Place (F (Feet (Sd)), (0.0, 1.8, -2.0)) - Rt * (Sign * 0.085);
                           Grip : constant Vec3 := F (Palm (Sd)).O - F (Palm (Sd)).Z * Px - Rt * (Sign * 0.113);
                           Boot : Float := Length (Toe - P);
                           Hand : Float := Float'Last;
                        begin
                           if Toe.Z - Stage.O.Z in -0.038 .. -0.002 and then Dot (Toe - Stage.O, Stage.Y) >= -Stage_Depth_M then
                              Through_Deck := Through_Deck + 1;
                           end if;
                           for K in 1 .. Rung_Count loop
                              Boot := Float'Min (Boot, Length (Toe - Castle.Props.Ladder_Rung (P, Eave, K).O));
                              Hand := Float'Min (Hand, Length (Grip - Castle.Props.Ladder_Rung (P, Eave, K, True).O));
                           end loop;
                           Best_Boot := Float'Min (Best_Boot, Boot);
                           Best_Hand := Float'Min (Best_Hand, Hand);
                           Supported := Supported + Boolean'Pos (Boot < 0.002) + Boolean'Pos (Hand < 0.002);
                        end;
                     end loop;
                     Worst_Boot := Float'Max (Worst_Boot, Best_Boot);
                     if U < 1.0 then
                        Worst_Hand := Float'Max (Worst_Hand, Best_Hand);
                        Contacts := Contacts + Boolean'Pos (Supported < 3);
                     end if;
                  end;
               end loop;
            end;
         end loop;
         Check (Through_Deck = 0, "climbing boots through the stage" & Through_Deck'Image);
         Check (Contacts = 0 and then Worst_Boot < 0.002 and then Worst_Hand < 0.002,
                "up and down on level and sloped ground, missed supports" & Contacts'Image
                & ", nearest boot " & Img (Worst_Boot * 1000.0, 2)
                & " mm and palm " & Img (Worst_Hand * 1000.0, 2) & " mm from the rungs");

         --  The same workers take a short step to reach a high course.
         --  One boot remains planted throughout the transfer. Both heels
         --  must stay above the planks during the thatching strokes.
         declare
            Slips, Unseated : Natural := 0;
         begin
            for T in 0 .. 60 loop
               declare
                  U : constant Float := Float (T) / 60.0;
               begin
                  for J in 1 .. N loop
                     CS.Drive (J, P, CS.Stand, Top (J),
                               Building => ((if J mod 2 = 0 then Lay_Thatch else Dress_Thatch), Top (J), U, 0),
                               Work_Step => True);
                     CS.Perch (J, 0.0);
                  end loop;
                  CS.Update (1.0 / 30.0, Eye);
                  CS.Submit;
                  for J in 1 .. N loop
                     declare
                        F : constant Frames := CS.Frames_Of (J);
                        Fw : constant Vec3 := Step_Facing (P, Top (J));
                        Supported : Natural := 0;
                     begin
                        for Sd in Side loop
                           declare
                              Sole : constant Vec3 := Place (F (Feet (Sd)), (0.0, 0.0, -2.0)) - P;
                              On_Deck : constant Boolean :=
                                abs (Sole.Z - Step_Up_M) < 0.002 and then abs (Dot (Sole, Fw) - Step_Forward_M) < 0.05;
                           begin
                              Supported := Supported + Boolean'Pos (On_Deck or else abs Sole.Z < 0.002);
                              if U in 0.22 .. 0.78 and then not On_Deck then
                                 Slips := Slips + 1;
                              end if;
                           end;
                        end loop;
                        Unseated := Unseated + Boolean'Pos (Supported = 0);
                     end;
                  end loop;
               end;
            end loop;
            Check (Slips = 0 and then Unseated = 0, "roof step slipped feet" & Slips'Image
                   & ", unsupported transitions" & Unseated'Image);
         end;

         --  Three heights at each compass heading. Press the reachable
         --  underside of the stable eave and seat a high course on a fork.
         declare
            Hands : array (1 .. N) of Side;
            function Bearing (J : Positive) return Float is (Float ((J - 1) mod 8) * 0.785398163);
            function Course (J : Positive; High : Boolean) return Vec3 is
              (P + (0.8 * Cos (Bearing (J)), 0.8 * Sin (Bearing (J)), (if High then 3.875 else 2.375)));
            Contacts, Clipped, Before, Released, Slips : Natural;
            Start : array (1 .. N) of Vec3;
            Miss, Raised, Travel, Loose : Float;

            --  Read back the actual top faces sent to the renderer.
            --  Each bunch has one central crest, each board three teeth.
            function At_Ridge return Natural is
               Count : Natural := 0;
               function Top (Axis, Lo, Size : CF.F32) return Float is
                 (Float (Axis) * Float (Lo) + Float'Max (0.0, Float (Axis) * Float (Size)));
            begin
               for K in 0 .. CF.Box_Count - 1 loop
                  declare
                     B : CF.GPU_Box renames CF.Boxes (K);
                     F : CF.GPU_Bone renames CF.Bones (Natural (B.Bone_Index));
                     Z : constant Float := Float (F.Oz) + Px * (Top (F.Xz, B.Lx, B.Sx) + Top (F.Yz, B.Ly, B.Sy)
                                                               + Top (F.Zz, B.Lz, B.Sz));
                  begin
                     Count := Count + Boolean'Pos (abs (Z - P.Z - 3.75) < 0.001);
                  end;
               end loop;
               return Count;
            end At_Ridge;

            procedure Check_Haft (Fork : CW.Thatch_Fork; F : Frames; R : Rig) is
               D : constant Vec3 := Fork.Socket - Fork.Heel;
               A : constant Vec3 := Normalize (D);
            begin
               if abs (Length (D) - CW.Fork_Length_M) > 0.001
                 or else Fork.Heel.Z < P.Z + Step_Up_M + 0.02
               then
                  Slips := Slips + 1;
               end if;
               for Sd in Side loop
                  declare
                     B : Frame renames F (Palm (Sd));
                     V : constant Vec3 := B.O - B.Z * Px - Fork.Heel;
                     Along : constant Float := Dot (V, A);
                  begin
                     Loose := Float'Max (Loose, Length (V - A * Along));
                     if Along not in 0.04 .. CW.Fork_Length_M - 0.04 then
                        Slips := Slips + 1;
                     end if;
                  end;
               end loop;
               for K in 0 .. 56 loop
                  if In_Head (R, F, Fork.Heel + D * (Float (K) / 56.0)) > -0.7 then
                     Clipped := Clipped + 1;
                     exit;
                  end if;
               end loop;
            end Check_Haft;
         begin
            CS.Clear;
            for J in Hands'Range loop
               declare
                  G : Genome := Random_Genome (Derive (4242, U64 (J)));
               begin
                  G.Height := 1.50 + 0.20 * Float ((J - 1) / 8);
                  G.Hand := (if J mod 2 = 0 then Left else Right);
                  Hands (J) := G.Hand;
                  if CS.Spawn_Driven (G, (Forester, False, False), P, Bearing (J)) /= J then
                     Check (False, "missing thatcher" & J'Image);
                     return;
                  end if;
               end;
            end loop;
            for Kind in Lay_Thatch .. Dress_Thatch loop
               for High in Boolean loop
                  Contacts := 0;
                  Clipped := 0;
                  Raised := Float'Last;
                  Travel := Float'Last;
                  Before := 0;
                  Released := 0;
                  Slips := 0;
                  Loose := 0.0;
                  Miss := 0.0;
                  for T in 0 .. 60 loop
                     for J in Hands'Range loop
                        CS.Drive (J, P, CS.Stand, Course (J, High), Work_Step => True,
                                  Building => (Kind, Course (J, High), Float (T) / 60.0, 0));
                     end loop;
                     CS.Update (1.0 / 15.0, Eye);
                     CS.Submit;
                     if T = 30 then
                        Before := CF.Figure_Count;
                     end if;
                     if High and then (T = 30 or else (Kind = Lay_Thatch and then T = 42)) then
                        Check (At_Ridge = (if Kind = Lay_Thatch then N else 3 * N),
                               Kind'Image & " drawn faces at the underside" & At_Ridge'Image & " at" & T'Image);
                     end if;
                     for J in Hands'Range loop
                        declare
                           F : constant Frames := CS.Frames_Of (J);
                           R : constant Rig := CS.Rig_Of (J);
                           Fork : constant CW.Thatch_Fork := CS.Fork_Of (J);
                           Stroke_At : constant Stroke :=
                             (Kind, Course (J, High), Float'Max (0.0, Float'Min (1.0, Float (T - 12) / 36.0)), 0);
                           G : constant CW.Grip :=
                             (if Fork.Active then (Fork.Face, CW.On_Tines (Fork, Stroke_At))
                              else CW.Held (F, CS.Heading (J), Hands (J), Stroke_At, On_Step => True));
                           Tip : constant Vec3 := (if Fork.Active then Fork.Face.O else CW.Face_At (G.Tool, Kind));
                           Edge : constant Vec3 :=
                             (if Kind = Lay_Thatch then Place (G.Piece, (0.0, 0.0, Castle.Props.Work_Top)) else Tip);
                           Seat : constant Vec3 := Course (J, High) - (0.0, 0.0, 0.125);
                        begin
                           if Fork.Active /= High then
                              Slips := Slips + 1;
                           elsif Fork.Active then
                              Check_Haft (Fork, F, R);
                              --  The bunch stays against the underside for a
                              --  visible interval after the tines withdraw.
                              if Kind = Lay_Thatch and then T in 40 .. 45 and then CF.Figure_Count = Before
                                and then Length (Edge - Seat) < 0.001 and then Tip.Z < Edge.Z - 0.18
                              then
                                 Released := Released + 1;
                              end if;
                           elsif In_Head (R, F, G.Tool.O) > -0.5 or else In_Head (R, F, Place (G.Tool, (0.0, 0.0, -1.9))) > -0.5
                             or else In_Head (R, F, Tip) > -0.5 or else In_Head (R, F, Tip - G.Tool.Y * 0.07) > -0.5
                           then
                              Clipped := Clipped + 1;
                           end if;
                           if T = 26 then
                              Start (J) := Tip;
                           elsif T = 34 then
                              Travel := Float'Min (Travel, Length (Tip - Start (J)));
                           elsif T = 30 then
                              if Kind = Lay_Thatch then
                                 Miss := Float'Max (Miss, Length (Tip - Place (G.Piece, (0.0, 0.0, 0.8))));
                              end if;
                              Raised := Float'Min (Raised, Tip.Z - F (Head).O.Z);
                              if Length (Edge - Seat) < (if High then 0.001 else 0.015) then
                                 Contacts := Contacts + 1;
                              end if;
                           end if;
                        end;
                     end loop;
                  end loop;
                  Check (Slips = 0 and then Loose < 0.002
                         and then (if High and then Kind = Lay_Thatch then Released = 6 * N),
                         Kind'Image & " fork selection, length or grip slips" & Slips'Image
                         & ", palm error " & Img (Loose * 1000.0, 2) & " mm, released samples" & Released'Image);
                  Check (Clipped = 0 and then Raised > 0.30 and then Contacts = (if High then N else 16)
                         and then (if Kind = Lay_Thatch then Miss < 0.005 and then Before = CF.Figure_Count + N
                                   else Travel > 0.06 and then Before = CF.Figure_Count),
                         Kind'Image & (if High then " ridge" else " eave") & " roof contacts" & Contacts'Image
                         & ", head contacts" & Clipped'Image & ", raised " & Img (Raised, 3) & " m"
                         & (if Kind = Lay_Thatch then ", bundle miss " & Img (Miss * 1000.0, 2) & " mm, passed"
                              & Integer'Image (Before - CF.Figure_Count)
                            else ", sweep " & Img (Travel, 3) & " m"));
               end loop;
            end loop;

            --  Distances and courses seen at the modular shed. Check
            --  both heads from the floor, on the deck and in contact.
            declare
               Runs : constant array (1 .. 3) of Float := [1.0, 1.07, 1.27];
               Times : constant array (1 .. 5) of Float := [0.0, 0.23, 0.50, 0.74, 1.0];
               Marks : array (1 .. N) of Vec3;
            begin
               for Kind in Lay_Thatch .. Dress_Thatch loop
                  Slips := 0;
                  Loose := 0.0;
                  Clipped := 0;
                  Contacts := 0;
                  for Height in 0 .. 4 loop
                     for Run of Runs loop
                        for J in Hands'Range loop
                           Marks (J) := P + (Run * Cos (Bearing (J)), Run * Sin (Bearing (J)), 2.875 + 0.25 * Float (Height));
                        end loop;
                        for T of Times loop
                           for J in Hands'Range loop
                              CS.Drive (J, P, CS.Stand, Marks (J), Work_Step => True,
                                        Building => (Kind, Marks (J), T, 0));
                           end loop;
                           CS.Update (1.0 / 15.0, Eye);
                           CS.Submit;
                           for J in Hands'Range loop
                              declare
                                 Fork : constant CW.Thatch_Fork := CS.Fork_Of (J);
                                 Seat : constant Vec3 := Marks (J) - (0.0, 0.0, (if Kind = Lay_Thatch then 0.235 else 0.125));
                              begin
                                 if Fork.Active then
                                    Check_Haft (Fork, CS.Frames_Of (J), CS.Rig_Of (J));
                                    if T = 0.5 and then Length (Fork.Face.O - Seat) < 0.001 then
                                       Contacts := Contacts + 1;
                                    end if;
                                 else
                                    Slips := Slips + 1;
                                 end if;
                              end;
                           end loop;
                        end loop;
                     end loop;
                  end loop;
                  Check (Contacts = 15 * N and then Slips = 0 and then Loose < 0.002 and then Clipped = 0,
                         Kind'Image & " stable courses" & Contacts'Image & ", slips" & Slips'Image
                         & ", palm error " & Img (Loose * 1000.0, 2) & " mm, head contacts" & Clipped'Image);
               end loop;
               --  Preserve an active pose while paused, put the fork
               --  away if the next mark lies behind or beyond the
               --  step, the job leaves it, or a tie obstructs the fork.
               for Sample in 1 .. 6 loop
                  for J in Hands'Range loop
                     declare
                        Mark : constant Vec3 :=
                          (case Sample is
                              when 3 => (2.0 * P.X - Marks (J).X, 2.0 * P.Y - Marks (J).Y, Marks (J).Z),
                              when 4 => Marks (J) + (0.0, 0.0, 0.50),
                              when others => Marks (J));
                     begin
                        CS.Drive (J, P, CS.Stand, Marks (J), Work_Step => Sample /= 5, Fork_Clear => Sample /= 6,
                                  Building => (Lay_Thatch, Mark, 0.5, 0));
                     end;
                  end loop;
                  CS.Update ((if Sample = 2 then 0.0 else 1.0 / 15.0), Eye);
                  CS.Submit;
                  Check ((for all J in Hands'Range => CS.Fork_Of (J).Active = (Sample <= 2)),
                         "stable fork retained on pause, stowed elsewhere" & Sample'Image);
               end loop;
            end;
         end;

         --  Both ways through a lift, with a paused first look in the
         --  middle. At least one real palm must support the weight and
         --  the feet of the ladder stay planted during the final tilt.
         CS.Clear;
         for J in 1 .. N loop
            declare
               G : Genome := Random_Genome (Derive (4242, U64 (J)), Elder => J mod 5 = 0);
            begin
               G.Hand := (if J mod 2 = 0 then Left else Right);
               Check (CS.Spawn_Driven (G, (Forester, False, False), P, 0.0) = J, "ladder carrier" & J'Image);
            end;
         end loop;
         Worst_Boot := 0.0;
         Worst_Hand := 0.0;
         Contacts := 0;
         for T in 0 .. 122 loop
            declare
               U : constant Float := (if T > 120 then 0.0 else Float (abs ((T + 30) mod 120 - 60)) / 60.0);
            begin
               --  Finish by bringing either end of the load up to
               --  a wall one metre from the carrier in the same alley.
               Wall := (case T is
                           when 121 => Integer (P.X * 4.0) + 4,
                           when 122 => Integer (P.X * 4.0) - 5,
                           when others => 0);
               for J in 1 .. N loop
                  CS.Drive (J, P, CS.Stand, Top (J));
                  CS.Perch (J, 0.0, P, Top (J), Hoist => U);
               end loop;
               CS.Update ((if T = 0 then 0.0 else 1.0 / 30.0), Eye);
               CS.Submit;
               for J in 1 .. N loop
                  declare
                     F : constant Frames := CS.Frames_Of (J);
                     L : constant Frame := CS.Ladder_Frame (J);
                     Best : Float := Float'Last;
                  begin
                     for Sd in Side loop
                        declare
                           Hand : constant Vec3 := F (Palm (Sd)).O - F (Palm (Sd)).Z * Px - L.O;
                           Across : constant Float := Float'Max (-0.17, Float'Min (0.17, Dot (Hand, L.Y)));
                        begin
                           for K in 0 .. Rung_Count - 1 loop
                              Best := Float'Min (Best, Length (Hand - L.Y * Across
                                - L.X * (First_Rung_M + Float (K) * Rung_Step_M - Half_Ladder_M)));
                           end loop;
                        end;
                     end loop;
                     if Wall /= 0 then
                        declare
                           Span : constant Float := Half_Ladder_M * abs L.X.X + 0.23 * abs L.Y.X + 0.03 * abs L.Z.X;
                           Edge : constant Float := (if T = 121 then L.O.X - P.X else P.X - L.O.X) + Span;
                        begin
                           Check (Edge < 0.96, "rail clears wall" & T'Image & J'Image & " by " & Img (1.0 - Edge, 3) & " m");
                        end;
                     end if;
                     Worst_Hand := Float'Max (Worst_Hand, Best);
                     Contacts := Contacts + Boolean'Pos (Best > 0.002);
                     if U >= 0.72 then
                        Worst_Boot := Float'Max (Worst_Boot, Length (L.O - L.X * Half_Ladder_M - P));
                     end if;
                     if U = 1.0 then
                        Worst_Boot := Float'Max (Worst_Boot, Length (L.X - Normalize (Top (J) - P)));
                     end if;
                  end;
               end loop;
            end;
         end loop;
         Wall := 0;
         Check (Contacts = 0 and then Worst_Boot < 0.002,
                "raising and lowering, unsupported frames" & Contacts'Image & ", worst palm "
                & Img (Worst_Hand * 1000.0, 2) & " mm, planted rail " & Img (Worst_Boot * 1000.0, 2) & " mm");
      end;
      --  Stop with five rungs fitted, then watch the full job from
      --  both sides. The real log is still in the builder's inventory.
      declare
         Hands : array (1 .. N) of Side;
         Prev : array (1 .. N) of Vec3;
         Worst, Seat, Slide, Pickup : Float := 0.0;
         High : Float := Float'Last;
         Hits, Heads, Covered : Natural := 0;
         function Job (J : Positive; T : Integer) return Stroke is
            A : constant Float := Float (J - 1) * 0.785398163;
            Mark : constant Vec3 := P + (0.56 * Cos (A), 0.56 * Sin (A), Rest_M + 2.0 * Rail_Half_M);
         begin
            return (Fit_Rung, Mark, (if T < 0 then 0.57 else Float (T) / 200.0), 0);
         end Job;
      begin
         CS.Clear;
         for J in Hands'Range loop
            declare
               G : Genome := Random_Genome (Derive (4242, U64 (J)), Elder => J mod 5 = 0);
            begin
               G.Hand := (if (J / 8) mod 2 = 0 then Right else Left);
               Hands (J) := G.Hand;
               Check (CS.Spawn_Driven (G, (Forester, False, False), P, 0.0) = J, "ladder maker" & J'Image);
            end;
         end loop;
         for T in -1 .. 200 loop
            for J in Hands'Range loop
               CS.Drive (J, P, CS.Pick, P, Log => True, Shoulder => True, Building => Job (J, T));
            end loop;
            CS.Update ((if T < 0 then 0.0 else 1.0 / 30.0), Eye);
            CS.Submit;
            for J in Hands'Range loop
               declare
                  F : constant Frames := CS.Frames_Of (J);
                  R : constant Rig := CS.Rig_Of (J);
                  W : constant Stroke := Job (J, T);
                  G : constant CW.Grip := CW.Held (F, CS.Heading (J), Hands (J), W);
                  Face : constant Vec3 := CW.Face_At (G.Tool, Fit_Rung);
                  Rails : constant Frame := CW.Rails_At (W, G.Piece.Y, G.Piece.X);
                  K : constant Natural := Rungs_In (W);
               begin
                  if CS.Fitting_Rungs (J) and then K = (if T < 0 then 5 else T / 20) then
                     Covered := Covered + 1;
                  end if;
                  if T > 0 then
                     Slide := Float'Max (Slide, Length (Rails.O - Prev (J)));
                  end if;
                  Prev (J) := Rails.O;
                  if T > 0 and then T mod 20 = 0 then
                     declare
                        Centre : constant Vec3 := Rails.O + Rails.X * Rung_Offset (K - 1);
                        Joint : constant Vec3 := Centre - Rails.Y * Half_Width_M + Rails.Z * Rail_Half_M;
                     begin
                        Worst := Float'Max (Worst, Length (Face - Joint));
                        Seat := Float'Max (Seat, Length (G.Piece.O - Centre));
                        Hits := Hits + 1;
                     end;
                  elsif T mod 20 = 6 then
                     Pickup := Float'Max (Pickup, Length (G.Piece.O - CW.Blank_At (W, G.Piece.Y, G.Piece.X, Hands (J), K)));
                  elsif T mod 20 = 14 then
                     High := Float'Min (High, Face.Z - W.Target.Z);
                  end if;
                  if In_Head (R, F, G.Tool.O) > -0.5 or else In_Head (R, F, Place (G.Tool, (0.0, 0.0, -1.9))) > -0.5
                    or else In_Head (R, F, Face) > -0.5 or else In_Head (R, F, Face - G.Tool.Y * 0.20) > -0.5
                  then
                     Heads := Heads + 1;
                  end if;
               end;
            end loop;
         end loop;
         Check (Hits = N * Rung_Count and then Covered = N * 202 and then Worst < 0.002 and then Seat < 0.002
                and then Pickup < 0.002 and then Slide < 0.062 and then High > 0.20 and then Heads = 0,
                "rungs fitted" & Hits'Image & ", impact error " & Img (Worst, 4) & " m, seating error "
                & Img (Seat, 4) & " m, pickup " & Img (Pickup, 4)
                & " m, largest slide " & Img (Slide, 4) & " m, lift " & Img (High, 3)
                & " m, head contacts" & Heads'Image & ", log on rests" & Covered'Image);
         --  Follow both tips from the last blow into the first
         --  carrying frame. Check the solved palms, not the IK goals.
         declare
            Palm : constant array (Side) of Bone := [Hand_L, Hand_R];
            Old : array (1 .. N) of Frame;
            Unsupported, Struck, Clipped : Natural := 0;
            Slip, Jump, Seam : Float := 0.0;
            Drawing, Reload : Float := 0.0;
            Lifted : array (1 .. N) of Vec3;
         begin
            for T in 0 .. 91 loop
               for J in Hands'Range loop
                  if T <= 90 then
                     CS.Drive (J, P, CS.Pick, P, Log => True, Shoulder => True,
                               Building => (Take_From_Rests, Job (J, 0).Target, Float (T) / 90.0, 0));
                  else
                     CS.Drive (J, P, CS.Stand, P, Log => True, Shoulder => True);
                     CS.Perch (J, 0.0, Hoist => 0.0);
                  end if;
               end loop;
               CS.Update (1.0 / 30.0, Eye);
               CS.Submit;
               for J in Hands'Range loop
                  declare
                     L : constant Frame := CS.Ladder_Frame (J);
                     F : constant Frames := CS.Frames_Of (J);
                     R : constant Rig := CS.Rig_Of (J);
                     Best : Float := Float'Last;
                  begin
                     if T = 0 then
                        Jump := Float'Max (Jump, Length (Prev (J) - L.O));
                     else
                        for Sd in -1 .. 1 loop
                           declare
                              D : constant Float := Length (L.O - Old (J).O +
                                (L.X - Old (J).X) * (Half_Ladder_M * Float (Sd)));
                           begin
                              Jump := Float'Max (Jump, D);
                              if T = 91 then
                                 Seam := Float'Max (Seam, D);
                              end if;
                           end;
                        end loop;
                     end if;
                     Old (J) := L;
                     if T = 70 then
                        Lifted (J) := L.O;
                     end if;
                     if T in 13 .. 49 then
                        declare
                           Off : constant Bone := (if Hands (J) = Right then Hand_L else Hand_R);
                           H : constant Vec3 := F (Off).O - F (Off).Z * Px - L.O;
                        begin
                           Drawing := Float'Max (Drawing, Length (H - L.X * Dot (H, L.X) + L.Y * Half_Width_M));
                        end;
                     end if;
                     if T <= 55 and then L.O.Z - abs L.Y.Z * Half_Width_M < P.Z + Rest_M + Rail_Half_M - 0.002 then
                        Clipped := Clipped + 1;
                     end if;
                     for Sd in Side loop
                        declare
                           H : constant Vec3 := F (Palm (Sd)).O - F (Palm (Sd)).Z * Px - L.O;
                           Across : constant Float := Float'Max (-0.17, Float'Min (0.17, Dot (H, L.Y)));
                           Rail : constant Vec3 := L.O + L.Y * (if Sd = Left then Half_Width_M else -Half_Width_M);
                           Near : constant Float := Dot (F (Head).O - Rail, L.X);
                        begin
                           for K in 0 .. Rung_Count - 1 loop
                              Best := Float'Min (Best, Length (H - L.Y * Across - L.X * Rung_Offset (K)));
                           end loop;
                           for K in -5 .. 5 loop
                              if In_Head (R, F, Rail + L.X * (Near + Float (K) * 0.05)) > -0.6 then
                                 Struck := Struck + 1;
                                 exit;
                              end if;
                           end loop;
                        end;
                     end loop;
                     if T >= 51 then
                        Slip := Float'Max (Slip, Best);
                        if Best > 0.002 then
                           Unsupported := Unsupported + 1;
                        end if;
                     end if;
                  end;
               end loop;
            end loop;
            CS.Clear;
            for J in Hands'Range loop
               declare
                  G : Genome := Random_Genome (Derive (4242, U64 (J)), Elder => J mod 5 = 0);
               begin
                  G.Hand := Hands (J);
                  Check (CS.Spawn_Driven (G, (Forester, False, False), P, 0.0) = J, "reload builder" & J'Image);
                  CS.Drive (J, P, CS.Pick, P, Log => True, Shoulder => True,
                            Building => (Take_From_Rests, Job (J, 0).Target, 70.0 / 90.0, 0));
               end;
            end loop;
            CS.Update (0.0, Eye);
            CS.Submit;
            for J in Hands'Range loop
               Reload := Float'Max (Reload, Length (CS.Ladder_Frame (J).O - Lifted (J)));
            end loop;
            Check (Unsupported + Struck + Clipped = 0 and then Jump < 0.10 and then Seam < 0.03
                   and then Drawing < 0.002 and then Reload < 0.015,
                   "from rests to shoulder, unsupported" & Unsupported'Image & ", worst palm "
                   & Img (Slip, 4) & " m, head" & Struck'Image & ", through rests" & Clipped'Image
                   & ", slide " & Img (Jump, 4) & " m, step out " & Img (Seam, 4) & " m"
                   & ", feeding " & Img (Drawing, 4) & " m, paused " & Img (Reload, 4) & " m");
         end;
         CS.Building_Tools := False;
         CS.Drive (1, P, CS.Pick, P, Log => True, Shoulder => True, Building => Job (1, -1));
         Check (not CS.Fitting_Rungs (1), "tools disabled leaves the log on the shoulder");
         CS.Building_Tools := True;
      end;
      --  Lay out the same end at each 45 degree heading. Drive all
      --  six blows and haul with both hands. The frame stays rigid.
      declare
         Frames_At : array (1 .. N) of Gable;
         Hands : array (1 .. N) of Side;
         Last_Z : array (1 .. N) of Float := [others => P.Z];
         Shape, Hit, Slip : Float := 0.0;
         Clipped, Backwards : Natural := 0;
         function Stroke_At (G : Gable; T : Float) return Stroke is
           (Raise_Gable, (if T < Pegged then Peg (G) else Sheave (G)), T, 0);
      begin
         CS.Clear;
         for J in Hands'Range loop
            declare
               A : constant Float := Float (J - 1) * 0.785398163;
               Fw : constant Vec3 := (Cos (A), Sin (A), 0.0);
               D : constant Float := 0.625 + Float (J mod 3) * 0.1375;
               G : Genome := Random_Genome (Derive (4242, U64 (J)), Elder => J mod 5 = 0);
            begin
               Frames_At (J) := (Rest => P + Fw * (D + 2.0) + (0.0, 0.0, Gable_Rest_M),
                                 Seat => P + Fw * (D + 3.125) + (0.0, 0.0, 2.625),
                                 Inward => Fw * (-1.0), Rise => 2.0, Half_Span => 2.125, Blocks => 48);
               G.Hand := (if (J / 3) mod 2 = 0 then Left else Right);
               Hands (J) := G.Hand;
               Check (CS.Spawn_Driven (G, (Forester, J mod 3 = 0, False), P, A) = J, "gable builder" & J'Image);
            end;
         end loop;
         for T in 0 .. 120 loop
            declare
               Progress : constant Float := Float (T) / 120.0;
            begin
               for J in Hands'Range loop
                  CS.Drive (J, P, CS.Pick, Peg (Frames_At (J)), Building => Stroke_At (Frames_At (J), Progress));
               end loop;
               CS.Update ((if T = 0 then 0.0 else 1.0 / 30.0), Eye);
               CS.Submit;
               for J in Hands'Range loop
                  declare
                     G : Gable renames Frames_At (J);
                     W : constant Stroke := Stroke_At (G, Progress);
                     End_At : constant CW.End_Points := CW.Gable_At (G, Progress);
                     F : constant Frames := CS.Frames_Of (J);
                     Held : constant CW.Grip := CW.Held (F, CS.Heading (J), Hands (J), W);
                  begin
                     Shape := Float'Max (Shape, abs (Length (End_At.Crown - End_At.Centre) - G.Rise));
                     Shape := Float'Max (Shape, abs (Length (End_At.Right_Foot - End_At.Left_Foot) - 2.0 * G.Half_Span));
                     if End_At.Crown.Z < Last_Z (J) - 0.001 or else CW.Stowed (W) /= Hauling (W) then
                        Backwards := Backwards + 1;
                     end if;
                     Last_Z (J) := End_At.Crown.Z;
                     if T = 120 then
                        Shape := Float'Max (Shape, Length (End_At.Crown - G.Seat - (0.0, 0.0, G.Rise)));
                     elsif Length (End_At.Centre - G.Seat) < 0.001 then
                        Backwards := Backwards + 1;
                     elsif T mod 10 = 0 and then T <= 60 then
                        Hit := Float'Max (Hit, Length (CW.Face_At (Held.Tool, W.Kind) - Peg (G)));
                     end if;
                     if Hauling (W) then
                        Slip := Float'Max (Slip, Length (Held.Tool.O - Held.Tool.Z * 0.17 - Held.Piece.O));
                        if In_Head (CS.Rig_Of (J), F, Held.Tool.O) > -0.5
                          or else In_Head (CS.Rig_Of (J), F, Held.Tool.O + Held.Tool.Z * 0.30) > -0.5
                        then
                           Clipped := Clipped + 1;
                        end if;
                     elsif In_Head (CS.Rig_Of (J), F, CW.Face_At (Held.Tool, W.Kind)) > -0.5
                       or else In_Head (CS.Rig_Of (J), F, Held.Tool.O) > -0.5
                     then
                        Clipped := Clipped + 1;
                     end if;
                  end;
               end loop;
            end;
         end loop;
         Check (Shape < 0.001 and then Backwards = 0 and then Hit < 0.04 and then Slip < 0.04 and then Clipped = 0,
                "gable rise, movement errors" & Backwards'Image & ", shape " & Img (Shape, 4) & " m, peg "
                & Img (Hit, 4) & " m, rope " & Img (Slip, 4) & " m, head contacts" & Clipped'Image);
      end;
      --  Hold a joint steady against an actual timber, including the
      --  first paused impact. Alternate hands and repeat every 45 degrees.
      declare
         Hands : array (1 .. N) of Side;
         First : array (1 .. N) of Vec3;
         Worst, Wander, Slip : Float := 0.0;
         Head_Hits : Natural := 0;
         function Joint (J : Positive) return Vec3 is
            A : constant Float := Float (J - 1) * 0.785398163;
            D : constant Float := (case J mod 3 is when 0 => 0.625, when 1 => 0.80, when others => 0.90);
            Z : constant Float := 0.625 + 0.25 * Float ((J / 3) mod 3);
         begin
            return P + (D * Cos (A), D * Sin (A), Z);
         end Joint;
      begin
         for Kind in Set_Post .. Fit_Joint loop
            CS.Clear;
            for J in Hands'Range loop
               declare
                  G : Genome := Random_Genome (Derive (4242, U64 (J)), Elder => J mod 5 = 0);
               begin
                  G.Hand := (if (J / 3) mod 2 = 0 then Right else Left);
                  Hands (J) := G.Hand;
                  Check (CS.Spawn_Driven (G, (Forester, False, False), P, 0.0) = J, "timber worker" & J'Image);
               end;
            end loop;
            for T in 0 .. 60 loop
               for J in Hands'Range loop
                  CS.Drive (J, P, CS.Pick, Joint (J),
                            Building => (Kind, Joint (J), Float (T) / 60.0, 3));
               end loop;
               CS.Update ((if T = 0 then 0.0 else 1.0 / 30.0), Eye);
               CS.Submit;
               for J in Hands'Range loop
                  declare
                     F : constant Frames := CS.Frames_Of (J);
                     R : constant Rig := CS.Rig_Of (J);
                     W : constant Stroke := (Kind, Joint (J), Float (T) / 60.0, 3);
                     G : constant CW.Grip := CW.Held (F, CS.Heading (J), Hands (J), W);
                     Face : constant Vec3 := CW.Face_At (G.Tool, Kind);
                     Tip : constant Vec3 := Place (G.Piece, (0.0, 0.0, Castle.Props.Work_Top));
                     Offset : constant Vec3 := Tip - W.Target;
                  begin
                     if T = 0 then
                        First (J) := Tip;
                     end if;
                     Wander := Float'Max (Wander, Length (Tip - First (J)));
                     if T mod (if Kind = Set_Post then 30 else 20) = 0 then
                        declare
                           Error : constant Float := Float'Max (Length (Face - Tip),
                             Float'Max (abs (Offset.Z - 0.125), Sqrt (Offset.X ** 2 + Offset.Y ** 2) - 0.115));
                        begin
                           if Error > Worst and then Error > 0.002 then
                              Put_Line ("    frame" & J'Image & T'Image & " error " & Img (Error, 4)
                                        & " slip " & Img (Length (Face - Tip), 4) & " z " & Img (Offset.Z, 4));
                           end if;
                           Worst := Float'Max (Worst, Error);
                        end;
                     end if;
                     for B of Feet loop
                        Slip := Float'Max (Slip, abs (F (B).O.Z - R.Ankle - P.Z));
                     end loop;
                     if In_Head (R, F, G.Tool.O) > -0.5 or else In_Head (R, F, Place (G.Tool, (0.0, 0.0, -1.9))) > -0.5
                       or else In_Head (R, F, Face) > -0.5 or else In_Head (R, F, Face - G.Tool.Y * 0.20) > -0.5
                     then
                        if Head_Hits < 5 then
                           Put_Line ("    face" & J'Image & T'Image & " " & Kind'Image);
                        end if;
                        Head_Hits := Head_Hits + 1;
                     end if;
                  end;
               end loop;
            end loop;
         end loop;
         Check (Worst < 0.002 and then Wander < 0.002 and then Slip < 0.005 and then Head_Hits = 0,
                "timber contact error " & Img (Worst, 4) & " m, grip drift " & Img (Wander, 4)
                & " m, boot slip " & Img (Slip, 4) & " m, head contacts" & Head_Hits'Image);
      end;
      --  Grip the near edge, roll onto the face, press it level, then
      --  release. Read back the plank submitted for each direction.
      for Kind in Floor_Work loop
         declare
            package CF renames Castle.Figures;
            Hands : constant array (Side) of Bone := [Hand_L, Hand_R];
            Knees : constant array (Side) of Bone := [Shin_L, Shin_R];
            Miss, Slip, Error : Float := 0.0;
            Clear : Boolean := True;
         begin
            for J in 0 .. 15 loop
               declare
                  A : constant Float := Float (J mod 8) * 0.785398163;
                  Front : constant Vec3 := (Cos (A), Sin (A), 0.0);
                  Axis : constant Natural := (if J < 8 then 0 else 1 + (J + 2) mod 8);
                  Target : constant Vec3 := P + Front * (if J mod 4 < 2 then 0.55 else 0.82);
                  G : Genome := Random_Genome (Derive (4242, U64 (J)));
                  R : Rig;
               begin
                  G.Height := (if J mod 8 < 4 then 1.50 else 1.86);
                  G.Hand := (if J mod 2 = 0 then Left else Right);
                  Build (G, (Forester, False, False), R, Skin_A.all);
                  for T in 0 .. 40 loop
                     declare
                        Seat : constant Natural := (if Kind = Lay_Board then T else 40 - T);
                        Work : constant Stroke := (Kind, Target, Float (T) / 40.0, Axis);
                        Ready : constant Pose := Standing (R, P, A);
                        M : Pose := Ready;
                        F : Frames;
                        Load : CW.Grip;
                        B : Frame renames Load.Piece;
                     begin
                        CW.Reach (R, M, G.Hand, Work, 0.0);
                        Solve (R, M, F);
                        Load := CW.Held (F, A, G.Hand, Work);
                        CF.Begin_Frame;
                        CW.Show (Load, Work, G.Hand, B);
                        Clear := Clear and then CW.Stowed (Work) and then abs Dot (B.X, Front) < 0.001
                          and then In_Head (R, F, B.O) < 0.0;
                        if (Kind = Lift_Board and then Seat >= 31) or else Seat = 40 then
                           Clear := Clear and then CF.Figure_Count = 0;
                        elsif CF.Figure_Count /= 1 or else CF.Box_Count /= 1 then
                           Clear := False;
                        else
                           declare
                              Box : CF.GPU_Box renames CF.Boxes (0);
                              V : CF.GPU_Bone renames CF.Bones (Natural (Box.Bone_Index));
                              X : constant Vec3 := (Float (V.Xx), Float (V.Xy), Float (V.Xz));
                              Y : constant Vec3 := (Float (V.Yx), Float (V.Yy), Float (V.Yz));
                              Z : constant Vec3 := (Float (V.Zx), Float (V.Zy), Float (V.Zz));
                              O : constant Vec3 := (Float (V.Ox), Float (V.Oy), Float (V.Oz));
                              Top : constant Vec3 := O + X * (Px * (Float (Box.Lx) + Float (Box.Sx) * 0.5))
                                + Y * (Px * (Float (Box.Ly) + Float (Box.Sy) * 0.5))
                                + Z * (Px * (Float (Box.Lz) + Float (Box.Sz)));
                           begin
                              Error := Float'Max (Error, Length (Top - B.O));
                              Error := Float'Max (Error, Length (X * (Px * Float (Box.Sx)) - B.X));
                              Error := Float'Max (Error, Length (Y * (Px * Float (Box.Sy)) - B.Y * 0.25));
                              Error := Float'Max (Error, Length (Z * (Px * Float (Box.Sz)) - B.Z * 0.05));
                           end;
                        end if;
                        if Seat = 0 then
                           Clear := Clear and then B.O.Z - P.Z > 0.34;
                        elsif Seat = 21 then
                           Clear := Clear and then abs (B.O.Z + 0.125 * B.Y.Z - P.Z) < 0.003 and then B.Y.Z < -0.20;
                        elsif Seat >= 31 then
                           Clear := Clear and then Length (B.O - Target) < 0.003 and then B.Z.Z > 0.999;
                        end if;
                        for Sd in Side loop
                           declare
                              Palm : constant Vec3 := Place (F (Hands (Sd)), (0.0, 0.0, -1.0));
                              D : constant Vec3 := Palm - B.O;
                           begin
                              Slip := Float'Max (Slip, Length (F (Feet (Sd)).O - Ready.Foot (Sd)));
                              Slip := Float'Max (Slip, abs (F (Knees (Sd)).O.Z - Ready.Foot (Sd).Z));
                              Miss := Float'Max (Miss, Length (Palm - M.Hand (Sd)));
                              if Seat <= 12 then
                                 Clear := Clear and then Dot (D, B.Y) in -0.16 .. -0.14
                                   and then Dot (D, B.Z) in -0.05 .. 0.0;
                              elsif Seat in 29 .. 33 then
                                 Clear := Clear and then abs Dot (D, B.X) in 0.21 .. 0.25
                                   and then abs Dot (D, B.Y) < 0.10 and then Dot (D, B.Z) in 0.03 .. 0.05;
                              elsif Seat = 40 then
                                 Clear := Clear and then D.Z > 0.18;
                              end if;
                           end;
                        end loop;
                     end;
                  end loop;
               end;
            end loop;
            Check (Clear and then Miss < 0.003 and then Slip < 0.003 and then Error < 0.001,
                   Kind'Image & " kneeling, two palms and release " & Clear'Image
                   & ", grip " & Img (Miss, 4) & " m, knee/boot slip " & Img (Slip, 4)
                   & " m, plank error " & Img (Error, 4) & " m");
         end;
      end loop;
      --  A stable extension opens a standing end. Measure the jaws
      --  and both solved palms on square and diagonal timber.
      for Kind in Dismantling loop
         declare
            type Samples is array (1 .. 3) of Float;
            Times : constant Samples :=
              (case Kind is
                  when Steady_Timber => [0.30, 0.525, 0.75],
                  when Draw_Pin | Haul_Timber => [Peak (Kind), 0.72, 0.82],
                  when Lift_Panel | Lift_Thatch => [Peak (Kind), 0.72, 0.90]);
            Hands : constant array (Side) of Bone := [Hand_L, Hand_R];
            Miss, Slip, Brace : Float := 0.0;
            Pull, Lower, Along : Float := Float'Last;
            Equipped : Boolean := True;
         begin
            for J in 0 .. 7 loop
               declare
                  A : constant Float := (if J < 4 then 0.785398163 else 1.570796327);
                  Fw : constant Vec3 := (Cos (A), Sin (A), 0.0);
                  Target : constant Vec3 :=
                    (if Kind = Haul_Timber then P + Fw * 3.0 + (0.0, 0.0, 2.6)
                     else P + Fw * 0.74 + (0.0, 0.0, 1.0));
                  Near : constant Vec3 := Target - Fw * 0.15;
                  Dom : constant Side := (if J mod 2 = 0 then Left else Right);
                  Off : constant Side := (if Dom = Left then Right else Left);
                  G : Genome := Random_Genome (Derive (4242, U64 (J)));
                  R : Rig;
                  First : Points;
                  Closed : Vec3;
               begin
                  G.Hand := Dom;
                  G.Height := (if J mod 4 < 2 then 1.50 else 1.86);
                  Build (G, (Forester, False, False), R, Skin_A.all);
                  for T in Times'Range loop
                     declare
                        Work : constant Stroke := (Kind, Target, Times (T), Boolean'Pos (Kind /= Haul_Timber));
                        Body_Pose : Pose := Standing (R, P, A);
                        F : Frames;
                        Held : CW.Grip;
                        function Palm (Sd : Side) return Vec3 is (F (Hands (Sd)).O - F (Hands (Sd)).Z * Px);
                     begin
                        CW.Reach (R, Body_Pose, Dom, Work, 0.0);
                        Solve (R, Body_Pose, F);
                        Held := CW.Held (F, A, Dom, Work);
                        Equipped := Equipped and then CW.Stowed (Work) = (Kind /= Draw_Pin);
                        if Kind = Draw_Pin then
                           Slip := Float'Max (Slip, Length (Held.Tool.O - Palm (Dom)));
                           if T <= 2 then
                              Brace := Float'Max (Brace, Length (Palm (Off) - Near));
                           end if;
                           if T = 1 then
                              Closed := CW.Face_At (Held.Tool, Kind);
                              Miss := Float'Max (Miss, Length (Closed - Near));
                           elsif T = 3 then
                              Pull := Float'Min (Pull, Dot (Closed - CW.Face_At (Held.Tool, Kind), Fw));
                           end if;
                        elsif Kind = Steady_Timber then
                           for Sd in Side loop
                              Brace := Float'Max (Brace, Length (Palm (Sd) - Near));
                           end loop;
                        else
                           if Kind = Haul_Timber then
                              --  The leading hand lies between the other palm and the anchor.
                              Slip := Float'Max (Slip, Length (Held.Tool.O - Palm (Dom)));
                              Slip := Float'Max (Slip, Length (Held.Piece.O - Palm (Off)));
                              Miss := Float'Max (Miss, Length (Palm (Dom) - Palm (Off)
                                - Normalize (Target - Palm (Off)) * 0.16));
                           end if;
                           if T = 1 then
                              First := [Palm (Left), Palm (Right)];
                           elsif T = 3 then
                              for Sd in Side loop
                                 Pull := Float'Min (Pull, Dot (First (Sd) - Palm (Sd), Fw));
                                 Lower := Float'Min (Lower, First (Sd).Z - Palm (Sd).Z);
                                 if Kind = Haul_Timber then
                                    Along := Float'Min (Along, Dot (First (Sd) - Palm (Sd), Normalize (Target - First (Sd))));
                                 end if;
                              end loop;
                           end if;
                        end if;
                     end;
                  end loop;
               end;
            end loop;
            if Kind = Draw_Pin then
               Check (Equipped and then Miss <= 0.03 and then Slip < 0.005 and then Brace < 0.30 and then Pull >= 0.13,
                      "stable pincers, jaw error " & Img (Miss, 3) & " m, grip slip " & Img (Slip, 3)
                      & " m, brace distance " & Img (Brace, 3) & " m, withdrawal " & Img (Pull, 3) & " m");
            elsif Kind = Haul_Timber then
               Check (Equipped and then Slip < 0.005 and then Miss < 0.015
                      and then Pull > 0.0 and then Lower > 0.0 and then Along >= 0.10,
                      "stable rope, grip slip " & Img (Slip, 3) & " m, spacing error " & Img (Miss, 3)
                      & " m, pull along rope " & Img (Along, 3) & " m");
            elsif Kind = Steady_Timber then
               Check (Equipped and then Brace <= 0.24,
                      "both palms steady the timber, furthest from near face " & Img (Brace, 3) & " m");
            else
               Check (Equipped and then Pull > 0.04 and then Lower > 0.04,
                      Kind'Image & " both palms draw back " & Img (Pull, 3) & " m and down " & Img (Lower, 3)
                      & " m with the mallet stowed");
            end if;
         end;
      end loop;
      --  Receive a loose panel or bundle from a distant course. The
      --  ladder supplies the stance before Reach, as it does in game.
      for Kind in Lift_Thatch .. Lift_Panel loop
         declare
            Hands : constant array (Side) of Bone := [Hand_L, Hand_R];
            Width : constant Float := (if Kind = Lift_Panel then 0.36 else 0.30);
            Slip, Miss, Jump : Float := 0.0;
            Pull, Drop : Float := Float'Last;
            Clear : Boolean := True;
         begin
            for Aloft in Boolean loop
               for Dom in Side loop
                  for J in 0 .. 3 loop
                     declare
                        A : constant Float := Float (J) * 0.785398163;
                        Fw : constant Vec3 := (Cos (A), Sin (A), 0.0);
                        Rung : constant Frame := Castle.Props.Ladder_Rung (P, P + Fw * 0.8 + (0.0, 0.0, 2.5));
                        G : Genome := Random_Genome (Derive (4242, U64 (J)));
                        R : Rig;
                        Ready : Pose;
                        Rest, Caught, Last : Points;
                     begin
                        G.Hand := Dom;
                        G.Height := (if J < 2 then 1.50 else 1.86);
                        Build (G, (Forester, False, False), R, Skin_A.all);
                        Ready := Standing (R, P, A);
                        if Aloft then
                           CW.Balance (R, Ready, Rung, 1.0);
                        end if;
                        for T in 0 .. 60 loop
                           declare
                              Work : constant Stroke := (Kind, P + Fw * 10.0 + (0.0, 0.0, 5.0), Float (T) / 60.0, 0);
                              At_Work : Pose := Ready;
                              F : Frames;
                              Load : CW.Grip;
                           begin
                              CW.Reach (R, At_Work, Dom, Work, 0.0);
                              Solve (R, At_Work, F);
                              Load := CW.Held (F, A, Dom, Work);
                              Clear := Clear and then CW.Stowed (Work)
                                and then Length (At_Work.Pelvis - Ready.Pelvis) < 0.01
                                and then In_Head (R, F, (Load.Tool.O + Load.Piece.O) * 0.5) < -0.5;
                              Miss := Float'Max (Miss, abs (Length (Load.Tool.O - Load.Piece.O) - Width));
                              for Sd in Side loop
                                 declare
                                    Palm : constant Vec3 := F (Hands (Sd)).O - F (Hands (Sd)).Z * Px;
                                 begin
                                    Slip := Float'Max (Slip, Length (F (Feet (Sd)).O - Ready.Foot (Sd)));
                                    Miss := Float'Max (Miss, Length (Palm - At_Work.Hand (Sd)));
                                    if T = 0 then
                                       Rest (Sd) := Palm;
                                    elsif T = 18 then
                                       Caught (Sd) := Palm;
                                    elsif T = 60 then
                                       Pull := Float'Min (Pull, Dot (Caught (Sd) - Palm, Fw));
                                       Drop := Float'Min (Drop, Caught (Sd).Z - Palm.Z);
                                       Miss := Float'Max (Miss, Length (Rest (Sd) - Palm));
                                    end if;
                                    if T > 0 then
                                       Jump := Float'Max (Jump, Length (Last (Sd) - Palm));
                                    end if;
                                    Last (Sd) := Palm;
                                 end;
                              end loop;
                           end;
                        end loop;
                     end;
                  end loop;
               end loop;
            end loop;
            Check (Clear and then Slip < 0.003 and then Miss < 0.003 and then Jump < 0.06
                   and then Pull > 0.06 and then Drop > 0.20,
                   Kind'Image & " caught on rung and ground, boot slip " & Img (Slip, 3)
                   & " m, grip error " & Img (Miss, 3) & " m, largest step " & Img (Jump, 3)
                   & " m, draw " & Img (Pull, 3) & " m, drop " & Img (Drop, 3) & " m");
         end;
      end loop;
      --  Read the submitted bunch, including the world-space rise of
      --  the thatcher. Neither ordering may reuse the last frame's hands.
      for Lead in 1 .. 2 loop
         declare
            package CF renames Castle.Figures;
            Helper : constant Positive := 3 - Lead;
            Top : constant Vec3 := P + (0.8, 0.0, 2.5);
            Flank : constant Float := (if Lead = 1 then 1.0 else -1.0);
            Lane : constant Vec3 := P + (0.4, 1.2 * Flank, 0.0);
            Bare : Natural := 0;
            Miss : Float := 0.0;
            function Bunch (F : Frames) return Vec3 is
              ((Place (F (Hand_L), (0.0, 0.0, -1.0)) + Place (F (Hand_R), (0.0, 0.0, -1.0))) * 0.5
               - (0.0, 0.0, 0.08));
         begin
            CS.Clear;
            for J in 1 .. 2 loop
               Check (CS.Spawn_Driven (Random_Genome (Derive (4242, U64 (J))), (Forester, False, False),
                                       (if J = Lead then P else Lane), (if J = Lead then 0.0 else -1.57 * Flank)) = J,
                      "thatch hand" & J'Image);
            end loop;
            for T in 0 .. 3 loop
               declare
                  Catch : constant Float := (if T = 0 then 0.0 else 0.06 + 0.12 * Float (T - 1));
                  Pull : constant Float := (if T = 0 then 0.0 else (0.35 + 0.65 * Catch) / 0.60);
               begin
                  CS.Drive (Lead, P, CS.Pick, Top, Building => (Lift_Thatch, Top, Pull, 0));
                  CS.Perch (Lead, 1.43, P, Top, 1.0);
                  CS.Drive (Helper, Lane, CS.Pick, P, Building => (Lift_Thatch, P, Catch, 0));
                  CS.Pass_Thatch (Lead, Helper);
                  CS.Update (1.0 / 30.0, Eye);
                  CS.Submit;
                  if T = 0 then
                     Bare := CF.Figure_Count;
                  elsif CF.Figure_Count /= Bare + 1 or else CF.Box_Count = 0 then
                     Check (False, "exactly one bundle in the pass");
                  else
                     declare
                        B : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (CF.Box_Count - 1).Bone_Index));
                        A : constant Vec3 := Bunch (CS.Frames_Of (Lead));
                        C : constant Vec3 := Bunch (CS.Frames_Of (Helper));
                        Mark : constant Vec3 :=
                          (if T = 1 then A elsif T = 3 then C else (A + C) * 0.5 + (0.0, 0.0, 0.20));
                     begin
                        if T = 1 then
                           Check ((A.Y - P.Y) * Flank > 0.20 and then CS.Posed (Lead).Twist * Flank > 0.8,
                                  "the bundle clears the ladder on the receiver's side");
                        end if;
                        Miss := Float'Max (Miss, Length ((Float (B.Ox), Float (B.Oy), Float (B.Oz)) - Mark));
                     end;
                  end if;
               end;
            end loop;
            Check (Miss < 0.003, "one bunch from ladder to helper, grip and arc error " & Img (Miss, 4) & " m");
         end;
      end loop;
      --  The working face of the pat must rise up the wall with the
      --  hand. Start on a paused press. Sample a low, middle and high
      --  course from the same stance, then a gable out of reach.
      declare
         Hands : array (1 .. N) of Side;
         Worst, Slip, Spread : Float := 0.0;
         Clear : Boolean := True;
         function Work (J, T : Natural) return Stroke is
            A : constant Float := Float (J - 1) * 0.785398163;
            Z : constant Float := (case J mod 4 is
                                     when 0 => 0.375, when 1 => 0.875, when 2 => 1.375, when others => 3.125);
            D : constant Float := (if Z > 1.125 then 0.65 else 0.81);
         begin
            return ((if Z > 2.0 then Mix_Daub else Press_Daub), P + (D * Cos (A), D * Sin (A), Z),
                    (if T = 0 then Peak (Press_Daub) else Float (T) / 50.0), 0);
         end Work;
      begin
         CS.Clear;
         for J in Hands'Range loop
            declare
               G : Genome := Random_Genome (Derive (4242, U64 (J)));
            begin
               G.Hand := (if (J / 4) mod 2 = 0 then Left else Right);
               G.Sex := (if (J / 8) mod 2 = 0 then Female else Male);
               G.Height := (if J <= 12 then 1.50 else 1.86);
               Hands (J) := G.Hand;
               Check (CS.Spawn_Driven (G, (Forester, False, False), P, Float (J - 1) * 0.785398163) = J,
                      "daub worker" & J'Image);
            end;
         end loop;
         for T in 0 .. 50 loop
            for J in Hands'Range loop
               CS.Drive (J, P, CS.Pick, Work (J, T).Target, Building => Work (J, T));
            end loop;
            CS.Update ((if T = 0 then 0.0 else 1.0 / 30.0), Eye);
            CS.Submit;
            for J in Hands'Range loop
               declare
                  F : constant Frames := CS.Frames_Of (J);
                  R : constant Rig := CS.Rig_Of (J);
                  W : constant Stroke := Work (J, T);
                  G : constant CW.Grip := CW.Held (F, CS.Heading (J), Hands (J), W);
                  Off : constant Bone := (if Hands (J) = Left then Hand_R else Hand_L);
                  Wad : constant Vec3 := F (Off).O - F (Off).Z * Px + (0.0, 0.0, 0.033);
               begin
                  Clear := Clear and then CW.Stowed (W) and then In_Head (R, F, G.Piece.O) < 0.0
                    and then In_Head (R, F, G.Tool.O) < 0.0 and then Length (Wad - G.Piece.O) < 0.002;
                  for B of Feet loop
                     Slip := Float'Max (Slip, abs (F (B).O.Z - R.Ankle - P.Z));
                  end loop;
                  if W.Kind = Press_Daub and then T in 0 | 20 | 39 then
                     declare
                        Aim : constant Vec3 := W.Target + (0.0, 0.0, (if T = 0 then 0.0 elsif T = 20 then -0.055 else 0.055));
                     begin
                        Worst := Float'Max (Worst, Length (Aim - G.Tool.O));
                     end;
                  elsif W.Kind = Mix_Daub then
                     Spread := Float'Max (Spread, Length (G.Tool.O - G.Piece.O));
                     Clear := Clear and then G.Piece.O.Z < P.Z + R.Height and then G.Tool.O.Z < P.Z + R.Height;
                  end if;
               end;
            end loop;
         end loop;
         Check (Clear and then Worst < 0.025 and then Slip < 0.005 and then Spread in 0.08 .. 0.32,
                "daub face error " & Img (Worst, 4) & " m, boot slip " & Img (Slip, 4)
                & " m, mixing span " & Img (Spread, 3) & " m, hands clear " & Clear'Image);
      end;
      for Kind in Set_Post .. Fit_Handle loop
         declare
            Aloft : constant Boolean := Kind in Lay_Thatch | Dress_Thatch;
            At_Bench : constant Boolean := Kind in Hollow_Bowl | Seat_Staves | Fit_Handle;
            Lowest : Float := Float'Last;
            Hands : array (1 .. N) of Side;
            Lift : Float := Float'Last;
            Miss, Slip : Float := 0.0;
            Stops, Hit_Head : Natural := 0;
            Parts, Stowed, Disabled : Natural := 0;
         begin
            CS.Clear;
            for J in Hands'Range loop
               declare
                  G : Genome := Random_Genome (Derive (4242, U64 (J)), Elder => J mod 5 = 0);
                  I : Natural;
               begin
                  G.Hand := (if J mod 2 = 0 then Left else Right);
                  Hands (J) := G.Hand;
                  I := CS.Spawn_Driven (G, (Forester, J mod 4 < 2, False), P, 0.0);
                  CS.Turn_About (I, P, (if J mod 8 < 4 then -0.7853982 else 0.0));
               end;
            end loop;
            for T in 0 .. 32 loop
               declare
                  Progress : constant Float :=
                    (if T = 0 or T > 30 then Peak (Kind) else Float (T) / 30.0);
               begin
                  CS.Building_Tools := T /= 32;
                  for J in Hands'Range loop
                     declare
                        A : constant Float := 0.7853982 * Float (J / 3);
                        Fw : constant Vec3 := (Cos (A), Sin (A), 0.0);
                        Top : constant Vec3 := P + Fw * 0.8 + (0.0, 0.0, 2.5);
                        Target : constant Vec3 :=
                          P + Fw * (if At_Bench then 0.70 elsif J mod 3 = 0 then 0.4 else 1.6)
                          + (0.0, 0.0, (if Aloft then 3.0 elsif At_Bench then 0.91 elsif J mod 3 = 1 then 0.1 else 2.8));
                        Work : constant Stroke := (Kind, Target, Progress, 0);
                     begin
                        CS.Drive (J, P, (if T >= 30 then CS.Stand else CS.Pick), Target,
                                  Building => (if T = 31 then At_Rest else Work));
                        if Aloft then
                           CS.Perch (J, 1.43, P, Top);
                        end if;
                     end;
                  end loop;
                  CS.Update (1.0 / 30.0, Eye);
                  CS.Submit;
                  if T = 32 then
                     Disabled := Castle.Figures.Figure_Count;
                  elsif T = 31 then
                     Stowed := Castle.Figures.Figure_Count;
                  elsif T = 0 then
                     Parts := Castle.Figures.Figure_Count;
                  end if;
                  for J in Hands'Range loop
                     exit when T > 30;
                     declare
                        F : constant Frames := CS.Frames_Of (J);
                        G : constant CW.Grip := CW.Held (F, CS.Heading (J), Hands (J), (Kind, P, Progress, 0));
                        Face : constant Vec3 := CW.Face_At (G.Tool, Kind);
                        Mark : constant Vec3 := Place (G.Piece, (0.0, 0.0, Castle.Props.Work_Top));
                        Heel : constant Vec3 := Place (G.Tool, (0.0, 0.0, -1.9));
                        Back : constant Vec3 := Face - G.Tool.Y * (if Aloft or else Kind = Hollow_Bowl then 0.07 else 0.20);
                        R : constant Rig := CS.Rig_Of (J);
                     begin
                        if In_Head (R, F, G.Tool.O) > -0.5 or else In_Head (R, F, Heel) > -0.5
                          or else In_Head (R, F, Face) > -0.5 or else In_Head (R, F, Back) > -0.5
                        then
                           if Hit_Head < 5 then
                              Put_Line ("    builder" & J'Image & " step" & T'Image & " grip " & Img (In_Head (R, F, G.Tool.O), 2)
                                        & " heel " & Img (In_Head (R, F, Heel), 2) & " face " & Img (In_Head (R, F, Face), 2)
                                        & " back " & Img (In_Head (R, F, Back), 2));
                           end if;
                           Hit_Head := Hit_Head + 1;
                        end if;
                        Lowest := Float'Min (Lowest, G.Piece.O.Z - P.Z);
                        if T = 0 then
                           Lift := Float'Min (Lift, Face.Z - Mark.Z);
                        elsif T = 30 then
                           Miss := Float'Max (Miss, Length (Face - Mark));
                           Stops := Stops + 1;
                        end if;
                        if Aloft then
                           declare
                              A : constant Float := 0.7853982 * Float (J / 3) - (if J mod 8 < 4 then 0.7853982 else 0.0);
                              Top : constant Vec3 := P + (0.8 * Cos (A), 0.8 * Sin (A), 2.5);
                              Rung : constant Frame := Castle.Props.Ladder_Rung (P, Top);
                           begin
                              for Sd in Side loop
                                 declare
                                    Boot : constant Vec3 := Place (F (Feet (Sd)), (0.0, 1.8, -2.0));
                                    Spot : constant Vec3 := Rung.O + Rung.X * (if Sd = Left then -0.085 else 0.085);
                                 begin
                                    Slip := Float'Max (Slip, Length (Boot - Spot));
                                 end;
                              end loop;
                           end;
                        end if;
                     end;
                  end loop;
               end;
            end loop;
            CS.Building_Tools := True;
            if At_Bench then
               Check (Lowest >= 0.96, Kind'Image & " clears the tabletop, palm at " & Img (Lowest, 3) & " m or higher");
            end if;
            Check (Stops = N and then Lift > 0.05 and then Miss < 0.01 and then Slip < 0.005
                   and then Hit_Head = 0 and then Disabled = Stowed
                   and then Parts = Stowed + N * (if Kind = Dress_Thatch then 1 else 2),
                   Kind'Image & " both hands," & Stops'Image & " builders, minimum lift " & Img (Lift, 3)
                   & " m, worst miss " & Img (Miss * 1000.0, 2) & " mm, boot slip " & Img (Slip * 1000.0, 2)
                   & " mm, head contacts" & Hit_Head'Image & ", parts put away" & Integer'Image (Parts - Stowed));
         end;
      end loop;
      --  Follow the rendered spoon through a full bite, including the
      --  turn used by old diagonal homes. One body, no other hand tools.
      for Hand in Side loop
         declare
            package CF renames Castle.Figures;
            G : Genome := Random_Genome (Derive (4242, U64 (Side'Pos (Hand))));
            I : Positive;
            Turn : constant Float := (if Hand = Left then 0.7853982 else 0.0);
            Spot : constant Vec3 := P + (0.64, 0.0, 0.77);
            Bowl : constant Vec3 := P + (0.64 * Cos (Turn), 0.64 * Sin (Turn), 0.77);
            Slip, Lift : Float := 0.0;
            Dip : Float := Float'Last;
         begin
            CS.Clear;
            G.Hand := Hand;
            I := CS.Spawn_Driven (G, (Gatherer, False, False), P - (0.23, 0.0, 0.0), 1.5);
            CS.Turn_About (I, P, Turn);
            CS.Drive (I, P, CS.Sit_Eat, Spot, Bowl => True, Dining => True);
            CS.Update (0.0, Eye);
            CS.Submit;
            Check (Length (CS.Posed (I).Pelvis - P - (0.0, 0.0, 0.45)) < 0.002
                   and then abs CS.Posed (I).Heading < 0.001 and then Length (CS.Bowl_Rest (I) - Bowl) < 0.002,
                   Hand'Image & " paused load starts seated with the bowl on the table");
            for T in 1 .. 120 loop
               CS.Update (1.0 / 30.0, Eye);
               if T >= 50 then
                  CS.Submit;
                  declare
                     F : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (CF.Box_Count - 1).Bone_Index));
                     Grip : constant Vec3 := (Float (F.Ox), Float (F.Oy), Float (F.Oz));
                     Axis : constant Vec3 := (Float (F.Yx), Float (F.Yy), Float (F.Yz));
                     Scoop : constant Vec3 := Grip + Axis * Castle.Props.Spoon_Reach;
                     Wrist : constant Frame := CS.Frames_Of (I) ((if Hand = Left then Hand_L else Hand_R));
                  begin
                     Slip := Float'Max (Slip, Length (CS.Bowl_Rest (I) - Bowl));
                     Slip := Float'Max (Slip, Length (Grip - (Wrist.O - Wrist.Z * Px)));
                     Dip := Float'Min (Dip, Length (Scoop - Bowl - (0.0, 0.0, 1.9 * Px)));
                     Lift := Float'Max (Lift, Scoop.Z - Bowl.Z);
                  end;
               end if;
            end loop;
            Check (Slip < 0.002 and then Dip < 0.065 and then Lift > 0.20,
                   Hand'Image & " dining, grip and bowl drift " & Img (Slip, 3)
                   & " m, nearest scoop " & Img (Dip, 3) & " m, lift " & Img (Lift, 3) & " m");
         end;
      end loop;
      Check_Cups;
      Check_Beds;
   end Check_Building_Tools;

   procedure Check_Hive is separate;
   procedure Check_Hearth is separate;
   procedure Check_Sources is separate;

   procedure Check_Hands is
      package CS renames Castle.Serfs;
      package EQ renames Castle.Equipment;
      package HT renames Castle.Hand_Tools;
      use type EQ.Action;
      function Ground (Bx, By, Bz : Integer) return Boolean is
         pragma Unreferenced (Bx, By);
      begin
         return Bz < 40;
      end Ground;
      function Length (V : Vec3) return Float is (Sqrt (Dot (V, V)));
      P : constant Vec3 := (1222.0, 1050.0, 10.0);
      Eye : constant Vec3 := P + (1.0, 2.0, 3.0);
      Hand : constant array (Side) of Bone := [Hand_L, Hand_R];
      Hands : array (1 .. 24) of Side;
      Jobs : array (Hands'Range) of EQ.Hand_Work;

      --  Follow one bow and its arrows on a turned rack, in two hands
      --  and between workers. A repair leaves the arrows at the peg.
      procedure Check_Bows is
         package CF renames Castle.Figures;
         S : constant Float := Sqrt (0.5);
         Base : constant Frame := ((S, S, 0.0), (-S, S, 0.0), (0.0, 0.0, 1.0), P);
         Grip : constant Vec3 := P + Base.X * EQ.Rack_X (EQ.Bow) - Base.Y * EQ.Rack_Y + Base.Z * EQ.Rack_Z;
         Mouth : constant Vec3 := EQ.Quiver_At (Grip, Base.X);
         F : Frames := [others => (O => P, others => <>)];
         W : EQ.Hand_Work := (Which => EQ.Bow, Target => Grip, Quiver => Mouth, others => <>);
         Miss : Float := 0.0;
         First : array (Hands'Range) of Float;
         function Draw (J : Positive) return Float is
           (Dot (CS.Hand_At (J, (if Hands (J) = Left then Right else Left)) - CS.Hand_At (J, Hands (J)), Base.X));
         function At_Collar return Boolean is
            B : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (CF.Box_Count - 1).Bone_Index));
            Q : constant Vec3 := (Float (B.Ox), Float (B.Oy), Float (B.Oz) + Castle.Props.Quiver_Mouth_M);
         begin
            return Length (Q - Mouth) < 0.001;
         end At_Collar;
      begin
         F (Hand_R).O := Grip + Base.Z * Px;
         F (Hand_L).O := Mouth + Base.Z * Px;
         for T in 10 .. 11 loop
            W.Kind := EQ.Take_Tool;
            W.Progress := Float (T) / 20.0;
            CF.Begin_Frame;
            Castle.Props.Put_Tool_Rack (Base, [EQ.Bow => Boolean'Pos (not HT.Lifting (W)), others => 0]);
            HT.Show (F, 0.0, Left, W, EQ.Empty, False, False);
            Check (CF.Figure_Count = 3 and then At_Collar, "one quiver at the lift, tick" & T'Image);
         end loop;
         W.Kind := EQ.Service_Tool;
         CF.Begin_Frame;
         Castle.Props.Put_Tool_Rack (Base, [others => 0], Bows_In_Service => 1);
         Check (CF.Figure_Count = 2 and then At_Collar, "the quiver stays on its peg during a repair");
         HT.Show (F, 0.0, Right, W, EQ.Empty, False, False);
         Check (CF.Figure_Count = 3, "only the stave goes to the stockhand for repair");
         for Kind in EQ.Carry_Tool .. EQ.Receive_Tool loop
            W.Kind := Kind;
            CF.Begin_Frame;
            HT.Show (F, 0.0, Right, W, EQ.Empty, False, False);
            Check (CF.Figure_Count = (if Kind = EQ.Receive_Tool then 0 else 2), "bow and quiver " & Kind'Image);
         end loop;
         for Kind in EQ.Take_Tool .. EQ.Return_Tool loop
            W.Kind := Kind;
            W.Progress := (if Kind = EQ.Take_Tool then 0.55 else 1.0);
            CS.Clear;
            for J in Hands'Range loop
               declare
                  G : Genome := Random_Genome (Derive (4242, U64 (J)), Elder => J mod 5 = 0);
                  Feet : constant Vec3 := Grip - Base.Z * EQ.Rack_Z - Base.Y * (0.64 - EQ.Rack_Y);
                  I : Natural;
               begin
                  G.Hand := (if J mod 2 = 0 then Left else Right);
                  I := CS.Spawn_Driven (G, (Idle, J mod 4 < 2, False), Feet, 2.3561945);
                  CS.Drive (I, Feet, CS.Put_Down, Grip, Tools => (True, EQ.Empty, W));
               end;
            end loop;
            CS.Update (0.0, Eye);
            CS.Submit;
            for J in Hands'Range loop
               F := CS.Frames_Of (J);
               Miss := Float'Max (Miss, Length (F (Hand_R).O - F (Hand_R).Z * Px - Grip));
               Miss := Float'Max (Miss, Length (F (Hand_L).O - F (Hand_L).Z * Px - Mouth));
            end loop;
         end loop;
         Check (Miss < 0.04, "both hands at the bow and quiver, worst miss " & Img (Miss * 1000.0, 2) & " mm");

         --  A save in the middle of a shot, with no animation time.
         CS.Clear;
         for J in Hands'Range loop
            declare
               G : Genome := Random_Genome (Derive (4242, U64 (J)), Elder => J mod 5 = 0);
               I : Natural;
            begin
               G.Hand := (if J mod 2 = 0 then Left else Right);
               Hands (J) := G.Hand;
               I := CS.Spawn_Driven (G, (Hunter, J mod 4 < 2, False), P, 2.3561945);
               CS.Drive (I, P, CS.Aim, P + Base.X * 18.0,
                         Tools => (True, [EQ.Bow => True, others => False], EQ.At_Rest));
            end;
         end loop;
         CS.Update (0.0, Eye);
         CS.Submit;
         for J in Hands'Range loop
            declare
               Off : constant Side := (if Hands (J) = Left then Right else Left);
            begin
               First (J) := Draw (J);
               Check (CS.Posed (J).Grip (Off) > 0.99 and then First (J) > 0.30
                      and then abs (CS.Heading (J) - 0.78539816) < 0.001,
                      "paused hunter" & J'Image & " holds the bow upright toward the target");
            end;
         end loop;
         for K in 1 .. 15 loop
            CS.Update (1.0 / 30.0, Eye);
         end loop;
         Miss := 0.0;
         for J in Hands'Range loop
            Miss := Float'Max (Miss, abs (First (J) - Draw (J)));
         end loop;
         Check (Miss < 0.03, "draw after resuming within " & Img (Miss * 1000.0, 2) & " mm of paused draw");
      end Check_Bows;
   begin
      CS.Set_Ground_Source (Ground'Unrestricted_Access);
      declare
         package CF renames Castle.Figures;
         F : Frames := [others => (O => P, others => <>)];
         Pail : constant EQ.Kit := [EQ.Bucket => True, others => False];
         Empty_Boxes : Natural;
      begin
         CF.Begin_Frame;
         HT.Show (F, 0.0, Right, EQ.At_Rest, EQ.Empty, False, True);
         Check (CF.Figure_Count = 0, "a water load cannot invent a bucket");
         CF.Begin_Frame;
         HT.Show (F, 0.0, Right, EQ.At_Rest, Pail, False, False);
         Empty_Boxes := CF.Box_Count;
         Check (CF.Figure_Count = 1 and then Empty_Boxes > 1, "one empty pail starts the water trip");
         for Sd in Side loop
            F (Hand (Sd)).O := P + (0.4, 0.0, 0.9);
            for Full in Boolean loop
               CF.Begin_Frame;
               HT.Show (F, 0.0, Sd, EQ.At_Rest, Pail, False, Full);
               declare
                  B : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (0).Bone_Index));
                  Handle : CF.GPU_Box renames CF.Boxes (Empty_Boxes - 1);
                  Height : constant Float := Px * (Float (Handle.Lz) + 0.5 * Float (Handle.Sz));
                  Bail : constant Vec3 := (Float (B.Ox), Float (B.Oy), Float (B.Oz) + Height);
               begin
                  Check (CF.Figure_Count = 1 and then CF.Box_Count = Empty_Boxes + Boolean'Pos (Full)
                         and then Length (Bail - (F (Hand (Sd)).O - F (Hand (Sd)).Z * Px)) < 0.001,
                         Sd'Image & " palm on the same bail, full " & Full'Image);
               end;
            end loop;
            F (Hand (Sd)).O := P;
         end loop;
      end;
      Check_Bows;
      declare
         --  Continue from the actual reach. A fresh standing pose can
         --  hide the cook still crouching too low when the cloth closes.
         procedure Lift_Clear (Source : String) is
            Miss : Float := 0.0;
            Gap : Float := 1.0;
         begin
            for T in 0 .. 6 loop
               for J in Hands'Range loop
                  Jobs (J).Kind := EQ.Carry_Food;
                  Jobs (J).Progress := Float (T) / 6.0;
                  CS.Drive (J, P, CS.Stand, Jobs (J).Target, Tools => (True, EQ.Empty, Jobs (J)));
               end loop;
               CS.Update (1.0 / 30.0, Eye);
               CS.Submit;
               for J in Hands'Range loop
                  declare
                     F : constant Frames := CS.Frames_Of (J);
                     G : constant Frame := HT.In_Hand (F, CS.Heading (J), Hands (J), Jobs (J));
                  begin
                     if T = 0 then
                        Miss := Float'Max (Miss, Length (G.O - Jobs (J).Target));
                     elsif T >= 4 then
                        Gap := Float'Min (Gap, G.O.Z - EQ.Joint_Grip_M - P.Z - 0.68);
                     end if;
                  end;
               end loop;
            end loop;
            Check (Miss < 0.04 and then Gap > 0.0, Source & ", transfer miss " & Img (Miss * 1000.0, 2)
                   & " mm, clearance over tub " & Img (Gap * 1000.0, 2) & " mm");
         end Lift_Clear;

         procedure Try_Job (Kind : EQ.Action; Height : Float := 0.0) is
            Miss : Float := 0.0;
            Clipped : Natural := 0;
            Gap : Float := 1.0;
            Progress : Float;
         begin
            CS.Clear;
            for J in Hands'Range loop
               declare
                  G : Genome := Random_Genome (Derive (4242, U64 (J)), Elder => J mod 5 = 0);
                  A : constant Float := 0.7853982 * Float (J / 3);
                  Fw : constant Vec3 := (Cos (A), Sin (A), 0.0);
                  I : Natural;
               begin
                  G.Hand := (if J mod 2 = 0 then Left else Right);
                  Hands (J) := G.Hand;
                  I := CS.Spawn_Driven (G, (Idle, J mod 4 < 2, False), P, A);
                  Jobs (I) := (Kind => Kind,
                    Target => P + Fw * (case Kind is
                      when EQ.Stir_Pot | EQ.Tip_Food => 0.95, when EQ.Lift_Food => 0.52,
                      when EQ.Fit_Shelf => EQ.Shelf_Reach,
                      when EQ.Hang_Tool | EQ.Unhook_Tool => Sqrt (EQ.Shelf_Reach ** 2 + (EQ.Hook_Spacing * 0.5) ** 2),
                      when EQ.Give_Tool | EQ.Receive_Tool => 0.30, when others => 0.6)
                      + (0.0, 0.0, (case Kind is
                         when EQ.Stir_Pot | EQ.Tip_Food => 0.775, when EQ.Lift_Food => Height,
                         when EQ.Fill_Pouch => 0.43, when EQ.Scatter_Seed | EQ.Carry_Pouch => 0.0,
                         when EQ.Hang_Tool | EQ.Unhook_Tool | EQ.Fit_Shelf => EQ.Shelf_Height,
                         when EQ.Give_Tool | EQ.Receive_Tool => 1.0, when others => 0.88)),
                    Which => EQ.Ladle, Food => EQ.Red_Meat, Amount => 4, others => <>);
               end;
            end loop;
            for T in 0 .. 20 loop
               Progress := Float (T) / 20.0;
               for J in Hands'Range loop
                  Jobs (J).Progress := Progress;
                  CS.Drive (J, P, (case Kind is when EQ.Stir_Pot => CS.Stir, when EQ.Carry_Food | EQ.Carry_Tool | EQ.Carry_Pouch => CS.Walk,
                                   when EQ.Scatter_Seed => CS.Pick,
                                   when others => CS.Put_Down), Jobs (J).Target,
                            Tools => (True, EQ.Empty, Jobs (J)));
               end loop;
               CS.Update ((if T = 0 then 0.0 else 1.0 / 30.0), Eye);
               CS.Submit;
               for J in Hands'Range loop
                  declare
                     F : constant Frames := CS.Frames_Of (J);
                     R : constant Rig := CS.Rig_Of (J);
                     W : constant EQ.Hand_Work := Jobs (J);
                     G : constant Frame := HT.In_Hand (F, CS.Heading (J), Hands (J), W);
                     function Palm (Sd : Side) return Vec3 is (F (Hand (Sd)).O - F (Hand (Sd)).Z * Px);
                  begin
                     for Sd in Side loop
                        if In_Head (R, F, Palm (Sd)) > -0.3 then
                           Clipped := Clipped + 1;
                        end if;
                     end loop;
                     if Kind in EQ.Give_Tool | EQ.Receive_Tool then
                        --  Each head must stay on its side of the point
                        --  where both workers grasp the same tool.
                        declare
                           N : constant Vec3 := Normalize ((W.Target.X - P.X, W.Target.Y - P.Y, 0.0));
                           H : constant Frame := F (Head);
                        begin
                           for B of R.Boxes (1 .. R.Count) loop
                              if B.On = Head and then not B.Cutout then
                                 declare
                                    Furthest : constant Vec3 := B.Lo +
                                      ((if Dot (N, H.X) > 0.0 then B.Size.X else 0.0),
                                       (if Dot (N, H.Y) > 0.0 then B.Size.Y else 0.0),
                                       (if Dot (N, H.Z) > 0.0 then B.Size.Z else 0.0));
                                 begin
                                    Gap := Float'Min (Gap, Dot (N, W.Target - Place (H, Furthest)));
                                 end;
                              end if;
                           end loop;
                        end;
                     end if;
                     if Kind in EQ.Seed_Work then
                        declare
                           Dom : constant Side := Hands (J);
                           Off : constant Side := (if Dom = Left then Right else Left);
                           Reach : constant Vec3 := Palm (Dom) - G.O;
                        begin
                           Miss := Float'Max (Miss, abs (Length (Palm (Off) - G.O) - 0.105));
                           if Kind = EQ.Scatter_Seed and then T = 6 then
                              Miss := Float'Max (Miss, Length (Reach));
                           elsif Kind = EQ.Scatter_Seed and then T = 14 then
                              Gap := Float'Min (Gap, Dot (Reach, G.X) * (if Dom = Right then 1.0 else -1.0));
                           end if;
                        end;
                     elsif Kind = EQ.Stir_Pot then
                        Miss := Float'Max (Miss, Length (G.O - G.Z * Castle.Props.Ladle_Length - HT.Stir_Point (W)));
                     elsif Kind = EQ.Carry_Food or else (Kind = EQ.Tip_Food and then T <= 14) then
                        Miss := Float'Max (Miss, abs (Length (Palm (Left) - Palm (Right)) - 2.0 * HT.Width (W.Food)));
                     elsif Kind = EQ.Lift_Food and then T = 20 then
                        Miss := Float'Max (Miss, Length ((Palm (Left) + Palm (Right)) * 0.5 - W.Target));
                     elsif Kind = EQ.Fit_Shelf and then T in 11 | 15 then
                        declare
                           N : constant Vec3 := Normalize (W.Target - P - (0.0, 0.0, EQ.Shelf_Height));
                           Sd : constant Side := (if T = 11 then Hands (J) elsif Hands (J) = Left then Right else Left);
                           Peg : constant Vec3 := W.Target + (N.Y, -N.X, 0.0)
                             * (if Sd = Left then -0.5 * EQ.Hook_Spacing else 0.5 * EQ.Hook_Spacing);
                        begin
                           Miss := Float'Max (Miss, Length (Palm (Sd) - Peg));
                        end;
                     elsif Kind = EQ.Carry_Tool then
                        Miss := Float'Max (Miss, Length (G.O - Palm (Hands (J))));
                     elsif Kind = EQ.Service_Tool then
                        if T in 3 .. 17 then
                           Miss := Float'Max (Miss, Length (G.O - G.Z * (0.18 + 0.065 * Sin (12.0 * Ada.Numerics.Pi * Progress))
                             - Palm (if Hands (J) = Right then Left else Right)));
                        end if;
                        if T = 0 or else T = 20 then
                           Miss := Float'Max (Miss, Length (G.O - W.Target));
                        end if;
                     elsif (Kind in EQ.Take_Tool | EQ.Unhook_Tool and then T = 11)
                       or else (Kind in EQ.Return_Tool | EQ.Hang_Tool | EQ.Give_Tool | EQ.Receive_Tool and then T = 20)
                     then
                        Miss := Float'Max (Miss, Length (G.O - W.Target));
                     end if;
                  end;
               end loop;
            end loop;
            if Kind in EQ.Give_Tool | EQ.Receive_Tool then
               Check (Gap > 0.0, Kind'Image & " head clearance to meeting point " & Img (Gap * 1000.0, 2) & " mm");
            end if;
            if Kind = EQ.Scatter_Seed then
               Check (Gap > 0.30, "sweep out from pouch in both hands, least throw " & Img (Gap, 3) & " m");
            end if;
            Check (Clipped = 0 and then Miss < 0.04, Kind'Image
                   & (if Kind = EQ.Lift_Food then " at " & Img (Height, 3) & " m" else "")
                   & " both hands, 24 bodies, worst miss "
                   & Img (Miss * 1000.0, 2) & " mm, head contacts" & Clipped'Image);
         end Try_Job;
      begin
         for Kind in EQ.Seed_Work loop
            Try_Job (Kind);
         end loop;
         for Kind in EQ.Take_Tool .. EQ.Fit_Shelf loop
            if Kind = EQ.Lift_Food then
               Try_Job (Kind, 0.16);
               Try_Job (Kind, 0.23);
               Try_Job (Kind, EQ.Tub_Grip_M);
               Lift_Clear ("meat tub");
               Try_Job (Kind, EQ.Rail_Grip_M);
               Lift_Clear ("hanging rail");
               Try_Job (Kind, 0.80);
            else
               Try_Job (Kind);
            end if;
         end loop;
      end;
      CS.Clear;
      CS.Set_Ground_Source (null);
      Check_Sources;
      Check_Hive;
      Check_Hearth;
   end Check_Hands;

begin
   if Argument_Count = 1 and then Argument (1) in
     "--load-grip-only" | "--rail-only" | "--building-tools-only" | "--hands-only" | "--sources-only" | "--axe-only"
     | "--joints-only" | "--spade-only" | "--clearance-only" | "--turns-only" | "--cups-only" | "--riding-only" | "--hive-only"
     | "--sleep-only" | "--hearth-only"
   then
      if Argument (1) = "--riding-only" then
         Check_Riding;
      elsif Argument (1) = "--load-grip-only" then
         Check_Load_Grip;
         Check_Rail;
      elsif Argument (1) = "--rail-only" then
         Check_Rail;
      elsif Argument (1) = "--clearance-only" then
         Check_Clearance (Trace => True);
      elsif Argument (1) = "--turns-only" then
         Check_Turns;
      elsif Argument (1) = "--joints-only" then
         Check_Joints;
         Check_Turns;
      elsif Argument (1) = "--spade-only" then
         Check_Spade;
      elsif Argument (1) = "--axe-only" then
         Check_Axes;
      elsif Argument (1) = "--sources-only" then
         Check_Sources;
      elsif Argument (1) = "--cups-only" then
         Check_Cups;
      elsif Argument (1) = "--sleep-only" then
         Check_Beds;
      elsif Argument (1) = "--hearth-only" then
         Check_Hearth;
      elsif Argument (1) = "--hive-only" then
         Check_Hive;
      elsif Argument (1) = "--hands-only" then
         Check_Hands;
      else
         Check_Building_Tools;
      end if;
      if Failed > 0 then
         Set_Exit_Status (1);
      end if;
      return;
   end if;

   Put_Line ("generation:");
   declare
      Built, Most_Boxes, Overlaps, Outside, Rows_Used : Natural := 0;
      Lefties, Men, Women : Natural := 0;
      Men_H, Women_H : Float := 0.0;
      R : Rig;
   begin
      for I in 1 .. 3000 loop
         declare
            G : constant Genome := Random_Genome (Derive (7, U64 (I)), Child => I mod 10 = 0, Elder => I mod 10 = 1);
         begin
            for J in Job_Kind loop
               for W in Boolean loop
                  Build (G, (J, W, False), R, Skin_A.all);
                  Built := Built + 1;
                  Most_Boxes := Natural'Max (Most_Boxes, R.Count);
                  for K in 1 .. R.Count loop
                     declare
                        A : constant Box := R.Boxes (K);
                     begin
                        if A.U + 2 * (A.W + A.D) > Skin_W or else A.V + A.D + A.H > Skin_H then
                           Outside := Outside + 1;
                        end if;
                        Rows_Used := Natural'Max (Rows_Used, A.V + A.D + A.H);
                        for L in K + 1 .. R.Count loop
                           declare
                              B2 : constant Box := R.Boxes (L);
                           begin
                              if A.U < B2.U + 2 * (B2.W + B2.D) and then B2.U < A.U + 2 * (A.W + A.D)
                                and then A.V < B2.V + B2.D + B2.H and then B2.V < A.V + A.D + A.H
                              then
                                 Overlaps := Overlaps + 1;
                              end if;
                           end;
                        end loop;
                     end;
                  end loop;
               end loop;
            end loop;
            if I mod 10 > 1 then
               if G.Hand = Left then
                  Lefties := Lefties + 1;
               end if;
               if G.Sex = Male then
                  Men := Men + 1;
                  Men_H := Men_H + G.Height;
               else
                  Women := Women + 1;
                  Women_H := Women_H + G.Height;
               end if;
            end if;
         end;
      end loop;
      Check (Outside = 0 and then Overlaps = 0,
             Img (Built) & " serfs built (3000 people, every outfit in summer and winter): every net inside the skin,"
             & " none overlapping; at most" & Most_Boxes'Image & " boxes of" & Max_Boxes'Image
             & ", at most" & Rows_Used'Image & " of the skin's" & Skin_H'Image & " rows");
      Check (abs (Float (Lefties) / Float (Men + Women) - 0.1) < 0.025,
             "left-handed: " & Img (100.0 * Float (Lefties) / Float (Men + Women), 1) & " % (one in ten)");
      Check (abs (Men_H / Float (Men) - 1.72) < 0.02 and then abs (Women_H / Float (Women) - 1.61) < 0.02,
             "adult heights: men " & Img (Men_H / Float (Men), 2) & " m, women " & Img (Women_H / Float (Women), 2) & " m");
   end;
   --  more form (Castle.Bodies.More_Form, 2026-11-22), beside the serfs as they were (off: --no-form):
   --  of the body before the reference body (Reference_Body off, --no-reference-body)
   Reference_Body := False;
   declare
      R_New, R_Old : Rig;
      Built : Natural := 0;
      More_Least : Integer := Integer'Last;
      More_Most  : Integer := Integer'First;
      Same_Limbs, Head_Where, Shoulders_Lower : Boolean := True;
   begin
      for I in 1 .. 500 loop
         declare
            G : constant Genome := Random_Genome (Derive (7, U64 (I)), Child => I mod 10 = 0, Elder => I mod 10 = 1);
         begin
            for J in Job_Kind loop
               for W in Boolean loop
                  More_Form := True;
                  Build (G, (J, W, False), R_New, Skin_A.all);
                  More_Form := False;
                  Build (G, (J, W, False), R_Old, Skin_B.all);     --  (raises if its nets do not fit)
                  More_Form := True;
                  Built := Built + 1;
                  More_Least := Integer'Min (More_Least, R_New.Count - R_Old.Count);
                  More_Most := Integer'Max (More_Most, R_New.Count - R_Old.Count);
                  Same_Limbs := Same_Limbs and then R_New.Height = R_Old.Height and then R_New.Hip = R_Old.Hip
                    and then R_New.Thigh = R_Old.Thigh and then R_New.Shin = R_Old.Shin
                    and then R_New.Upper_Arm = R_Old.Upper_Arm and then R_New.Forearm = R_Old.Forearm
                    and then R_New.Hip_Half = R_Old.Hip_Half;
                  --  (the head's joint over the hips' is the chest's over the hips' and the head's over the chest's)
                  Head_Where := Head_Where
                    and then abs ((R_New.Joint (Chest).Z + R_New.Joint (Head).Z)
                                  - (R_Old.Joint (Chest).Z + R_Old.Joint (Head).Z)) < 1.0E-5;
                  Shoulders_Lower := Shoulders_Lower
                    and then R_New.Joint (Chest).Z = R_Old.Joint (Chest).Z          --  (the hips as they were)
                    and then abs (R_Old.Joint (Upper_Arm_L).Z - R_New.Joint (Upper_Arm_L).Z - Float (Neck_Px) * Px) < 1.0E-5;
               end loop;
            end loop;
         end;
      end loop;
      Check (More_Least = 2 and then More_Most = 3,
             "with more form a serf has two boxes more, or three (a neck, a nose; a cap of hair or a kerchief"
             & " unless it is bald): " & Img (Built) & " built both ways, the serfs as they were among them");
      Check (Same_Limbs and then Head_Where and then Shoulders_Lower,
             "as tall, its legs and its arms as long and its head where it was; its shoulders a pixel lower (its neck)");
   end;
   Reference_Body := True;

   --  The reference body (John, 2026-11-23: "the skeleton model is the refrence bone structure ... a
   --  small button nose is fine, but the nose you have is too long"), against the bought skeleton's
   --  own measures: its thighs' joints at 40 % (24.5 voxels of 61), its hands, hanging, ending at
   --  28 % (17.3: the middle of the thigh).  An adult is held within five points of each: a pixel and
   --  a half of the shortest adult (29 pixels).  Its head, a third of its height (20 voxels: 33 %),
   --  is a bit smaller here (John, 2026-11-24, with a chart of a face's proportions: "cut the head
   --  down a bit, make it a bit smaller"): every adult's under that third; every head 8 or 9 pixels
   --  tall and its face in thirds as on his chart; since his words of the same morning ("lower the nose a
   --  square", and "lower the top of the head a couple of blocks, make the head shorter") every head 7 or
   --  8 pixels tall, its crown a pixel lower, the nose's foot 2.5 pixels (five voxels) over the chin's
   --  bottom, and the hair's edge over the forehead, where there is a cap, 3.5 over the nose's foot.
   Put_Line ("the reference body:");
   declare
      R : Rig;
      Built : Natural := 0;
      Head_Lo, Leg_Lo, Hand_Lo : Float := 1.0;
      Head_Hi, Leg_Hi, Hand_Hi : Float := 0.0;
      Below_Knee : Natural := 0;           --  serfs of any age whose hands, hanging, end at the knee or under it
      Nose_Most : Float := 0.0;           --  how far the nose stands out of the face, body pixels
      Noses, No_Nose : Natural := 0;
      Rows_Off, Thirds_Off : Natural := 0;   --  heads not 8 or 9 pixels tall; faces not in thirds
      Rows_8, Rows_9 : Natural := 0;         --  adults' heads of 8 pixels and of 9
      Eared, Ears_Off : Natural := 0;        --  heads with two ears; heads with ears where none should be, or none
      Crowned, Crown_Off : Natural := 0;     --  hair or a kerchief narrowing over the crown; where it does not
      --  (Long_Forearm) the upper arm from the chest's top to the elbow against the forearm from the elbow to
      --  the wrist: as long, the upper arm a pixel longer, or otherwise; and as it was, how much longer
      Arm_Even, Arm_Up1, Arm_Off : Natural := 0;
      Was_Lo : Float := 99.0;
      Was_Hi : Float := -99.0;
      function Arm_Over (R : Rig) return Float is     --  body pixels the upper arm, seen, is longer
         Up_Seen : Float := 0.0;
      begin
         for K in 1 .. R.Count loop
            if R.Boxes (K).On = Upper_Arm_L and then Up_Seen = 0.0 then
               --  Measure to the elbow pivot. The hem beyond it is cloth.
               Up_Seen := R.Boxes (K).Lo.Z + R.Boxes (K).Size.Z + Float'Rounding (R.Upper_Arm / Px);
            end if;
         end loop;
         return Up_Seen - Float'Rounding (R.Forearm / Px);
      end Arm_Over;
      F : Frames;
   begin
      for I in 1 .. 500 loop
         declare
            G : constant Genome := Random_Genome (Derive (7, U64 (I)), Child => I mod 10 = 0, Elder => I mod 10 = 1);
         begin
            Castle.Bodies.Long_Forearm := False;
            Build (G, (Job_Kind'First, False, False), R, Skin_A.all);
            Was_Lo := Float'Min (Was_Lo, Arm_Over (R));
            Was_Hi := Float'Max (Was_Hi, Arm_Over (R));
            Castle.Bodies.Long_Forearm := True;
            for J in Job_Kind loop
               for W in Boolean loop
                  Build (G, (J, W, False), R, Skin_A.all);
                  Built := Built + 1;
                  if Arm_Over (R) = 0.0 then
                     Arm_Even := Arm_Even + 1;
                  elsif Arm_Over (R) = 1.0 then
                     Arm_Up1 := Arm_Up1 + 1;
                  else
                     Arm_Off := Arm_Off + 1;
                  end if;
                  --  the head's shape (Head_Shape): an ear a box half a pixel wide, a pixel deep and a pixel and
                  --  a half tall on each side where the hair leaves the sides bare; the cap of hair or kerchief
                  --  narrowing to its top
                  declare
                     Ears, Narrowing, Caps : Natural := 0;
                     Bare : constant Boolean :=
                       not W and then not G.Coif and then G.Hair_Style in Bald | Cropped | Short | Bun;
                  begin
                     for K in 1 .. R.Count loop
                        if R.Boxes (K).On = Head and then R.Boxes (K).Size = (0.5, 1.0, 1.5) then
                           Ears := Ears + 1;
                        end if;
                        if R.Boxes (K).On = Head and then R.Boxes (K).Taper < 0.0 and then not R.Boxes (K).Cutout then
                           Narrowing := Narrowing + 1;            --  (the hood narrows too: it is see-through at the face)
                        end if;
                     end loop;
                     Caps := (if (G.Hair_Style /= Bald or else G.Coif) and then not W then 1 else 0);   --  (in a hood: none)
                     if Ears = 2 and then Bare then
                        Eared := Eared + 1;
                     elsif Ears /= 0 or else Bare then
                        Ears_Off := Ears_Off + 1;
                     end if;
                     if Narrowing = Caps then
                        Crowned := Crowned + Caps;
                     else
                        Crown_Off := Crown_Off + 1;
                     end if;
                  end;
                  Solve (R, Standing (R, (0.0, 0.0, 0.0), 0.0), F);
                  if Place (F (Hand_L), (0.0, 0.0, -2.0)).Z <= R.Ankle + R.Shin + 0.001 then
                     Below_Knee := Below_Knee + 1;
                  end if;
                  declare
                     Head_Box : Natural := 0;
                     Nose_Box : Natural := 0;
                  begin
                     for K in 1 .. R.Count loop
                        if R.Boxes (K).On = Head and then Head_Box = 0 then
                           Head_Box := K;
                        elsif R.Boxes (K).On = Head and then R.Boxes (K).Size.X = 1.0 and then R.Boxes (K).Size.Z = 1.0
                          and then R.Boxes (K).Lo.Y > 0.0
                        then
                           Nose_Box := K;
                        end if;
                     end loop;
                     if R.Boxes (Head_Box).Size.Z /= 7.0 and then R.Boxes (Head_Box).Size.Z /= 8.0 then
                        Rows_Off := Rows_Off + 1;
                     end if;
                     declare
                        Foot : constant Float :=
                          (if Nose_Box = 0 then -1.0 else R.Boxes (Nose_Box).Lo.Z - R.Boxes (Head_Box).Lo.Z);
                        Cap  : Natural := 0;          --  the cap of hair or kerchief: narrowing, not see-through
                     begin
                        for K in 1 .. R.Count loop
                           if R.Boxes (K).On = Head and then R.Boxes (K).Taper < 0.0 and then not R.Boxes (K).Cutout then
                              Cap := K;
                           end if;
                        end loop;
                        if abs (Foot - 2.5) > 0.001
                          or else (Cap > 0 and then abs (R.Boxes (Cap).Lo.Z - R.Boxes (Head_Box).Lo.Z - Foot - 3.5) > 0.001)
                        then
                           Thirds_Off := Thirds_Off + 1;
                        end if;
                     end;
                     if G.Age >= 16.0 and then not W then
                        declare
                           Hb : constant Box := R.Boxes (Head_Box);
                        begin
                           if Hb.Size.Z = 7.0 then
                              Rows_8 := Rows_8 + 1;
                           elsif Hb.Size.Z = 8.0 then
                              Rows_9 := Rows_9 + 1;
                           end if;
                           Head_Lo := Float'Min (Head_Lo, Hb.Size.Z * Px / R.Height);
                           Head_Hi := Float'Max (Head_Hi, Hb.Size.Z * Px / R.Height);
                           Leg_Lo := Float'Min (Leg_Lo, R.Hip / R.Height);
                           Leg_Hi := Float'Max (Leg_Hi, R.Hip / R.Height);
                           declare
                              Low : constant Float := Place (F (Hand_L), (0.0, 0.0, -2.0)).Z / R.Height;   --  the hand's bottom
                           begin
                              Hand_Lo := Float'Min (Hand_Lo, Low);
                              Hand_Hi := Float'Max (Hand_Hi, Low);
                           end;
                           if Nose_Box > 0 then
                              Noses := Noses + 1;
                              Nose_Most := Float'Max (Nose_Most, R.Boxes (Nose_Box).Lo.Y + R.Boxes (Nose_Box).Size.Y
                                                                - (Hb.Lo.Y + Hb.Size.Y));
                           else
                              No_Nose := No_Nose + 1;
                           end if;
                        end;
                     end if;
                  end;
               end loop;
            end loop;
         end;
      end loop;
      Check (Head_Hi < 0.33,
             "adults' heads are " & Img (100.0 * Head_Lo, 1) & " to " & Img (100.0 * Head_Hi, 1)
             & " % of their height, under the skeleton's 33 % (a tall man's the least), of " & Img (Built) & " built");
      Check (Ears_Off = 0 and then Crown_Off = 0 and then Eared > 0 and then Crowned > 0,
             "the head's shape: two ears on every head whose sides the hair leaves bare (" & Img (Eared)
             & "), none under a kerchief, long hair or a hood; the hair or the kerchief narrowing over the crown on"
             & " every head that has one (" & Img (Crowned) & "): " & Img (Ears_Off) & " and " & Img (Crown_Off)
             & " otherwise");
      Check (Rows_Off = 0 and then Thirds_Off = 0,
             "every head 7 or 8 pixels tall (adults' " & Img (Rows_8) & " of 7 and " & Img (Rows_9)
             & " of 8), the nose's foot 2.5 pixels over the chin's bottom and the hair's edge 3.5 over it (the brows"
             & " and two voxels of forehead between) ("
             & Img (Rows_Off) & " heads and " & Img (Thirds_Off) & " faces otherwise)");
      --  (the skeleton's 40 %, held within five points but a point and a half more at the top: the head
      --  smaller than its third, the legs take their share of the rest, up to 46 % of a tall man)
      Check (Leg_Lo >= 0.40 - 0.05 and then Leg_Hi <= 0.40 + 0.065,
             "their hips' joints at " & Img (100.0 * Leg_Lo, 1) & " to " & Img (100.0 * Leg_Hi, 1)
             & " % of their height (the skeleton's 40 %; with its head smaller than the skeleton's third)");
      Check (Hand_Lo >= 0.28 - 0.05 and then Hand_Hi <= 0.28 + 0.05,
             "their hands, hanging, end at " & Img (100.0 * Hand_Lo, 1) & " to " & Img (100.0 * Hand_Hi, 1)
             & " % of their height (the skeleton's 28 %: the middle of the thigh)");
      Check (Below_Knee = 0, "no serf's hands, of any age, hang to its knees (" & Img (Below_Knee) & " do)");
      Check (Arm_Off = 0 and then Arm_Even > 0,
             "the forearm as long from the elbow to the wrist as the upper arm from the shoulder's top to the elbow: "
             & Img (Arm_Even) & " of " & Img (Built) & ", the upper arm a pixel longer in " & Img (Arm_Up1)
             & ", otherwise " & Img (Arm_Off) & " (as it was the upper arm " & Img (Integer (Was_Lo)) & " to "
             & Img (Integer (Was_Hi)) & " pixels longer)");
      Check (No_Nose = 0 and then Nose_Most <= 0.5001,
             "a button nose on every face, a pixel square and at most half a pixel (a voxel) out of it: "
             & Img (Nose_Most, 2) & " px (it was 0.8 px, a pixel and a half tall)");
   end;

   declare
      G  : constant Genome := Random_Genome (12345);
      R1, R2 : Rig;
   begin
      Build (G, (Forester, True, False), R1, Skin_A.all);
      Build (G, (Forester, True, False), R2, Skin_B.all);
      Check (R1 = R2 and then Skin_A.all = Skin_B.all, "the same genome builds the same serf, pixel for pixel");
   end;

   Put_Line ("symmetry:");
   declare
      Mirrors, Off : Natural := 0;
      Rolled_Seen : Natural := 0;
   begin
      for I in 1 .. 200 loop
         declare
            G : constant Genome := Random_Genome (Derive (11, U64 (I)));
            R : Rig;
         begin
            Build (G, (Idle, False, False), R, Skin_A.all);
            for K in 1 .. R.Count loop
               declare
                  A : constant Box := R.Boxes (K);
               begin
                  if A.On in Upper_Arm_L .. Hand_L | Thigh_L .. Foot_L then
                     for L in 1 .. R.Count loop
                        declare
                           B2 : constant Box := R.Boxes (L);
                        begin
                           if B2.On = Mirror (A.On) and then B2.Size = A.Size
                             and then abs (B2.Lo.X + A.Lo.X + A.Size.X) < 1.0E-5
                             and then B2.Lo.Y = A.Lo.Y and then B2.Lo.Z = A.Lo.Z
                           then
                              --  compare the skins face by face, one mirrored
                              declare
                                 Same : Boolean := True;
                                 Ua, Va, Wa, Ha, Ub, Vb, Wb, Hb : Natural;
                              begin
                                 for F in Face loop
                                    Face_Rect (A, F, Ua, Va, Wa, Ha);
                                    Face_Rect (B2, (case F is when Pos_X => Neg_X, when Neg_X => Pos_X, when others => F),
                                               Ub, Vb, Wb, Hb);
                                    for T in 0 .. Ha - 1 loop
                                       for S in 0 .. Wa - 1 loop
                                          if Skin_A (Va + T, Ua + S) /= Skin_A (Vb + T, Ub + Wb - 1 - S) then
                                             Same := False;
                                          end if;
                                       end loop;
                                    end loop;
                                 end loop;
                                 if Same then
                                    Mirrors := Mirrors + 1;
                                 elsif A.On = Forearm_L then
                                    Rolled_Seen := Rolled_Seen + 1;
                                 else
                                    Off := Off + 1;
                                 end if;
                              end;
                           end if;
                        end;
                     end loop;
                  end if;
               end;
            end loop;
         end;
      end loop;
      Check (Off = 0 and then Mirrors > 1000,
             Img (Mirrors) & " limb pairs are mirror images, box and skin; the only exceptions are"
             & Rolled_Seen'Image & " forearms with one sleeve pushed up (on purpose)");
      Check (Rolled_Seen > 10, "and those do happen");
   end;

   Put_Line ("standing:");
   declare
      Worst_H, Worst_Sole : Float := 0.0;
      Hands_Ok : Boolean := True;
   begin
      for I in 1 .. 500 loop
         declare
            G : constant Genome := Random_Genome (Derive (13, U64 (I)), Child => I mod 7 = 0);
            R : Rig;
            F : Frames;
            Top, Sole : Float := 0.0;
         begin
            Build (G, (Idle, False, False), R, Skin_A.all);
            Solve (R, Standing (R, (100.0, 200.0, 30.0), 0.7), F);
            Sole := 1.0E9;
            for K in 1 .. R.Count loop
               declare
                  A : constant Box := R.Boxes (K);
               begin
                  if A.On = Head and then Top = 0.0 then        --  (the head's own box is the first of the head's)
                     Top := Place (F (Head), (0.0, 0.0, A.Lo.Z + A.Size.Z)).Z;
                  end if;
                  if A.On in Foot_L | Foot_R then
                     Sole := Float'Min (Sole, Place (F (A.On), (0.0, 0.0, A.Lo.Z)).Z);
                  end if;
               end;
            end loop;
            Worst_H := Float'Max (Worst_H, abs ((Top - 30.0) - G.Height));
            Worst_Sole := Float'Max (Worst_Sole, abs (Sole - 30.0));
            if F (Hand_L).O.Z - 30.0 < R.Hip * 0.6 or else F (Hand_L).O.Z > F (Pelvis).O.Z + 0.2 then
               Hands_Ok := False;
            end if;
         end;
      end loop;
      Check (Worst_H <= 0.0251, "500 serfs stand as tall as their genomes say, within "
             & Img (Worst_H * 100.0, 1) & " cm (half a 5 cm pixel)");
      Check (Worst_Sole < 0.001, "with their soles on the ground (within " & Img (Worst_Sole * 1000.0, 1) & " mm)");
      Check (Hands_Ok, "and their hands hanging between the knee and the hip");
   end;

   Put_Line ("two-bone IK:");
   declare
      Mid, Tip : Vec3;
      Ok : Boolean;
      Worst : Float := 0.0;
      Bent_Right_Way : Boolean := True;
   begin
      for I in 1 .. 1000 loop
         declare
            T : constant Vec3 :=
              (Unit (Hash_2 (5, I, 1)) - 0.5, Unit (Hash_2 (5, I, 2)) - 0.5, -0.2 - 0.6 * Unit (Hash_2 (5, I, 3)));
            Pole : constant Vec3 := (0.0, 1.0, 0.0);
            D : Vec3;
         begin
            Two_Bone ((0.0, 0.0, 0.0), T, Pole, 0.4, 0.38, Mid, Tip, Ok);
            if Ok then
               D := Tip - T;
               Worst := Float'Max (Worst, Sqrt (Dot (D, D)));
               --  the middle joint sits toward the pole, off the root-tip line
               declare
                  J : constant Vec3 := Normalize (T);
                  Side_Off : constant Vec3 := Mid - J * Dot (Mid, J);
               begin
                  if Dot (Side_Off, Pole - J * Dot (Pole, J)) < -1.0E-4 then
                     Bent_Right_Way := False;
                  end if;
               end;
               D := Mid;
               if abs (Sqrt (Dot (D, D)) - 0.4) > 1.0E-3 or else abs (Sqrt (Dot (Tip - Mid, Tip - Mid)) - 0.38) > 1.0E-3 then
                  Bent_Right_Way := False;
               end if;
            end if;
         end;
      end loop;
      Check (Worst < 1.0E-4, "1000 reachable targets reached within " & Img (Worst * 1.0E6, 1) & " micrometres");
      Check (Bent_Right_Way, "with the bones their own lengths and the joint bent toward the pole");
      Two_Bone ((0.0, 0.0, 0.0), (0.0, 0.0, -2.0), (0.0, 1.0, 0.0), 0.4, 0.38, Mid, Tip, Ok);
      Check (not Ok and then abs (Tip.Z + 0.78) < 1.0E-3, "out of reach: straight toward it, " & Img (Tip.Z, 3));
   end;

   --  Walking on flat ground (nothing is loaded, so the ground is flat at
   --  the height given): six seconds at 30 frames a second, measured after
   --  the first two.
   Put_Line ("walking:");
   declare
      type Run_Result is record
         Max_Ahead, Max_Behind, Hip_Lo, Hip_Hi, Speed, Stride : Float := 0.0;
         Both_Up, Slides, Arm_Ok, Arm_N : Natural := 0;
      end record;

      function Run (Index : Positive; Fps : Float) return Run_Result is
         Res  : Run_Result;
         Dt   : constant Float := 1.0 / Fps;
         Prev : Pose;
         First_X : Float := 0.0;
         Landings : Natural := 0;
         Land_Sum : Float := 0.0;
         Last_Land : array (Side) of Float := [others => -1.0];
         Was_Up : array (Side) of Boolean := [others => False];
         R    : constant Rig := Castle.Serfs.Rig_Of (Index);
      begin
         Res.Hip_Lo := 1.0E9;
         Res.Hip_Hi := -1.0E9;
         Res.Max_Ahead := -1.0E9;
         Res.Max_Behind := 1.0E9;
         for F in 1 .. Natural (6.0 * Fps) loop
            Castle.Serfs.Update (Dt, (0.0, -20.0, 30.0));
            declare
               P  : constant Pose := Castle.Serfs.Posed (Index);
               Fw : constant Vec3 := (Cos (P.Heading), Sin (P.Heading), 0.0);
               Up : array (Side) of Boolean;
            begin
               for Sd in Side loop
                  Up (Sd) := P.Foot (Sd).Z > 10.0 + R.Ankle + 0.005;
               end loop;
               if Float (F) > 2.0 * Fps and then Float (F) < 5.0 * Fps then
                  if F = Natural (2.0 * Fps) + 1 then
                     First_X := P.Pelvis.X;
                  end if;
                  Res.Hip_Lo := Float'Min (Res.Hip_Lo, P.Pelvis.Z - 10.0);
                  Res.Hip_Hi := Float'Max (Res.Hip_Hi, P.Pelvis.Z - 10.0);
                  for Sd in Side loop
                     declare
                        Off : constant Float := Dot (P.Foot (Sd) - P.Pelvis, Fw);
                     begin
                        Res.Max_Ahead := Float'Max (Res.Max_Ahead, Off);
                        Res.Max_Behind := Float'Min (Res.Max_Behind, Off);
                     end;
                     --  a foot on the ground must stay where it is
                     if not Up (Sd) and then not Was_Up (Sd)
                       and then abs (P.Foot (Sd).X - Prev.Foot (Sd).X) + abs (P.Foot (Sd).Y - Prev.Foot (Sd).Y) > 0.002
                     then
                        Res.Slides := Res.Slides + 1;
                     end if;
                     if Was_Up (Sd) and then not Up (Sd) then
                        if Last_Land (Sd) >= 0.0 then
                           Land_Sum := Land_Sum + (P.Foot (Sd).X - Last_Land (Sd));
                           Landings := Landings + 1;
                        end if;
                        Last_Land (Sd) := P.Foot (Sd).X;
                     end if;
                  end loop;
                  if Up (Left) and then Up (Right) then
                     Res.Both_Up := Res.Both_Up + 1;
                  end if;
                  --  arms against the legs: the left arm forward when the right foot is
                  declare
                     Lead : constant Float := Dot (P.Foot (Right) - P.Foot (Left), Fw);
                  begin
                     if abs Lead > 0.15 then
                        Res.Arm_N := Res.Arm_N + 1;
                        if (Lead > 0.0) = (P.Swing (Left) > P.Swing (Right)) then
                           Res.Arm_Ok := Res.Arm_Ok + 1;
                        end if;
                     end if;
                  end;
                  Res.Speed := (P.Pelvis.X - First_X) / (Float (F) * Dt - 2.0);
               end if;
               for Sd in Side loop
                  Was_Up (Sd) := Up (Sd);
               end loop;
               Prev := P;
            end;
         end loop;
         Res.Stride := (if Landings > 0 then Land_Sum / Float (Landings) else 0.0);
         return Res;
      end Run;

      A, B : Run_Result;

      pragma Warnings (Off, "formal parameter * is not referenced");   --  the map is the same everywhere
      --  The walkers plan routes (Castle.Nav): a map of flat grass at 10 m
      --  everywhere, as the feet find it (no blocks loaded: Ground_At gives
      --  back the height it is asked about).
      procedure Flat_Column (Bx, By : Integer; C : out Castle.Water.Column; Known : out Boolean) is
      begin
         C := (N => 1, S => [1 => (Floor => 40, Ceil => Castle.Dims.Height_B, Water => 0), others => (0, 0, 0)],
               others => <>);
         Known := True;
      end Flat_Column;
      function Flat_Block (Bx, By, Bz : Integer) return Castle.Blocks.Material is
        (if Bz < 40 then Castle.Blocks.Grass else Castle.Blocks.Air);
      function Flat_Version (CX, CY : Integer) return Natural is (1);
   begin
      Castle.Nav.Set_Source (Flat_Column'Unrestricted_Access, Flat_Block'Unrestricted_Access,
                             Flat_Version'Unrestricted_Access);
      Castle.Serfs.Spawn_Walker ((0.0, 0.0, 10.0), (40.0, 0.0, 10.0), 777, Forester, False, 1.3);
      Castle.Serfs.Spawn_Walker ((0.0, 5.0, 10.0), (40.0, 5.0, 10.0), 777, Forester, False, 1.3);
      A := Run (1, 30.0);
      B := Run (2, 120.0);
      Check (A.Speed > 1.2 and then A.Speed < 1.4, "a walker keeps the pace it is given: " & Img (A.Speed, 2) & " m/s (1.3)");
      Check (A.Max_Ahead < 0.4 and then A.Max_Behind > -0.4,
             "feet stay within reach of the hips: " & Img (A.Max_Behind, 2) & " .. " & Img (A.Max_Ahead, 2) & " m");
      Check (A.Hip_Hi - A.Hip_Lo > 0.02 and then A.Hip_Hi - A.Hip_Lo < 0.09,
             "the pelvis bobs " & Img ((A.Hip_Hi - A.Hip_Lo) * 100.0, 1) & " cm a step");
      Check (A.Slides = 0, "no foot slides while it is down (" & Img (A.Slides) & " frames)");
      Check (A.Both_Up = 0, "one foot always on the ground: a walk, not a hop");
      Check (A.Arm_N > 0 and then Float (A.Arm_Ok) / Float (A.Arm_N) > 0.85,
             "the arms swing against the legs " & Img (100.0 * Float (A.Arm_Ok) / Float (Natural'Max (1, A.Arm_N)), 0)
             & " % of the time");
      Check (A.Stride > 0.5 and then abs (A.Stride - B.Stride) < 0.1 * A.Stride,
             "the same stride at 30 and 120 frames a second: " & Img (A.Stride, 2) & " and " & Img (B.Stride, 2) & " m");
   end;

   --  The poses as they were before the animations were gone over (2026-11-24): twelve serfs in a
   --  row at each of the twelve motions of that day, with nothing, with a load on the shoulder and
   --  with buckets, three seconds each, on the reference body and on the body before it; every bone's
   --  frame of every frame folded into one number, to the bit.  With every switch of that round off
   --  (Castle.Serfs.Clear_Of_Head and what follows it), the number is the one main gave on 2bf95c0,
   --  so that "as it was" is held by a check and not by a still.
   --  The bodies as they were (the same day): 600 genomes, every job, summer and winter, on the reference
   --  body and on the body before it, with every switch of that round off: each rig's measures, its boxes
   --  and every texel of its skin folded into one number, which must be main's (2bf95c0's code, counted on
   --  fb239df with this very fold): the forearm's box, how far it reaches into the upper arm and the rest
   --  as they were, to the bit.  (The voxel parts are made from the rig and the skin.)
   Put_Line ("the bodies as they were:");
   declare
      function Bits is new Ada.Unchecked_Conversion (Float, Unsigned_32);
      Was : constant array (Boolean) of U64 := [False => Bodies_Old_Body, True => Bodies_Reference_Body];
      R   : Rig;
      procedure F1 (H : in out U64; X : Float) is
      begin
         H := Mix (H xor U64 (Bits (X)));
      end F1;
      procedure FV (H : in out U64; V : Vec3) is
      begin
         F1 (H, V.X);
         F1 (H, V.Y);
         F1 (H, V.Z);
      end FV;
   begin
      Castle.Serfs.Set_As_It_Was (True);
      for Ref in Boolean loop
         declare
            H : U64 := 20261124;
         begin
            Reference_Body := Ref;
            for I in 1 .. 600 loop
               declare
                  G : constant Genome :=
                    Random_Genome (Derive (7, U64 (I)), Child => I mod 10 = 0, Elder => I mod 10 = 1);
               begin
                  --  Compare the exact six looks present in the 2026-11-24
                  --  baseline. Generation and voxel checks cover all looks.
                  for J in Idle .. Lord loop
                     for W in Boolean loop
                        Build (G, (J, W, False), R, Skin_A.all);
                        H := Mix (H xor U64 (R.Count));
                        for B in Bone loop
                           FV (H, R.Joint (B));
                        end loop;
                        F1 (H, R.Height);
                        F1 (H, R.Hip);
                        F1 (H, R.Ankle);
                        F1 (H, R.Hip_Half);
                        F1 (H, R.Thigh);
                        F1 (H, R.Shin);
                        F1 (H, R.Upper_Arm);
                        F1 (H, R.Forearm);
                        for K in 1 .. R.Count loop
                           H := Mix (H xor U64 (Bone'Pos (R.Boxes (K).On)));
                           FV (H, R.Boxes (K).Lo);
                           FV (H, R.Boxes (K).Size);
                           H := Mix (H xor U64 (R.Boxes (K).U * 1000 + R.Boxes (K).V));
                           F1 (H, R.Boxes (K).Round);
                           F1 (H, R.Boxes (K).Taper);
                           F1 (H, R.Boxes (K).Round_Ends);
                        end loop;
                        for Y in Skin_A'Range (1) loop
                           for X in Skin_A'Range (2) loop
                              H := Mix (H xor U64 (Skin_A (Y, X)));
                           end loop;
                        end loop;
                     end loop;
                  end loop;
               end;
            end loop;
            Check (H = Was (Ref),
                   (if Ref then "the reference body" else "the body before it") & ", every switch of 2026-11-24 off: "
                   & U64'Image (H) & " (main's:" & U64'Image (Was (Ref)) & ")");
         end;
      end loop;
      Reference_Body := True;
      Castle.Serfs.Set_As_It_Was (False);
   end;

   Put_Line ("the poses as they were:");
   declare
      function Bits is new Ada.Unchecked_Conversion (Float, Unsigned_32);
      Was : constant array (Boolean) of U64 := [False => Poses_Old_Body, True => Poses_Reference_Body];
      Fr  : Frames;
      procedure Fold (H : in out U64; V : Vec3) is
      begin
         H := Mix (H xor U64 (Bits (V.X)));
         H := Mix (H xor U64 (Bits (V.Y)));
         H := Mix (H xor U64 (Bits (V.Z)));
      end Fold;
   begin
      Castle.Serfs.Set_As_It_Was (True);
      for Ref in Boolean loop
         declare
            H : U64 := 20261124;
         begin
            Reference_Body := Ref;
            for Mp in 0 .. 11 loop
               for Carry in 0 .. 2 loop
                  declare
                     M : constant Castle.Serfs.Motion_Kind := Castle.Serfs.Motion_Kind'Val (Mp);
                  begin
                     Castle.Serfs.Clear;
                     Castle.Serfs.Spawn_Lineup (12, (0.0, 30.0, 10.0), 0.0, 4242, False);
                     for F in 1 .. 90 loop
                        for I in 1 .. Castle.Serfs.Count loop
                           Castle.Serfs.Drive (I, Castle.Serfs.Where (I), M, Work_Spot (I, M),
                                               Log => Carry = 1, Buckets => Carry = 2);
                        end loop;
                        Castle.Serfs.Update (1.0 / 30.0, (0.0, -20.0, 30.0));
                        for I in 1 .. Castle.Serfs.Count loop
                           Solve (Castle.Serfs.Rig_Of (I), Castle.Serfs.Posed (I), Fr);
                           for B in Bone loop
                              Fold (H, Fr (B).X);
                              Fold (H, Fr (B).Y);
                              Fold (H, Fr (B).Z);
                              Fold (H, Fr (B).O);
                           end loop;
                           Fold (H, Castle.Serfs.Log_Rest (I));
                           Fold (H, Castle.Serfs.Shoulders_Top (I));
                        end loop;
                     end loop;
                  end;
               end loop;
            end loop;
            Check (H = Was (Ref),
                   (if Ref then "the reference body" else "the body before it") & ", every switch of 2026-11-24 off: "
                   & U64'Image (H) & " (main's:" & U64'Image (Was (Ref)) & ")");
         end;
      end loop;
      Reference_Body := True;
      Castle.Serfs.Set_As_It_Was (False);
      Castle.Serfs.Clear;
   end;

   Check_Clearance;

   --  The low chop's axe turned with its edge in line with the swing (John, 2026-11-24, evening: "the
   --  edge of the axe needs to be in line with the swing, right now the serf is hitting the tree with
   --  the side of the axe"): sixty serfs chopping for three seconds, the axe as the game draws it
   --  (Castle.Serfs.Axe_Held), its head's way from one frame to the next, square to the haft, against
   --  its bit's way (+Y, the edge's): in the frames of the stroke (the head going faster than 2 m/s and
   --  nearer the trunk; not the swing back) the edge leads within 45 degrees; and with --no-axe-edge, as
   --  it was.
   Put_Line ("the axe's edge:");
   declare
      N_Row : constant := 60;
      Lead, Swing : array (Boolean) of Natural := [others => 0];
      Worst : array (Boolean) of Float := [others => 1.0];
      Fr : Frames;
      Prev : array (1 .. N_Row) of Vec3;
   begin
      for Edge in Boolean loop
         Castle.Serfs.Axe_Edge := Edge;
         Castle.Serfs.Clear;
         Castle.Serfs.Spawn_Lineup (N_Row, (0.0, 30.0, 10.0), 0.0, 4242, False);
         for F in 1 .. 90 loop
            for I in 1 .. Castle.Serfs.Count loop
               Castle.Serfs.Drive (I, Castle.Serfs.Where (I), Castle.Serfs.Chop, Work_Spot (I, Castle.Serfs.Chop));
            end loop;
            Castle.Serfs.Update (1.0 / 30.0, (0.0, -20.0, 30.0));
            for I in 1 .. Castle.Serfs.Count loop
               Solve (Castle.Serfs.Rig_Of (I), Castle.Serfs.Posed (I), Fr);
               declare
                  B    : constant Frame := Castle.Serfs.Axe_Held (I, Fr);
                  Head : constant Vec3 := B.O + B.Z * Castle.Props.Axe_Head_M;
               begin
                  if F > 30 then
                     declare
                        V  : constant Vec3 := Head - Prev (I);
                        Vp : constant Vec3 := V - B.Z * Dot (V, B.Z);
                        Lv : constant Float := Sqrt (Dot (Vp, Vp));
                     begin
                        if 30.0 * Sqrt (Dot (V, V)) > 2.0 and then Lv > 1.0E-6
                          and then Dot (V, Work_Spot (I, Castle.Serfs.Chop) - Head) > 0.0
                        then
                           Swing (Edge) := Swing (Edge) + 1;
                           declare
                              C : constant Float := Dot (B.Y, Vp) / Lv;
                           begin
                              if C >= Cos (Ada.Numerics.Pi / 4.0) then
                                 Lead (Edge) := Lead (Edge) + 1;
                              end if;
                              Worst (Edge) := Float'Min (Worst (Edge), C);
                           end;
                        end if;
                     end;
                  end if;
                  Prev (I) := Head;
               end;
            end loop;
         end loop;
      end loop;
      Castle.Serfs.Axe_Edge := True;
      Castle.Serfs.Clear;
      Check (Swing (True) > 0 and then Lead (True) = Swing (True),
             "chopping, the axe's edge leads its swing within 45 degrees in " & Img (Lead (True)) & " of "
             & Img (Swing (True)) & " frames of the stroke (the worst "
             & Img (Arccos (Float'Max (-1.0, Float'Min (1.0, Worst (True)))) * 180.0 / Ada.Numerics.Pi, 0)
             & " degrees off); as it was (--no-axe-edge) in " & Img (Lead (False)) & " of " & Img (Swing (False))
             & " (the worst " & Img (Arccos (Float'Max (-1.0, Float'Min (1.0, Worst (False)))) * 180.0 / Ada.Numerics.Pi, 0)
             & ")");
   end;

   --  A load on the shoulder (the same day): sixty serfs standing with a load on the off shoulder for
   --  three seconds, looking about as they do; every corner of every box of the head (unrounded: so
   --  never less than is drawn) that lies past the load's side toward the head, within its height
   --  over the shoulder, is counted, by the load's half width across the shoulder: a log 10 cm, a sheaf
   --  12.5, a sack 17.5, a ladder lying flat 23 as it was, on its edge a rail's 3.  Now, and as it was.
   Put_Line ("a load on the shoulder:");
   declare
      N_Row : constant := 60;
      type Load is (Log, Sheaf, Sack, Ladder);
      Half  : constant array (Load) of Float := [Castle.Props.Log_Half_M, Castle.Props.Sheaf_Half_M, 0.175, 0.03];
      Tall  : constant array (Load) of Float := [0.20, 0.25, 0.25, 0.46];   --  over where it rests
      type Count_Of is array (Load) of Natural;
      type Depth_Of is array (Load) of Float;
      procedure Row (Into : out Count_Of; Deepest : out Depth_Of; As_It_Was : Boolean) is
      begin
         Into := [others => 0];
         Deepest := [others => 0.0];
         for L in Load loop
            declare
               --  (as it was the ladder lay flat, 5 cm over the rest, its rails 23 cm either side)
               Hw : constant Float := (if As_It_Was and then L = Ladder then 0.23 else Half (L));
               Hit : array (1 .. N_Row) of Boolean := [others => False];
            begin
               Castle.Serfs.Clear;
               Castle.Serfs.Spawn_Lineup (N_Row, (0.0, 30.0, 10.0), 0.0, 4242, False);
               for F in 1 .. 90 loop
                  for I in 1 .. Castle.Serfs.Count loop
                     Castle.Serfs.Drive (I, Castle.Serfs.Where (I), Castle.Serfs.Stand,
                                         Work_Spot (I, Castle.Serfs.Stand), Log => True, Shoulder => True,
                                         Grip_Half => (if L in Log | Sheaf then Hw else 0.0));
                  end loop;
                  Castle.Serfs.Update (1.0 / 30.0, (0.0, -20.0, 30.0));
                  if F > 30 then
                     for I in 1 .. Castle.Serfs.Count loop
                        declare
                           R    : constant Rig := Castle.Serfs.Rig_Of (I);
                           Fr   : Frames;
                           Rest : constant Vec3 := Castle.Serfs.Log_Rest (I, Hw);
                        begin
                           Solve (R, Castle.Serfs.Posed (I), Fr);
                           declare
                              C   : constant Frame := Fr (Chest);
                              --  the off side: the way from the chest's middle to where the load rests
                              Sd  : constant Float := (if Dot (Rest - C.O, C.X) > 0.0 then 1.0 else -1.0);
                              Inner : constant Float := Sd * Dot (Rest - C.O, C.X) - Hw;   --  its side toward the head
                              Lo_Z  : constant Float := Rest.Z + (if As_It_Was and then L = Ladder then 0.05 else 0.0);
                           begin
                              for K in 1 .. R.Count loop
                                 if R.Boxes (K).On = Head and then not R.Boxes (K).Cutout then
                                    for Cx in 0 .. 1 loop
                                       for Cy in 0 .. 1 loop
                                          for Cz in 0 .. 1 loop
                                             declare
                                                B  : constant Box := R.Boxes (K);
                                                W  : constant Vec3 :=
                                                  Place (Fr (Head), (B.Lo.X + B.Size.X * Float (Cx), B.Lo.Y + B.Size.Y * Float (Cy),
                                                                     B.Lo.Z + B.Size.Z * Float (Cz)));
                                                Past : constant Float := (Sd * Dot (W - C.O, C.X) - Inner) / Px;
                                             begin
                                                if Past >= 0.25 and then W.Z > Lo_Z and then W.Z < Lo_Z + Tall (L) then
                                                   Hit (I) := True;
                                                   Deepest (L) := Float'Max (Deepest (L), Past);
                                                end if;
                                             end;
                                          end loop;
                                       end loop;
                                    end loop;
                                 end if;
                              end loop;
                           end;
                        end;
                     end loop;
                  end if;
               end loop;
               for I in Hit'Range loop
                  Into (L) := Into (L) + (if Hit (I) then 1 else 0);
               end loop;
            end;
         end loop;
         Castle.Serfs.Clear;
      end Row;
      Now_In, Was_In : Count_Of;
      Now_D, Was_D : Depth_Of;
      Worst : Natural := 0;
      Said_Now, Said_Was : Unbounded_String;
   begin
      Row (Now_In, Now_D, False);
      Castle.Serfs.Set_As_It_Was (True);
      Row (Was_In, Was_D, True);
      Castle.Serfs.Set_As_It_Was (False);
      for L in Load loop
         Worst := Natural'Max (Worst, Now_In (L));
         Append (Said_Now, " " & Ada.Characters.Handling.To_Lower (L'Image) & " " & Img (Now_In (L))
                 & (if Now_In (L) > 0 then " (" & Img (Now_D (L), 1) & " px)" else ""));
         Append (Said_Was, " " & Ada.Characters.Handling.To_Lower (L'Image) & " " & Img (Was_In (L))
                 & (if Was_In (L) > 0 then " (" & Img (Was_D (L), 1) & " px)" else ""));
      end loop;
      Put_Line ("  " & (if Worst = 0 then "ok    " else "MISS  ") & "of " & Img (Natural'(N_Row))
                & " serfs with a load on the shoulder, how many have the head in it (the farthest):"
                & To_String (Said_Now));
      Put_Line ("        main's (every switch of 2026-11-24 off):" & To_String (Said_Was));
      Check (Now_In (Log) + Now_In (Sheaf) = 0, "a supported log or sheaf stays clear of the head");
   end;

   Check_Riding;
   Check_Load_Grip;
   Check_Rail;
   Check_Building_Tools;
   Check_Hands;

   --  Voxel parts (docs/design/Voxel_people_brief.md, step 1: the parity).  Counted over 600
   --  genomes, every job, summer and winter: 7,200 looks.
   Put_Line ("voxel parts:");
   declare
      package BV renames Castle.Bodies.Voxels;
      package VM renames Castle.Voxel_Mesh;
      L1 : constant BV.Look_Access := new BV.Voxel_Look;
      L2 : constant BV.Look_Access := new BV.Voxel_Look;
      R  : Rig;
      type Tally is record
         N, Sum, Most : Natural := 0;
      end record;
      procedure Add (T : in out Tally; Q : Natural) is
      begin
         T.N := T.N + 1;
         T.Sum := T.Sum + Q;
         T.Most := Natural'Max (T.Most, Q);
      end Add;
      function Said (T : Tally) return String is
        (Img (2 * T.Sum / Natural'Max (1, T.N)) & " (the most " & Img (2 * T.Most) & ")");
      Every, Women, Men, Children, Summer, Winter_T, Boxes_T : Tally;
      By_Job : array (Job_Kind) of Tally;
      Same : Boolean := True;
      Colours_Most, Merged_Looks, Empty_Boxes, Empty_Looks : Natural := 0;
      Stray, Bare, Unlike : Natural := 0;
      Solid_Sum, Surface_Sum : Natural := 0;
      Half : VM.Part := (G => new VM.Grid, others => <>);
      Alt_N, Alt_Own, Alt_Any, Alt_Un, Alt_Half, Alt_Half_Any : Natural := 0;
      Drawn_Sum, Drawn_Most, Bytes_Most, Boxes_Most : Natural := 0;   --  what is drawn (merged whatever the colour)
      Old_Drawn_Most, Old_Bytes_Most, Old_N, Old_Drawn_Sum : Natural := 0;   --  the same, of the body as it was
      Build_Ms : Float := 0.0;                                                --  a look made for the game, ms
      Off_Face, Off_Area, Off_Byte : Natural := 0;   --  drawn quads not on an open face; looks short or over; bytes astray
   begin
      for I in 1 .. 600 loop
         declare
            G : constant Genome := Random_Genome (Derive (7, U64 (I)), Child => I mod 10 = 0, Elder => I mod 10 = 1);
         begin
            for J in Job_Kind loop
               for W in Boolean loop
                  Build (G, (J, W, False), R, Skin_A.all);
                  BV.Build (R, Skin_A.all, L1.all);
                  Add (Every, L1.N);
                  Add (Boxes_T, 54 * R.Count);          --  (a box is 108 triangles)
                  Drawn_Sum := Drawn_Sum + L1.Drawn_N;
                  Drawn_Most := Natural'Max (Drawn_Most, L1.Drawn_N);
                  Bytes_Most := Natural'Max (Bytes_Most, L1.Bytes_N);
                  Boxes_Most := Natural'Max (Boxes_Most, R.Count);
                  if G.Age < Working_Age then
                     Add (Children, L1.N);
                  elsif G.Sex = Female then
                     Add (Women, L1.N);
                  else
                     Add (Men, L1.N);
                  end if;
                  if W then
                     Add (Winter_T, L1.N);
                  else
                     Add (Summer, L1.N);
                  end if;
                  Add (By_Job (J), L1.N);
                  Colours_Most := Natural'Max (Colours_Most, L1.Colours);
                  Merged_Looks := Merged_Looks + (if L1.Merged > 0 then 1 else 0);
                  Empty_Boxes := Empty_Boxes + L1.Empty;
                  Empty_Looks := Empty_Looks + (if L1.Empty > 0 then 1 else 0);
                  Solid_Sum := Solid_Sum + L1.Solid;
                  Surface_Sum := Surface_Sum + L1.Surface;
                  if I <= 120 then        --  (what else it could be meshed as: counted, not built)
                     for B in Bone loop
                        declare
                           P : constant VM.Part := BV.Part_Of (B);
                           Bc, Ac, Un : Natural;
                        begin
                           VM.Quads_Of (P, Bc, Ac, Un);
                           Alt_Any := Alt_Any + Ac;
                           Alt_Un := Alt_Un + Un;
                           VM.Halve (P, Half);
                           VM.Quads_Of (Half, Bc, Ac, Un);
                           Alt_Half := Alt_Half + Bc;
                           Alt_Half_Any := Alt_Half_Any + Ac;
                        end;
                     end loop;
                     Alt_N := Alt_N + 1;
                     Alt_Own := Alt_Own + L1.N;
                  end if;
                  if I <= 40 then
                     --  the drawn quads (merged whatever the colour) lie on open faces, each face of
                     --  each quad, and cover as many faces as there are open, as the brief's quads do
                     declare
                        Open, Area_Drawn, Area_Brief : Natural := 0;
                     begin
                        for B in Bone loop
                           declare
                              P : constant VM.Part := BV.Part_Of (B);
                              function At_G (X, Y, Z : Integer) return Boolean is
                                (X in 0 .. P.Nx - 1 and then Y in 0 .. P.Ny - 1 and then Z in 0 .. P.Nz - 1
                                 and then P.G (X, Y, Z) /= 0);
                           begin
                              for X in 0 .. P.Nx - 1 loop
                                 for Y in 0 .. P.Ny - 1 loop
                                    for Z in 0 .. P.Nz - 1 loop
                                       if At_G (X, Y, Z) then
                                          Open := Open + Boolean'Pos (not At_G (X + 1, Y, Z)) + Boolean'Pos (not At_G (X - 1, Y, Z))
                                            + Boolean'Pos (not At_G (X, Y + 1, Z)) + Boolean'Pos (not At_G (X, Y - 1, Z))
                                            + Boolean'Pos (not At_G (X, Y, Z + 1)) + Boolean'Pos (not At_G (X, Y, Z - 1));
                                       end if;
                                    end loop;
                                 end loop;
                              end loop;
                              for K in 1 .. L1.Drawn_N loop
                                 declare
                                    Qx, Qy, Qz : VM.Coord;
                                    Qw, Qh : Positive;
                                    Qf : VM.Facing;
                                    Qc : VM.U8;
                                    Qb : Natural;
                                 begin
                                    VM.Unpack (L1.Drawn (K), Qx, Qy, Qz, Qw, Qh, Qf, Qc, Qb);
                                    if Qb = Bone'Pos (B) then
                                       Area_Drawn := Area_Drawn + Qw * Qh;
                                       for U in 0 .. Qw - 1 loop
                                          for V in 0 .. Qh - 1 loop
                                             declare

                                                Ax : constant Natural := VM.Facing'Pos (Qf) / 2;
                                                St : constant Integer := (if VM.Facing'Pos (Qf) mod 2 = 0 then 1 else -1);
                                                X : constant Integer := Qx + (if Ax = 0 then 0 else U);
                                                Y : constant Integer := Qy + (if Ax = 0 then U elsif Ax = 1 then 0 else V);
                                                Z : constant Integer := Qz + (if Ax = 2 then 0 else V);
                                                Nx : constant Integer := X + (if Ax = 0 then St else 0);
                                                Ny : constant Integer := Y + (if Ax = 1 then St else 0);
                                                Nz : constant Integer := Z + (if Ax = 2 then St else 0);
                                             begin
                                                if not At_G (X, Y, Z) or else At_G (Nx, Ny, Nz) or else Qc /= 0 then
                                                   Off_Face := Off_Face + 1;
                                                end if;
                                             end;
                                          end loop;
                                       end loop;
                                    end if;
                                 end;
                              end loop;
                              for K in 1 .. L1.N loop
                                 declare
                                    Qx, Qy, Qz : VM.Coord;
                                    Qw, Qh : Positive;
                                    Qf : VM.Facing;
                                    Qc : VM.U8;
                                    Qb : Natural;
                                 begin
                                    VM.Unpack (L1.Quads (K), Qx, Qy, Qz, Qw, Qh, Qf, Qc, Qb);
                                    if Qb = Bone'Pos (B) then
                                       Area_Brief := Area_Brief + Qw * Qh;
                                    end if;
                                 end;
                              end loop;
                              --  and the bytes are the grid, at the part's own offset
                              for X in 0 .. P.Nx - 1 loop
                                 for Y in 0 .. P.Ny - 1 loop
                                    for Z in 0 .. P.Nz - 1 loop
                                       if L1.Bytes (L1.Parts (B).Offset + X + P.Nx * (Y + P.Ny * Z)) /= P.G (X, Y, Z) then
                                          Off_Byte := Off_Byte + 1;
                                       end if;
                                    end loop;
                                 end loop;
                              end loop;
                           end;
                        end loop;
                        if Area_Drawn /= Open or else Area_Brief /= Open then
                           Off_Area := Off_Area + 1;
                        end if;
                     end;
                     --  the same again: the same quads and palette
                     BV.Build (R, Skin_A.all, L2.all);
                     Same := Same and then L1.N = L2.N and then L1.Colours = L2.Colours
                       and then (for all K in 1 .. L1.N => VM."=" (L1.Quads (K), L2.Quads (K)))
                       and then (for all K in 0 .. 255 => L1.Pal (K) = L2.Pal (K));
                     --  the parity: a voxel is solid if and only if its centre lies inside a box of
                     --  its bone (but where the skin is see-through); a ring of voxels round each part too
                     for B in Bone loop
                        declare
                           P : constant VM.Part := BV.Part_Of (B);
                        begin
                           for X in -1 .. P.Nx loop
                              for Y in -1 .. P.Ny loop
                                 for Z in -1 .. P.Nz loop
                                    declare
                                       C : constant Vec3 := ((Float (P.Ox + X) + 0.5) * 0.5, (Float (P.Oy + Y) + 0.5) * 0.5,
                                                             (Float (P.Oz + Z) + 0.5) * 0.5);
                                       In_Grid : constant Boolean :=
                                         X in 0 .. P.Nx - 1 and then Y in 0 .. P.Ny - 1 and then Z in 0 .. P.Nz - 1;
                                       Is_Solid : constant Boolean := In_Grid and then P.G (X, Y, Z) /= 0;
                                       Inside_One, Inside_Plain : Boolean := False;
                                    begin
                                       for K in 1 .. R.Count loop
                                          if R.Boxes (K).On = B and then BV.Outside (R.Boxes (K), C) <= 0.0 then
                                             Inside_One := True;
                                             Inside_Plain := Inside_Plain or else not R.Boxes (K).Cutout;
                                          end if;
                                       end loop;
                                       if Is_Solid and then not Inside_One then
                                          Stray := Stray + 1;
                                       elsif Inside_Plain and then not Is_Solid then
                                          Bare := Bare + 1;
                                       end if;
                                    end;
                                 end loop;
                              end loop;
                           end loop;
                        end;
                     end loop;
                  end if;
                  if I <= 200 and then J = Idle and then not W then
                     --  left and right: the same shape, mirrored (colours are the skin's, checked above)
                     for B in Bone loop
                        if not Is_Middle (B) and then Bone'Pos (B) < Bone'Pos (Mirror (B)) then
                           declare
                              P : constant VM.Part := BV.Part_Of (B);
                              Q : constant VM.Part := BV.Part_Of (Mirror (B));
                           begin
                              if P.Nx /= Q.Nx or else P.Ny /= Q.Ny or else P.Nz /= Q.Nz or else P.Oy /= Q.Oy
                                or else P.Oz /= Q.Oz or else P.Ox /= -(Q.Ox + Q.Nx)
                              then
                                 Unlike := Unlike + 1;
                              else
                                 for X in 0 .. P.Nx - 1 loop
                                    for Y in 0 .. P.Ny - 1 loop
                                       for Z in 0 .. P.Nz - 1 loop
                                          if (P.G (X, Y, Z) /= 0) /= (Q.G (Q.Nx - 1 - X, Y, Z) /= 0) then
                                             Unlike := Unlike + 1;
                                          end if;
                                       end loop;
                                    end loop;
                                 end loop;
                              end if;
                           end;
                        end if;
                     end loop;
                  end if;
               end loop;
            end loop;
         end;
      end loop;
      --  what a look costs the game to make (drawn quads only, Brief_Mesh off): the first 200
      declare
         use type Ada.Real_Time.Time;
         T0 : constant Ada.Real_Time.Time := Ada.Real_Time.Clock;
         Made : Natural := 0;
      begin
         for I in 1 .. 100 loop
            declare
               G : constant Genome := Random_Genome (Derive (7, U64 (I)), Child => I mod 10 = 0, Elder => I mod 10 = 1);
            begin
               for W in Boolean loop
                  Build (G, (Gatherer, W, False), R, Skin_A.all);
                  BV.Build (R, Skin_A.all, L1.all, Brief_Mesh => False);
                  Made := Made + 1;
               end loop;
            end;
         end loop;
         Build_Ms := Float (Ada.Real_Time.To_Duration (Ada.Real_Time.Clock - T0)) * 1000.0 / Float (Made);
      end;
      --  the body as it was (--no-reference-body), voxels drawn: what it needs room for
      Reference_Body := False;
      for I in 1 .. 300 loop
         declare
            G : constant Genome := Random_Genome (Derive (7, U64 (I)), Child => I mod 10 = 0, Elder => I mod 10 = 1);
         begin
            for J in Job_Kind loop
               for W in Boolean loop
                  Build (G, (J, W, False), R, Skin_A.all);
                  BV.Build (R, Skin_A.all, L1.all);
                  Old_N := Old_N + 1;
                  Old_Drawn_Sum := Old_Drawn_Sum + L1.Drawn_N;
                  Old_Drawn_Most := Natural'Max (Old_Drawn_Most, L1.Drawn_N);
                  Old_Bytes_Most := Natural'Max (Old_Bytes_Most, L1.Bytes_N);
               end loop;
            end loop;
         end;
      end loop;
      Reference_Body := True;
      Check (Same, "the same rig and skin give the same quads and palette");
      --  (the room a look has: twice the most of the reference body, and room for the body as it was)
      Check (2 * Drawn_Most <= BV.Max_Drawn and then 2 * Bytes_Most <= BV.Max_Bytes
               and then Old_Drawn_Most <= BV.Max_Drawn and then Old_Bytes_Most <= BV.Max_Bytes,
             "a look as drawn (its faces merged whatever their colour): " & Img (2 * Drawn_Sum / Every.N)
             & " triangles (the most " & Img (2 * Drawn_Most) & "), its parts' voxels at the most "
             & Img (Bytes_Most) & ", in room for" & BV.Max_Drawn'Image & " quads and" & BV.Max_Bytes'Image
             & " voxels; the body as it was " & Img (2 * Old_Drawn_Sum / Old_N) & " (the most " & Img (2 * Old_Drawn_Most)
             & "), at the most " & Img (Old_Bytes_Most) & " voxels, over " & Img (Old_N) & " looks; at the most "
             & Img (Boxes_Most) & " boxes a look");
      Put_Line ("        a look made as the game makes it (its drawn quads only): " & Img (Build_Ms, 2)
                & " ms, the body with its rig and skin included (200 looks; this build's own speed)");
      Check (Off_Face = 0 and then Off_Area = 0 and then Off_Byte = 0,
             "the drawn quads lie on open faces and cover them all, as the brief's do; each part's bytes are its grid ("
             & Img (Off_Face) & " faces astray, " & Img (Off_Area) & " looks short or over, " & Img (Off_Byte)
             & " bytes astray, over 480 looks)");
      Check (Stray = 0 and then Bare = 0,
             "a voxel is solid where its centre lies inside a box of its bone, and nowhere else (" & Img (Stray)
             & " outside every box, " & Img (Bare) & " inside one and air)");
      Check (Unlike = 0, "left and right parts are the same shape, mirrored (" & Img (Unlike) & " voxels or parts unlike)");
      --  (The brief's two first values, as measured on 2026-11-23, are not met: a skin's grain is a
      --  shade a texel, so a look has more colours than a palette holds and few faces merge.  They
      --  are printed, not failed on: which way to go is put to John (the voxel handoff, his calls).)
      Check (Colours_Most <= 255, "no palette past 255 entries");
      Put_Line ("  " & (if Merged_Looks = 0 then "ok    " else "MISS  ") & "a look's colours fit its palette without merging: "
                & Img (Merged_Looks) & " of " & Img (Every.N) & " looks had colours merged for room");
      Put_Line ("        boxes that took no voxel (thinner than one): " & Img (Empty_Boxes) & " in " & Img (Empty_Looks)
                & " of " & Img (Every.N) & " looks");
      Put_Line ("        voxels a look: " & Img (Solid_Sum / Every.N) & ", " & Img (Surface_Sum / Every.N) & " of them with a side open");
      Put_Line ("        triangles a look, as boxes: " & Said (Boxes_T));
      Put_Line ("        triangles a look, voxel parts: " & Said (Every) & "; women " & Said (Women) & ", men " & Said (Men)
                & ", children " & Said (Children));
      Put_Line ("        summer " & Said (Summer) & ", winter " & Said (Winter_T));
      Put_Line ("        counted over the first " & Img (Alt_N) & " looks, triangles a look: as built " & Img (2 * Alt_Own / Alt_N)
                & "; merged whatever the colour " & Img (2 * Alt_Any / Alt_N) & "; a quad an open side, nothing merged "
                & Img (2 * Alt_Un / Alt_N) & "; at half the fineness (5 cm) " & Img (2 * Alt_Half / Alt_N)
                & ", and merged whatever the colour " & Img (2 * Alt_Half_Any / Alt_N));
      for J in Job_Kind loop
         Put_Line ("        " & J'Image & " " & Said (By_Job (J)));
      end loop;
      Put_Line ("  " & (if 2 * Every.Sum / Every.N <= 2600 then "ok    " else "MISS  ")
                & "the brief's first limit, a mean of 2,600 triangles a serf merged by colour: " & Img (2 * Every.Sum / Every.N));
   end;

   --  one serf's voxels, to draw (tools outside the repository): --voxels FILE [N [JOB [winter]]]
   for A in 1 .. Argument_Count - 1 loop
      if Argument (A) = "--voxels" then
         declare
            package BV renames Castle.Bodies.Voxels;
            package VM renames Castle.Voxel_Mesh;
            N : constant Natural := (if A + 2 <= Argument_Count then Natural'Value (Argument (A + 2)) else 0);
            Jb : constant Job_Kind := (if A + 3 <= Argument_Count then Job_Kind'Value (Argument (A + 3)) else Idle);
            Wn : constant Boolean := A + 4 <= Argument_Count and then Argument (A + 4) = "winter";
            G : constant Genome := Random_Genome (Derive (21, U64 (N)));
            R : Rig;
            L : constant BV.Look_Access := new BV.Voxel_Look;
            F : File_Type;
            At_J : array (Bone) of Vec3;
         begin
            Build (G, (Jb, Wn, False), R, Skin_A.all);
            BV.Build (R, Skin_A.all, L.all);
            Create (F, Out_File, Argument (A + 1));
            Put_Line (F, "serf " & Describe (G, (Jb, Wn, False)) & "; height" & Integer'Image (Integer (R.Height * 1000.0))
                      & " mm; quads" & L.N'Image & "; boxes" & R.Count'Image);
            for B in Bone loop
               At_J (B) := (if B = Pelvis then R.Joint (B) else At_J (Parent (B)) + R.Joint (B));
               declare
                  P : constant VM.Part := BV.Part_Of (B);
               begin
                  Put_Line (F, "bone " & B'Image & Integer'Image (Integer (At_J (B).X * 1.0e5)) & Integer'Image (Integer (At_J (B).Y * 1.0e5))
                            & Integer'Image (Integer (At_J (B).Z * 1.0e5)));
                  for X in 0 .. P.Nx - 1 loop
                     for Y in 0 .. P.Ny - 1 loop
                        for Z in 0 .. P.Nz - 1 loop
                           if P.G (X, Y, Z) /= 0 then
                              Put_Line (F, "v" & Integer'Image (P.Ox + X) & Integer'Image (P.Oy + Y) & Integer'Image (P.Oz + Z)
                                        & Unsigned_32'Image (L.Pal (Natural (P.G (X, Y, Z))) and 16#FFFFFF#));
                           end if;
                        end loop;
                     end loop;
                  end loop;
               end;
            end loop;
            Close (F);
            Put_Line ("wrote " & Argument (A + 1) & ": " & Describe (G, (Jb, Wn, False)));
         end;
      end if;
   end loop;

   --  a sheet of skins to look at
   for A in 1 .. Argument_Count - 1 loop
      if Argument (A) = "--png" then
         declare
            Cols : constant := 6;
            Scale : constant := 3;
            Img_P : Castle.PNG.Image_Access :=
              new Castle.PNG.Image (0 .. 2 * Skin_H * Scale - 1, 0 .. Cols * Skin_W * Scale - 1);
            R : Rig;
            type Job_List is array (0 .. Cols * 2 - 1) of Job_Kind;
            Jobs : constant Job_List :=
              [Idle, Forester, Hunter, Gatherer, Porter, Lord, Idle, Forester, Hunter, Gatherer, Porter, Lord];
         begin
            for N in 0 .. Cols * 2 - 1 loop
               Build (Random_Genome (Derive (21, U64 (N)), Child => N = 6), (Jobs (N), N >= Cols, False), R, Skin_A.all);
               for Y in 0 .. Skin_H - 1 loop
                  for X in 0 .. Skin_W - 1 loop
                     declare
                        P : constant Unsigned_32 := Skin_A (Y, X);
                        A8 : constant Unsigned_32 := Shift_Right (P, 24);
                        C : constant Castle.PNG.RGB :=
                          (if A8 = 0 then (40, 36, 44)
                           else (Unsigned_8 (P and 255), Unsigned_8 (Shift_Right (P, 8) and 255),
                                 Unsigned_8 (Shift_Right (P, 16) and 255)));
                     begin
                        for Sy in 0 .. Scale - 1 loop
                           for Sx in 0 .. Scale - 1 loop
                              Img_P ((N / Cols) * Skin_H * Scale + Y * Scale + Sy,
                                     (N mod Cols) * Skin_W * Scale + X * Scale + Sx) := C;
                           end loop;
                        end loop;
                     end;
                  end loop;
               end loop;
            end loop;
            Castle.PNG.Write (Argument (A + 1), Img_P.all);
            Castle.PNG.Free (Img_P);
            Put_Line ("wrote " & Argument (A + 1));
         end;
      end if;
   end loop;

   --  Kept on the ground of its place (2026-12-12; Castle.Serfs.Kept_On_Ground; John: "Serfs in the air is a
   --  fault").  Made-up ground: a wall's top ten blocks over a floor, its edge along Y: block columns of X < 0
   --  stand to row 49 (their top at 12.50 m), those of X >= 0 to row 39 (10.00 m).  The colony has one over the
   --  first column of the floor at the wall's top's height, walking along the edge: its place of the walking
   --  map steps over the hole (two of its four columns are the wall's).
   Check_Turns;
   Put_Line ("kept on the ground of its place:");
   declare
      function Wall (Bx, By, Bz : Integer) return Boolean is (Bz <= (if Bx < 0 then 49 else 39));
      Top_M   : constant Float := 12.5;
      Floor_M : constant Float := 10.0;
      type Walked is record
         At_End  : Vec3 := (0.0, 0.0, 0.0);
         Lowest  : Float := Float'Last;       --  the lowest its ground was
         Out_Most : Float := Float'First;     --  the furthest out over the floor its root was (X)
      end record;
      --  four seconds along the edge, the colony's place for it at (X, ., Z)
      function Along (Kept : Boolean; X, Z : Float) return Walked is
         W : Walked;
      begin
         Castle.Serfs.Kept_On_Ground := Kept;
         Castle.Serfs.Clear;
         Castle.Serfs.Spawn_Lineup (1, (-0.375, 0.125, Top_M), 0.0, 4242, False);
         for F in 1 .. 120 loop
            Castle.Serfs.Drive (1, (X, 0.125 + 1.3 * Float (F) / 30.0, Z), Castle.Serfs.Walk, (X, 100.0, Z));
            Castle.Serfs.Update (1.0 / 30.0, (0.0, -20.0, 30.0));
            W.Lowest := Float'Min (W.Lowest, Castle.Serfs.Where (1).Z);
            W.Out_Most := Float'Max (W.Out_Most, Castle.Serfs.Where (1).X);
         end loop;
         W.At_End := Castle.Serfs.Where (1);
         return W;
      end Along;
      Was, Now, Down, Over : Walked;
   begin
      Castle.Serfs.Set_Ground_Source (Wall'Unrestricted_Access);
      Was  := Along (Kept => False, X => 0.06, Z => Top_M);      --  as before: down the hole
      Now  := Along (Kept => True, X => 0.06, Z => Top_M);       --  kept on the wall's top, beside the edge
      Down := Along (Kept => True, X => 0.60, Z => Floor_M);     --  the colony has it down on the floor: it goes down
      Over := Along (Kept => True, X => 2.00, Z => Top_M);       --  over nothing at all: its own ground, as before
      Castle.Serfs.Set_Ground_Source (null);
      Castle.Serfs.Kept_On_Ground := True;
      Castle.Serfs.Clear;
      Check (abs (Was.Lowest - Floor_M) < 0.001 and then Was.Out_Most > 0.0,
             "without the rule: one the colony has walking along a wall's edge, over the first column of the floor ten"
             & " blocks down, is drawn down on that floor (its ground as low as " & Img (Was.Lowest, 2) & " m, the wall's top "
             & Img (Top_M, 2) & ")");
      Check (abs (Now.Lowest - Top_M) < 0.001 and then Now.Out_Most < 0.0
             and then abs (Now.At_End.X - (-Castle.Serfs.Kept_Inset)) < 0.03 and then abs (Now.At_End.Z - Top_M) < 0.001,
             "with it: drawn on the wall's top all the way (its ground never under " & Img (Now.Lowest, 2)
             & " m), its root never over the floor (furthest " & Img (Now.Out_Most, 3) & " m), ending "
             & Img (-Now.At_End.X, 3) & " m in from the edge");
      Check (abs (Down.At_End.Z - Floor_M) < 0.001 and then abs (Over.Lowest - Floor_M) < 0.001,
             "and one the colony has down on the floor goes down to it (" & Img (Down.At_End.Z, 2)
             & " m), and one it has over nothing at all, two metres out at the wall's height, stands on its own"
             & " ground as before (" & Img (Over.Lowest, 2) & " m)");
   end;

   if Failed = 0 then
      Put_Line ("all checks passed");
   else
      Put_Line (Img (Failed) & " checks FAILED");
      Set_Exit_Status (1);
   end if;
end Serf_Check;
