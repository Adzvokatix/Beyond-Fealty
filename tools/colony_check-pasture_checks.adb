with Castle.Caravan;
with Castle.Rack_Delivery;
separate (Colony_Check)
procedure Pasture_Checks is
   Site : constant Vec3 := (33.0, 31.0, Ground_M);
   Added : Natural;

   --  Inspect the stable records independently of Colony.Load. The
   --  loan and granary tags have trailing data. A rack carries its
   --  position and any outstanding loads immediately after its tag.
   function Stable_Pos (B : Bytes) return Natural is
      package RD renames Castle.Rack_Delivery;
      P : Natural := B'First;
      Site_Bytes : constant := 12 + 8;    --  base and heading
      Loads : constant := Castle.Caravan.Rack_Load'Pos (Castle.Caravan.Rack_Load'Last) + 1;
   begin
      if Natural (B (P)) = 146 then
         P := P + 2;
      end if;
      if Natural (B (P)) = 145 then
         declare
            Stage : constant RD.Stage := RD.Stage'Val (B (P + 2));
         begin
            P := P + 3 + Site_Bytes;
            if Stage in RD.Folding | RD.Moving then
               P := P + Site_Bytes;
            end if;
            if Stage in RD.Unloading | RD.Folding | RD.Moving then
               --  Next load, two workers, loose position and quantities.
               P := P + 1 + 4 + 12 + 2 * Loads;
            end if;
         end;
      end if;
      if Natural (B (P)) = 144 then
         P := P + 2;
      end if;
      return P;
   end Stable_Pos;

   function Room (Z : Positive) return String is
     (Castle.Views.Value_Of (Castle.Views.Zone (Z), "Room"));

   procedure Start is
   begin
      Reset;
      Hours := 16.0 * 24.0 + 9.0;
      Set_Pastures (True);
      Set_Curing (True);
      Set_Caravan (True);
      Set_Task_Tools (True);
      Set_Site_Tools (True);
      Set_Tool_Making (True);
      Set_Tool_Wear (1);
      Set_Arrival (True);
      Set_Arrival_M (35.0);
      Set_Needs (False);
      Set_Demand_Chain (False);
      Set_Stable_Stalls (True);
      Set_Roof_Timbers (True);
      Set_Full_Truss (True);
      Set_Stable_Horses (True);
      Set_Stable_Night (True);
      Set_Stable_Feed (True);
      Set_Stable_Replace (True);
      Set_Stable_Whole (True);
      Set_Stable_Flat (True);
      Set_Stable_Way_Out (True);
      Set_Stable_Walls (True);
      Set_Stable_Roots (True);
      Set_Wall_Steps (True);
      Set_Stable_Rim (True);
      Set_Stable_Turn (True);
      Set_Pen_Fence (True);
      Set_Pen_Banks (True);
      Meadow;
      Place_Stake ((7.0, 15.0, Ground_M), Retinue_Size, 42, With_Households => True);
      Run (1);
   end Start;

   procedure Check_Layout (Way : Way_Index) is
      P : constant Box_Plan := Plan_Box (Stable_Box, Site, Way);
      C : Lot_Corners renames P.Where.Corner;
   begin
      Place_Box (Stable_Box, Site, Way, Added);
      Check (Horse_Count = 5 and then P.Lot.Ok and then P.Where.Bays = 5 and then Added > 0
             and then abs (Flat (C (1), C (4)) - 21.5) < 0.01 and then Stable_Capacity (Stable) = 5
             and then Stable_Shelter.Bedded = 0
             and then (Way mod 2 = 0 or else (Stable_Stats.Stand_Off = 0 and then Stable_Stats.Clash = 0)),
             "five complete stalls and pasture at bearing" & Way'Image & ", offered" & P.Where.Bays'Image
             & " for" & Horse_Count'Image & " horses " & Box_Refusal);
      if Way = 0 then
         Check ((for all K in 1 .. Max_Carts => Saddle_Of (K).Place = No_Saddle)
                and then (for all K in Max_Carts + 1 .. Max_Horses => Saddle_Of (K).Place = Under_Rider),
                "two mounted saddles and no saddles on the cart teams");
      end if;
      if Stable > 0 then
         declare
            Data : constant Bytes := Save;
            Ok : Boolean;
         begin
            Set_Pastures (False);
            Load (Data, Ok);
            Check (Ok and then Stable_Capacity (Stable) = 5 and then Save = Data, "reload the chosen bays");
            Set_Pastures (True);
         end;
      end if;
   end Check_Layout;

   procedure Build (Of_Z : Natural) is
   begin
      for Step in 1 .. 5_000 loop
         exit when Of_Z = 0 or else Zone_At (Of_Z).Built;
         Run (1);
      end loop;
      Check (Of_Z > 0 and then Zone_At (Of_Z).Built
             and then Stable_Ground (Of_Z).Fenced + Stable_Ground (Of_Z).Banked = Stable_Ground (Of_Z).Rim
             and then Pen_Rails (Of_Z).N_Rails > 0
             and then Stable_Shelter (Of_Z).Bedded = Stable_Capacity (Of_Z),
             "finish the roof and the complete enclosure at site" & Of_Z'Image
             & ", fence" & Stable_Ground (Of_Z).Fenced'Image & " of" & Stable_Ground (Of_Z).Rim'Image);
   end Build;

   procedure Settle (Stock_Straw : Boolean := True) is
   begin
      Start;
      for I in 1 .. Arrivals loop
         Set_Job (I, (if I = 1 then Forester else Gatherer));
      end loop;
      Place_Box (Stockpile_Box, (22.0, 12.0, Ground_M), 0, Added);
      Supply (Wood, 32, Added);
      if Stock_Straw then
         Supply (Straw, 80, Added);
      end if;
      Supply (Stone, 50, Added);
   end Settle;

   procedure Night (Housed : Natural := Horse_Count) is
   begin
      --  Give the hands one working day to lead in the loose horses
      --  and to move those whose stall is at the other stable.
      Hours := (Long_Float'Floor (Hours / 24.0) + 1.0) * 24.0 + 7.0;
      Run (15 * 60);
      for K in 1 .. Housed loop
         declare
            P : constant Vec3 := Horse (K).At_P;
         begin
            Check (In_Stall (K) and then Zone_On (P.X, P.Y) = Stall_Home (K)
                   and then (for all J in 1 .. K - 1 => Flat (Horse (J).At_P, P) > 2.0),
                   "horse" & K'Image & " reaches its own stall in stable" & Stall_Home (K)'Image
                   & " at " & P.X'Image & ", " & P.Y'Image & " led by" & Horse (K).Led_By'Image
                   & " cart" & Horse (K).Cart'Image & " tether" & Horse (K).Tied_To'Image);
         end;
      end loop;
      for K in Max_Carts + 1 .. Housed loop
         declare
            S : constant Saddle_View := Saddle_Of (K);
            Offset : constant Vec3 := Horse (K).At_P - S.Wall;
            Along : constant Vec3 := (-S.Outward.Y, S.Outward.X, 0.0);
         begin
            Check (S.Place = On_Arm and then S.Site = Stall_Home (K) and then S.Bay in 1 .. Open_Stalls (S.Site)
                   and then abs Dot (Offset, Along) in 0.65 .. 1.0
                   and then abs (Dot (Offset, S.Outward) - 1.5625) < 0.005,
                   "saddle" & K'Image & " beside the horse's head in bay" & S.Bay'Image & " at site" & S.Site'Image);
         end;
      end loop;
   end Night;

   procedure Feed_Both is
      First : constant Positive := Stable;
      Second : constant Positive := Spare_Stable;
      Seen : Boolean := False;
      Ok : Boolean;

      --  Keep the yard heaps when testing the separate trough suffix.
      function Feed_Pos (B : Bytes) return Natural is
         P : constant Natural := Stable_Pos (B);
      begin
         return (if Natural (B (P)) in 142 .. 143 then P + 2 else P);
      end Feed_Pos;

      function Separate_Feed (B : Bytes) return Boolean is
        (Natural (B (Feed_Pos (B))) = 137);

      procedure Cancel (I : Positive) is
         Data : constant Bytes := Save;
         A : constant Manger_View := Manger;
         K : constant Item_Kind := Carrying (I);
         N : constant Natural := Carried (I);
      begin
         Remove_Stockpile (Second);
         Check (Spare_Stable = 0 and then Manger = A and then not Manger_At (Second).Here
                and then Carrying (I) = K and then Carried (I) = N and then not Separate_Feed (Save),
                "cancelling the second delivery keeps its load in hand and the first trough intact");
         Load (Data, Ok);
         Check (Ok and then Separate_Feed (Data) and then Save = Data and then Carried (I) = N,
                "restore a carrier bound for the second stable");
         Seen := True;
         Set_Job (I, Unassigned);
         declare
            Cancelled : constant Bytes := Save;
            Bad : Bytes := Data;
         begin
            Load (Cancelled, Ok);
            Check (Ok and then not Separate_Feed (Cancelled) and then Save = Cancelled
                   and then Carrying (I) = K and then Carried (I) = N,
                   "reassignment releases the trip without losing the load on reload");
            Bad (Bad'Last - Members + I) := 2;
            Load (Bad, Ok);
            Check (not Ok, "reject an unknown feed destination");
            Load (Data, Ok);
            Check (Ok and then Save = Data, "resume the original delivery");
         end;
      end Cancel;

      procedure Check_Stocks is
         A : constant Manger_View := Manger;
         B : constant Manger_View := Manger_At (Second);
         Data : constant Bytes := Save;
         Hay_N : constant Natural := Stored (Hay);
         Straw_N : constant Natural := Stored (Straw);
         Given : constant Natural := B.Hay_In_Trough + B.Hay_Staged;

         --  Hold one mixed pile closed while filling all the other places.
         --  Reopen it after a reload so the next tick can finish the move.
         procedure Packed is
            Pile : constant Positive := Zone_On (33.0, 45.0);
            Snap : Snapshot;
            Then_Hours : constant Long_Float := Hours;
            Space, Put : Natural;
            Mixed : Bytes := Data;
            Last : constant Natural := Mixed'Last - Members;

            function Total (K : Item_Kind) return Natural is
               N : Natural := Stored (K);
            begin
               for Z in 1 .. Zone_Count loop
                  if Z = First or else Z = Second then
                     declare
                        F : constant Manger_View := Manger_At (Z);
                        H : constant Natural := F.Hay_Staged + F.Hay_In_Trough;
                     begin
                        N := N + (if K = Hay then H else F.Staged + F.Sheaves - H);
                     end;
                  end if;
               end loop;
               for I in 1 .. Members loop
                  if Carrying (I) = K then
                     N := N + Carried (I);
                  end if;
               end loop;
               return N;
            end Total;
         begin
            --  Which load arrives first depends on the fence crew.
            --  In this v137 branch keep the trough's hay and set the
            --  staged hay count to zero, making the stack all straw.
            Mixed (Last - 3 .. Last - 2) := [others => 0];
            Load (Mixed, Ok);
            Take (Snap);
            Remove_Stockpile (Pile);
            Supply (Straw, 100_000, Space);
            Check (Ok and then Space > 1 and then Manger_At (Second).Hay_In_Trough > 0
                   and then Manger_At (Second).Hay_Staged = 0 and then Manger_At (Second).Staged > 0,
                   "the second yard holds mixed feed before storage fills");
            for Room in 0 .. 1 loop
               Load (Mixed, Ok);
               Remove_Stockpile (Pile);
               Supply (Straw, Space - Room, Put);
               Supply (Hay, 100_000, Put);
               declare
                  All_Hay : constant Natural := Total (Hay);
                  All_Straw : constant Natural := Total (Straw);
                  Before : constant Natural := Stored (Straw);
               begin
                  Remove_Stockpile (Second);
                  Check (Ok and then Leaving_Stable = Second and then Stable = First
                         and then Stored (Straw) = Before + Room and then Manger.Staged <= Manger_Holds
                         and then Manger_At (Second).Here and then Total (Hay) = All_Hay and then Total (Straw) = All_Straw
                         and then Castle.Views.Value_Of (Castle.Views.Zone (Second), "Removal") /= "",
                         "keep both feeds and show the wait with room for" & Room'Image & " straw");
                  declare
                     Waiting : constant Bytes := Save;
                  begin
                     Load (Waiting, Ok);
                     Check (Ok and then Separate_Feed (Waiting) and then Save = Waiting
                            and then Total (Hay) = All_Hay and then Total (Straw) = All_Straw,
                            "reload the departing yard with only the unreturned feed");
                  end;
                  Remove_Stockpile (Pile, False);
                  Run (1);
                  Check (not Manger_At (Second).Here and then not Separate_Feed (Save)
                         and then Total (Hay) + Manger.Hay_Eaten = All_Hay
                         and then Total (Straw) + Manger.Eaten - Manger.Hay_Eaten = All_Straw,
                         "reopening a pile clears the remaining sheaves exactly once");
               end;
               Give_Back (Snap);
               Hours := Then_Hours;
            end loop;
            Load (Data, Ok);
            Check (Ok and then Save = Data, "restore the stocked yards before normal removal");
         end Packed;
      begin
         Check (A.Sheaves > 0 and then A.Staged > 0 and then B.Hay_In_Trough > 0 and then B.Staged > 0,
                "two stocked troughs and stacks" & A.Sheaves'Image & " +" & A.Staged'Image
                & " and" & B.Sheaves'Image & " +" & B.Staged'Image & " with" & Given'Image & " hay");
         Check (Castle.Views.Value_Of (Castle.Views.Zone (First), "Straw")
                = Img (A.Staged - A.Hay_Staged) & " sheaves at its place, "
                  & Img (A.Sheaves - A.Hay_In_Trough) & " in the trough"
                and then Castle.Views.Value_Of (Castle.Views.Zone (Second), "Hay")
                = Img (B.Hay_Staged) & " ready, " & Img (B.Hay_In_Trough) & " in the trough",
                "each stable's inspector reads its own stack and trough");
         if not Separate_Feed (Data) then
            Check (False, "a separate feed store needs a save suffix");
            return;
         end if;
         Packed;
         Remove_Stockpile (Second);
         Check (Manger = A and then Stored (Hay) = Hay_N + Given
                and then Stored (Straw) = Straw_N + B.Staged + B.Sheaves - Given,
                "only the second site's hay and straw return to stores");
         Load (Data, Ok);
         Check (Ok and then Save = Data, "the two stocks and their hay portions survive reloading");
         Remove_Stockpile (First);
         Check (Stable = Second and then Manger.Top = B.Top and then Manger.Staged = B.Staged
                and then Manger.Sheaves = B.Sheaves and then Manger.Hay_In_Trough = B.Hay_In_Trough,
                "promoting the surviving stable retains its own feed");
         declare
            Last : constant Natural := Data'Last - Members;
            Bad : Bytes := Data;
            Pos : constant Natural := Feed_Pos (Data);
            Old : constant Bytes := Data (0 .. Pos - 1) & Data (Pos + 2 .. Last - 10);
         begin
            Bad (Last - 3) := 255;   --  staged hay exceeds all staged sheaves
            Load (Bad, Ok);
            Check (not Ok, "reject an inconsistent second stack");
            Load (Old, Ok);
            Check (Ok and then Save = Old and then Manger.Sheaves = A.Sheaves
                   and then Manger_At (Second).Sheaves + Manger_At (Second).Staged = 0,
                   "older saves keep the first trough without duplicating it");
         end;
         Load (Data, Ok);
         Check (Ok and then Save = Data, "both working stables restored");
      end Check_Stocks;
   begin
      Check (Manger = Manger_At (First) and then Trough_View_Off (Manger) = ""
             and then Trough_View_Off (Manger_At (Second)) = ""
             and then Zone_On (Manger_At (Second).Stage_At.X, Manger_At (Second).Stage_At.Y) = Second
             and then Flat (Manger.Top, Manger_At (Second).Top) > 10.0,
             "both displayed troughs match their plank beds and the second stack lies inside its yard");
      for Step in 1 .. 1_440 loop
         Run (1);
         if not Seen then
            for I in 1 .. Members loop
               if Carrying (I) in Hay | Straw and then Carried (I) > 0
                 and then Work_Spot (I) = Manger_At (Second).Stage_At
               then
                  Cancel (I);
                  exit;
               end if;
            end loop;
         end if;
         exit when Manger_At (Second).Hay_In_Trough > 0 and then Manger_At (Second).Staged > 0
           and then Manger.Sheaves > 0 and then Manger.Staged > 0;
      end loop;
      Check (Seen, "a worker brings feed to the second store");
      Check_Stocks;
      Night;
      Check ((for all J in 1 .. 2 => Stable_Shelter (First).Dirty (J))
             and then (for all J in 1 .. 3 => Stable_Shelter (Second).Dirty (J))
             and then Stable_Shelter (First).Wear (3) = 0,
             "the last three horses soil the second shed's own bays");
      Run (14 * 60);
      Check (Manger.Eaten > 0 and then Manger_At (Second).Hay_Eaten > 0
             and then (for all K in 1 .. Horse_Count => not In_Stall (K)),
             "morning release and eating from each local trough" & Manger.Eaten'Image
             & " and" & Manger_At (Second).Eaten'Image);
   end Feed_Both;

   --  Branch from the same partially fitted yard. Remove its ground
   --  claim in one playthrough, then restore the world and finish it.
   procedure Cancel_Extension (Z : Positive) is
      First : constant Positive := Stable;
      Second : constant Positive := Spare_Stable;
      Kept : constant Positive := (if Z = First then Second else First);
      Laid : constant Natural := Pen_At (Z).Laid;
      Before : constant Yard_Pieces_View := Pen_Rails (Z);
      Snap : Snapshot;
      Ok : Boolean;
   begin
      for Step in 1 .. 2_000 loop
         exit when Pen_At (Z).Laid > Laid + 20 or else Zone_At (Z).Built;
         Run (1);
      end loop;
      Check (not Zone_At (Z).Built and then Pen_At (Z).Laid > Laid and then Open_Stalls (Z) = 2,
             "stable" & Z'Image & " has new timber and its old two-bay enclosure");
      declare
         Now : constant Yard_Pieces_View := Pen_Rails (Z);
      begin
         Check (Before.N_Rails > 0 and then
                (for all I in 1 .. Before.N_Rails =>
                   (for some J in 1 .. Now.N_Rails => Before.Rails (I) = Now.Rails (J))),
                "grading keeps the old cross fence joined all the way to the gable");
      end;
      Take (Snap);
      declare
         Growing : constant Bytes := Save;
         Time_Of_Order : constant Long_Float := Hours;
      begin
         Remove_Stockpile (Z);
         declare
            Leaving : constant Bytes := Save;
         begin
            Load (Leaving, Ok);
            Check (Ok and then Save = Leaving and then Leaving_Stable = Z and then Open_Stalls (Z) = 0,
                   "resume dismantling an unfinished extension");
            Check (Stable = Kept and then (for all K in 1 .. 2 => Stall_Home (K) = Kept)
                   and then (for all K in 3 .. 5 => Stall_Home (K) = 0)
                   and then (for all K in 4 .. 5 => Saddle_Of (K).Place = With_Kit),
                   "the two surviving bays take the first horses and both saddles are packed");
         end;
         for Step in 1 .. 5_000 loop
            exit when Leaving_Stable = 0;
            Run (1);
         end loop;
         Check (Leaving_Stable = 0 and then Stable_Left_Standing = 0 and then Stable_Left_Over = 0
                and then Stable = Kept and then Open_Stalls (Kept) = 2 and then Manger.Here,
                "take down both footprints and keep yard" & Kept'Image & ", leftover blocks" & Stable_Left_Over'Image
                & ", horses still at the removed site" & Horses_On (Z)'Image);
         Give_Back (Snap);
         Hours := Time_Of_Order;
         Load (Growing, Ok);
         Check (Ok and then Save = Growing and then Stable = First and then Spare_Stable = Second
                and then Build_Stable = Z, "restore the partial extension at yard" & Z'Image);
      end;
   end Cancel_Extension;

   --  Branch from the same two occupied yards as the second-site test.
   --  Growing the first shed must not renumber the second shed's horses.
   procedure Grow_First is
      First : constant Positive := Stable;
      Second : constant Positive := Spare_Stable;
      Before : constant Bytes := Save;
      At_Order : constant Long_Float := Hours;
      Snap : Snapshot;
      Lines, Metres : Natural;
      Ok : Boolean;
      Beds : array (1 .. 4) of Vec3;
      Arm : constant Saddle_View := Saddle_Of (4);

      function Original_Four return Boolean is
        (Stable = First and then Spare_Stable = Second
         and then Stall_Home (1) = First and then Stall_Home (2) = First
         and then Stall_Home (3) = Second and then Stall_Home (4) = Second
         and then Arm.Place = On_Arm and then Arm.Site = Second and then Arm.Bay = 2
         and then Saddle_Of (4) = Arm);

      function In_Old_Beds return Boolean is
        (for all K in Beds'Range => In_Stall (K) and then Flat (Horse (K).At_P, Beds (K)) < 0.01);

      function Same_Feed (Z : Positive; Was : Manger_View) return Boolean is
         Now : constant Manger_View := Manger_At (Z);
      begin
         return Was.Here and then Now.Here and then Now.Top = Was.Top and then Now.Stage_At = Was.Stage_At
           and then Now.Sheaves = Was.Sheaves and then Now.Staged = Was.Staged
           and then Now.Hay_In_Trough = Was.Hay_In_Trough and then Now.Hay_Staged = Was.Hay_Staged;
      end Same_Feed;

      function Pending return Boolean is
        (Original_Four and then Build_Stable = First and then Other_Stable = Second
         and then Stable_Capacity (First) = 3 and then Stable_Capacity (Second) = 2
         and then Open_Stalls (First) = 2 and then Open_Stalls (Second) = 2
         and then Manger_At (First).Here and then Manger_At (Second).Here
         and then Stall_Home (5) = 0 and then Saddle_Of (5).Place = With_Kit
         and then Stable_Extension_Site = 0 and then Stable_Extension_Site (First) = 0
         and then Stable_Extension_Site (Second) = 0 and then Room (First) = "" and then Room (Second) = "");

      function Full return Boolean is
         S : constant Saddle_View := Saddle_Of (5);
      begin
         return Original_Four and then Open_Stalls (First) = 3 and then Open_Stalls (Second) = 2
           and then Stall_Home (5) = First and then S.Place = On_Arm and then S.Site = First and then S.Bay = 3
           and then not Stable_Wanted and then Room (First) = "" and then Room (Second) = "";
      end Full;

      procedure Retire_Second (Order : Bytes) is
         Ground : Snapshot;
         At_Night : constant Long_Float := Hours;

         function Returned return Boolean is
           (for all K in 3 .. 4 =>
              In_Stable (K) and then not In_Stall (K)
              and then Zone_On (Horse (K).At_P.X, Horse (K).At_P.Y) = First);
      begin
         Take (Ground);
         Remove_Stockpile (Second);
         declare
            Leaving : constant Bytes := Save;
         begin
            Load (Leaving, Ok);
            Check (Ok and then Save = Leaving and then Leaving_Stable = Second and then Spare_Stable = 0
                   and then Stable = First and then Open_Stalls (First) = 2
                   and then (for all K in Beds'Range => Flat (Horse (K).At_P, Beds (K)) < 0.01)
                   and then (for all K in 3 .. 5 => Stall_Home (K) = 0),
                   "reload the second yard's removal without moving any sleeping horse");
         end;
         --  The only log carrier changes jobs. The horses must reach
         --  the existing pasture in daylight without waiting for bay three.
         Set_Job (1, Gatherer);
         Hours := (Long_Float'Floor (Hours / 24.0) + 1.0) * 24.0 + 7.0;
         for Step in 1 .. 12 * 60 loop
            Run (1);
            exit when Returned or else Zone_At (First).Built;
         end loop;
         Check (Returned and then Horses_On (Second) = 0 and then not Zone_At (First).Built
                and then Stable_Capacity (First) = 3 and then Open_Stalls (First) = 2,
                "lead both displaced horses into the first pasture before its third bay opens, left behind"
                & Horses_On (Second)'Image);
         Give_Back (Ground);
         Hours := At_Night;
         Load (Order, Ok);
         Check (Ok and then Save = Order and then Pending and then In_Old_Beds,
                "restore the sleeping horses and both sheds before testing cancellation of the first extension");
      end Retire_Second;
   begin
      Take (Snap);
      Place_Box (Stable_Box, Site, 0, Added);
      Check (Added = 0 and then Original_Four and then Open_Stalls (First) = 2 and then Open_Stalls (Second) = 2,
             "a blocked extension of the first yard leaves both sheds in use");
      Night (4);
      for K in Beds'Range loop
         Beds (K) := Horse (K).At_P;
      end loop;
      Remove_Path (33.0, 40.0, Lines, Metres);
      declare
         P : constant Box_Plan := Plan_Box (Stable_Box, Site, 0);
         A : constant Manger_View := Manger_At (First);
         B : constant Manger_View := Manger_At (Second);
      begin
         Check (Lines > 0 and then P.Lot.Ok and then P.Where.Add_To = First and then P.Where.Bays = 3,
                "the first yard can now take the missing bay");
         Place_Box (Stable_Box, Site, 0, Added);
         Check (Added > 0 and then Pending and then Same_Feed (First, A) and then Same_Feed (Second, B),
                "build at the first yard with the old stalls, saddles and both feed stores intact " & Box_Refusal);
         declare
            Order : constant Bytes := Save;
         begin
            Load (Order, Ok);
            Check (Ok and then Save = Order and then Pending and then In_Old_Beds
                   and then Same_Feed (First, A) and then Same_Feed (Second, B),
                   "reload the first order without moving the four sleeping horses or their feed");
            if Added > 0 then
               Retire_Second (Order);
            end if;
         end;
      end;
      if Added > 0 then
         Cancel_Extension (First);
         Check (Pending, "restore both original pairs and their mangers after cancelling the first extension");
         Build (First);
         Check (Full and then Pen_At (First).Laid = Pen_At (First).Blocks,
                "open the third bay of the first shed to horse five without moving the other saddle");
         Night;
         declare
            Done : constant Bytes := Save;
         begin
            Load (Done, Ok);
            Check (Ok and then Save = Done and then Full and then In_Old_Beds and then In_Stall (5),
                   "reload all five sleeping horses with the first four in their original bays");
         end;
         Remove_Stockpile (Second);
         Run (1);
         Check (Stable = First and then Stall_Home (3) = First and then Stall_Home (4) = 0 and then Stall_Home (5) = 0
                and then Saddle_Of (4).Place = With_Kit and then Saddle_Of (5).Place = With_Kit,
                "removing the second yard returns the three surviving stalls to caravan order");
      end if;
      Give_Back (Snap);
      Hours := At_Order;
      Load (Before, Ok);
      Check (Ok and then Save = Before and then Original_Four, "restore both short sheds and the path behind them");
   end Grow_First;

   --  Start at the last unfurnished bay. Feed hay exclusively so a
   --  missed turnout cannot be mistaken for a shortage of bedding.
   procedure Stall_Care (Z : Positive) is
      package EQ renames Castle.Equipment;
      Stood : array (1 .. 2) of Vec3;
      Saved_Dig, Saved_Bed : Boolean := False;
      Saved_Walk, Saved_Tip : Boolean := False;
      Stock : Natural;

      function Shovel_Uses return Natural is
         N : Natural := 0;
      begin
         for J in 1 .. Kit_On_Rack (EQ.Shovel) loop
            N := N + Hook_Uses (EQ.Shovel, J);
         end loop;
         for I in 1 .. Members loop
            if Owned_Kit (I) (EQ.Shovel) then
               N := N + Tool_Uses (I) (EQ.Shovel);
            end if;
         end loop;
         return N;
      end Shovel_Uses;

      procedure Interrupt_Work (I, Bay : Positive; Dig : Boolean) is
         function Phase return Float is (if Dig then Mucking_Phase (I) else Bedding_Phase (I));
         Data : constant Bytes := Save;
         Before : constant Float := Phase;
         Spot : constant Vec3 := Work_Spot (I);
         Uses : constant Natural := Shovel_Uses;
         S : constant Shelter_View := Stable_Shelter (Z);
         Ok : Boolean;
      begin
         Set_Job (I, (if Job_Of (I) = Unassigned then Gatherer else Unassigned));
         Check (Phase < 0.0 and then Stable_Shelter (Z).Dirty (Bay) = S.Dirty (Bay)
                and then Stable_Shelter (Z).Wear (Bay) = S.Wear (Bay) and then Shovel_Uses = Uses
                and then (Dig or else (Carried (I) = 1 and then Carrying (I) = Straw)),
                "reassignment leaves the unfinished " & (if Dig then "shovel stroke unpaid" else "sheaf in hand"));
         declare
            Cancelled : constant Bytes := Save;
         begin
            Load (Cancelled, Ok);
            Check (Ok and then Save = Cancelled and then Phase < 0.0
                   and then Stable_Shelter (Z).Dirty (Bay) = S.Dirty (Bay)
                   and then Stable_Shelter (Z).Wear (Bay) = S.Wear (Bay) and then Shovel_Uses = Uses
                   and then (Dig or else (Carried (I) = 1 and then Carrying (I) = Straw)),
                   "reload the reassigned hand without reviving the abandoned stall claim");
         end;
         Load (Data, Ok);
         Check (Ok and then Save = Data and then Phase = Before and then Work_Spot (I) = Spot,
                "resume the same " & (if Dig then "shovel stroke" else "replacement sheaf") & " in bay" & Bay'Image);
      end Interrupt_Work;

      --  Before the heap gets a load, it must still be in its stall,
      --  on a shovel or at the feet of an interrupted carrier.
      function Accounted (Day : Positive) return Boolean is
         S : constant Shelter_View := Stable_Shelter (Z);
         D : constant Compost_View := Compost_At (Z);
         N : Natural := D.Fresh;
      begin
         for Bay in Stood'Range loop
            N := N + Boolean'Pos (S.Dirty (Bay)) + Boolean'Pos (D.Sweepings (Bay).Day > 0);
         end loop;
         for I in 1 .. Members loop
            declare
               C : constant Cleanout_View := Cleanout_At (I);
            begin
               if C.Yard > 0 then
                  if C.Yard /= Z or else C.Bay not in Stood'Range or else S.Dirty (C.Bay)
                    or else C.Loaded /= (D.Sweepings (C.Bay).Day = 0)
                    or else not Owned_Kit (I) (EQ.Shovel) or else Carried (I) > 0
                    or else (for some J in 1 .. I - 1 =>
                               Cleanout_At (J).Yard = Z and then Cleanout_At (J).Bay = C.Bay)
                  then
                     return False;
                  end if;
                  N := N + Boolean'Pos (C.Loaded);
               end if;
            end;
         end loop;
         return N = Stood'Length and then D.Ripe = (Day - 1) * Stood'Length and then not D.Dropped;
      end Accounted;

      --  Branch from a real walk or tip. Resume the original run
      --  afterwards so its five nights and straw shortage stay intact.
      procedure Interrupt_Load (I, Day : Positive; Uses : Natural) is
         C : constant Cleanout_View := Cleanout_At (I);
         Stage : constant String := (if C.Phase < 0.0 then "walk" else "tip");
         Feet : constant Vec3 := Where (I);
         D : constant Compost_View := Compost_At (Z);
         Data : constant Bytes := Save;
         Before : constant Long_Float := Hours;
         Snap : Snapshot;
         Ok : Boolean;
         Sound : Boolean := True;
         Lift, Taken : Boolean := False;
      begin
         Take (Snap);
         Set_Job (I, (if Job_Of (I) = Forester then Gatherer else Forester));
         declare
            Spill : constant Compost_View := Compost_At (Z);
            Cancelled : constant Bytes := Save;
         begin
            Check (Cleanout_At (I).Yard = 0 and then Spill.Fresh = D.Fresh and then Accounted (Day)
                   and then Spill.Sweepings (C.Bay).Day = 1 + Natural (Long_Float'Floor (Hours / 24.0))
                   and then Flat (Spill.Sweepings (C.Bay).Point, Feet) < 0.2,
                   "reassignment during the " & Stage & " leaves one fresh load at the carrier's feet");
            Load (Cancelled, Ok);
            Check (Ok and then Natural (Cancelled (Stable_Pos (Cancelled))) = 143 and then Save = Cancelled
                   and then Compost_At (Z) = Spill and then Cleanout_At (I).Yard = 0,
                   "restore the loose load after the interrupted " & Stage);
         end;
         for Step in 1 .. 300 loop
            Run (1);
            Sound := Sound and then Accounted (Day);
            for J in 1 .. Members loop
               declare
                  R : constant Cleanout_View := Cleanout_At (J);
               begin
                  if R.Yard = Z and then R.Bay = C.Bay then
                     if not R.Loaded and then R.Phase >= 0.0 and then not Lift then
                        declare
                           Lifting : constant Bytes := Save;
                        begin
                           Load (Lifting, Ok);
                           Check (Ok and then Natural (Lifting (Stable_Pos (Lifting))) = 143 and then Save = Lifting
                                  and then Cleanout_At (J) = R and then Accounted (Day),
                                  "resume lifting the loose load after the " & Stage);
                        end;
                        Lift := True;
                     elsif Lift and then R.Loaded then
                        Taken := True;
                     end if;
                  end if;
               end;
            end loop;
            exit when Compost_At (Z).Fresh = Stood'Length;
         end loop;
         Check (Sound and then Taken and then Compost_At (Z).Fresh = Stood'Length
                and then Shovel_Uses = Uses + Stood'Length,
                "recover the interrupted " & Stage & " once without cleaning twice");
         Give_Back (Snap);
         Hours := Before;
         Load (Data, Ok);
         Check (Ok and then Natural (Data (Stable_Pos (Data))) = 143 and then Save = Data and then Cleanout_At (I) = C
                and then Compost_At (Z) = D, "resume the original loaded " & Stage);
      end Interrupt_Load;

      --  Block the first stand before issuing the two sheaves.
      --  A replacement may fetch straw but cannot finish from the next
      --  stall or on top of the barricade. Leave the second bay open.
      procedure Blocked_Stand is
         Data : constant Bytes := Save;
         Before : constant Long_Float := Hours;
         Snap : Snapshot;
         P : constant Vec3 := Stood (1);
         Ok : Boolean;
         function Worn (Bay : Positive) return Boolean is (Stable_Shelter (Z).Wear (Bay) = 5);
      begin
         Take (Snap);
         Fill (P.X - 0.75, P.Y - 1.0, P.X + 1.5, P.Y + 1.0, Ground_Row, Ground_Row + 8, Granite);
         Supply (Straw, 60, Stock);
         Run (300);
         Check (Worn (1) and then not Worn (2),
                "a blocked first stand cannot take straw or delay the neighbouring replacement");
         Give_Back (Snap);
         Run (300);
         Check (not Worn (1) and then not Worn (2) and then Stored (Straw) = 58,
                "reopen the first stall and pay once for each completed bed");
         Give_Back (Snap);
         Hours := Before;
         Load (Data, Ok);
         Check (Ok and then Save = Data, "restore the unobstructed stalls before serving both beds");
      end Blocked_Stand;

      procedure Service (Day : Positive; Dig : Boolean) is
         Seen : array (Stood'Range) of Boolean := [others => False];
         Walked, Tipped : array (Stood'Range) of Boolean := [others => False];
         Uses : constant Natural := Shovel_Uses;
         Sound : Boolean := True;
         function Phase (I : Positive) return Float is (if Dig then Mucking_Phase (I) else Bedding_Phase (I));
      begin
         for Step in 1 .. 600 loop
            Run (1);
            declare
               S : constant Shelter_View := Stable_Shelter (Z);
            begin
               Sound := Sound and then Accounted (Day);
               for I in 1 .. Members loop
                  declare
                     C : constant Cleanout_View := Cleanout_At (I);
                  begin
                     if C.Yard = Z and then C.Loaded and then C.Bay in Stood'Range then
                        if C.Phase < 0.0 and then Flat (Where (I), Stood (C.Bay)) > 1.0 then
                           Walked (C.Bay) := True;
                           if not Saved_Walk then
                              Interrupt_Load (I, Day, Uses);
                              Saved_Walk := True;
                           end if;
                        elsif C.Phase in 0.0 .. 1.0 then
                           Tipped (C.Bay) := True;
                           Sound := Sound and then Walked (C.Bay) and then Flat (Where (I), Compost_At (Z).Centre) < 1.6;
                           if not Saved_Tip and then C.Phase in 0.1 .. 0.9 then
                              Interrupt_Load (I, Day, Uses);
                              Saved_Tip := True;
                           end if;
                        end if;
                     end if;
                  end;
                  if Phase (I) in 0.1 .. 0.9 then
                     declare
                        P : constant Vec3 := Work_Spot (I);
                        Bay : constant Positive := (if Flat (P, Stood (1)) < Flat (P, Stood (2)) then 1 else 2);
                     begin
                        Seen (Bay) := True;
                        Sound := Sound and then Flat (P, Stood (Bay)) < 0.8 and then not In_Stall (Bay)
                          and then Flat (P, Horse (Bay).At_P) > 0.8 and then S.Wear (Bay) = Day
                          and then S.Dirty (Bay) = Dig
                          and then (for all J in 1 .. I - 1 => Phase (J) < 0.0 or else Flat (P, Work_Spot (J)) > 1.0)
                          and then (if Dig then Owned_Kit (I) (EQ.Shovel) and then Carried (I) = 0
                                    else not Owned_Kit (I) (EQ.Shovel) and then Carrying (I) = Straw and then Carried (I) = 1);
                        if (if Dig then not Saved_Dig else not Saved_Bed) then
                           Interrupt_Work (I, Bay, Dig);
                           if Dig then
                              Saved_Dig := True;
                           else
                              Saved_Bed := True;
                           end if;
                        end if;
                     end;
                  end if;
               end loop;
               exit when Compost_At (Z).Fresh = Stood'Length and then
                 (for all J in Stood'Range => not S.Dirty (J) and then (Dig or else S.Wear (J) = 0));
            end;
         end loop;
         Check (Sound and then (for all J in Stood'Range =>
                  Seen (J) and then not Stable_Shelter (Z).Dirty (J)
                  and then (not Dig or else (Walked (J) and then Tipped (J)))
                  and then Stable_Shelter (Z).Wear (J) = (if Dig then Day else 0))
                and then Shovel_Uses = Uses + (if Dig then 2 else 0),
                (if Dig then "one shovel use per empty bay after night" & Day'Image
                 else "one replacement per worn bed, bare hands and no extra digging"));
      end Service;
   begin
      Check (Site_Tools and then Kit_Supply (EQ.Shovel) > 0, "the stable crew can borrow a real shovel");
      Supply (Hay, 72, Stock);
      Check (Stock = 72, "hay for turnout and two spare feed rounds");
      Supply (Straw, 1, Stock);
      Build (Z);
      Hours := (Long_Float'Floor (Hours / 24.0) + 1.0) * 24.0 + 7.0;
      Run (15 * 60);   --  allow time to lead the two horses to the new pen
      for Day in 1 .. 5 loop
         if Day > 1 then
            Hours := Long_Float'Floor (Hours / 24.0) * 24.0 + 20.5;
            Run (90);
         end if;
         for J in Stood'Range loop
            Stood (J) := Horse (J).At_P;
         end loop;
         Check ((for all J in Stood'Range => In_Stall (J) and then Stable_Shelter (Z).Dirty (J)
                   and then Stable_Shelter (Z).Wear (J) = Day),
                "two horses occupy their stalls on night" & Day'Image);
         Hours := (Long_Float'Floor (Hours / 24.0) + 1.0) * 24.0 + 4.0;
         Run (2);
         Check ((for all J in Stood'Range => In_Stall (J) and then Stable_Shelter (Z).Dirty (J)
                   and then Stable_Shelter (Z).Wear (J) = Day),
                "crossing midnight neither doubles wear nor starts mucking under a horse");
         Hours := Hours + 2.0;
         Service (Day, Dig => True);
         declare
            D : constant Compost_View := Compost_At (Z);
            Data : constant Bytes := Save;
            Ok : Boolean;
         begin
            Check (D.Fresh = 2 and then D.Ripe = (Day - 1) * 2 and then not D.Dropped
                   and then Natural (Data (Stable_Pos (Data))) = 142,
                   "only completed cleanings enter the heap on morning" & Day'Image);
            Load (Data, Ok);
            Check (Ok and then Save = Data and then Compost_At (Z) = D,
                   "fresh and rested manure stay with the same yard across a reload");
         end;
      end loop;
      Run (30);
      Check (Stored (Straw) = 0 and then Stored (Hay) > 0 and then Open_Stalls (Z) = 2
             and then (for all J in Stood'Range => Stable_Shelter (Z).Wear (J) = 5)
             and then (for all I in 1 .. Members => Bedding_Phase (I) < 0.0),
             "hay alone leaves both clean, worn beds in service awaiting straw");
      Check (Castle.Views.Value_Of (Castle.Views.Zone (Z), "Bedding") = "clean, 2 need fresh straw",
             "the stable reports worn bedding separately from feed");
      Check (Demand_For (Straw).Once >= 2 and then Demand_For (Straw).Asked,
             "the village orders both missing sheaves above its reserve");
      Blocked_Stand;
      Supply (Straw, 60, Stock);
      Service (5, Dig => False);
      Check (Compost_At (Z).Fresh = 2 and then Compost_At (Z).Ripe = 8
             and then Castle.Views.Value_Of (Castle.Views.Zone (Z), "Manure") = "8 ready, 2 fresh",
             "replacing the straw cannot add a second cleaning to the same heap");
      Check (Stock = 60 and then Stored (Straw) = 58 and then Saved_Dig and then Saved_Bed and then Saved_Walk and then Saved_Tip,
             "two completed replacements cost exactly two sheaves across both reloads");
   end Stall_Care;

   --  A load would replace the walking map and hide a stale two-bay
   --  footprint. Follow the original entrance through a live extension.
   procedure Grow_Diagonal is
      Was_Drawn : constant Boolean := Build_Drawn;
      Lines, Metres : Natural;
      Z : Natural;
      First : Shelter_View;

      --  Way 1 stores the building along +Y before the 45 degree turn.
      --  Use its original pivot throughout, just as a worker sees it.
      function At_Shed (Across, Back : Float) return Vec3 is
         P : constant Vec3 := First.Corner (1) + Vec3'(Across, Back, 0.0) - First.Pivot;
         C : constant Float := Cos (First.Turn);
         S : constant Float := Sin (First.Turn);
      begin
         return First.Pivot + Vec3'(P.X * C - P.Y * S, P.X * S + P.Y * C, P.Z);
      end At_Shed;

      function Closed (Bay : Positive) return Boolean is
         P : constant Vec3 := At_Shed (1.5, Float (Bay) * 3.0 + 0.125);
      begin
         return Castle.Nav.Surface_Z (P.X, P.Y) < 0.0;
      end Closed;

      --  A worker may finish the last rail directly underfoot.
      --  Recreate the position just before opening the new enclosure,
      --  independent of which neighbour got the last fence job.
      procedure Finish_At_Rail is
         Hand : Natural := 0;
         Rail : Vec3 := (0.0, 0.0, Ground_M);
      begin
         for Step in 1 .. 5_000 loop
            exit when Stable_Shelter (Z).Bedded >= 4;
            Run (1);
         end loop;
         for I in 1 .. Members loop
            if Job_Of (I) = Gatherer and then Carried (I) = 0 and then Doing (I) = Standing then
               Hand := I;
               exit;
            end if;
         end loop;
         Search :
         for X in B (12.0) .. B (49.0) loop
            for Y in B (16.0) .. B (54.0) loop
               Rail := ((Float (X) + 0.5) * 0.25, (Float (Y) + 0.5) * 0.25, Ground_M);
               exit Search when Stable_Fence_At (Rail.X, Rail.Y);
            end loop;
         end loop Search;
         Check (Hand > 0 and then Pen_At.Beds_Left = 1 and then Stable_Fence_At (Rail.X, Rail.Y),
                "one idle hand at the rail while the final bed goes down");
         if Hand > 0 then
            Hold_Still (Hand, Rail, 5_000.0);
         end if;
         Build (Z);
         Check (Hand > 0 and then Flat (Where (Hand), Rail) in 0.24 .. 1.0
                and then Where (Hand).Z = Ground_M
                and then not Stable_Fence_At (Where (Hand).X, Where (Hand).Y)
                and then not Stable_Wall_At (Where (Hand).X, Where (Hand).Y),
                "the last rail opens with both feet on clear ground beside it");
      end Finish_At_Rail;

      procedure Check_Bay (Bay : Positive) is
         V : constant Float := Float (Bay) * 3.0 + 1.5;
         Door : constant Vec3 := At_Shed (3.0, V);
         Bed : constant Vec3 := At_Shed (1.5, V);
         R : constant Castle.Nav.Route := Castle.Nav.Plan (At_Shed (4.25, V), Bed);
      begin
         Check (Closed (Bay) and then Castle.Nav.Surface_Z (Door.X, Door.Y) = Ground_M
                and then Castle.Nav."=" (R.Result, Castle.Nav.Found) and then R.N >= 2
                and then Flat (R.Pts (R.N).P, Bed) < 0.5 and then Castle.Nav.Length (R) < 4.0,
                "live diagonal bay" & Bay'Image & " blocks the divider and admits a hand through the open side");
      end Check_Bay;
   begin
      Settle;
      Set_Build_Drawn (True);
      --  The temporary path parallels the frontage, across the third bay.
      Lay_Path ((17.0, 27.5, Ground_M), (40.0, 50.5, Ground_M), Lines);
      Place_Box (Stable_Box, Site, 1, Added);
      Z := Stable;
      Check (Lines > 0 and then Z > 0 and then Stable_Capacity (Z) = 2,
             "a diagonal path leaves the first two stalls " & Box_Refusal);
      if Z > 0 and then Stable_Capacity (Z) = 2 then
         Build (Z);
         Run (1);
         First := Stable_Shelter (Z);
         Check (First.Turned and then First.Walked and then not Closed (5), "the fifth divider is still open pasture");
         Check_Bay (1);
         Check_Bay (2);
         Remove_Path (28.0, 38.5, Lines, Metres);
         Place_Box (Stable_Box, Site, 1, Added);
         Check (Lines > 0 and then Added > 0 and then Stable = Z and then Stable_Capacity (Z) = 5,
                "extend the same diagonal shed to five bays " & Box_Refusal);
         if Stable_Capacity (Z) = 5 then
            Run (1);
            Check (Open_Stalls (Z) = 2 and then Stable_Shelter (Z).Walked and then Closed (5),
                   "the crew sees the fifth divider while the first two stalls remain in service");
            Finish_At_Rail;
            Check (Open_Stalls (Z) = 5 and then Stable_Shelter (Z).Corner (1) = First.Corner (1),
                   "the diagonal entrance stays put as all five stalls open");
            for Bay in 1 .. 5 loop
               Check_Bay (Bay);
            end loop;
         end if;
      end if;
      Set_Build_Drawn (Was_Drawn);
   end Grow_Diagonal;

   procedure Grow is
      function Uprights return Natural is
        (Count_In (B (27.0), B (27.0), B (39.0), B (40.0), Ground_Row, Ground_Row + 18, Log));
      Lines, Metres, Original : Natural;
   begin
      Settle (Stock_Straw => False);
      Lay_Path ((22.0, 40.0, Ground_M), (48.0, 40.0, Ground_M), Lines);
      Place_Box (Stable_Box, Site, 0, Added);
      Check (Lines > 0 and then Stable_Capacity (Stable) = 2, "a path behind the second stall leaves its own right of way");
      declare
         Roof : constant Natural := Pen_At.Sheaves;
      begin
         Supply (Straw, Roof, Added);
         for Step in 1 .. 3_000 loop
            exit when Pen_At.Beds_Left = 2 or else Zone_At (Stable).Built;
            Run (1);
         end loop;
         Run (30);
         Check (Roof > 0 and then Pen_At.Sheaves_Got = Roof and then Pen_At.Beds_Left = 2
                and then Stored (Straw) = 0 and then Open_Stalls (Stable) = 0 and then Stable_Shelter.Bedded = 0,
                "a roof alone cannot furnish the stalls, sheaves" & Pen_At.Sheaves_Got'Image & " of"
                & Roof'Image & ", left in stores" & Stored (Straw)'Image);
         Supply (Straw, 1, Added);
         for Step in 1 .. 500 loop
            exit when Stable_Shelter.Bedded > 0;
            Run (1);
         end loop;
         Check (Added = 1 and then Stored (Straw) = 0 and then Pen_At.Sheaves_Got = Roof and then Pen_At.Beds_Left = 1
                and then Stable_Shelter.Bedded = 1 and then Open_Stalls (Stable) = 0,
                "one sheaf buys the first bed without changing paid thatch");
         declare
            Snap : Snapshot;
            Data : constant Bytes := Save;
            Before : constant Long_Float := Hours;
            Ok : Boolean;
         begin
            Take (Snap);
            Stall_Care (Stable);
            Give_Back (Snap);
            Hours := Before;
            Load (Data, Ok);
            Check (Ok and then Save = Data, "return to the original order before growing the shed");
         end;
         Supply (Straw, 80 - Roof - 1, Added);
      end;
      Build (Stable);
      Check (Count_In (B (27.0), B (27.0), B (39.0), B (40.0), Ground_Row, Ground_Row + 8, Plank) > 50
             and then Count_In (B (27.0), B (27.0), B (39.0), B (40.0), Ground_Row, Ground_Row + 8, Daub) = 0,
             "a new shed uses plank walls from the first bay");
      Hours := (Long_Float'Floor (Hours / 24.0) + 1.0) * 24.0 + 7.0;
      Run (15 * 60);
      Check (In_Stall (1) and then In_Stall (2), "two horses sleeping before the order");
      declare
         Z : constant Natural := Stable;
         N : constant Natural := Zone_Count;
         A : constant Shelter_View := Stable_Shelter;
         F : constant Manger_View := Manger;
         Before : constant Pen_View := Pen_At;
         P : Box_Plan;
         Ok : Boolean;
      begin
         P := Plan_Box (Stable_Box, Site, 0);
         Check (not P.Lot.Ok and then P.Where.Add_To = Z, "no extension through a working path");
         Remove_Path (32.0, 40.0, Lines, Metres);
         Original := Uprights;
         P := Plan_Box (Stable_Box, Site, 0);
         Place_Box (Stable_Box, Site, 0, Added);
         Check (Lines > 0 and then P.Lot.Ok and then P.Where.Add_To = Z and then P.Where.Bays = 5
                and then Zone_Count = N and then Stable = Z and then Added > 0 and then Stable_Capacity (Z) = 5
                and then Stable_Shelter.Corner (1) = A.Corner (1) and then Pen_At.Laid > Before.Laid / 2
                and then Pen_At.Logs_Got = Before.Logs_Got, "retain the entrance, paid timber and original site " & Box_Refusal);
         if Added > 0 then
            Check (Original > 0 and then Uprights = Original and then Pen_Rails (Z).N_Rails > 0,
                   "the order leaves every original post and the cross fence standing");
            declare
               Data : constant Bytes := Save;
            begin
               Load (Data, Ok);
               Check (Ok and then Save = Data, "resume the extension before grading its new bays");
               Check (F.Here and then Manger.Here and then F.Top = Manger.Top
                      and then F.Sheaves = Manger.Sheaves and then F.Staged = Manger.Staged,
                      "the horses keep their own feed stack and trough during the extension");
            end;
            Run (1);
            Check ((for all K in 1 .. 2 => A.Dirty (K) and then Stable_Shelter.Dirty (K)
                      and then Stable_Shelter.Wear (K) = A.Wear (K))
                   and then (for all K in 3 .. 5 => not Stable_Shelter.Dirty (K) and then Stable_Shelter.Wear (K) = 0),
                   "the original beds keep their use through expansion, the new bays start fresh");
            Check (Open_Stalls (Z) = 2 and then Stable_Shelter.Bedded = 2
                   and then (for all K in 1 .. 2 => Stall_Home (K) = Z and then In_Stall (K))
                   and then (for all K in 3 .. 5 => Stall_Home (K) = 0),
                   "keep the sleeping horses and their beds out of the new work");
            declare
               Laid : constant Natural := Pen_At.Laid;
            begin
               for Step in 1 .. 2_000 loop
                  exit when Pen_At.Laid > Laid + 30 or else Zone_At (Z).Built;
                  Run (1);
               end loop;
               declare
                  Data : constant Bytes := Save;
               begin
                  Load (Data, Ok);
                  Check (Ok and then Save = Data and then not Zone_At (Z).Built and then Pen_At.Laid > Laid
                         and then Stable_Shelter.Bedded = 2 and then Open_Stalls (Z) = 2,
                         "reload during fitting without reopening earthwork or moving the first two beds");
               end;
            end;
            declare
               use type Castle.Equipment.Action;
               Seen : Natural := 2;
            begin
               for Step in 1 .. 3_000 loop
                  exit when Zone_At (Z).Built or else Seen = 5;
                  Run (1);
                  for I in 1 .. Members loop
                     if Bedding_Phase (I) in 0.15 .. 0.85 and then Stable_Shelter.Bedded = Seen then
                        declare
                           P : constant Pen_View := Pen_At (Z);
                           At_Bed : constant Vec3 := Work_Spot (I);
                        begin
                           Check (Carrying (I) = Straw and then Carried (I) = 1
                                  and then not Shovelling (I) and then Kitchen_And_Kit (I).Kind = Castle.Equipment.Free
                                  and then Zone_On (At_Bed.X, At_Bed.Y) = Z
                                  and then Flat (Where (I), At_Bed) in 0.32 .. 0.98
                                  and then Open_Stalls (Z) = 2 and then P.Beds_Left = 5 - Seen
                                  and then P.To_Remove = 0 and then P.Laid = P.Blocks
                                  and then (for all J in 1 .. Members => J = I or else Bedding_Phase (J) < 0.0),
                                  "one worker spreads one sheaf in bay" & Natural'Image (Seen + 1)
                                  & " at" & Flat (Where (I), At_Bed)'Image & " m, old stalls still open");
                           if Seen = 3 then
                              declare
                                 Data : constant Bytes := Save;
                                 Phase : constant Float := Bedding_Phase (I);
                              begin
                                 Set_Job (I, Unassigned);
                                 Check (Bedding_Phase (I) < 0.0 and then Carried (I) = 1 and then Carrying (I) = Straw
                                        and then Stable_Shelter.Bedded = 3,
                                        "a change of work keeps the unspread sheaf in hand");
                                 declare
                                    Cancelled : constant Bytes := Save;
                                 begin
                                    Load (Cancelled, Ok);
                                    Check (Ok and then Save = Cancelled and then Bedding_Phase (I) < 0.0
                                           and then Carried (I) = 1 and then Carrying (I) = Straw
                                           and then Stable_Shelter.Bedded = 3,
                                           "reload the reassigned builder before the sheaf is returned");
                                 end;
                                 Load (Data, Ok);
                                 Check (Ok and then Save = Data and then Work_Spot (I) = At_Bed
                                        and then Bedding_Phase (I) = Phase and then Stable_Shelter.Bedded = 3
                                        and then Carried (I) = 1 and then Pen_At.Sheaves_Got = P.Sheaves_Got,
                                        "reload one bed down and the next sheaf still in hand");
                              end;
                           end if;
                           Seen := Seen + 1;
                        end;
                     end if;
                  end loop;
               end loop;
               Check (Seen = 5, "bed just the three added stalls in order");
            end;
            Build (Z);
            Check (Stable_Shelter.Bedded = 5, "the enlarged shed has five bedded stalls");
            Check (Stable_Wanted and then Stable_Extension_Site = 0 and then Room (Z) = "",
                   "a replacement is possible but the herd fits the first shed");
            Night;
         end if;
      end;
   end Grow;
begin
   for Way in Way_Index loop
      Start;
      Check_Layout (Way);
   end loop;

   Grow_Diagonal;
   --  The old fixed two-stall layout can still be standing when the
   --  player enables modular construction. It cannot accept a new bay.
   Start;
   Set_Pen_Fence (False);
   Place_Box (Stable_Box, Site, 0, Added);
   Set_Pen_Fence (True);
   Check (Added > 0 and then Stable_Capacity (Stable) = 2 and then Stable_Extension_Site = 0
          and then Room (Stable) = "Use Stable to check a second site",
          "a fixed shed offers only a second site");

   Grow;
   Settle;
   --  Leave room for two bays. The next field already belongs to another
   --  zone. A low ridge crosses the far half of the remaining paddock.
   Place_Box (Stockpile_Box, (33.0, 45.0, Ground_M), 0, Added);
   for X in B (34.0) .. B (42.0) loop
      for Y in B (31.0) .. B (38.0) loop
         for H in 0 .. Integer'Min (X - B (34.0), Y - B (31.0)) / 4 loop
            Set (X, Y, Ground_Row + H, Dirt);
         end loop;
      end loop;
   end loop;
   Changed_World;
   Index_All;
   Place_Box (Stable_Box, Site, 0, Added);
   Check (Added > 0 and then Stable_Capacity (Stable) = 2, "the earlier plot restricts the shed to two bays " & Box_Refusal);
   Build (Stable);
   declare
      R : constant Yard_Pieces_View := Pen_Rails;
   begin
      Check ((for some I in 1 .. R.N_Rails => R.Rails (I).A.Z /= R.Rails (I).B.Z)
             and then Stable_Ground.Yard_Bare = Stable_Ground.Yard, "the rails rise with the meadow above the cart yard");
   end;
   Place_Box (Stable_Box, (50.0, 31.0, Ground_M), 0, Added);
   Check (Added > 0 and then Stable_Capacity (Zone_Count) = 3, "a second site for the other three horses " & Box_Refusal);
   if Added > 0 then
      Supply (Hay, 32, Added);
      Check (Added = 32, "provide the farms' hay for the two pens");
      Build (Zone_Count);
      Check ((for all K in 1 .. 5 => Stall_Home (K) = (if K <= 2 then Stable else Zone_Count)),
             "each horse has a stall across the two sites");
      Feed_Both;
   end if;
   --  Two cramped sites must not permanently disable the Stable tool.
   --  Move the path behind the sheds and finish the last bay at either one.
   declare
      Lines, Metres : Natural;
      Second : constant Vec3 := (50.0, 31.0, Ground_M);
   begin
      Settle;
      Lay_Path ((22.0, 40.0, Ground_M), (59.0, 40.0, Ground_M), Lines);
      Place_Box (Stable_Box, Site, 0, Added);
      Build (Stable);
      Check (Stable_Extension_Site = Stable
             and then Room (Stable) = "Use Stable to check space here or try a second site",
             "one short shed offers a survey here or on open ground");
      Place_Box (Stable_Box, Second, 0, Added);
      Check (Spare_Stable > 0 and then Stable_Extension_Site = 0
             and then Room (Stable) = "" and then Room (Spare_Stable) = "",
             "no further orders while the second shed goes up");
      Build (Spare_Stable);
      Check (Stable_Capacity (Stable) = 2 and then Stable_Capacity (Spare_Stable) = 2
             and then Stable_Wanted and then not Plan_Box (Stable_Box, (13.0, 32.0, Ground_M), 0).Lot.Ok,
             "two short sites allow extension without opening another cart yard");
      declare
         P : constant Box_Plan := Plan_Box (Stable_Box, Second, 0);
         A : constant Box_Plan := Plan_Box (Stable_Box, Site, 0);
         Hint : constant String := "Use Stable here to check space for more stalls";
      begin
         Check (Stable_Extension_Site = Spare_Stable and then P.Where.Add_To = Spare_Stable and then not P.Lot.Ok
                and then Stable_Extension_Site (Stable) = Stable and then A.Where.Add_To = Stable and then not A.Lot.Ok
                and then Stable_Extension_Site (Spare_Stable) = Spare_Stable
                and then Room (Stable) = Hint and then Room (Spare_Stable) = Hint,
                "survey either short shed while the path blocks both and prefer the newer one by default");
      end;
      if Spare_Stable > 0 then
         Grow_First;
      end if;
      Remove_Path (49.0, 40.0, Lines, Metres);
      Place_Box (Stable_Box, Second, 0, Added);
      Check (Lines > 0 and then Added > 0 and then Stable_Capacity (Spare_Stable) = 3,
             "extend the second pen by the missing stall " & Box_Refusal);
      if Added > 0 then
         Check (Stable_Extension_Site = 0 and then Room (Stable) = "" and then Room (Spare_Stable) = "",
                "no further survey while the second shed grows");
         Check (Open_Stalls (Spare_Stable) = 2 and then Stall_Home (4) = Spare_Stable and then Stall_Home (5) = 0
                and then Manger_At (Spare_Stable).Here,
                "keep the second shed in use without lending its unfinished stall");
         declare
            Arm : constant Saddle_View := Saddle_Of (4);
         begin
            Check (Arm.Place = On_Arm and then Arm.Site = Spare_Stable and then Arm.Bay = 2
                   and then Saddle_Of (5).Place = With_Kit,
                   "reuse the existing saddle arm and keep the fifth horse's saddle packed");
            Cancel_Extension (Spare_Stable);
            Check (Saddle_Of (4) = Arm, "the same arm returns after restoring the order");
            Build (Spare_Stable);
            Check (Saddle_Of (4) = Arm and then Saddle_Of (5).Place = On_Arm and then Saddle_Of (5).Bay = 3,
                   "put away the fifth horse's saddle once the new bay opens");
         end;
         Check (not Stable_Wanted and then Stall_Home (5) = Spare_Stable, "the last stall serves the fifth horse");
         Check (Stable_Extension_Site = 0 and then Room (Stable) = "" and then Room (Spare_Stable) = "",
                "no more room needed when both yards serve all five horses");
      end if;
   end;
end Pasture_Checks;
