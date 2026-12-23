with Castle.Construction;
separate (Colony_Check)
procedure Raze_Checks is
   package C renames Castle.Construction;
   use type C.Operation;

   --  A spare store ordered away before the frame starts. With no
   --  other wood in play, every block and every returned log is known.
   procedure Spare_Floor (Way : Way_Index) is
      package CB renames Castle.Buildings;
      use type CB.Stage;
      Logs : constant := 4;
      Boards : constant := Logs * Planks_Per_Log;
      Mid : constant Vec3 := (44.1, 42.3, Ground_M);
      Test : constant String := "spare store floor, way" & Way'Image;
      Places, First, Z, H, Added, N : Natural := 0;
      Points : array (1 .. Boards) of Vec3;
      Planned : array (0 .. W_B - 1, 0 .. W_B - 1) of Boolean := [others => [others => False]];
      Lay, Lift, Tried, Restored : Boolean := False;
      Sound, Bare, Edges : Boolean := True;

      procedure Note (Bx, By, Bz : Integer; M : Material; S : CB.Stage; State : Natural) is
         pragma Unreferenced (State);
      begin
         if S = CB.Floor and then M = Plank then
            Planned (Bx, By) := True;
            if N < Boards then
               N := N + 1;
               Points (N) := ((Float (Bx) + 0.5) * 0.25, (Float (By) + 0.5) * 0.25, Float (Bz + 1) * 0.25);
            end if;
         end if;
      end Note;
      procedure Draw is new CB.Blueprint (Note);

      function Surface (P : Vec3) return Material is (Get (B (P.X), B (P.Y), Ground_Row - 1));
      --  Leave the unbuilt part of the plan for future boards.
      function Swept (X, Y : Integer) return Boolean is (Planned (X, Y) or else Get (X, Y, Ground_Row - 1) = Footpath);
      procedure Observe (Undo : Boolean) is
         W : constant C.Stroke := Building_Work (3);
         S : constant Site_View := Site_Progress (H);
      begin
         if W.Kind not in C.Floor_Work or else W.Progress not in 0.01 .. 0.99 then
            return;
         end if;
         Sound := Sound and then Site_Of (3) = H and then Owned_Kit (3) (Castle.Equipment.Builders_Roll)
           and then Carried (3) = 0 and then not Aloft (3) and then W.Target.Z = Ground_M
           and then (for some K in Points'Range => Flat (W.Target, Points (K)) < 0.01
                       and then (if Undo then K <= S.Placed and then Surface (Points (K)) = Plank
                                 else K > S.Placed and then K <= S.Placed + S.Lying (Wood)
                                   and then Surface (Points (K)) /= Plank));
         if Undo then
            Lift := Lift or else (W.Kind = C.Lift_Board and then Flat (Where (3), W.Target) <= 1.25);
            if S.Placed < Boards and then not Tried then
               declare
                  Data : constant Bytes := Save;
                  Ok : Boolean;
               begin
                  Tried := True;
                  Load (Data, Ok);
                  Restored := Ok and then Save = Data and then Site_Progress (H).Placed = S.Placed
                    and then Site_Progress (H).Lying (Wood) = Boards - S.Placed
                    and then Building_Work (3).Kind = W.Kind and then Building_Work (3).Target = W.Target
                    and then (for all K in Points'Range =>
                                Surface (Points (K)) = (if K <= S.Placed then Plank else Footpath));
                  Check (Restored, Test & " reload keeps the paid prefix, stripped ground, loose wood and active stroke");
               end;
            end if;
         else
            Lay := Lay or else (W.Kind = C.Lay_Board and then Flat (Where (3), W.Target) <= 1.25);
         end if;
      end Observe;
   begin
      Set_Up (With_Stockpile => False, With_Bushes => False);
      Set_Box_Place (True);
      Set_Yard_Box (True);
      Set_Storehouse (True);
      Set_Store_Size (48, 32, 6);
      Set_Yard_Replace (True);
      Set_Yard_Turn (True);
      Set_Build_Drawn (True);
      Set_Carpenter (False);
      Set_Task_Tools (True);
      Set_Build_Help (True);
      Set_Work_Crews (True);
      Set_Floor_Boards (True);
      Run (1);
      Hours := 17.0 * 24.0 + 7.5;
      Run (2);
      Place_Box (Stockyard_Box, (13.0, 42.0, Ground_M), 0, Places);
      First := Stockyard;
      Build_Homes_Now;
      Place_Box (Stockyard_Box, Mid, Way, Places);
      Build_Paths_Now;
      Z := Spare_Stockyard;
      H := Store_Of (Z);
      if First = 0 or else H = 0 or else House_At (H).Yard_Turned /= (Way = 1) then
         Check (False, Test & " needs a working yard and the requested second bearing: " & Box_Refusal);
         return;
      end if;
      Draw (House_Design (H));
      Supply (Wood, Logs, Added);
      if N /= Boards or else Added /= Logs then
         Check (False, Test & " needs at least" & Boards'Image & " planned boards and room for four logs");
         return;
      end if;
      Set_Builder (3, True);
      for T in 1 .. 3_600 loop
         Run (1);
         Observe (False);
         exit when Site_Progress (H).Placed >= Boards;
      end loop;
      Check (Site_Progress (H).Placed = Boards
             and then Site_Progress (H).Lying (Wood) = 0 and then Stored (Wood) = 0
             and then (for all P of Points => P.Z = Ground_M and then Surface (P) = Plank),
             Test & " lays four logs as" & Boards'Image & " paid boards, placed" & Site_Progress (H).Placed'Image);
      Remove_Stockpile (Z);
      for T in 1 .. 3_600 loop
         Run (1);
         --  Drop_Emptied retires the zone on the next stock check.
         exit when House_Count = 1 and then Leaving_Stockyard = 0;
         if H <= House_Count and then House_At (H).Marked then
            Observe (True);
         end if;
      end loop;
      Check (Sound and then Lay and then Lift and then Restored,
             Test & " real targets" & Sound'Image & ", laying" & Lay'Image & ", lifting" & Lift'Image
             & ", reloaded" & Restored'Image);
      for P of Points loop
         Bare := Bare and then Surface (P) = Footpath and then Get (B (P.X), B (P.Y), Ground_Row) = Air;
         for Side in -1 .. 1 loop
            Edges := Edges and then Swept (B (P.X) + Side, B (P.Y)) and then Swept (B (P.X), B (P.Y) + Side);
         end loop;
      end loop;
      Check (House_Count = 1 and then Stockyard = First and then Spare_Stockyard = 0 and then Leaving_Stockyard = 0,
             Test & " kept yard" & Stockyard'Image & ", spare" & Spare_Stockyard'Image & ", leaving" & Leaving_Stockyard'Image);
      Check (Razed_Came_Back (Wood) = Logs / 2 and then Stored (Wood) = Logs / 2
             and then Razed_Came_Back (Straw) = 0 and then Bare and then Edges
             and then Count_In (B (Mid.X) - 60, B (Mid.Y) - 60, B (Mid.X) + 60, B (Mid.Y) + 60,
                                Ground_Row - 1, Ground_Row, Plank) = 0,
             Test & " ground restored" & Bare'Image & ", apron swept" & Edges'Image
             & ", logs back" & Razed_Came_Back (Wood)'Image & ", stored" & Stored (Wood)'Image);
      Check (Castle.Nav."=" (Castle.Nav.Plan (Points (1), Points (Boards)).Result, Castle.Nav.Found),
             Test & " walking route crosses the old floor");
   end Spare_Floor;

   --  The spare opens empty. Let a carpenter fit both stores, filling
   --  the first pair of water barrels so both have an upper barrel too.
   procedure Retire_Fittings is
      package CB renames Castle.Buildings;
      use type CB.Stage;
      First : constant := 2 * Shelf_Places + 8;
      Paid : constant := First + Water_Barrels;
      Pails : constant := Water_Barrels * Barrel_Pails;
      Old, Next_Yard, H, Added, Timber, Boards : Natural := 0;
      Keys, Layers : array (1 .. First) of Natural := [others => 0];
      Done, Pin : Natural := 0;
      Ordered, Credited : Boolean := True;
      Tried, Reloaded, Lifted : Boolean := False;

      procedure Note (Bx, By, Bz : Integer; M : Material; S : CB.Stage; State : Natural) is
         pragma Unreferenced (Bx, By, Bz, State);
      begin
         if M in Plank | Log and then S not in CB.Dress | CB.Smooth then
            Timber := Timber + 1;
            if S = CB.Floor then
               Boards := Boards + 1;
            end if;
         end if;
      end Note;
      procedure Draw is new CB.Blueprint (Note);

      function Height (V : Cell_View) return Natural is
        (Boolean'Pos (V.Made) + Boolean'Pos (V.Second));
      function Made (Z : Natural) return Natural is
         N : Natural := 0;
      begin
         for K in 1 .. Cell_Count loop
            if Zone_Of_Cell (K) = Z and then Cell_At (K).Fit in Shelf | Meat_Barrel | Water_Barrel then
               N := N + Height (Cell_At (K));
            end if;
         end loop;
         return N;
      end Made;
      function Fitted (Z, Wanted : Natural) return Boolean is
      begin
         for T in 1 .. 200 loop
            Run (30);
            if Made (Z) = Wanted then
               return True;
            end if;
         end loop;
         Check (False, "yard" & Z'Image & " needs" & Wanted'Image & " fittings, got" & Made (Z)'Image & ", " & Status (3));
         return False;
      end Fitted;

      procedure Observe is
         S : constant Site_View := Site_Progress (H);
         W : constant C.Stroke := Building_Work (3);
      begin
         if S.Placed > Boards then
            return;
         end if;
         for J in Keys'Range loop
            declare
               V : constant Cell_View := Cell_At (Keys (J));
               Left : constant Natural := Height (V);
            begin
               Ordered := Ordered and then V.Count = 0 and then V.Closed and then (not V.Second or else V.Made);
               if Left /= Layers (J) then
                  Ordered := Ordered and then S.Placed = Boards and then Left + 1 = Layers (J) and then Pin = J;
                  Pin := 0;
                  Layers (J) := Left;
                  Done := Done + 1;
               end if;
               if S.Placed = Boards and then W.Kind = C.Draw_Pin and then W.Progress in 0.01 .. 0.99
                 and then Left > 0 and then (Flat (W.Target, V.Centre) < 0.5
                                            or else (V.Fit = Shelf and then Flat (W.Target, V.Wall) < 0.5))
                 and then (if V.Second then W.Target.Z - V.Centre.Z in 1.10 .. 1.30
                           else W.Target.Z - V.Centre.Z in 0.55 .. 0.85)
               then
                  Pin := J;
               end if;
            end;
         end loop;
         Credited := Credited and then S.Lying (Wood) = Timber - S.Placed + Done * Planks_Per_Log;
         if S.Placed < Boards or else W.Kind = C.Lift_Board then
            Ordered := Ordered and then Done = Paid;
            Lifted := Lifted or else W.Kind = C.Lift_Board;
         elsif Done in 1 .. Paid - 1 and then Pin > 0 and then W.Kind = C.Draw_Pin and then not Tried then
            declare
               Data : constant Bytes := Save;
               Ok : Boolean;
            begin
               Tried := True;
               Load (Data, Ok);
               Reloaded := Ok and then Save = Data and then Made (Old) = Paid - Done
                 and then Site_Progress (H).Lying (Wood) = S.Lying (Wood)
                 and then Building_Work (3).Kind = W.Kind and then Building_Work (3).Target = W.Target;
               Check (Reloaded, "mid-pin reload keeps the next fitting, the remaining barrels and the recovered wood");
            end;
         end if;
      end Observe;
   begin
      Set_Up (With_Stockpile => False, With_Bushes => False);
      Set_Box_Place (True);
      Set_Yard_Box (True);
      Set_Storehouse (True);
      Set_Store_Size (48, 32, 6);
      Set_Yard_Replace (True);
      Set_Store_Stacks (True);
      Set_Task_Tools (True);
      Set_Build_Help (True);
      Set_Work_Crews (True);
      Set_Floor_Boards (True);
      Set_Water (False);
      Set_Stockman (False);
      Run (1);
      Hours := 17.0 * 24.0 + 7.5;
      Run (2);
      Place_Box (Stockyard_Box, (13.0, 42.0, Ground_M), 0, Added);
      Old := Stockyard;
      H := Storehouse;
      Build_Homes_Now;
      Place_Box (Stockyard_Box, (44.1, 42.3, Ground_M), 0, Added);
      Next_Yard := Spare_Stockyard;
      Build_Paths_Now;
      Build_Homes_Now;
      if H = 0 or else Next_Yard = 0 or else House_Count /= 2 then
         Check (False, "retiring the fittings needs a standing spare store: " & Box_Refusal);
         return;
      end if;
      Draw (House_Design (H));
      Name_Carpenter (3);
      Supply (Wood, Paid, Added);
      if not Fitted (Old, First) then
         return;
      end if;
      Supply (Water, Pails, Added);
      if not Fitted (Old, Paid) then
         return;
      end if;
      declare
         N : Natural := 0;
      begin
         for K in 1 .. Cell_Count loop
            if Zone_Of_Cell (K) = Old and then Cell_At (K).Fit in Shelf | Meat_Barrel | Water_Barrel then
               N := N + 1;
               if N <= First then
                  Keys (N) := K;
                  Layers (N) := Height (Cell_At (K));
               end if;
            end if;
         end loop;
         if N /= First or else Stored (Wood) /= 0 or else Added /= Pails then
            Check (False, "the first store needs 14 fitted cells, both water barrels stacked and no spare wood");
            return;
         end if;
      end;
      Remove_Stockpile (Old);
      Supply (Wood, First, Added);
      if not Fitted (Next_Yard, First) then
         return;
      end if;
      Set_Carpenter (False);
      Set_Builder (3, True);
      Set_Stockman (True);
      Name_Stockman (4);
      for T in 1 .. 12_000 loop
         Run (1);
         exit when House_Count < 2;
         --  Finish the transfer, then leave the returned logs in place
         --  for the count instead of sorting them onto the new racks.
         if Job_Of (4) /= Unassigned and then not Site_Progress (H).Built and then Stored (Water) = Pails then
            Set_Job (4, Unassigned);
         end if;
         Observe;
      end loop;
      Run (2);
      Check (Ordered and then Done = Paid and then Reloaded and then Lifted,
             "empty fittings pulled one at a time, upper barrel first, before the boards: removed" & Done'Image
             & ", ordered" & Ordered'Image & ", board lifted" & Lifted'Image);
      Check (Credited and then Razed_Came_Back (Wood) = (Timber / Planks_Per_Log + Paid) / 2
             and then Stored (Wood) = Razed_Came_Back (Wood),
             "each fitting adds one log to the salvage before halving, credited" & Credited'Image
             & ", logs back" & Razed_Came_Back (Wood)'Image & ", stored" & Stored (Wood)'Image);
      Check (House_Count = 1 and then Stockyard = Next_Yard and then Leaving_Stockyard = 0
             and then Made (Next_Yard) = First and then Stored (Water) = Pails,
             "the replacement keeps its own shelves, barrels and all the water");
   end Retire_Fittings;
begin
   --  ground taken out of the housing, and the mark (John: "Add away to delete parts of a zone, and if a
   --  structure exists, mark a structure for razing")
   Put_Line ("the next pass: housing taken out again, a hovel marked:");
   Set_Up (With_Bushes => True, With_Labour => True);
   declare
      use Castle.Views;
      Laid, Lots, Placed, Columns, Marked : Natural;
      Hz, Zones_Were, Blocks_Were, Lots_Were : Natural;
      Mid : Vec3;
   begin
      Lay_Path ((44.0, 20.0, Ground_M), (44.0, 58.0, Ground_M), Laid);
      Build_Paths_Now;
      Zone_Housing (44.6, 22.0, 55.0, 56.0, Lots);
      Hz := Zone_Count;
      Supply (Wood, 20, Placed);
      Supply (Straw, 40, Placed);
      Set_Job (3, Forester);
      Set_Job (2, Gatherer);
      for S in 1 .. 6_000 loop
         Run (1);
         exit when House_Count > 0 and then House_At (1).Phase = Framing;
      end loop;
      Mid := (House_At (1).Corner (1) + House_At (1).Corner (3)) * 0.5;
      Zones_Were := Zone_Count;
      Blocks_Were := Zone_At (Hz).Blocks;
      Lots_Were := Lot_Count;
      --  the far end of it, where no house is begun
      Unzone_Housing (44.0, 46.0, 60.0, 60.0, Columns, Marked);
      Check (House_Count = 1 and then Mid.Y < 40.0 and then Columns > 500 and then Marked = 0
             and then Zone_At (Hz).Blocks = Blocks_Were - Columns and then Zone_On (50.0, 50.0) = 0
             and then Zone_On (50.0, 43.0) = Hz and then Lot_Count < Lots_Were and then Zone_Count = Zones_Were
             and then not House_At (1).Marked,
             "the far end of a housing zone taken out:" & Columns'Image & " block columns are no zone's, and the lots still"
             & " to begin are laid out anew (" & Img (Lots_Were) & " before, " & Img (Lot_Count) & " after)");
      --  and the rest, the begun hovel's lot with it
      Unzone_Housing (40.0, 20.0, 60.0, 47.0, Columns, Marked);
      Check (Marked = 1 and then House_At (1).Marked and then Hovel_At (Mid.X, Mid.Y) = 1
             and then Zone_On (Mid.X, Mid.Y) = Hz and then Zone_At (Hz).Blocks >= 28 * 28 - 60
             and then Zone_At (Hz).Blocks <= 30 * 34 and then Lot_Count = 0
             and then Value_Of (House (1), "Marked") = "for razing",
             "the rest taken out with a hovel begun on it: the hovel is marked for razing and keeps its lot ("
             & Img (Zone_At (Hz).Blocks) & " block columns), and its sheet says so");
      declare
         Data : constant Bytes := Save;
         Ok   : Boolean;
      begin
         Load (Data, Ok);
         Check (Ok and then Save = Data and then House_At (1).Marked and then Zone_At (Hz).Blocks >= 28 * 28 - 60,
                "saved and loaded with a gatherer at its work: the same bytes, the mark kept");
      end;
      declare
         Placed_Was : constant Natural := House_At (1).Placed;
         Taking, Way : Boolean := False;
         function Says (I : Positive; Part : String) return Boolean is
           (Ada.Strings.Fixed.Index (Status (I), Part) > 0);
      begin
         Way := True;
         for S in 1 .. 20_000 loop
            Run (1);
            exit when House_Count = 0;
            Taking := Taking or else Says (3, "taking down a hovel");
            Way := Way and then Castle.Nav."=" (Castle.Nav.Plan (Where (3), Stake).Result, Castle.Nav.Found);
         end loop;
         Check (House_Count = 0 and then Razed = 1 and then Taking and then Way and then Placed_Was > 100
                and then Site_Of (3) = 0 and then Zone_At (Hz).Blocks = 0 and then Zone_On (Mid.X, Mid.Y) = 0
                and then Count_In (B (Mid.X) - 16, B (Mid.Y) - 16, B (Mid.X) + 16, B (Mid.Y) + 16, Ground_Row, Ground_Row + 24, Log) = 0
                and then Count_In (B (Mid.X) - 16, B (Mid.Y) - 16, B (Mid.X) + 16, B (Mid.Y) + 16, Ground_Row, Ground_Row + 24, Daub) = 0,
                "marked, with nobody its owner, it is taken down by its builder (" & Img (Placed_Was) & " blocks): no timber"
                & " or daub of it stands, the hovel is gone from the list, its lot from the zone, and "
                & Img (Razed_Came_Back (Wood)) & " logs and " & Img (Razed_Came_Back (Straw)) & " sheaves came back");
      end;
   end;
   --  the mark lifted half way down; one lived in is never marked
   Set_Up (With_Bushes => False, With_Labour => True);
   declare
      Laid, Lots, Placed, Columns, Marked : Natural;
      Low : Natural := Natural'Last;
   begin
      Lay_Path ((44.0, 20.0, Ground_M), (44.0, 58.0, Ground_M), Laid);
      Build_Paths_Now;
      Zone_Housing (44.6, 22.0, 55.0, 40.0, Lots);
      Supply (Wood, 20, Placed);
      Supply (Straw, 60, Placed);
      Set_Job (3, Forester);
      for S in 1 .. 30_000 loop
         Run (1);
         exit when House_Count > 0 and then House_At (1).Phase = Roofing;
      end loop;
      Mark_Hovel (1, True);
      for S in 1 .. 600 loop
         Run (1);
         Low := Natural'Min (Low, House_At (1).Placed);
         exit when House_At (1).Phase = Framing;
      end loop;
      Mark_Hovel (1, False);
      for S in 1 .. 30_000 loop
         Run (1);
         exit when House_At (1).Phase = Standing and then House_At (1).Owner > 0;
      end loop;
      Check (House_At (1).Phase = Standing and then House_At (1).Owner > 0 and then Razed = 0
             and then Low < House_At (1).Blocks / 2,
             "the mark lifted with the hovel half down (" & Img (Low) & " of " & Img (House_At (1).Blocks)
             & " blocks left): it is built up again from what lies there, and is somebody's");
      Mark_Hovel (1, True);
      Unzone_Housing (40.0, 18.0, 60.0, 60.0, Columns, Marked);
      Check (not House_At (1).Marked and then Unzone_Lived_In = 1
             and then House_At (1).Phase = Standing and then Zone_On (House_At (1).Bed.X, House_At (1).Bed.Y) > 0,
             "a hovel lived in is never marked, by the menu's order or by the box: it stands, and keeps its lot");
   end;
   --  the case his answer names: a hovel that stands and is nobody's (here its owner has died, and nobody
   --  is without a home to draw it), marked and taken down from its roof to nothing
   Set_Up (With_Bushes => False, With_Labour => True);
   Set_Task_Tools (True);
   Set_Site_Tools (True);
   Set_Build_Help (True);
   Set_Work_Crews (True);
   Set_Ladders (True);
   Set_Climbing (True);
   declare
      Laid, Lots, Placed : Natural;
      Mid : Vec3 := (0.0, 0.0, 0.0);
      Empty, Gone : Natural := 0;
      Blocks_Were : Natural := 0;
      Line_Said : Boolean := False;
      Same : Boolean := False;
      Roof, Panels, Frame, Moved, Climbed, High : Boolean := False;
      Equipped, Counted, Ladder_Clear : Boolean := True;
      First_Feet, First_Mark : Vec3 := (0.0, 0.0, 0.0);
      C1, C3 : Vec3 := (0.0, 0.0, 0.0);                  --  (its walls' corners: what is counted is over its own ground)
      function Left_Of (M : Material) return Natural is
        (Count_In (B (Float'Min (C1.X, C3.X)) - 1, B (Float'Min (C1.Y, C3.Y)) - 1, B (Float'Max (C1.X, C3.X)) + 1,
                   B (Float'Max (C1.Y, C3.Y)) + 1, Ground_Row, Ground_Row + 30, M));
   begin
      for I in 1 .. Members loop                          --  (two of the band left: as many as there will be hovels)
         if I not in 3 | 4 then
            Strike_Down (I);
         end if;
      end loop;
      Lay_Path ((44.0, 20.0, Ground_M), (44.0, 58.0, Ground_M), Laid);
      Build_Paths_Now;
      Zone_Housing (44.6, 22.0, 55.0, 56.0, Lots);
      Supply (Wood, 40, Placed);
      Supply (Straw, 120, Placed);
      Set_Job (3, Forester);
      Set_Job (4, Forester);
      for S in 1 .. 60_000 loop
         Run (1);
         exit when House_Count = 2 and then House_At (1).Phase = Standing and then House_At (2).Phase = Standing
           and then House_At (1).Owner > 0 and then House_At (2).Owner > 0;
      end loop;
      Empty := (if House_At (1).Owner = 4 then 1 else 2);       --  (the hovel of the one who dies)
      C1 := House_At (Empty).Corner (1);
      C3 := House_At (Empty).Corner (3);
      Mid := (C1 + C3) * 0.5;
      Blocks_Were := House_At (Empty).Blocks;
      Strike_Down (4);
      Run (120);
      Check (House_Count = 2 and then House_At (Empty).Phase = Standing and then House_At (Empty).Owner = 0
             and then Left_Of (Thatch) > 500,
             "a hovel stands and is nobody's: its owner dead, and nobody without a home to draw it");
      Mark_Hovel (Empty, True);
      Check (House_At (Empty).Marked and then House_At (Empty).Phase /= Standing and then House_At (Empty).Owner = 0
             and then House_At (Empty).Placed = Blocks_Were and then House_At (3 - Empty).Phase = Standing,
             "marked, it stands no longer as a home (every block of it still to come off), and the other is untouched");
      for S in 1 .. 60_000 loop
         Run (1);
         Line_Said := Line_Said or else Ada.Strings.Fixed.Index (Castle.Scenario.Housing_Line, "1 being taken down") > 0;
         Counted := Counted and then Ladders_Add_Up;
         if Site_Of (3) = Empty then
            declare
               W : constant C.Stroke := Building_Work (3);
            begin
               Climbed := Climbed or else (Ladder_Site (3) = Empty and then Climbing_To_Work (3));
               if W.Kind in C.Dismantling and then W.Progress > 0.0 then
                  Equipped := Equipped and then Owned_Kit (3) (Castle.Equipment.Builders_Roll)
                    and then not Owned_Kit (3) (Castle.Equipment.Shovel) and then Carried (3) = 0;
                  if W.Kind = C.Lift_Thatch then
                     if not Roof then
                        First_Feet := Where (3);
                        First_Mark := W.Target;
                     end if;
                     Roof := True;
                     High := High or else (Ladder_Site (3) = Empty and then Climb_Phase (3) = 1.0
                                           and then Shown_At (3).Z > Where (3).Z + 0.5);
                  elsif W.Kind in C.Lift_Panel | C.Draw_Pin | C.Haul_Timber then
                     --  Gable infill can come off from the ladder.
                     --  Its supporting wall comes off from the ground.
                     if W.Kind = C.Lift_Panel and then Ladder_Site (3) = 0 then
                        Panels := True;
                        Ladder_Clear := Ladder_Clear and then not Ladder_At (Empty).Standing;
                     end if;
                     Frame := Frame or else W.Kind in C.Draw_Pin | C.Haul_Timber;
                     Moved := Moved or else (Roof and then Flat (First_Feet, Where (3)) > 0.75
                                             and then Flat (First_Mark, W.Target) > 0.75);
                  end if;
               end if;
            end;
         end if;
         if S = 300 then
            declare
               Data : constant Bytes := Save;
               Ok   : Boolean;
            begin
               Load (Data, Ok);
               Same := Ok and then Save = Data;
               Gone := 0;
            end;
         end if;
         Gone := Natural'Max (Gone, Razed);
         exit when House_Count = 1;
      end loop;
      Check (Roof and then Panels and then Frame and then Moved and then Equipped,
             "the surviving builder changes station with a roll to strip thatch" & Roof'Image
             & ", panels" & Panels'Image & " and timber" & Frame'Image & ", moved" & Moved'Image
             & ", equipped" & Equipped'Image);
      Check (Panels and then Ladder_Clear, "the ladder is put away before work on the wall from the ground");
      Check (Climbed and then High and then Counted and then Ladder_Site (3) = 0,
             "the builder climbs" & Climbed'Image & ", strips thatch from the work rung" & High'Image
             & " and comes down, all ladders accounted for" & Counted'Image);
      Check (House_Count = 1 and then Gone = 1 and then House_At (1).Phase = Standing and then House_At (1).Owner = 3
             and then Left_Of (Thatch) = 0 and then Left_Of (Daub) = 0 and then Left_Of (Log) = 0
             and then Left_Of (Plank) = 0 and then Zone_On (Mid.X, Mid.Y) = 0 and then Site_Of (3) = 0,
             "it is taken down from its roof to nothing (" & Img (Blocks_Were) & " blocks): no thatch, daub, timber or"
             & " plank of it left, its lot out of the zone, the other hovel standing and its owner's; "
             & Img (Razed_Came_Back (Wood)) & " logs and " & Img (Razed_Came_Back (Straw)) & " sheaves came back");
      declare
         Data : constant Bytes := Save;
         Ok   : Boolean;
      begin
         Load (Data, Ok);
         Check (Same and then Ok and then Save = Data and then Line_Said,
                "saved half way down and after, each loads back to the same bytes; the log's housing line said"
                & " '1 being taken down' meanwhile");
      end;
   end;

   Spare_Floor (0);
   Spare_Floor (1);
   Retire_Fittings;

   --  the list renumbered: two hovels raised by two builders with ladders, the first marked and taken down
   Set_Up (With_Bushes => False, With_Labour => True);
   Set_Ladders (True);
   declare
      Laid, Lots, Placed : Natural;
      Second_Door : Vec3 := (0.0, 0.0, 0.0);
      B2 : Natural := 0;
      Ladders_Ok, Same : Boolean := True;
      Gone : Boolean := False;              --  (Razed is a measure a load begins again)
   begin
      Lay_Path ((44.0, 20.0, Ground_M), (44.0, 58.0, Ground_M), Laid);
      Build_Paths_Now;
      Zone_Housing (44.6, 22.0, 55.0, 56.0, Lots);
      Supply (Wood, 40, Placed);
      Supply (Straw, 120, Placed);
      Set_Job (3, Forester);
      Set_Job (4, Forester);
      for S in 1 .. 30_000 loop
         Run (1);
         exit when House_Count >= 2 and then House_At (1).Phase = Roofing and then House_At (2).Builder > 0
           and then House_At (2).Phase in Walling | Roofing;
      end loop;
      Second_Door := House_At (2).Door;
      B2 := House_At (2).Builder;
      Mark_Hovel (1, True);
      for S in 1 .. 30_000 loop
         Run (1);
         Ladders_Ok := Ladders_Ok and then Ladders_Add_Up;
         Gone := Gone or else Razed = 1;
         if S = 400 then
            declare
               Data : constant Bytes := Save;
               Ok   : Boolean;
            begin
               Load (Data, Ok);
               Same := Ok and then Save = Data;      --  (a hovel half down, its builder at it)
            end;
         end if;
         exit when Gone and then House_At (1).Phase = Standing;
      end loop;
      declare
         Data : constant Bytes := Save;
         Ok   : Boolean;
      begin
         Load (Data, Ok);
         Same := Same and then Ok and then Save = Data;
      end;
      Check (Gone and then B2 > 0 and then House_At (1).Phase = Standing
             and then Flat (House_At (1).Door, Second_Door) < 0.01 and then House_At (1).Owner > 0,
             "two hovels being raised and the first marked: it is taken down, and the second is the first in the list"
             & " now, raised to standing by its own builder and somebody's");
      Check (Ladders_Ok and then Same,
             "the ladders add up all the while (" & Img (Ladders_Made) & " made), and a save half way down and one"
             & " after load back to the same bytes");
   end;

   Set_Up (With_Bushes => False, With_Labour => True);
   declare
      Laid, Lots, Placed, Columns, Marked : Natural;
   begin
      --  the strip by the path taken out under a hovel just begun: its front yard and its door's way
      Lay_Path ((44.0, 20.0, Ground_M), (44.0, 58.0, Ground_M), Laid);
      Build_Paths_Now;
      Zone_Housing (44.6, 22.0, 55.0, 40.0, Lots);
      Supply (Wood, 20, Placed);
      Supply (Straw, 60, Placed);
      Set_Job (3, Forester);
      for S in 1 .. 2_000 loop
         Run (1);
         exit when House_Count > 0;
      end loop;
      Unzone_Housing (44.0, 20.0, 45.0, 60.0, Columns, Marked);
      Mark_Hovel (1, False);                              --  (kept after all)
      for S in 1 .. 30_000 loop
         Run (1);
         exit when House_At (1).Phase = Standing;
      end loop;
      Check (Marked = 1 and then House_At (1).Phase = Standing and then House_At (1).Owner > 0
             and then Castle.Nav."=" (Castle.Nav.Plan (House_At (1).Door, Stake).Result, Castle.Nav.Found)
             and then Castle.Nav."=" (Castle.Nav.Plan (House_At (1).Bed, Stake).Result, Castle.Nav.Found),
             "the strip by the path taken out under a hovel just begun (" & Img (Columns) & " block columns), and"
             & " the mark lifted: it is built to standing, a way from its bed and its door to the stake");
   end;
   Set_Up (With_Bushes => False, With_Labour => True);
   declare
      Laid, Lots, Columns, Marked, Zones_Were, Hz : Natural;
   begin
      Lay_Path ((44.0, 20.0, Ground_M), (44.0, 58.0, Ground_M), Laid);
      Build_Paths_Now;
      Zone_Housing (44.6, 22.0, 55.0, 56.0, Lots);
      Hz := Zone_Count;
      Zones_Were := Zone_Count;
      Unzone_Housing (40.0, 18.0, 60.0, 60.0, Columns, Marked);
      Check (Zone_At (Hz).Blocks = 0 and then Lot_Count = 0 and then Marked = 0 and then Zone_Count = Zones_Were
             and then Zone_On (50.0, 30.0) = 0,
             "a housing zone with nothing begun on it, all taken out: no ground, no lots (the zone's place in the list"
             & " stays)");
      Zone_Housing (44.6, 22.0, 55.0, 40.0, Lots);
      Check (Lots > 0 and then Zone_Count = Zones_Were and then Zone_On (50.0, 30.0) = Hz and then Housing_Refusal = "",
             "and the next housing zoned takes that place: room for" & Lots'Image & " hovels");
   end;
end Raze_Checks;
