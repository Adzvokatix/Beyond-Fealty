with Ada.Text_IO; use Ada.Text_IO;
with Interfaces;
with Castle.Angling_Geometry;
with Castle.Blocks; use Castle.Blocks;
with Castle.Bodies;
with Castle.Buildings;
with Castle.Chunks;
with Castle.Construction;
with Castle.Dims; use Castle.Dims;
with Castle.Edits;
with Castle.Fisher_Huts; use Castle.Fisher_Huts;
with Castle.Fisher_Huts.Worksites;
with Castle.Fishing_Banks.Lake_Shores;
with Castle.Jobs;
with Castle.Maps; use Castle.Maps;
with Castle.Math; use Castle.Math;
with Castle.Nav;
with Castle.Pallets;
with Castle.Piles;
with Castle.Poses;
with Castle.Text; use Castle.Text;
with Castle.Water;
with Castle.World_Blocks;
with Castle.Worldgen;

procedure Fisher_Hut_Check is
   package B renames Castle.Buildings;
   package LS renames Castle.Fishing_Banks.Lake_Shores;
   package Nav renames Castle.Nav;
   package Sites renames Castle.Fisher_Huts.Worksites;
   package WB renames Castle.World_Blocks;
   package Edits renames Castle.Edits;
   package Chunks renames Castle.Chunks;
   package Water renames Castle.Water;
   use type B.Stage, LS.Verdict, Nav.Outcome;
   use type Sites.Verdict;

   W : World;
   Work : constant Chunks.Stack_Work_Access := new Chunks.Stack_Work;
   Held : constant Nav.Region := Nav.Within_Stacks (223, 102, 8);
   Start : constant Vec3 := (1786.25, 820.25, 21.5);
   Stand_Off_B : constant := 3.5;      --  Colony.Stand_Off_B

   procedure Check (Ok : Boolean; Reason : String) is
   begin
      if not Ok then
         raise Program_Error with Reason;
      end if;
   end Check;

   function Mat (X, Y, Z : Integer) return Material is (WB.Block_At (X, Y, Z).Mat);

   procedure Keep (SX, SY : Integer) is
      Packed : Chunks.Chunk_Stack_Access := new Chunks.Chunk_Stack;
      Sum : Water.Summary_Access := new Water.Ground_Summary;
      Gen : Natural;
      Rim : Edits.Rim_Access;
   begin
      Chunks.Generate (W, SX, SY, Work.all);
      Edits.Apply (SX, SY, Work, Gen, Rim);
      Edits.Free (Rim);
      Water.Summarize (Work.all, Sum.all);
      Chunks.Pack (Work.all, Packed.all);
      WB.Keep (SX, SY, Packed, Gen, Sum);
   end Keep;

   procedure Edit (X, Y, Z : Integer; Piece : Block) is
   begin
      Edits.Set (X, Y, Z, Piece);
      WB.Note_Edit (X, Y);
      WB.Reground (X, Y, Z, Z);
   end Edit;

   function Show (P : Vec3) return String is
     ("(" & Img (P.X, 3) & "," & Img (P.Y, 3) & "," & Img (P.Z, 2) & ")");

   function Drawn (F : B.House; U, V : Float) return Vec3 is
      X, Y : Float;
   begin
      B.Fore_Turn (F, U, V, X, Y);
      return (Center_M (F.Fx) + (X * Float (F.Ux) + Y * Float (F.Vx)) * 0.25,
              Center_M (F.Fy) + (X * Float (F.Uy) + Y * Float (F.Vy)) * 0.25, Float (F.Pad) * 0.25);
   end Drawn;

   function Reached (R : Nav.Route; From, Goal : Vec3) return Boolean is
     (R.Result = Nav.Found and then R.N > 1 and then R.Pts (1).P = From and then R.Pts (R.N).P = Goal);

   procedure Access_Check (P : Plan; Stage : String) is
      V : constant Sites.Verdict := Sites.Access_To_Work (P, Held, Stand_Off_B);
   begin
      Check (V = Sites.Clear, "work access " & Stage & " " & V'Image);
      Put_Line ("Ladders " & Stage & " " & Show (Sites.Ladder_Foot (P, False, Stand_Off_B))
                & " " & Show (Sites.Ladder_Foot (P, True, Stand_Off_B)));
   end Access_Check;

   procedure Check_Pad (P : Plan) is
      F : B.House renames P.Frame;
      Box : constant B.Frame_Box := B.Drawn_Box (F, Float (B.Apron_B));
      Half : constant := LS.Lot_M * 0.5;
      Span : constant Float := (abs P.U.X + abs P.U.Y) * 0.125;
      Reserved, Prepared : Natural := 0;
   begin
      --  Count the reservation by world block centres, independently
      --  of the builder's frame and its axis-aligned bounding box.
      for U in -B.Lot_B .. F.W + B.Lot_B loop
         for V in -B.Lot_B .. F.D + B.Lot_B loop
            declare
               X : constant Float := Center_M (F.Fx + F.Ux * U + F.Vx * V);
               Y : constant Float := Center_M (F.Fy + F.Uy * U + F.Vy * V);
               Q : constant Vec3 := (X - P.Centre.X, Y - P.Centre.Y, 0.0);
               Edge : constant Float := Float'Max (abs Dot (Q, P.U), abs Dot (Q, P.V));
               Taken : constant Boolean := Sites.In_Pad (F, U, V);
            begin
               if Edge < Half then
                  Reserved := Reserved + 1;
               end if;
               Check (Taken = (Edge < LS.Hut_M * 0.5 + 0.25 * Float (B.Apron_B)), "wrong grading mask");
               if Taken then
                  Check (Edge + Span <= Half and then U in Box.U0 .. Box.U1 and then V in Box.V0 .. Box.V1,
                         "pad exceeds surveyed lot or builder's box");
                  Prepared := Prepared + 1;
               end if;
            end;
         end loop;
      end loop;
      Check (Reserved = (if F.Fitted then 760 else 784) and then Prepared = (if F.Fitted then 684 else 676),
             "pad count" & Prepared'Image & " of" & Reserved'Image);
      Check (Sites.Ladder_Foot (P, False, Stand_Off_B) = Drawn (F, 4.0, -Stand_Off_B)
             and then Sites.Ladder_Foot (P, True, Stand_Off_B) = Drawn (F, 4.0, 21.0 + Stand_Off_B),
             "ladder moved off the hovel's stance");
   end Check_Pad;

   procedure Check_Obstructions (P : Plan) is
      Front : constant Vec3 := Sites.Ladder_Foot (P, False, Stand_Off_B);
      Rear : constant Vec3 := Sites.Ladder_Foot (P, True, Stand_Off_B);
      function Cell_Start (M : Float) return Integer is (2 * Integer (Float'Floor (M / Nav.Cell_M)));
      function Test return Sites.Verdict is (Sites.Access_To_Work (P, Held, Stand_Off_B));
      procedure Change (Place : Vec3; M : Material; Expected : Sites.Verdict) is
         X : constant Integer := Cell_Start (Place.X);
         Y : constant Integer := Cell_Start (Place.Y);
         C : Water.Column;
         Known : Boolean;
      begin
         WB.Ground (X, Y, C, Known);
         Check (Known and then C.N > 0, "missing column");
         declare
            Z : constant Integer := C.S (1).Floor;
            Original : constant Block := WB.Block_At (X, Y, Z);
         begin
            Edit (X, Y, Z, (M, 0));
            Check (Test = Expected, "wrong verdict for " & M'Image & " at " & Show (Place));
            Edit (X, Y, Z, Original);
            Check (Test = Sites.Clear, "work access not restored");
         end;
      end Change;
   begin
      Check (Sites.Access_To_Work (P, Nav.Within_Stacks (1, 1, 1), Stand_Off_B) = Sites.Unheld, "unheld access");
      Change (P.Centre, Dirt, Sites.Clear);      --  cut by the builder
      Change (Rear, Dirt, Sites.Clear);          --  normal step up to the ladder
      Change (P.Landing, Log, Sites.Landing_Blocked);
      Change (Front, Castle.Blocks.Water, Sites.Front_Blocked);
      Change (Rear, Berry_Bush, Sites.Rear_Blocked);
      if not P.Frame.Fitted then
         --  A dry, level ladder cell inside a 75 cm lip. A worker can
         --  walk up the outer slope and step down but cannot get back.
         declare
            X : constant Integer := Cell_Start (Rear.X);
            Y : constant Integer := Cell_Start (Rear.Y);
            Z : constant Integer := P.Frame.Pad;
            Before : array (-4 .. 5, -4 .. 5, 0 .. 2) of Block;
            Frame : constant Nav.Footprint := (P.Centre, P.U, 3.0, 3.0);
            function Can_Walk (A, B : Vec3) return Boolean is
              (Reached (Nav.Plan (A, B, Budget => 512, Wade => 0, Within => Held, Refuse => True, Avoid => Frame), A, B));
         begin
            for I in -4 .. 5 loop
               for J in -4 .. 5 loop
                  for K in 0 .. 2 loop
                     Before (I, J, K) := WB.Block_At (X + I, Y + J, Z + K);
                     if (I not in 0 .. 1 or else J not in 0 .. 1)
                       and then (K = 0 or else (I in -2 .. 3 and then J in -2 .. 3))
                     then
                        Edit (X + I, Y + J, Z + K, (Dirt, 0));
                     end if;
                  end loop;
               end loop;
            end loop;
            Check (Can_Walk (P.Landing, Rear) and then not Can_Walk (Rear, P.Landing), "one-way exit fixture");
            Check (Test = Sites.Rear_Blocked, "would strand a roofer");
            for I in -4 .. 5 loop
               for J in -4 .. 5 loop
                  for K in 0 .. 2 loop
                     Edit (X + I, Y + J, Z + K, Before (I, J, K));
                  end loop;
               end loop;
            end loop;
            Check (Test = Sites.Clear, "exit not restored");
            Put_Line ("PASS dry rear stance with only an inward step refused");
         end;
      end if;
   end Check_Obstructions;

   procedure Deliveries (P : Plan; A : Bill) is
      package Piles renames Castle.Piles;
      use type Piles.Goods;
      Half : constant := LS.Hut_M * 0.5;
      Door : constant Vec3 := P.Centre - P.V * Half;
      Beds : constant array (Piles.Logs .. Piles.Sheaves) of Piles.Bed :=
        [for K in Piles.Logs .. Piles.Sheaves => Piles.By_Door (Door, P.U, P.V, Half, Half, K)];
      --  Stacks_Of includes 20 cm for the carrier's boots.
      Avoid : constant Nav.Footprints :=
        [for Bed of Beds => (Bed.Centre, P.V, Bed.Length * 0.5 + 0.20, Bed.Width * 0.5 + 0.20)];
      Straw_Load : constant := 6;

      function Reach (From, To : Vec3) return Boolean is
         R : constant Nav.Route :=
           Nav.Plan (From, To, Budget => 256, Within => Held, Wade => 0, Refuse => True, Obstacles => Avoid);
      begin
         return Reached (R, From, To) and then
           (for all K in 2 .. R.N => (for all Bed of Avoid => Nav.Clear_Of (R.Pts (K - 1).P, R.Pts (K).P, Bed)));
      end Reach;
   begin
      --  Even with the walls marked out, loads can be lowered from the
      --  inner ends of the actual stacks. The door stays open both ways.
      Nav.Set_Drawn ([1 => Walking (P)]);
      for Kind in Beds'Range loop
         for I in 1 .. (if Kind = Piles.Logs then A.Logs else (A.Sheaves - 1) / Straw_Load + 1) loop
            declare
               Piece : constant Castle.Poses.Frame := Piles.Place (Beds (Kind), Kind, I);
               Lift : constant Castle.Poses.Frame := (if Kind = Piles.Logs then Piece else Piles.Upright (Piece));
               Feet : constant Vec3 := Piles.Stand (Lift, P.Centre.Z, P.V * (-1.0), Castle.Bodies.Right);
            begin
               Check (Reach (P.Landing, Feet) and then Reach (Feet, P.Landing), "no stack access " & Kind'Image & I'Image);
            end;
         end loop;
      end loop;
      Nav.Set_Drawn ([]);
      Put_Line ("PASS both ways to stack ends for" & A.Logs'Image & " logs and"
                & Integer'Image ((A.Sheaves - 1) / Straw_Load + 1) & " straw loads");
   end Deliveries;

   procedure Build (P : Plan) is
      F : B.House renames P.Frame;
      Box : constant B.Frame_Box := B.Drawn_Box (F, Float (B.Apron_B));
      A : constant Bill := Schedule (P, 96, 64);
      Cost : Stage_Counts := [others => 0];
      Count : array (Material) of Natural := [others => 0];
      Cut, Fill, Clear, Press, Fork : Natural := 0;
      Last : B.Stage := B.Site;
      function X (U, V : Integer) return Integer is (F.Fx + F.Ux * U + F.Vx * V);
      function Y (U, V : Integer) return Integer is (F.Fy + F.Uy * U + F.Vy * V);
      function Piece (I, J, K : Integer) return Block is
        (if F.Fitted and then K >= F.Pad then Edits.Frame_At (I, J, K) else WB.Block_At (I, J, K));
      function Here (U, V, R : Integer) return Material is (Piece (X (U, V), Y (U, V), F.Pad + R).Mat);

      procedure Grade (I, J : Integer) is
         C : Water.Column;
         Known : Boolean;
      begin
         WB.Ground (I, J, C, Known);
         Check (Known and then C.N > 0 and then C.S (1).Water = 0, "wet foundation");
         declare
            From : constant Integer := C.S (1).Floor;
         begin
            Check (abs (From - F.Pad) <= 1, "seed site now needs retaining work");
            if Class_Of (Mat (I, J, From)) = Plant then
               Edit (I, J, From, (Air, 0));
               Clear := Clear + 1;
            end if;
            for K in F.Pad .. From - 1 loop
               Edit (I, J, K, (Air, 0));
               Cut := Cut + 1;
            end loop;
            for K in From .. F.Pad - 1 loop
               Edit (I, J, K, (Dirt, 0));
               Fill := Fill + 1;
            end loop;
         end;
      end Grade;

      --  One trip for each tool, with the work so far in place.
      procedure Work_At (Feet : Vec3) is
      begin
         Nav.Set_Drawn ([1 => Walking (P)]);
         Check (Reached (Nav.Plan (P.Inside, Feet, Budget => 256, Within => Held, Refuse => True),
                         P.Inside, Feet), "builder cannot reach work");
      end Work_At;

      procedure Put (Bx, By, Bz : Integer; M : Material; S : B.Stage; State : Natural) is
         U : constant Integer := (Bx - F.Fx) * F.Ux + (By - F.Fy) * F.Uy;
         V : constant Integer := (Bx - F.Fx) * F.Vx + (By - F.Fy) * F.Vy;
         Before : constant Block := Piece (Bx, By, Bz);
         After : constant Block := (M, Interfaces.Unsigned_8 (State));
      begin
         if M = Air then
            return;
         end if;
         Check (S in B.Floor .. B.Dress and then S >= Last, "work stages");
         Last := S;
         Cost (S) := Cost (S) + 1;
         if S = B.Dress then
            Check (Before.Mat = M and then State >= Dressed and then Before /= After, "roof dressing");
         else
            Count (M) := Count (M) + 1;
            if S = B.Floor then
               Check (Bz = F.Pad - 1 and then Before.Mat in Dirt .. Clay and then M = Footpath
                      and then B.Under_Drawn (F, Float (U), Float (V)), "unsupported floor");
            else
               Check (Before.Mat = Air and then Bz >= F.Pad and then Float (Bz + 1 - F.Pad) * 0.25 <= LS.Roof_M
                      and then U in -3 .. F.W + 2 and then V in -3 .. F.D + 2,
                      "overlap or overflow" & U'Image & V'Image & Bz'Image & " " & Before.Mat'Image & " " & M'Image);
            end if;
         end if;
         if F.Fitted and then S /= B.Floor then
            Edits.Set_Frame (Bx, By, Bz, After);
            Check (Mat (Bx, By, Bz) /= M, "turned timber changed terrain");
         else
            Edit (Bx, By, Bz, After);
         end if;
         Check (Piece (Bx, By, Bz) = After, "block lost");
         --  Real block centres in the turned work frame. A worker
         --  can press low daub and fork a higher roof row from inside.
         if V in F.D - 3 .. F.D - 1 and then U in 3 .. F.W - 4 then
            declare
               package C renames Castle.Construction;
               Face : constant Vec3 := Drawn (F, Float (U), Float (V));
               Aim : constant Vec3 := Face + (0.0, 0.0, Center_M (Bz) - Face.Z);
               Feet : constant Vec3 := Face - P.V * (if S = B.Walls then 0.81 else 1.0);
               Offset : constant Vec3 := Aim - Feet;
            begin
               if S = B.Walls and then M = Daub and then C.Can_Press (Dot (Offset, P.V) - C.Daub_Inset_M, Offset.Z) then
                  if Press = 0 then
                     Work_At (Feet);
                  end if;
                  Press := Press + 1;
               elsif S = B.Roof and then C.Fork_In_Range (Offset, P.V, P.U) then
                  if Fork = 0 then
                     Work_At (Feet);
                  end if;
                  Fork := Fork + 1;
               end if;
            end;
         end if;
      end Put;
      procedure Raise_Frame is new B.Blueprint (Put);
   begin
      for U in Box.U0 .. Box.U1 loop
         for V in Box.V0 .. Box.V1 loop
            if Sites.In_Pad (F, U, V) then
               Grade (X (U, V), Y (U, V));
            end if;
         end loop;
      end loop;
      Access_Check (P, "graded");
      Deliveries (P, A);
      Raise_Frame (F);
      Put_Line ("Pad cleared" & Clear'Image & " cut" & Cut'Image & " fill" & Fill'Image
                & ", floor" & A.Earth'Image & " timber" & A.Timber'Image
                & " daub" & A.Daub'Image & " thatch" & A.Thatch'Image & " dress" & A.Work (B.Dress)'Image
                & ", logs" & A.Logs'Image & " sheaves" & A.Sheaves'Image & ", press" & Press'Image & " fork" & Fork'Image);
      Check (A.Work = Cost and then A.Earth = Count (Footpath) and then A.Timber = Count (Log) + Count (Plank)
             and then A.Daub = Count (Daub) and then A.Thatch = Count (Thatch)
             and then A.Timber in (A.Logs - 1) * 96 + 1 .. A.Logs * 96
             and then A.Daub + A.Thatch in (A.Sheaves - 1) * 64 + 1 .. A.Sheaves * 64, "unfunded materials");
      Check (A.Logs = 5 and then A.Sheaves = 27 and then A.Timber = 453 and then A.Daub = 607
             and then A.Thatch = 1_060 and then A.Work (B.Dress) = 692
             and then A.Earth = (if F.Fitted then 423 else 404), "hut bill");
      Check (Press > 0 and then Fork > 0, "no working reach on rear wall or roof");
      declare
         Units : constant Bill := Schedule (P, 1, 1);
         Full : constant Bill := Schedule (P, A.Timber, A.Daub + A.Thatch);
      begin
         Check (Units.Logs = A.Timber and then Units.Sheaves = A.Daub + A.Thatch
                and then Full.Logs = 1 and then Full.Sheaves = 1, "wrong rounding or duplicate straw");
      end;
      for S in B.Floor .. B.Dress loop
         Check (Cost (S) > 0, "missing stage " & S'Image);
      end loop;
      for I in 9 .. 12 loop
         for K in 0 .. B.Door_H_B - 1 loop
            Check (Here (I, 0, K) = Air, "closed doorway");
         end loop;
         Check (Here (I, 0, B.Door_H_B) = Log, "missing lintel");
      end loop;
      for K in 0 .. B.Door_H_B - 1 loop
         Check (Here (8, 0, K) = Log and then Here (13, 0, K) = Log, "missing jamb");
      end loop;
      for I in 0 .. 1 loop
         for K in 5 .. 6 loop
            Check (Here (4 + I, 0, K) = Air and then Here (21, 16 + I, K) = Air, "blocked window");
         end loop;
         Check (Here (4 + I, 0, 4) = Log and then Here (21, 16 + I, 4) = Log, "missing sill");
         Check (Here (0, 10 + I, 10) = Log and then Here (21, 10 + I, 10) = Log, "missing king post");
      end loop;
   end Build;

   procedure Check_Fittings (P : Plan) is
      package Rods renames Castle.Angling_Geometry;
      Up : constant Vec3 := (0.0, 0.0, 1.0);
      Bed : constant Castle.Poses.Frame := Bed_Frame (P);
      Reach : constant Vec3 := Castle.Pallets.Reach (P.Bed_Stand, Bed);
      D : constant Nav.Drawn_House := Walking (P);
      A : constant Vec3 := P.Threshold - P.U * 0.75;
      B : constant Vec3 := P.Threshold + P.U * 0.75;
      Swing : constant Nav.Kept_Corners := [A, B, B + P.V * 1.05, A + P.V * 1.05];
      function Near (A, B : Vec3) return Boolean is (Dot (A - B, A - B) < 0.001 ** 2);
   begin
      Check (Near (Bed.O, P.Bed) and then Near (Bed.X, P.V * (-1.0))
             and then Near (Reach, P.Bed - P.V * 0.94), "cannot untie bed");
      Check (P.Rod.Z + Rods.Rod_M + 0.085 < P.Centre.Z + Float (P.Frame.Wall_H) * 0.25,
             "cannot lift rod under tie");
      for Which in Rods.Slot loop
         declare
            Base : constant Castle.Poses.Frame := Rod_Frame (P, Which);
         begin
            Check (Near (Rods.Rack_Grip (Base, Which), P.Rod + Up * Rods.Balance_M), "off binding");
            for Right in Boolean loop
               Check (Near (Rods.Rack_Feet (Base, Which, Right), Rod_Feet (P, Right)), "misplaced rod hand");
            end loop;
         end;
      end loop;
      for Item in Fitting loop
         Check (not Nav.Overlap (Footprint (P, Item), D.Door (1))
                and then not Nav.Overlap (Footprint (P, Item), Swing), "blocked door");
         for K in 1 .. D.Walls loop
            Check (not Nav.Overlap (Footprint (P, Item), D.Wall (K)), "fixture through wall");
         end loop;
         for J in Fitting loop
            Check (J = Item or else not Nav.Overlap (Footprint (P, Item), Footprint (P, J)), "overlap");
         end loop;
      end loop;
   end Check_Fittings;

   procedure Room (P : Plan; Installed : Fixtures; Flat : Boolean := False) is
      D : Nav.Drawn_House := Walking (P, Installed);
      type Places is array (Fitting) of Vec3;
      Stand : constant Places := [P.Bed_Stand, P.Rod_Stand, P.Rack_Stand, P.Hearth_Stand];
      procedure Go (From, Goal : Vec3; Cross : Boolean) is
         R : constant Nav.Route := Nav.Plan (From, Goal, Budget => 256, Wade => 0, Within => Held, Refuse => True);
         Passed : Boolean := False;
      begin
         Check (Reached (R, From, Goal), "no exact path " & Show (From) & " to " & Show (Goal)
                & " " & R.Result'Image & (if R.N = 0 then "" else " at " & Show (R.Pts (R.N).P)));
         for K in 2 .. R.N loop
            declare
               A : constant Vec3 := R.Pts (K - 1).P;
               B : constant Vec3 := R.Pts (K).P;
               V : constant Float := Dot (A - P.Threshold, P.V);
               W : constant Float := Dot (B - P.Threshold, P.V);
            begin
               for I in 1 .. D.Walls loop
                  declare
                     Q : Nav.Kept_Corners renames D.Wall (I);
                     Area : constant Nav.Footprint :=
                       ((Q (1) + Q (3)) * 0.5, P.U, Dot (Q (2) - Q (1), P.U) * 0.5,
                        Dot (Q (4) - Q (1), P.V) * 0.5);
                  begin
                     Check (Nav.Clear_Of (A, B, Area), "walk through wall or fitting");
                  end;
               end loop;
               if (V < 0.0) /= (W < 0.0) then
                  Check (abs Dot ((A + (B - A) * (V / (V - W))) - P.Threshold, P.U) < 0.38, "missed jamb");
                  Passed := True;
               end if;
            end;
         end loop;
         Check (Passed = Cross, "wrong threshold crossing");
      end Go;
   begin
      if Flat then
         D.Ground_Kept := False;
         D.Box := (P.Centre.X - 6.0, P.Centre.Y - 6.0, P.Centre.X + 6.0, P.Centre.Y + 6.0);
      end if;
      Nav.Set_Drawn ([1 => D]);
      Go (P.Landing, P.Inside, True);
      Go (P.Inside, P.Landing, True);
      Go (P.Inside, Rod_Feet (P, False), False);
      Go (Rod_Feet (P, False), P.Inside, False);
      for Item in Fitting loop
         Go (P.Inside, Stand (Item), False);
         Go (Stand (Item), P.Inside, False);
      end loop;
   end Room;

   procedure Blocked (P : Plan) is
      D : Nav.Drawn_House := Walking (P, [others => True]);
      function Missed (From, Goal : Vec3) return Boolean is
        (not Reached (Nav.Plan (From, Goal, Budget => 256, Within => Held, Refuse => True), From, Goal));
   begin
      Check (D.Walls = 9 and then D.Doors = 1, "fitting count");
      Nav.Set_Drawn ([1 => D]);
      Check (Missed (P.Inside, P.Bed) and then Missed (P.Inside, P.Hearth)
             and then Missed (P.Inside, P.Smoking_Rack)
             and then Missed (P.Inside, (P.Rod.X, P.Rod.Y, P.Centre.Z)), "walk onto fitting");
      D.Walls := D.Walls + 1;
      D.Wall (D.Walls) := D.Door (1);
      D.Doors := 0;
      Nav.Set_Drawn ([1 => D]);
      Check (Missed (P.Inside, P.Landing) and then Missed (P.Landing, P.Inside), "through sealed wall");
   end Blocked;

   procedure Visit (S : LS.Site) is
      P : constant Plan := Design (S);
      There, Back : Nav.Route;
      Result : LS.Verdict;
      Installed : Fixtures := [others => False];
   begin
      Put_Line ("Lot " & Show (P.Centre) & " way" & S.Way'Image & " door " & Show (P.Threshold));
      Check (Design (S) = P and then P.Landing = S.Landing and then Drawn (P.Frame, 10.5, 10.5) = P.Centre
             and then Drawn (P.Frame, 10.5, 0.0) = P.Threshold, "misaligned frame");
      Check_Pad (P);
      Access_Check (P, "vacant");
      Check_Obstructions (P);
      Build (P);
      Check_Fittings (P);
      Room (P, Installed);
      Access_Check (P, "built");
      for Item in Fitting loop
         Installed (Item) := True;
         Room (P, Installed);
      end loop;
      LS.Approach (W, S, Held, There, Back, Result, Built => True);
      Check (Result = LS.Suitable and then Reached (There, P.Landing, S.Stand.Feet)
             and then Reached (Back, S.Stand.Feet, P.Landing), "bank blocked");
      Put_Line ("Bank " & Show (P.Landing) & " to " & Show (S.Stand.Feet)
                & " out " & Img (There.Pts (There.N).D, 2) & " m home " & Img (Back.Pts (Back.N).D, 2) & " m");
      LS.Village_Access (W, S, Start, Held, There, Back, Result, Built => True);
      Check (Result = LS.Suitable and then Reached (There, Start, P.Landing)
             and then Reached (Back, P.Landing, Start), "village blocked");
      Put_Line ("Village out " & Img (There.Pts (There.N).D, 2) & " m home " & Img (Back.Pts (Back.N).D, 2) & " m");
      Blocked (P);
      Nav.Set_Drawn ([]);
   end Visit;

   procedure Headings is
      S : LS.Site;
      function Cell (Q : Float) return Float is (Float'Floor (Q * 2.0) * 0.5 + 0.25);
   begin
      S.Result := LS.Suitable;
      for I in 0 .. 1 loop
         for J in 0 .. 1 loop
            S.Centre := (1802.0 + Float (I) * 0.25, 798.0 + Float (J) * 0.25, 21.0);
            for H in Flow_Dir range 0 .. 7 loop
               S.Way := Natural (H);
               S.U := Normalize ((Float (Dir_DX (H)), Float (Dir_DY (H)), 0.0));
               S.V := (-S.U.Y, S.U.X, 0.0);
               S.Landing := S.Centre - S.V * 4.0;
               S.Landing := (Cell (S.Landing.X), Cell (S.Landing.Y), S.Landing.Z);
               declare
                  P : constant Plan := Design (S);
               begin
                  Check (Drawn (P.Frame, 10.5, 10.5) = P.Centre and then Drawn (P.Frame, 10.5, 0.0) = P.Threshold,
                         "turn moved the centre or door");
                  Check_Pad (P);
                  Check_Fittings (P);
                  Room (P, [others => True], Flat => True);
               end;
            end loop;
         end loop;
      end loop;
      Nav.Set_Drawn ([]);
      Put_Line ("PASS 32 fitted rotations and grid alignments, grade inside 676/784 or 684/760 reserved columns");
   end Headings;

   procedure Old_Pivots is
   begin
      for Camp in Boolean loop
         for T in -1 .. 1 loop
            declare
               F : B.House := B.Design (23, Lumber_Camp => Camp, With_Bay => Camp);
               Door : B.Opening renames F.Openings (1);
               U : constant Float := Float (Door.Offset) + Float (Door.Width - 1) * 0.5;
            begin
               F.Turn := T;
               F.Fitted := Camp and then T /= 0;
               Check (B.Pivot_U (F) = U and then B.Pivot_V (F) = 0.0, "old hovel pivot");
            end;
         end loop;
      end loop;
   end Old_Pivots;

   procedure Require_Survey is
      S : LS.Site;
   begin
      S.Result := LS.Running_Water;
      declare
         P : constant Plan := Design (S);
      begin
         raise Program_Error with "accepted a river at " & Show (P.Centre);
      end;
   exception
      when Constraint_Error => null;
   end Require_Survey;
begin
   Old_Pivots;
   Require_Survey;
   Castle.Jobs.Worker_Count := 3;
   Castle.Worldgen.Create (1, W, Report => False);
   Water.Set_Ground (WB.Ground'Access);
   Nav.Set_Source (WB.Ground'Access, Mat'Unrestricted_Access, WB.Ground_Version'Access, WB.Changes_Since'Access);
   for SX in 221 .. 227 loop
      for SY in 97 .. 104 loop
         Keep (SX, SY);
      end loop;
   end loop;
   Visit (LS.Survey (W, 1802.0, 798.0, 0, Held));
   Visit (LS.Survey (W, 1811.0, 800.0, 7, Held));
   Headings;
end Fisher_Hut_Check;
