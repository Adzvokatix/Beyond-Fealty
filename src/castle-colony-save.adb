separate (Castle.Colony)
function Save return Bytes is
   Buf  : Bytes_Access := new Bytes (0 .. 65_535);
   Size : Natural := 0;

   procedure Put (V : Unsigned_64; Count : Positive) is
   begin
      if Size + Count > Buf'Length then
         declare
            Bigger : constant Bytes_Access := new Bytes (0 .. 2 * Buf'Length - 1);
         begin
            Bigger (0 .. Size - 1) := Buf (0 .. Size - 1);
            Free (Buf);
            Buf := Bigger;
         end;
      end if;
      for K in 0 .. Count - 1 loop
         Buf (Size) := Unsigned_8 (Shift_Right (V, 8 * K) and 255);
         Size := Size + 1;
      end loop;
   end Put;
   procedure Put_F (V : Float) is
   begin
      Put (Unsigned_64 (F32_Bits (V)), 4);
   end Put_F;
   procedure Put_V (V : Vec3) is
   begin
      Put_F (V.X);
      Put_F (V.Y);
      Put_F (V.Z);
   end Put_V;
   procedure Put_Heading (V : Vec3) is
   begin
      Put_F (V.X);
      Put_F (V.Y);
   end Put_Heading;
   procedure Put_B (V : Boolean) is
   begin
      Put ((if V then 1 else 0), 1);
   end Put_B;
   procedure Put_Cast (P : FB.Spot) is
   begin
      Put_V (P.Feet);
      Put_V (P.Target);
      Put_F (P.Depth_M);
      Put (Castle.Maps.Water_Kind'Pos (P.Kind), 1);
      Put (Unsigned_64 (Integer (P.Downstream) + 1), 1);
   end Put_Cast;
   procedure Put_Fishing is
      Total : Natural := 0;
   begin
      for G of Fishing_Land loop
         if G.Count > 0 then
            Total := Total + 1;
         end if;
      end loop;
      if Total = 0 then
         return;
      end if;
      Put (Fishing_Version, 2);
      Put (Unsigned_64 (Total), 1);
      for Id in Fishing_Land'Range loop
         declare
            G : FG.Ground renames Fishing_Land (Id);
         begin
            if G.Count > 0 then
               Put (Unsigned_64 (Id), 1);
               Put_F (G.X);
               Put_F (G.Y);
               Put (Unsigned_64 (G.Count), 1);
               for Rod in 1 .. G.Count loop
                  Put_Cast (G.Rods (Rod));
               end loop;
            end if;
         end;
      end loop;
   end Put_Fishing;

   Has_Camp_Housing : constant Boolean :=
     (for some H in 1 .. N_Houses => Houses (H).F.Lumber_Camp)
     or else (for some K in 1 .. N_Lots => Lots (K).F.Lumber_Camp);
   Meals : constant Boolean :=
     (for some Z in 1 .. N_Zones => Zones (Z).Fire.Delivered > 0)
     or else (for some I in 1 .. N_Members => Band (I).Carried_Stew > 0)
     or else (for some C in 1 .. N_Carts => Carts (C).Stew > 0)
     or else (for some T of Trains => T.Leader > 0 and then T.Leg in 51 .. 52);
   Has_Bay : constant Boolean :=
     (for some H in 1 .. N_Houses => Houses (H).F.Bay /= CB.No_Bay)
     or else (for some K in 1 .. N_Lots => Lots (K).F.Bay /= CB.No_Bay);
   Has_Terrace : constant Boolean :=
     (for some H in 1 .. N_Houses => Houses (H).F.Fitted)
     or else (for some K in 1 .. N_Lots => Lots (K).F.Fitted);
   function Turn_Flags (F : CB.House) return Unsigned_64 is
     (Unsigned_64 (F.Turn + 1 + (if F.Turn_Ground then 4 else 0) + (if F.Walk then 8 else 0)
                   + (if F.Fitted then 16 else 0)));
   --  A distant pile can force a bush search outside the normal rings.
   --  A newly widened ring may still have stacks waiting to be searched.
   --  Where the saved radius alone suffices, keep the existing format.
   function Needs_Index_Flag return Boolean is
     (for some X in Indexed'Range (1) =>
        (for some Y in Indexed'Range (2) =>
           Indexed (X, Y) and then Indexed_Far (X, Y) /= Beyond_Forage (X, Y)));
   Has_Exchange : constant Boolean :=
     (for some I in 1 .. N_Members => Band (I).Gear /= Needed (Band (I)));
   Has_Service : constant Boolean :=
     Wear > 1 or else Services > 0 or else Deliveries_By_Hand > 0
       or else Castle.Tool_Wear.Any_Worn (Rack_Uses)
       or else (for some I in 1 .. N_Members =>
                   Band (I).Uses /= EQ.Counts'[others => 0] or else Band (I).State >= Servicing
                   or else Band (I).Parcel.In_Hand or else Band (I).Parcel.Recipient /= 0);
   With_Lake : constant Boolean := Lake_Work.In_Use;
   With_Posts : constant Boolean := Lake_Posts.In_Use;
   With_Smoke : constant Boolean := Has_Smoking_Racks;
   Has_Finished : constant Boolean := Keep_Furniture or else (for some H of Finished => H > 0)
     or else Bundle.To_Store > 0;
   Has_Shelves : constant Boolean :=
     (Bundle.Ready and then Bundle.Kind = EQ.Make_Shelves)
     or else (for some H in 1 .. N_Houses =>
                Has_Shelf (H) or else Has_Shelf (H, True) or else Houses (H).Cut_For = EQ.Make_Shelves)
     or else (for some I in 1 .. N_Members =>
                Band (I).State in To_Bench | At_Bench and then Band (I).Project = EQ.Make_Shelves);
   Has_Seating : constant Boolean :=
     (Bundle.Ready and then Bundle.Kind = EQ.Make_Stool)
     or else (for some H in 1 .. N_Houses => Has_Stool (H) or else Houses (H).Cut_For = EQ.Make_Stool)
     or else (for some I in 1 .. N_Members =>
                Band (I).State in To_Bench | At_Bench and then Band (I).Project = EQ.Make_Stool);
   Has_Furniture : constant Boolean := Bundle.Ready
     or else (for some H in 1 .. N_Houses => Has_Table (H) or else Table_Wood (H) > 0)
     or else (for some I in 1 .. N_Members =>
                Band (I).State in To_Bench | At_Bench and then Band (I).Project = EQ.Make_Table);
   Has_Room : constant Boolean := (for some H in 1 .. N_Houses => Room_Of (H) /= EQ.Open_Shop)
     or else (for some I in 1 .. N_Members =>
                Band (I).State in To_Bench | At_Bench and then Band (I).Project >= EQ.Raise_Screen);
   Has_Shed : constant Boolean := (for some H in 1 .. N_Houses => Houses (H).Shed /= EQ.Bare)
     or else (for some I in 1 .. N_Members =>
                Band (I).State in To_Bench | At_Bench and then Band (I).Project in EQ.Extension);
   Has_Quarter : constant Boolean := Shop > 0 or else (Staged_Wood > 0 and then Staged_At > 0)
     or else (for some Z in 1 .. N_Zones => Zones (Z).Craft)
     or else (for some H in 1 .. N_Houses => Houses (H).Bench)
     or else (not Bench_Stands and then (for some N of Made_Kit => N > 0));
   Has_Bench : constant Boolean := Bench_Stands or else Staged_Wood > 0
     or else (for some I in 1 .. N_Members => Band (I).State in To_Bench | At_Bench);
   Longer : constant Boolean := (for some Z of Zones (1 .. N_Zones) => Agr.Long_Layout (Z.Fields));
   Heated : constant Boolean := Home_Fires.Present;
   Expanded : constant Boolean := (for some Z in 1 .. N_Zones => Zones (Z).Fields.Groups > 1);
   Surveyed : constant Boolean := Longer or else Expanded or else
     (for some Z in 1 .. N_Zones => Zones (Z).Fields.Retry > 0
        or else (for some S of Zones (Z).Fields.Strips (1 .. Agr.Limit (Zones (Z).Fields)) => Agr.Marked (S)));
   In_Work : constant Boolean := Surveyed and then
     ((for some Z in 1 .. N_Zones => (for some S of Zones (Z).Fields.Strips (1 .. Agr.Limit (Zones (Z).Fields)) => S.Bed.Turned > 0))
      or else (for some M of Band (1 .. N_Members) => M.Farm_Z > 0));
   Contoured : constant Boolean := (for some Z in 1 .. N_Zones => Zones (Z).Bays > 0);
   --  Dressing may outlast the yard that supplied it. A spadeful
   --  already on its way also counts even if the heap is now empty.
   With_Cleanout : constant Boolean :=
     (for some M of Band (1 .. N_Members) => Cleanout (M))
     or else (for some Z of Zones (1 .. N_Zones) => (for some L of Z.Dung.Sweepings => L.Day > 0));
   With_Compost : constant Boolean := With_Cleanout or else
     (for some M of Band (1 .. N_Members) => M.Muck_From > 0)
     or else (for some Z of Zones (1 .. N_Zones) =>
                Z.Dung.Fresh + Z.Dung.Ripe > 0 or else Z.Dung.Dropped > 0
                or else (Z.Purpose = Farmstead and then
                  (for some S of Z.Fields.Strips (1 .. Agr.Limit (Z.Fields)) =>
                     Agr.Marked (S) and then (for some K in 1 .. S.Bays => S.Dressed (K)))));
   --  Freight and orders can outlast the orchard. Leave the old array
   --  widths intact for settlements with neither skeps nor hive goods.
   With_Catch : constant Boolean :=
     Drops_N > 0 or else Asking (Fish) or else Demand (Fish) > 0 or else Reserves (Fish) > 0 or else In_Pot_N (Fish) > 0
     or else (for some M of Band (1 .. N_Members) => M.Carry = Fish or else M.Fetch = Fish)
     or else (for some C of Cells (1 .. N_Cells) => C.Kind = Fish)
     or else (for some Z in 1 .. N_Zones => Zones (Z).Got (Fish) > 0)
     or else (for some J in 1 .. N_Carts => Carts (J).Load (Fish) > 0);
   With_Apiary : constant Boolean := Apiaries.Present or else Sweetened
     or else (for some M of Band (1 .. N_Members) => M.Carry in Hive_Goods or else M.Fetch in Hive_Goods)
     or else (for some C of Cells (1 .. N_Cells) => C.Kind in Hive_Goods)
     or else (for some K in Hive_Goods =>
                Asking (K) or else Demand (K) > 0 or else Reserves (K) > 0 or else In_Pot_N (K) > 0
                or else (for some Z in 1 .. N_Zones => Zones (Z).Got (K) > 0)
                or else (for some J in 1 .. N_Carts => Carts (J).Load (K) > 0));
   Planted : constant Boolean := (for some K in 1 .. N_Trees => Trees (K).Planted > 0)
     or else (for some I in 1 .. N_Members => Band (I).Row_Z /= 0);
   Banked : constant Boolean := (for some Z in 1 .. N_Zones => Zones (Z).Banks /= No_Bank);
   Harvest : constant Boolean :=
     (for some Z in 1 .. N_Zones =>
        (for some S of Zones (Z).Fields.Strips (1 .. Agr.Limit (Zones (Z).Fields)) => S.Bed.Reaped > 0 or else S.Last_Harvest > 0))
     or else (for some M of Band (1 .. N_Members) =>
                M.Produce.Farm > 0 or else M.State in Pulling_Roots | Cutting_Grain);
   --  The first yard stays in the old slots. Empty replacement yards
   --  and one-site settlements keep the original encoding.
   First_Feed : constant Feed_Stock := (if Stable = 0 then (others => <>) else Zones (Stable).Fodder);
   --  A yard being emptied retains the second slot until its last
   --  sheaf has found room. No new stable can be placed meanwhile.
   Second : constant Natural := (if Leaving_Stable > 0 then Leaving_Stable else Spare_Stable);
   Other_Feed : constant Feed_Stock := (if Second = 0 then (others => <>) else Zones (Second).Fodder);
   With_Other_Feed : constant Boolean := Second > 0 and then
     (Other_Feed.Staged_N + Other_Feed.Trough_N > 0 or else (for some M of Band (1 .. N_Members) => M.Other_Feed));
   With_Hay : constant Boolean :=
     (for some Z in 1 .. N_Zones => (for some S of Zones (Z).Fields.Strips (1 .. Agr.Limit (Zones (Z).Fields)) => S.Cut.Summer > 0))
       or else (for some M of Band (1 .. N_Members) => M.Carry = Hay or else M.State in Mowing | Lifting_Hay)
       or else (for some C of Cells (1 .. N_Cells) => C.Kind = Hay)
       or else (for some C of Carts => C.Load (Hay) > 0)
       or else First_Feed.Staged_Hay + First_Feed.Trough_Hay > 0 or else Asking (Hay);
   Dated : constant Boolean := Fresh_Meat.Oldest_Tick /= 0
     or else (for some M of Band (1 .. N_Members) => M.Why = Rail_Full);
   procedure Put_Cuts (Stock : Cuts.Stock) is
   begin
      Put (Unsigned_64 (Cuts.Pounds (Stock)), 2);
      for P in 1 .. Cuts.Pounds (Stock) loop
         Put (Unsigned_64 (Cuts.Oldest (Stock, P - 1)), 4);
      end loop;
   end Put_Cuts;

   Aside : constant Boolean := (for some C of Carcasses (1 .. N_Carcasses) => C.Aside)
     or else (for some M of Band (1 .. N_Members) => M.State in Verge_Trip);
   Addressed : constant Boolean := Loose_Furniture and then (Bundle.Intended.Home > 0 or else Bundle.Intended.For_Stock);
   Clearance : constant Boolean := (for some K in 1 .. N_Piles => Piles (K).Clear_First)
     or else (for some I in 1 .. N_Members =>
                Band (I).State in To_Store | Storing and then Band (I).Cell = 0 and then Band (I).Pile > 0);
   Version : constant Natural :=
     (if Full_Caravan and then Pitch_Work then Save_Version
      elsif Full_Caravan then 114
      elsif (for some P of Outer_Pitches => P.Z > 0.0) then 113
      elsif Drinking_Water then 111
      elsif Household_Start then 110
      elsif (for some H in 1 .. N_Houses => Store_Of (H).Wall /= WR.No_Space) then 108
      elsif Cargo_Steps then 107
      elsif Crock_Steps then 106
      elsif Wait_For_Crock then 105
      elsif Clear_Turns then 104
      elsif Forest_Frontage then 103
      elsif Gable_Lifts then 102
      elsif Frame_Steps then 101
      elsif Ladder_Returns then 100
      elsif Idle_Returns then 99
      elsif Ladder_Logs then 98
      elsif Ladder_Handling then 97
      elsif Climbing then 96
      elsif Rack_Orders then 95
      elsif Sickles then 94
      elsif Site_Tools then 93
      elsif Task_Tools then 92
      elsif Workshop_Delivery.Hand > 0 then 91
      elsif With_Smoke or else Has_Finished then 90 elsif Has_Shelves then 89 elsif Has_Seating then 88
      elsif Has_Furniture then 87 elsif Has_Room then 86
      elsif Has_Shed then 85 elsif Has_Quarter then 84 elsif Has_Bench then 83
      elsif Has_Service then 82 elsif Has_Exchange then 81
      elsif Has_Terrace then 80 elsif Has_Bay or else Needs_Index_Flag then 79
      elsif Meals then 78 elsif Has_Camp_Housing then 77 else 76);
   Last_Kind : constant Item_Kind :=
     (if With_Catch then Fish elsif With_Apiary then Wax elsif With_Hay then Hay
      elsif Version >= 110 then Vegetable_Seed else Ladder);
   Scaffold_Hands : Natural := 0;
   With_Setup, With_Deck : Boolean := False;
   With_Lodges : constant Boolean := Lodges.Present;
begin
   for M of Band (1 .. N_Members) loop
      if M.Stage_Tick > 0 then
         Scaffold_Hands := Scaffold_Hands + 1;
         With_Setup := With_Setup or else M.Stage_Tick <= Scaffold_Setup_Ticks;
         With_Deck := With_Deck or else M.Wing /= 0;
      end if;
   end loop;
   if Drops_N > 0 then
      Put (Loose_Version, 2);
      Put (Unsigned_64 (Drops_N), 1);
      for K in 1 .. Drops_N loop
         Put_V (Dropped_Fish (K).Place);
         Put (Unsigned_64 (Dropped_Fish (K).Count), 1);
      end loop;
   end if;
   if With_Lake then
      Put (Lake_Version, 2);
   end if;
   if With_Posts then
      Put (Post_Version, 2);
   end if;
   if With_Smoke then
      Put (Smoke_Version, 2);
   end if;
   if Fisheries.Present then
      pragma Assert (Fisheries.Valid);
      Put (Shore_Version, 2);
   end if;
   if With_Lodges then
      pragma Assert (Lodges.Valid);
      Put (Lodge_Version, 2);
      Put_F (Lodges.Reach);
   end if;
   if not AG.All_In (Poles) then
      pragma Assert (Anglers.Valid);
      Put (Rod_Version, 2);
      for R of Poles loop
         Put (AG.Step'Pos (R.Doing), 1);
         Put (Unsigned_64 (R.Hand), 1);
         Put (Unsigned_64 (R.Bank), 1);
         Put (Unsigned_64 (R.Place), 1);
         if With_Lake then
            Put (Unsigned_64 (R.Lake), 2);
         end if;
         Put_V (R.Loose);
      end loop;
   end if;
   if With_Catch then
      Put (Catch_Version, 2);
      Put (Unsigned_64 (Demand (Fish)), 2);
      Put (Unsigned_64 (Reserves (Fish)), 2);
      Put (Unsigned_64 (In_Pot_N (Fish)), 4);
   end if;
   Put_Fishing;
   if Loan.Cart > 0 or else Retry_Early > Tick_N then
      Put (Early_Version, 2);
   end if;
   if Rack_Move.Phase /= RD.Established then
      Put (Rack_Delivery_Version, 2);
      Put (RD.Stage'Pos (Rack_Move.Phase), 1);
      Put_V (Rack_Move.Target.Base);
      Put_Heading (Rack_Move.Target.X);
      if RD.Pending (Rack_Move) then
         if Rack_Move.Phase in RD.Folding | RD.Moving then
            Put_V (Rack_Move.Origin.Base);
            Put_Heading (Rack_Move.Origin.X);
         end if;
         Put (Train_Goods.Rack_Load'Pos (Rack_Move.Next), 1);
         Put (Unsigned_64 (Rack_Move.Hand), 2);
         Put (Unsigned_64 (Rack_Move.Relief), 2);
         Put_V (Rack_Move.Loose);
         for N of Rack_Move.Items loop
            Put (Unsigned_64 (N), 2);
         end loop;
      end if;
   end if;
   if Granaries.Present then
      Put (Granary_Version, 2);
   end if;
   if With_Compost then
      Put ((if With_Cleanout then Cleanout_Version else Compost_Version), 2);
   end if;
   if Portable.Phase /= At_Rack then
      pragma Assert (Scaffold_Hands = 0);
      Put (Scaffold_Trip_Version, 2);
   elsif With_Deck then
      --  Only the shared frame can extend. Older crews already
      --  aloft keep the narrow frames they started with.
      pragma Assert (Scaffold_Hands = 1);
      Put (Scaffold_Deck_Version, 2);
   elsif Scaffold_Hands > 0 then
      --  Keep the original rung clock unless someone is setting up
      --  or packing a bay. Everyone in the trailer uses the same clock.
      Put ((if With_Setup then Scaffold_Setup_Version else Scaffold_Version), 2);
   end if;
   if With_Other_Feed then
      Put (Manger_Version, 2);
   end if;
   if (for some M of Band (1 .. N_Members) => M.Role = Grown_Child) then
      Put (Growth_Version, 2);
   end if;
   --  A household forces a newer layout even if the opening kit predates
   --  shovels or sickles. The rack saves wear for occupied hooks only.
   if Household_Start and then not Sickles then
      Put (Tool_Rules_Version, 2);
      Put ((if Task_Tools then 0 else 1) + (if Issue_Shovels then 0 else 2)
           + (if Issue_Sickles then 0 else 4), 1);
   end if;
   if Word.Stage /= No_Word then
      Put (Counsel_Version, 2);
   end if;
   if Longer then
      Put (Long_Version, 2);
   end if;
   if Heated then
      Put (Ember_Version, 2);
   end if;
   if Expanded then
      Put (Expanded_Version, 2);
   end if;
   if With_Apiary then
      Put (Apiary_Version, 2);
   end if;
   if Contoured then
      Put (Pasture_Version, 2);
   end if;
   if Planted then
      Put (Orchard_Version, 2);
   end if;
   if Banked then
      Put (Pen_Bank_Version, 2);
   end if;
   if Harvest then
      Put (Harvest_Version, 2);
   end if;
   if With_Hay then
      Put (Hay_Version, 2);
      Put (Unsigned_64 (First_Feed.Staged_Hay), 2);
      Put (Unsigned_64 (First_Feed.Trough_Hay), 2);
   end if;
   if In_Work then
      Put (Sowing_Version, 2);
   end if;
   if Surveyed then
      Put (Fields_Version, 2);
   end if;
   if Dated then
      Put (Cuts_Version, 2);
   end if;
   if Aside then
      Put (Verge_Version, 2);
   end if;
   if Addressed then
      Put (Address_Version, 2);
   end if;
   if Clearance then
      Put (Timber_Version, 2);
   end if;
   Put (Unsigned_64 (Version), 2);
   Put (Unsigned_64 (Tick_N), 4);
   Put_F (Left_Over);
   Put (F64_Bits (Now_Hours), 8);
   Put_B (Stake_Set);
   Put_V (Stake_At);
   Put (Band_Seed, 8);
   Put (Unsigned_64 (N_Paths), 2);
   for K in 1 .. N_Paths loop
      Put_V (Path_List (K).A);
      Put_V (Path_List (K).B);
   end loop;
   Put (Unsigned_64 (N_Cells), 2);
   for K in 1 .. N_Cells loop
      Put_V (Cells (K).Centre);
      Put (Unsigned_64 (Item_Kind'Pos (Cells (K).Kind)), 1);
      Put (Unsigned_64 (Cells (K).Count), 4);
   end loop;
   declare
      N : Natural := 0;
   begin
      for X in Indexed'Range (1) loop
         for Y in Indexed'Range (2) loop
            if Indexed (X, Y) then
               N := N + 1;
            end if;
         end loop;
      end loop;
      Put (Unsigned_64 (N), 4);
      for X in Indexed'Range (1) loop
         for Y in Indexed'Range (2) loop
            if Indexed (X, Y) then
               Put (Unsigned_64 (X), 2);
               Put (Unsigned_64 (Y), 2);
            end if;
         end loop;
      end loop;
   end;
   Put (Unsigned_64 (N_Bushes), 4);
   for K in 1 .. N_Bushes loop
      declare
         Bu : Bush renames Bushes (K);
      begin
         Put_V (Bu.Centre);
         Put_F (Bu.Radius);
         Put (Unsigned_64 (Bu.N), 2);
         for J in 1 .. Bu.N loop
            Put (Unsigned_64 (Bu.Blocks (J).X), 2);   --  block rows and columns: never negative
            Put (Unsigned_64 (Bu.Blocks (J).Y), 2);
            Put (Unsigned_64 (Bu.Blocks (J).Z), 2);
         end loop;
         Put (Unsigned_64 (Bu.Ripe), 2);
         Put (F64_Bits (Bu.Regrow_At), 8);
      end;
   end loop;
   Put (Unsigned_64 (N_Members), 1);
   for I in 1 .. N_Members loop
      declare
         M : Member renames Band (I);
      begin
         Put (M.Seed, 8);
         Put_B (M.Child);
         Put_B (M.Elder);
         if Version >= 109 then
            Put (Unsigned_64 (M.Household), 1);
            Put (Unsigned_64 (Household_Role'Pos (M.Role)), 1);
         end if;
         Put (Unsigned_64 (M.Name), 1);
         Put (Unsigned_64 (Job_Kind'Pos (M.Job)), 1);
         Put_V (M.Pos);
         Put (Unsigned_64 (Task_State'Pos (M.State)), 1);
         Put (Unsigned_64 (Why_Idle'Pos (M.Why)), 1);
         Put (Unsigned_64 (M.Bush), 4);
         Put (Unsigned_64 (M.Cell), 4);
         Put_V (M.Goal);
         Put (Unsigned_64 (Item_Kind'Pos (M.Carry)), 1);
         Put (Unsigned_64 (M.Carried), 2);
         Put_F (M.Work);
         Put_F (M.Wait);
         Put_F (M.Speed);
         Put_V (M.Spot);
         Put (Unsigned_64 (M.Thoughts), 4);
         Put (Unsigned_64 (M.Check_Tick), 4);
         for F of M.Fails loop
            Put (Unsigned_64 (F.Bush), 4);
            Put (Unsigned_64 (F.Until_Tick), 4);
         end loop;
         --  the way it is going, so a save resumes exactly where it was
         Put (Unsigned_64 (Castle.Nav.Outcome'Pos (M.Route.Result))
              + (if Version >= 87 and then M.Replan then Replan_Bit else 0), 1);
         Put (Unsigned_64 (M.Route.N), 2);
         for K in 1 .. M.Route.N loop
            Put_V (M.Route.Pts (K).P);
            Put_F (M.Route.Pts (K).T);
            Put_F (M.Route.Pts (K).D);
         end loop;
         Put (Unsigned_64 (M.Route.N_Stamps), 1);
         for K in 1 .. M.Route.N_Stamps loop
            Put (Unsigned_64 (Integer (M.Route.Stamps (K).CX)), 2);
            Put (Unsigned_64 (Integer (M.Route.Stamps (K).CY)), 2);
         end loop;
         Put_B (M.Route.Overflow);
         Put (Unsigned_64 (M.Leg), 2);
         Put_F (M.Along);
         Put_F (M.Pace);
      end;
   end loop;
   --  version 2
   for I in 1 .. N_Members loop
      Put (Unsigned_64 (Band (I).Tree), 2);
      Put (Unsigned_64 (Band (I).Pile), 2);
   end loop;
   Put_B (Apples_Safe);
   Put (Unsigned_64 (Reserves (Wood)), 4);
   Put (Unsigned_64 (N_Felled), 4);
   Put (Unsigned_64 (N_Trees), 2);
   for K in 1 .. N_Trees loop
      declare
         T : Tree_Rec renames Trees (K);
      begin
         Put (Unsigned_64 (T.I), 2);
         Put (Unsigned_64 (T.J), 2);
         Put (Unsigned_64 (Tree_Kind'Pos (T.Info.Kind)), 1);
         Put (Unsigned_64 (T.Info.Bx), 2);
         Put (Unsigned_64 (T.Info.By), 2);
         Put (Unsigned_64 (T.Info.Bz), 2);
         Put (Unsigned_64 (T.Info.Trunk_W), 1);
         Put (Unsigned_64 (T.Info.Trunk_H), 1);
         Put_B (T.Down);
      end;
   end loop;
   Put (Unsigned_64 (N_Piles), 2);
   for K in 1 .. N_Piles loop
      Put_V (Piles (K).Centre);
      Put_F (Piles (K).Turn);
      Put (Unsigned_64 (Piles (K).Count), 1);
      if Clearance then
         Put_B (Piles (K).Clear_First);
      end if;
   end loop;
   --  version 3
   for I in 1 .. N_Members loop
      Put (Unsigned_64 (Item_Kind'Pos (Band (I).Fetch)), 1);
      Put (Unsigned_64 (Band (I).Tgt.X), 2);
      Put (Unsigned_64 (Band (I).Tgt.Y), 2);
      Put (Unsigned_64 (Band (I).Tgt.Z), 2);
   end loop;
   for K of V3_Kinds loop
      Put (Unsigned_64 (Reserves (K)), 2);
   end loop;
   Put_B (Trees_Pending);
   for X in Indexed'Range (1) loop
      for Y in Indexed'Range (2) loop
         if Indexed (X, Y) then
            Put (Unsigned_64 (Sources (X, Y) or (if Version >= 79 and then Indexed_Far (X, Y) then Far_Index_Bit else 0)), 1);
         end if;
      end loop;
   end loop;
   --  version 4
   for K in 1 .. N_Piles loop
      Put (Unsigned_64 (Piles (K).Owner), 1);
   end loop;
   for K in V4_Kinds loop
      Put (Unsigned_64 (Demand (K)), 2);
   end loop;
   --  version 5
   declare
      H : constant Castle.Herds.Bytes := Castle.Herds.Save;
   begin
      Put (Unsigned_64 (H'Length), 4);
      for K in H'Range loop
         Put (Unsigned_64 (H (K)), 1);
      end loop;
   end;
   --  version 6
   for I in 1 .. N_Members loop
      Put (Unsigned_64 (Band (I).Prey), 2);
      if With_Lodges and then Band (I).State in To_Lodge | To_Lookout | Stalking | Aiming then
         Put (Unsigned_64 (Band (I).Hunt_Z), 2);
         Put (Unsigned_64 (Band (I).Lead), 2);
      end if;
      Put (Unsigned_64 (Band (I).Prize), 1);
      Put (Unsigned_64 (Band (I).Cell2), 2);
   end loop;
   Put (Unsigned_64 (Reserves (Meat)), 2);
   Put_B (Deer_Safe);
   Put (Unsigned_64 (N_Kills), 4);
   Put (Unsigned_64 (N_Shots), 4);
   Put (Unsigned_64 (N_Carcasses), 1);
   for K in 1 .. N_Carcasses loop
      declare
         C : Carcass_Rec renames Carcasses (K);
      begin
         Put_B (C.Used);
         if With_Lodges and then C.Used then
            Put_B (C.To_Village);
         end if;
         Put_V (C.Centre);
         Put_F (C.Turn);
         Put (Unsigned_64 (Castle.Deer.Class'Pos (C.Class)), 1);
         Put_B (C.Lying);
         Put (Unsigned_64 (C.Holder), 1);
         Put (Unsigned_64 (C.Owner), 1);
         if Aside then
            Put_B (C.Aside);
         end if;
      end;
   end loop;
   --  version 7
   Put_B (Needs_On);
   Put (Unsigned_64 (N_Eaten), 4);
   for I in 1 .. N_Members loop
      Put_F (Band (I).Fed);
      Put (Unsigned_64 (Band (I).Ration), 2);
   end loop;
   --  version 8
   for K in V8_Kinds loop
      Put (Unsigned_64 (Demand (K)), 2);
      Put (Unsigned_64 (Reserves (K)), 2);
   end loop;
   Put_B (Camp_Set);
   Put_V (Camp_At);
   Put (Unsigned_64 (Seats_Laid), 1);
   Put (Unsigned_64 (Fire_Logs), 2);
   Put_F (Fuel_H);
   Put (Unsigned_64 (Pot_Stew), 4);
   Put (Unsigned_64 (Pot_Raw), 4);
   Put (Unsigned_64 (Pot_Meat), 4);
   Put_B (Cook_Chosen);
   Put (Unsigned_64 (N_Cooked), 4);
   Put (Unsigned_64 (N_Burnt), 4);
   for K in To_V8_Kinds loop
      Put (Unsigned_64 (In_Pot_N (K)), 4);
      Put (Unsigned_64 (Raw_Eaten_N (K)), 4);
   end loop;
   Put (Unsigned_64 (N_Pulled_All), 4);
   Put (Unsigned_64 (N_Pulled), 2);
   for K in 1 .. N_Pulled loop
      Put (Unsigned_64 (Pulled (K).P.X), 2);
      Put (Unsigned_64 (Pulled (K).P.Y), 2);
      Put (Unsigned_64 (Pulled (K).P.Z), 2);
      Put (F64_Bits (Pulled (K).At_H), 8);
   end loop;
   for K in 1 .. N_Trees loop
      Put (Unsigned_64 (Trees (K).Apples), 2);
      Put (Unsigned_64 (Trees (K).Apple_Year + 1), 2);
   end loop;
   for I in 1 .. N_Members loop
      declare
         M : Member renames Band (I);
      begin
         Put_B (M.From_Pot);
         Put (Unsigned_64 (M.Seat), 1);
         Put_B (M.Had_Stew);
         Put (Unsigned_64 (M.Due), 2);
         Put (Unsigned_64 (Camp_Use'Pos (M.Use_For)), 1);
         Put_B (M.Fends);
         Put_F (M.Mood);
         Put_F (M.Empty_H);
         Put_B (M.Is_Dead);
      end;
   end loop;
   Put (Unsigned_64 (N_Deaths), 1);
   --  version 9
   for K in V9_Kinds loop
      Put (Unsigned_64 (Demand (K)), 2);
      Put (Unsigned_64 (Reserves (K)), 2);
      Put (Unsigned_64 (In_Pot_N (K)), 4);
      Put (Unsigned_64 (Raw_Eaten_N (K)), 4);
   end loop;
   if With_Apiary then
      for K in Hive_Goods loop
         Put (Unsigned_64 (Demand (K)), 2);
         Put (Unsigned_64 (Reserves (K)), 2);
      end loop;
      Put (Unsigned_64 (In_Pot_N (Honey)), 4);
      Put_B (Sweetened);
   end if;
   for I in 1 .. N_Members loop
      Put (Unsigned_64 (Band (I).Grain), 2);
   end loop;
   Put (Unsigned_64 (Store_Days), 1);   --  version 10
   --  version 11: the zones, the zone of each stockpile cell, each member's director
   Put (Unsigned_64 (N_Zones), 2);
   for Z in 1 .. N_Zones loop
      Put (Unsigned_64 (Zone_Kind'Pos (Zones (Z).Kind)), 1);
      Put_V (Zones (Z).Lo);
      Put_V (Zones (Z).Hi);
      Put (Unsigned_64 (Zones (Z).Cells), 2);
      if Zones (Z).Kind = Fisher_Zone then
         Put_V (Zones (Z).Shore.Centre);
         Put (Unsigned_64 (Zones (Z).Shore.Way), 1);
         Put_Cast (Zones (Z).Shore.Stand);
      end if;
   end loop;
   for K in 1 .. N_Cells loop
      Put (Unsigned_64 (Cells (K).Zone), 2);
   end loop;
   Put (Unsigned_64 (Camp_Zone_N), 2);
   for I in 1 .. N_Members loop
      Put (Unsigned_64 (Band (I).Director + 1), 1);   --  0: the player; 1: no one; then the members
   end loop;
   --  version 12: skills.  How many there are is stored, so a blob written
   --  before a skill was added still loads.
   Put_B (Skills_On);
   Put (Skill_Kind'Pos (Skill_Kind'Last) + 1, 1);
   for I in 1 .. N_Members loop
      for S in Skill_Kind loop
         Put (F64_Bits (Band (I).Skill (S)), 8);
      end loop;
   end loop;
   --  version 13: the demand chain: on or off, and whether each good is
   --  being asked for (food, then each kind; how many kinds is stored, so a
   --  blob written before a kind was added still loads)
   Put_B (Chain_On);
   Put_B (Food_Asking);
   Put (Item_Kind'Pos (Last_Kind) + 1, 1);
   for K in Nothing .. Last_Kind loop
      Put_B (Asking (K));
   end loop;
   --  version 14: each zone's ground (the way its lot lies, and its strips
   --  of block columns); whether the camp takes labour, and the fire's dying down
   for Z in 1 .. N_Zones loop
      Put_F (Zones (Z).Turn);
      Put (Unsigned_64 (Zones (Z).N), 4);
      for K in Zones (Z).First + 1 .. Zones (Z).First + Zones (Z).N loop
         Put (Unsigned_64 (Unsigned_16'Mod (Integer (Runs (K).Y))), 2);
         Put (Unsigned_64 (Unsigned_16'Mod (Integer (Runs (K).X0))), 2);
         Put (Unsigned_64 (Unsigned_16'Mod (Integer (Runs (K).X1))), 2);
         Put (Unsigned_64 (Unsigned_16'Mod (Integer (Runs (K).Z))), 2);
      end loop;
   end loop;
   Put_B (Labour_On);
   Put_F (Ember_H);
   --  and what is built on each zone: whether it stands and what has been
   --  delivered for it (how many kinds is stored); the patch of the camp's
   --  ground each member is at
   for Z in 1 .. N_Zones loop
      Put_B (Zones (Z).Built);
      Put (Item_Kind'Pos (Last_Kind) + 1, 1);
      for K in Nothing .. Last_Kind loop
         Put (Unsigned_64 (Zones (Z).Got (K)), 2);
      end loop;
   end loop;
   for I in 1 .. N_Members loop
      Put (Unsigned_64 (Band (I).Patch), 2);
   end loop;
   --  version 15: how far the band is looking for what the camp's building
   --  takes; the stretch of path, and the metre of it, each member is at
   Put_F (Far_Reach);
   Put_F (Stone_From);
   for I in 1 .. N_Members loop
      Put (Unsigned_64 (Band (I).Site_Seg), 2);
      Put (Unsigned_64 (Band (I).Site_M), 1);
   end loop;
   --  version 16: how many hands extra tasks may take, as set (0: by the
   --  rule); whether a path is laid a stretch to a serf, and the metres each
   --  member has laid since it was given one
   Put (Unsigned_64 (Hands_Set), 1);
   Put_B (Stretches_On);
   for I in 1 .. N_Members loop
      Put (Unsigned_64 (Band (I).Site_Laid), 1);
   end loop;
   --  and whether a camp's floor is levelled, and the level of this one's (-1: left as it lies)
   Put_B (Level_On);
   Put (Unsigned_64 (Unsigned_16'Mod (Camp_Level)), 2);
   Put (Unsigned_64 (Sod_Bits), 2);
   Put (Unsigned_64 (Cut_Left_N), 2);          --  (as last counted: who does what goes by them)
   Put (Unsigned_64 (Fill_Left_N), 2);
   --  and what is asked and kept of the kinds added since
   for K in V16_Kinds loop
      Put (Unsigned_64 (Demand (K)), 2);
      Put (Unsigned_64 (Reserves (K)), 2);
   end loop;
   --  version 20: housing.  The houses (each one's zone, seed, place, the
   --  way it faces, its pad's level, its door's way to the path, whose it is, how far it is built, what
   --  has been carried to it and what of that is not yet laid: its size and
   --  openings are its seed's, and what it takes is counted from its
   --  blueprint), and the house and patch of ground each builder is at
   Put (Unsigned_64 (House_Serial), 2);
   Put (Unsigned_64 (N_Houses), 1);
   for H in 1 .. N_Houses loop
      declare
         Hs : House_Rec renames Houses (H);
      begin
         Put (Unsigned_64 (Hs.Zone), 2);
         Put (Hs.Seed, 8);
         if Version >= 77 then
            Put_B (Hs.F.Lumber_Camp);
            if Hs.F.Lumber_Camp or else Version >= 109 then
               Put (Unsigned_64 (Hs.Bunkmate), 1);
               Put_B (Hs.Second_Bed);
            end if;
            if Version >= 109 then
               for Bed of Hs.Middle_Beds loop
                  Put (Unsigned_64 (Bed.Resident), 1);
                  Put_B (Bed.Made);
               end loop;
            end if;
            if Hs.F.Lumber_Camp and then Version >= 79 then
               Put_B (Hs.F.Bay /= CB.No_Bay);
            end if;
         end if;
         if Hut_Zone (Hs.Zone) then
            --  The survey fixes both axes, the turn about the centre,
            --  the openings and the order of every course.
            Put (Hut_Record, 1);
            Put_B (Hs.Raze);
            if With_Smoke then
               Put_B (Hs.Smoking_Rack);
            end if;
            if With_Posts then
               Put_B (Hs.Lake_Paused);
               Put (Unsigned_64 (Hs.Fisher), 1);
            end if;
            if With_Lake then
               Put (Unsigned_64 (Hs.Hooked), 1);
               Put (Unsigned_64 (Hs.Catch_Tick), 4);
            end if;
         else
            --  (26: what it is; a storehouse's yard)
            Put (Unsigned_64 (Castle.Buildings.Building_Kind'Pos (Hs.F.Kind)), 1);
            if Hs.F.Kind = Castle.Buildings.Storehouse then
               Put (Unsigned_64 (Hs.F.W), 1);          --  (44: its walls, as it was begun)
               Put (Unsigned_64 (Hs.F.D), 1);
               Put (Unsigned_64 (Unsigned_16'Mod (Hs.F.Yard_U0)), 2);
               Put (Unsigned_64 (Unsigned_16'Mod (Hs.F.Yard_U1)), 2);
               Put (Unsigned_64 (Unsigned_16'Mod (Hs.F.Yard_V0)), 2);
               Put (Unsigned_64 (Unsigned_16'Mod (Hs.F.Yard_V1)), 2);
               Put (Unsigned_64 (Unsigned_16'Mod (Hs.F.Gate_U)), 2);
               Put (Unsigned_64 (Hs.F.Covers), 1);
               for K in 1 .. Hs.F.Covers loop
                  Put (Unsigned_64 (Unsigned_16'Mod (Hs.F.Cover_U (K))), 2);
               end loop;
            end if;
            Put (Unsigned_64 (Unsigned_16'Mod (Hs.F.Fx)), 2);
            Put (Unsigned_64 (Unsigned_16'Mod (Hs.F.Fy)), 2);
            Put ((if Hs.F.Vx > 0 then 0 elsif Hs.F.Vx < 0 then 1 elsif Hs.F.Vy > 0 then 2 else 3), 1);
            Put (Unsigned_64 (Unsigned_16'Mod (Hs.F.Pad)), 2);
            Put (Unsigned_64 (Hs.F.Door_Run), 1);
            Put (Unsigned_64 (Unsigned_16'Mod (Hs.F.Door_Row)), 2);
            for U in Hs.F.Front'Range loop           --  (its front yard, as it was placed)
               Put (Unsigned_64 (Hs.F.Front (U)), 1);
            end loop;
            Put (Unsigned_64 (Hs.F.Reach_L), 1);       --  (and how far its ground reaches to a neighbour's)
            Put (Unsigned_64 (Hs.F.Reach_R), 1);
            Put_B (Hs.F.Truss);                        --  (31: how it was begun)
            Put_B (Hs.F.Sill);
            Put_B (Hs.Raze);                           --  (and whether it is marked for razing)
            Put_B (Hs.F.Jambs);                        --  (32: plank beside its windows, a hovel's ridge beam)
            Put_B (Hs.F.Ridge);
            --  (36: the eighth of a turn it is drawn by, and 1; 37: and 4 if its ground is made where it is drawn)
            --  (40: and 8 if it is walked where it is drawn)
            --  The two orders differ only inside the unfinished gable.
            Put (Turn_Flags (Hs.F) + (if Hs.F.Gable_Courses and then Part_Gable (Hs) then 32 else 0), 1);
            if Is_Granary (Hs.F) then                  --  (144: and what a granary is)
               Put_F (Hs.F.Piv_U);
               Put_F (Hs.F.Piv_V);
            end if;
            if Is_Store (Hs.F) then                    --  (39: what a storehouse drawn turned is turned about)
               Put_F (Hs.F.Piv_U);
               Put_F (Hs.F.Piv_V);
               --  (41: 1 if its coverings' roofs are smoothed, and 2 if its fence is laid in pieces)
               --  (and, with no new version: 4 if its stockyard's way in is at the low end of its front, 8 if
               --  at the high end, in a corner of the zone.  A build of before reads neither: it had no such
               --  way, and says the blob is bad.)
               Put (Unsigned_64 ((if Hs.F.Smooth_Covers then 1 else 0) + (if Hs.F.Fence_Pieces then 2 else 0)
                                 + 4 * Hs.F.Way_End), 1);
            end if;
         end if;
         Put (Unsigned_64 (Hs.Got (Stone)), 2);
         Put (Unsigned_64 (Hs.Lying (Stone)), 2);
         Put (Unsigned_64 (Hs.Stone_Left), 2);
         Put (Unsigned_64 (Hs.Owner), 1);
         Put_B (Hs.Bed);
         Put_B (Hs.Pad_Done);
         Put_B (Hs.Built);
         Put (Unsigned_64 (Hs.Placed), 2);
         Put (Unsigned_64 (Hs.Got (Wood)), 2);
         Put (Unsigned_64 (Hs.Got (Straw)), 2);
         Put (Unsigned_64 (Hs.Lying (Wood)), 2);
         Put (Unsigned_64 (Hs.Lying (Straw)), 2);
      end;
   end loop;
   for I in 1 .. N_Members loop
      Put (Unsigned_64 (Band (I).Site), 1);
      Put (Unsigned_64 (Band (I).Site_Patch), 2);
   end loop;
   --  beds: whether the band makes them, the straw in them all, and each
   --  member's own at the camp
   Put_F (Pace_Now);                     --  (and the band's pace)
   Put_B (Beds_On);
   Put (Unsigned_64 (Bed_Sheaves), 2);
   for I in 1 .. N_Members loop
      Put_B (Band (I).Bed);
      Put_V (Band (I).Bed_At);
      Put (Unsigned_64 (Band (I).Bed_Has), 1);
      Put_B (Band (I).Placed);
      Put_F (Band (I).Bed_Dir);
      Put (Unsigned_64 (Band (I).Bed_Lo + 1), 2);
      Put (Unsigned_64 (Band (I).Bed_Hi + 1), 2);
   end loop;
   --  the lots laid out for the houses still to begin (each one's house is
   --  the design of its serial's seed)
   Put (Unsigned_64 (N_Lots), 1);
   Put_B (Lots_Are_Short);
   for K in 1 .. N_Lots loop
      declare
         F : Castle.Buildings.House renames Lots (K).F;
      begin
         Put (Unsigned_64 (Lots (K).Zone), 2);
         if Version >= 77 then
            Put_B (F.Lumber_Camp);
            if Version >= 79 and then F.Lumber_Camp then
               Put_B (F.Bay /= CB.No_Bay);
            end if;
         end if;
         Put (Unsigned_64 (Unsigned_16'Mod (F.Fx)), 2);
         Put (Unsigned_64 (Unsigned_16'Mod (F.Fy)), 2);
         Put ((if F.Vx > 0 then 0 elsif F.Vx < 0 then 1 elsif F.Vy > 0 then 2 else 3), 1);
         Put (Unsigned_64 (Unsigned_16'Mod (F.Pad)), 2);
         Put (Unsigned_64 (F.Door_Run), 1);
         Put (Unsigned_64 (Unsigned_16'Mod (F.Door_Row)), 2);
         for U in F.Front'Range loop
            Put (Unsigned_64 (F.Front (U)), 1);
         end loop;
         Put (Turn_Flags (F), 1);
      end;
   end loop;
   --  the pass's fourth round (23): whether the cook keeps a pot's fill;
   --  curing, the lord's cart and its salt, what salting has kept and lost;
   --  what is asked and kept of the kinds added with it
   Put_B (Hold_On);
   Put_B (Curing_On);
   Put_B (Cart_Set);
   Put_B (Cart_Tried);
   Put_V (Cart_P);
   Put_B (Cart_X);
   Put (Unsigned_64 (Cart_Salt_N), 2);
   Put (Unsigned_64 (N_Salted), 4);
   Put (Unsigned_64 (N_Unsalted), 4);
   Put (Unsigned_64 (N_Meat_Lost), 4);
   for K in V23_Kinds loop
      Put (Unsigned_64 (Demand (K)), 2);
      Put (Unsigned_64 (Reserves (K)), 2);
   end loop;
   if Version >= 110 then
      for K in Cart_Provision loop
         Put (Unsigned_64 (Cart_Stores (K)), 2);
         Put (Unsigned_64 (Demand (K)), 2);
         Put (Unsigned_64 (Reserves (K)), 2);
      end loop;
      Put (Unsigned_64 (Raw_Eaten_N (Ration_Bread)), 4);
   end if;
   if Version >= 111 then
      if Version >= 112 then
         Put_B (Drinking_On);
      end if;
      if Version >= 113 then
         for P of Outer_Pitches loop
            Put_V (P);
         end loop;
      end if;
      if Version >= 115 then
         Put_B (Canvas_On);
         for P of Tent_Kit loop
            Put_B (P.Here);
            Put (Unsigned_64 (P.Hand), 1);
            Put_B (P.Loose.Z > 0.0);
            if P.Loose.Z > 0.0 then
               Put_V (P.Loose);
            end if;
         end loop;
      end if;
      if Version >= 116 then
         for T of Bindings loop
            Put (Unsigned_64 (T.Hand), 1);
            Put_F (T.Folded);
            if Version >= 117 then
               Put (Tent_Transfer'Pos (T.Transfer), 1);
            end if;
         end loop;
      end if;
      Put (Unsigned_64 (Drawn_Pails), 4);
      for I in 1 .. N_Members loop
         Put (Unsigned_64 (Band (I).Drink_At), 4);
         Put (Unsigned_64 (Band (I).Drinks), 4);
      end loop;
   end if;
   --  ladders: whether roofs are thatched from them, those made and lost,
   --  the one standing at each house, the one each member is going for
   Put_B (Ladders_On);
   Put (Unsigned_64 (N_Ladders), 2);
   Put (Unsigned_64 (N_Ladders_Lost), 2);
   for H in 1 .. N_Houses loop
      Put (Unsigned_64 (Houses (H).Ladder), 1);
      Put_V (Houses (H).Ladder_P);
      Put (Unsigned_64 (Houses (H).Ladder_Fells), 1);
   end loop;
   for I in 1 .. N_Members loop
      Put (Unsigned_64 (Band (I).Ladder_Of), 1);
   end loop;
   --  the fifth round (24): whether a hole under a path is filled as it is laid
   Put_B (Holes_On);
   --  the lord's cart pulled into a stockpile (25): whether it is, the way it
   --  points, whether it is in tow and by whom, the place held for it, where
   --  it was lifted from
   Put_B (Pull_On);
   Put_F (Cart_Turn);
   Put_B (Cart_Towed);
   Put (Unsigned_64 (Cart_By), 1);
   Put_B (Cart_Bound);
   Put_V (Goal_P);
   Put_F (Goal_Turn);
   Put_V (Cart_From);
   --  the stockpile's first pass (26): how many may be builders at once
   Put (Unsigned_64 (Builders_Cap), 1);
   Put_F (Least_M);                     --  and how large a stockpile has to be,
   Put_B (Overflow_On);                 --  whether one gets overflow places, and which places they are
   for K in 1 .. N_Cells loop
      Put_B (Cells (K).Overflow);
   end loop;
   --  the storehouse: whether it is asked for, the stake's day, whether the
   --  request has been made, its house; the places closed for it
   Put_B (Store_On);
   Put (Unsigned_64 (Unsigned_16'Mod (Stake_Day)), 2);
   Put_B (Store_Asked);
   Put (Unsigned_64 (Store_House), 1);
   for K in 1 .. N_Cells loop
      Put_B (Cells (K).Closed);
   end loop;
   --  the storehouse used (28): each place's fitting and whether its shelf
   --  or barrel is made; whether a stockman and a carpenter are made, who,
   --  and whether water is brought in
   for K in 1 .. N_Cells loop
      Put (Unsigned_64 (Fitting'Pos (Cells (K).Fit)), 1);
      --  (2: a second barrel on the first; only of a barrel's place, as the loader reads it)
      Put ((if Cells (K).Second and then Cells (K).Fit in Meat_Barrel | Water_Barrel then 2
            elsif Cells (K).Made then 1 else 0), 1);
      if Version >= 111 and then Cells (K).Fit = Water_Barrel then
         Put (Unsigned_64 (Cells (K).Served), 1);
      end if;
   end loop;
   Put_B (Keep_On);
   Put (Unsigned_64 (Keeper_N), 1);
   Put_B (Carp_On);
   Put (Unsigned_64 (Carp_N), 1);
   Put_B (Water_Is_On);
   Put (Unsigned_64 (Store_Built_By), 1);
   --  the playtest round of 2026-11-18 (29): the stores' last places kept, the
   --  one stockpile placed, long grass cut from the top, bushes shared
   Put (Unsigned_64 (Last_N), 2);
   Put_B (One_Pile_On);
   Put_B (Top_Cut_On);
   Put_B (Share_On);
   --  the stockyard (30): which zone is it, and whether its ground is levelled
   for Z in 1 .. N_Zones loop
      Put_B (Zones (Z).Yard);
   end loop;
   Put_B (Yard_Level_On);
   Put_B (Move_On);
   --  the next pass of his notes (31): whoever stands where a block goes steps aside, a path
   --  levelled as it is laid, and how a house begun from now on is made: its roof's timbers,
   --  its windows' timber (each house's own with the house, above)
   Put_B (Way_On);
   Put_B (Path_Level_On);
   Put_B (Truss_On);
   Put_B (Sill_On);
   --  his answers of 2026-11-19 (32): who is set to building, one a member
   for I in 1 .. N_Members loop
      Put_B (Band (I).Build_First);
   end loop;
   --  how far the foresters look for a tree (33), and whether they look further than the work radius
   Put_F (Wood_Reach);
   Put_B (Wood_Far_On);
   Put_F (Wood_From);                        --  (34)
   Put_F (Food_Reach);                       --  (35)
   Put_F (Haul_Reach);
   Put_B (Turn_On);                          --  (36: whether a hovel beside a path at 45 degrees is turned)
   Put_B (Turn_Ground_On);                   --  (37: and its ground made where it is drawn)
   Put_B (Keep_Off_On);                      --  (37: and that ground kept off by who walks)
   declare                                   --  (and the trees none could get to, each until when)
      N : Natural := 0;
   begin
      for K in 1 .. N_Trees loop
         if Trees (K).No_Way_Till > Tick_N then
            N := N + 1;
         end if;
      end loop;
      Put (Unsigned_64 (N), 2);
      for K in 1 .. N_Trees loop
         if Trees (K).No_Way_Till > Tick_N then
            Put (Unsigned_64 (K), 2);
            Put (Unsigned_64 (Trees (K).No_Way_Till), 4);
         end if;
      end loop;
   end;
   --  (38: whether the band is told of ways that are not there, and what it has been told)
   Put_B (Ways_Told_On);
   declare
      N : Natural := 0;
   begin
      for T of Told loop
         if T.Until_Tick > Tick_N then
            N := N + 1;
         end if;
      end loop;
      Put (Unsigned_64 (N), 2);
      for T of Told loop
         if T.Until_Tick > Tick_N then
            Put (Unsigned_64 (T.Id), 4);
            Put (Unsigned_64 (T.Until_Tick), 4);
         end if;
      end loop;
   end;
   Put_B (Yard_Turn_On);                     --  (39: whether a stockyard beside a path at 45 degrees is laid out along it)
   Put_B (Hovel_Walk_On);                    --  (40: whether a hovel placed turned is walked where it is drawn)
   Put_B (Smooth_Covers_On);                 --  (41: whether a storehouse begun from now on has its coverings'
   Put_B (Fence_Pieces_On);                  --  roofs smoothed, and its fence laid in pieces along a turned yard)
   Put_B (Box_On);                           --  (42: whether the player's stockpile is put down whole with its
   for Z in 1 .. N_Zones loop                --  path, and the frame of each zone that was)
      Put_B (Zones (Z).Placed);
      if Zones (Z).Placed then
         Put (Unsigned_64 (Unsigned_16'Mod (Zones (Z).Fx)), 2);
         Put (Unsigned_64 (Unsigned_16'Mod (Zones (Z).Fy)), 2);
         Put (Unsigned_64 (Zones (Z).Way), 1);
         --  (the square the colony was founded on, where it was founded with its walls outside its
         --  floor: that, and the rings kept outside its four sides, two bits a side, over the blocks
         --  of its frame, which are fewer than 128.  A square of before the rule, and every other
         --  zone, is saved as it always was, to the byte.)
         --  (blob 75: and a stockpile that keeps a strip round it for its walls, Set_Pile_Rim, says so by the bit
         --  of 16,384: no other zone's frame has that bit, the square's rings being the camp's zone's alone)
         --  (blob 76: one whose walls are stepped in it, Set_Wall_Steps, says how many rings it keeps instead, one
         --  to three, by 4,096 each: 16,384 is still the strip of one ring walled sheer)
         --  (and since 2026-12-13, Set_Deep_Strips: a fourth ring by the bit of 32,768, which no frame had, and
         --  4,096 over it for each ring more should the most ever be raised: the range of a value widened, the
         --  blob as it was)
         Put (Unsigned_64 (Zones (Z).Along_B
                           + (if Z = Camp_Zone_N and then Camp_Square and then Square_Outside
                              then 128 + 256 * (Square_Strip (1) + 4 * Square_Strip (2) + 16 * Square_Strip (3)
                                                + 64 * Square_Strip (4))
                              elsif Zones (Z).Rim > 0 and then Zones (Z).Stepped
                              then (if Zones (Z).Rim <= 3 then 16#1000# * Zones (Z).Rim
                                    else 16#8000# + 16#1000# * (Natural'Min (Rim_Most_B, Zones (Z).Rim) - 4))
                              elsif Zones (Z).Rim > 0 then 16#4000#
                              else 0)), 2);
      end if;
   end loop;
   Put_B (Camp_Square);                      --  (43: whether the colony was founded on a square)
   for Z in 1 .. N_Zones loop                --  (46: which stockpiles are ordered removed)
      Put_B (Zones (Z).Leaving);
   end loop;
   Put_B (Full_On);                          --  (45: whether a house begun from now on has the fuller truss,
   for H in 1 .. N_Houses loop               --  and which houses have)
      Put_B (Houses (H).F.Full);
   end loop;
   Put_B (Arrival_On);                       --  (47: the arrival: whether the band walks in, whether it has
   Put_B (Band_Placed);                      --  been put on its way, the kit cart, the horses, and each
   Put (Unsigned_64 (N_Carts), 1);           --  cart on its way in with its leader)
   for K in 2 .. N_Carts loop
      declare
         C : Cart_Rec renames Carts (K);
      begin
         Put_B (C.Set);
         Put_V (C.P);
         Put_B (C.X);
         Put (Unsigned_64 (C.Salt), 2);
         Put_F (C.Turn);
         Put_B (C.Towed);
         Put (Unsigned_64 (C.By), 1);
         Put_B (C.Bound);
         Put_V (C.Goal_P);
         Put_F (C.Goal_Turn);
         Put_V (C.From);
      end;
   end loop;
   Put (Unsigned_64 (N_Horses), 1);
   for K in 1 .. N_Horses loop
      Put_B (Horses (K).Here);
      Put_V (Horses (K).P);
      Put_F (Horses (K).Turn);
      Put (Unsigned_64 (Horses (K).Coat), 1);
      Put (Unsigned_64 (Horses (K).Cart), 1);
      if Version >= 112 then
         Put (Unsigned_64 (Horses (K).Rider), 1);
      end if;
      if Version >= 114 then
         Put (Unsigned_64 (Horses (K).Rail), 1);
         if Horses (K).Rail > 0 then
            Put (Unsigned_64 (Horses (K).Corner), 1);
            Put_V (Horses (K).Stand);
         elsif Version >= 118 then
            Put_B (Horses (K).Stepping_Aside);
            if Horses (K).Stepping_Aside then
               Put_V (Horses (K).Stand);
            end if;
         end if;
      end if;
   end loop;
   for K in 1 .. (if Version >= 112 then Max_Carts else 2) loop
      declare
         T : Train_Rec renames Trains (K);
      begin
         Put (Unsigned_64 (T.Leader), 1);
         if T.Leader > 0 then
            Put (Unsigned_64 (T.Horse), 1);
            Put (Unsigned_64 (T.Cart), 1);
            Put (Unsigned_64 (T.Leg), 1);
            Put_V (T.Stand);
            Put_B (T.Stand_X);
            Put_F (T.Stand_Turn);
            Put_V (T.Behind);
            Put_V (T.Ahead);
            Put_V (T.Out_P);
            Put_V (T.Home);
            Put_F (T.Hold);
            Put (Unsigned_64 (T.N), 1);
            for J in 1 .. T.N loop
               Put_V (T.Crumbs (J));
            end loop;
         end if;
      end;
   end loop;
   Put (Unsigned_64 (First_Feed.Staged_N), 2);         --  (48: the stable's straw for its horses: at its place, in its
   Put (Unsigned_64 (First_Feed.Trough_N), 2);         --  trough)
   Put_B (Stable_Stalls_On);                --  (49: whether a stable placed from now on has its stalls, and
   for Z in 1 .. N_Zones loop               --  which stable has)
      if Zones (Z).Kind = Stable_Zone then
         Put_B (Zones (Z).Stalls);
         if Contoured then
            declare
               Zn : Zone_Rec renames Zones (Z);
               --  Older surveys have no detail byte except for a
               --  partial run of beds. Keep those values unchanged.
               Used : constant Boolean := (for some W of Zn.Wear => W > 0);
               Detail : constant Natural := Zn.Straw_Down + 8 * Zn.First_Share
                 + (if Used then 64 else 0) + (if Zn.Boarded_Stalls then 128 else 0);
            begin
               Put (Unsigned_64 (Zn.Bays + 16 * Zn.Growing_From + (if Zn.Fitting_Bays then 128 else 0)
                                 + (if Detail > 0 then 8 else 0)), 1);
               if Detail > 0 then
                  Put (Unsigned_64 (Detail), 1);
               end if;
               if Used then
                  for Bay in 1 .. Zn.Bays loop
                     Put (Unsigned_64 (Zn.Wear (Bay) + (if Zn.Dirty (Bay) then 8 else 0)), 1);
                     if Zn.Wear (Bay) > 0 then
                        Put (Unsigned_64 (Zn.Last_Night (Bay)), 4);
                     end if;
                  end loop;
               end if;
               if With_Compost and then Zn.Boarded_Stalls and then not Zn.Leaving then
                  Put (Unsigned_64 (Zn.Dung.Fresh), 1);
                  Put (Unsigned_64 (Zn.Dung.Ripe), 1);
                  Put (Unsigned_64 (Zn.Dung.Day), 4);
                  Put (Unsigned_64 (Zn.Dung.Dropped), 4);
                  if Zn.Dung.Dropped > 0 then
                     Put_V (Zn.Dung.Loose);
                  end if;
                  if With_Cleanout then
                     for L of Zn.Dung.Sweepings (1 .. Zn.Bays) loop
                        Put (Unsigned_64 (L.Day), 4);
                        if L.Day > 0 then
                           Put_V (L.Point);
                        end if;
                     end loop;
                  end if;
               end if;
            end;
         end if;
      end if;
   end loop;
   Put_B (Stable_Flat_On);                  --  (50: whether a stable with its stalls placed from now on is
   for Z in 1 .. N_Zones loop               --  built flat, and which stable is)
      if Zones (Z).Kind = Stable_Zone then
         Put_B (Zones (Z).Flat);
      end if;
   end loop;
   Put_B (Stable_Night_On);                 --  (51: whether the horses go into their stalls at night, and each
   for K in 1 .. N_Horses loop              --  horse's night: where it is, its leg, where that leg ends)
      Put (Unsigned_64 (Horses (K).Night), 1);
      Put (Unsigned_64 (Horses (K).Leg), 1);
      Put_V (Horses (K).Goal);
   end loop;
   Put_B (Stable_Way_Out_On);               --  (blob 52) whether a stable placed from now on shuts nobody in
   for Z in 1 .. N_Zones loop               --  by its building, and which stable does not
      if Zones (Z).Kind = Stable_Zone then
         Put_B (Zones (Z).Way_Out);
      end if;
   end loop;
   Put_B (Stable_Whole_On);                 --  (blob 53) whether a stable placed from now on takes the whole
   for Z in 1 .. N_Zones loop               --  of its box, and which stable does
      if Zones (Z).Kind = Stable_Zone then
         Put_B (Zones (Z).Whole);
      end if;
   end loop;
   Put_B (Stable_Beaten_On);                --  (blob 54) whether a stable placed from now on has its yard beaten,
   for Z in 1 .. N_Zones loop               --  and which stable has
      if Zones (Z).Kind = Stable_Zone then
         Put_B (Zones (Z).Beaten);
      end if;
   end loop;
   for K in 1 .. N_Carts loop               --  (blob 55) (55: each cart's bed aslant or square, and the
      Put (Unsigned_64 (Carts (K).Slant + 1), 1);          --  place each train is taking a cart to)
   end loop;
   for K in Trains'Range loop
      if Trains (K).Leader > 0 then
         Put (Unsigned_64 (Trains (K).Stand_Slant + 1), 1);
      end if;
   end loop;
   Put_B (Zone_Level_On);                   --  (blob 56) whether a zone's ground is made at its path's height,
   for Z in 1 .. N_Zones loop               --  (blob 56) and the level each stable was given when it was placed
      if Zones (Z).Kind = Stable_Zone then
         Put (Unsigned_64 (Zones (Z).Pad), 2);   --  (blob 56)
      end if;
   end loop;
   Put_B (Stable_Turn_On);                  --  (blob 57) (57: whether a stable is put down beside a path at 45 degrees)
   Put_B (Hands_On);                        --  (blob 58) (58: the stockhands' switch, and who they are)
   for K in Hand_N'Range loop
      Put (Unsigned_64 (Hand_N (K)), 1);
   end loop;
   Put_B (Haul_Carts_On);                   --  (blob 59) (59: a stockhand's cart: the switch, what each cart holds,
   for K in 1 .. N_Carts loop               --  and what each train is at)
      Put (Unsigned_64 (Carts (K).Loads), 1);
      for Kd in Nothing .. Last_Kind loop
         Put (Unsigned_64 (Carts (K).Load (Kd)), 2);
      end loop;
   end loop;
   for K in Trains'Range loop
      if Trains (K).Leader > 0 then
         Put (Unsigned_64 (Trains (K).Haul), 1);
         Put (Unsigned_64 (Trains (K).Pile), 2);
         Put (Unsigned_64 (Trains (K).Phase), 1);
      end if;
   end loop;
   Put_B (Clear_Pen_On);                    --  (blob 60) (60: the faults of a stockhand's cart mended: a cart clear of
                                            --  the pen,
   Put_B (Cart_Ways_On);                    --  a cart's own way,
   Put_B (Eight_Ways_On);                   --  eight ways for a cart's shafts,
   Put_B (Rounds_On);                       --  the stockhands' rounds with the horses)
   Put_B (Bed_Clear_On);                    --  (blob 61) (61: a cart's bed and its horse clear)
   Put_B (End_Turns_On);                    --  (blob 62) (62: turned about at the end of the path; taking goods out:
   Put_B (Deliveries_On);                   --  its switch, and the hovel each train delivers to)
   for K in Trains'Range loop
      if Trains (K).Leader > 0 then
         Put (Unsigned_64 (Trains (K).Site), 2);
      end if;
   end loop;
   Put_B (Hand_Turns_On);                   --  (blob 63) (63: turned about by hand: its switch, and the side of the
   for K in Trains'Range loop               --  cart each train turns it about on and how far over, plus 3: 3 none)
      if Trains (K).Leader > 0 then
         Put (Unsigned_64 (Trains (K).Side + 3), 1);
      end if;
   end loop;
   Put_B (Slower_Hunger_On);                --  (blob 64) (64: slower to get hungry)
   Put_B (Fuller_Stew_On);                  --  (blob 65) (65: stew more filling)
   --  (blobs 66 to 68 had here the switch of the builders' help unloading, and the train of each builder at it:
   --  taken out on his word of 2026-12-04, blob 69)
   Put_B (Carp_Aside_On);                   --  (blob 67) (67: the carpenter left out of the builders)
   Put_B (Eat_Ahead_On);                    --  (blob 68) (68: eating ahead of hunger)
   Put_B (Beside_On);                       --  (blob 70) (70: paths side by side, and a cart keeping to a road:
   Put_B (Cart_Roads_On);                   --  their switches)
   Put_B (Purpose_On);                      --  (blob 71) (71: a stockpile designated for a purpose: its switch,
   for Z in 1 .. N_Zones loop               --  and what each zone is designated for)
      Put (Unsigned_64 (Pile_Purpose'Pos (Zones (Z).Purpose)), 1);
   end loop;
   Put_B (Yard_Fire_On);                    --  (blob 72) (72: a lumber yard's campfire: its switch, and each zone's:
   for Z in 1 .. N_Zones loop               --  whether it has a place; where, what has been brought for its
      Put_B (Zones (Z).Fire.Set);           --  building, whether it stands, how it burns, the logs it has taken)
      if Zones (Z).Fire.Set then
         Put_F (Zones (Z).Fire.Spot.X);
         Put_F (Zones (Z).Fire.Spot.Y);
         Put_F (Zones (Z).Fire.Spot.Z);
         Put (Unsigned_64 (Zones (Z).Fire.Stones), 1);
         Put (Unsigned_64 (Zones (Z).Fire.Logs), 1);
         Put_B (Zones (Z).Fire.Built);
         Put_F (Zones (Z).Fire.Fuel_H);
         Put_F (Zones (Z).Fire.Ember_H);
         Put (Unsigned_64 (Zones (Z).Fire.Burnt), 4);
      end if;
   end loop;
   Put_B (Flat_On);                         --  (blob 73) (73: a stockpile made one level, and its banks walled in
   Put_B (Pile_Walls_On);                   --  stone: their switches, read every second after one is put down)
   Put_B (Pile_Labour_On);                  --  (blob 74) (74: and its ground the band's to make level, read so too)
   if Version >= 78 then
      for Z in 1 .. N_Zones loop
         Put (Unsigned_64 (Zones (Z).Fire.Stew), 2);
         Put (Unsigned_64 (Zones (Z).Fire.Delivered), 4);
      end loop;
      for C in 1 .. N_Carts loop
         Put (Unsigned_64 (Carts (C).Stew), 2);
      end loop;
      for I in 1 .. N_Members loop
         Put (Unsigned_64 (Band (I).Meal_Zone), 2);
         Put (Unsigned_64 (Band (I).Carried_Stew), 2);
      end loop;
   end if;
   if Version >= 81 then
      for I in 1 .. N_Members loop
         if Version >= 92 then
            Put (Duty_Kind'Pos (Band (I).Duty), 1);
            Put (Rack_Plan'Pos (Band (I).After_Rack), 1);
            if Version >= 96 then
               Put (Unsigned_64 (Band (I).Rung_Site), 1);
               Put (Unsigned_64 (Band (I).Climb_Tick), 1);
               if Version >= 97 then
                  Put (Unsigned_64 (Band (I).Lift_Tick), 1);
                  if Version >= 98 then
                     Put (Unsigned_64 (Band (I).Ladder_Log), 4);
                  end if;
               end if;
            end if;
         end if;
         for T in EQ.Tool'First .. Last_Tool (Version) loop
            Put_B (Band (I).Gear (T));
         end loop;
         if Version >= 89 then
            for T in EQ.Tool'First .. Last_Tool (Version) loop
               Put_B (Band (I).Shelved (T));
            end loop;
         end if;
      end loop;
   end if;
   if Version >= 82 then
      Put (Unsigned_64 (Wear), 2);
      Put (Unsigned_64 (Services), 4);
      Put (Unsigned_64 (Deliveries_By_Hand), 4);
      for I in 1 .. N_Members loop
         for T in EQ.Tool'First .. Last_Tool (Version) loop
            Put (Unsigned_64 (Band (I).Uses (T)), 2);
         end loop;
         declare
            P : Tool_Load renames Band (I).Parcel;
         begin
            Put (Unsigned_64 (P.Recipient), 1);
            Put_B (P.In_Hand);
            if P.In_Hand or else P.Recipient /= 0 then
               Put (EQ.Tool'Pos (P.Which), 1);
               Put (Unsigned_64 (P.Uses), 2);
            end if;
         end;
      end loop;
      --  The reader needs the new supply before counting occupied hooks.
      if Version >= 83 then
         Put_B (Bench_Stands);
         Put (Unsigned_64 (Staged_Wood), 1);
         if Version >= 84 then
            Put (Unsigned_64 (Shop), 1);
            Put (Unsigned_64 ((if Staged_Wood = 0 then 0 else Staged_At)), 1);
            for Z in 1 .. N_Zones loop
               Put_B (Zones (Z).Craft);
            end loop;
            for H in 1 .. N_Houses loop
               Put_B (Houses (H).Bench);
               if Version >= 85 then
                  Put (EQ.Shed_Stage'Pos (Shed_Of (H)), 1);
                  if Version >= 86 then
                     Put (EQ.Room_Stage'Pos (Room_Of (H)), 1);
                     Put (Unsigned_64 (Rack_Logs (H)), 1);
                     if Version >= 108 then
                        Put (WR.Eave'Pos (Store_Of (H).Wall), 1);
                        Put (WR.Store_Stage'Pos (Store_Of (H).Stage), 1);
                        Put (Unsigned_64 (Store_Of (H).Logs), 1);
                     end if;
                  end if;
               end if;
            end loop;
            if Version >= 85 then
               Put_B (Staged_Wood > 0 and then Staged_Outside);
            end if;
         end if;
         for P in EQ.Product loop
            Put (Unsigned_64 (Made_Kit (EQ.Output (P))), 1);
         end loop;
         for I in 1 .. N_Members loop
            if Band (I).State in To_Bench | At_Bench or else Band (I).Use_For = For_Workshop then
               Put (EQ.Project'Pos (Band (I).Project), 1);
               if Band (I).Use_For = For_Workshop then
                  Put (Unsigned_64 (Band (I).Supply_To), 1);
               end if;
            end if;
         end loop;
      end if;
      if Version >= 87 then
         for H in 1 .. N_Houses loop
            Put_B (Has_Table (H));
            Put (Unsigned_64 (Table_Wood (H)), 1);
            if Version >= 88 then
               Put_B (Has_Stool (H));
               Put (EQ.Project'Pos (Houses (H).Cut_For) - EQ.Project'Pos (EQ.Make_Table), 1);
            end if;
            if Version >= 89 then
               for Fitted of Houses (H).Shelves loop
                  Put_B (Fitted);
               end loop;
            end if;
         end loop;
         if Version >= 90 then
            Put_B (Keep_Furniture);
            for Kind in EQ.Furniture loop
               if Kind in EQ.Household_Piece or else With_Smoke then
                  Put (Unsigned_64 (Finished (Kind)), 1);
               end if;
            end loop;
         end if;
         Put_B (Bundle.Ready);
         if Bundle.Ready then
            if Version >= 88 then
               Put (EQ.Project'Pos (Bundle.Kind) - EQ.Project'Pos (EQ.Make_Table), 1);
               if Bundle.Kind = EQ.Make_Shelves then
                  Put_B (Bundle.Second);
               end if;
            end if;
            Put (Unsigned_64 (Bundle.Source), 1);
            Put (Unsigned_64 (Bundle.Home), 1);
            if Version >= 90 then
               Put (Unsigned_64 (Bundle.From_Store), 1);
               Put (Unsigned_64 (Bundle.To_Store), 1);
            end if;
            if Loose_Furniture then
               Put_V (Bundle.Ground);
               if Addressed then
                  Put (Unsigned_64 (Bundle.Intended.Home), 1);  --  zero goes back to the current storehouse
                  Put_B (Bundle.Intended.Second);
               end if;
            end if;
         end if;
      end if;
      declare
         Stock : constant EQ.Counts := Kit_On_Rack;
      begin
         for T in EQ.Tool'First .. Last_Tool (Version) loop
            for S in 1 .. Stock (T) loop
               Put (Unsigned_64 (Hook_Uses (T, S)), 2);
            end loop;
         end loop;
      end;
   end if;
   if Dated then
      for C of Cells (1 .. N_Cells) loop
         if C.Kind = Meat then
            Put_Cuts (C.Fresh);
         end if;
      end loop;
      for M of Band (1 .. N_Members) loop
         if M.Carry = Meat then
            Put_Cuts (M.Fresh);
         end if;
      end loop;
      for T of Carts (1 .. N_Carts) loop
         if T.Load (Meat) > 0 then
            Put_Cuts (T.Fresh);
         end if;
      end loop;
   end if;
   if Surveyed then
      for Z of Zones (1 .. N_Zones) loop
         if Z.Purpose = Farmstead then
            Put (Unsigned_64 (Z.Fields.Year), 4);
            Put (Unsigned_64 (Z.Fields.Retry), 4);
            Put (Agr.Course'Pos (Z.Fields.First), 1);
            if Longer then
               Put_B (Z.Fields.Longer);
            end if;
            if Expanded then
               Put (Unsigned_64 (Z.Fields.Groups), 1);
            end if;
            for S of Z.Fields.Strips (1 .. Agr.Limit (Z.Fields)) loop
               Put_B (Agr.Marked (S));
               if Agr.Marked (S) then
                  Put_V (S.Centre);
                  Put (Unsigned_64 (S.Way), 1);
                  Put (Unsigned_64 (S.Bays), 1);
                  for K in 1 .. (if S.Bays > Agr.Short_Bays then S.Bays else 1) loop
                     Put_B (S.Water (K));
                  end loop;
                  if In_Work then
                     Put (Unsigned_64 (S.Bed.Turned), 1);
                     Put (Agr.Crop_Kind'Pos (S.Bed.Crop), 1);
                     Put (Unsigned_64 (S.Bed.Sown), 1);
                     for K in 1 .. S.Bed.Sown loop
                        Put (Unsigned_64 (S.Bed.When_Sown (K)), 4);
                     end loop;
                  end if;
                  if With_Hay then
                     Put (Unsigned_64 (S.Cut.Summer), 4);
                     Put (Unsigned_64 (S.Cut.Mown), 1);
                     Put (Unsigned_64 (S.Cut.Green), 1);
                     Put (Unsigned_64 (S.Cut.Dry_At), 4);
                     Put_B (S.Cut.Cleared);
                  end if;
                  if Harvest then
                     Put (Unsigned_64 (S.Bed.Reaped), 1);
                     Put (Unsigned_64 (S.Last_Harvest), 4);
                  end if;
                  if With_Compost then
                     for K in 1 .. S.Bays loop
                        Put_B (S.Dressed (K));
                     end loop;
                  end if;
               end if;
            end loop;
         end if;
      end loop;
   end if;
   if In_Work then
      for M of Band (1 .. N_Members) loop
         Put (Unsigned_64 (M.Farm_Z), 2);
         if M.Farm_Z > 0 then
            Put (Unsigned_64 (M.Land), 1);
            Put (Unsigned_64 (M.Pass), 1);
            if With_Compost then
               Put (Unsigned_64 (M.Muck_From), 2);
               Put_B (M.Muck_Full);
            end if;
         end if;
      end loop;
   end if;
   if Harvest then
      for M of Band (1 .. N_Members) loop
         Put (Unsigned_64 (M.Produce.Farm), 2);
         Put (Unsigned_64 (M.Produce.Pips), 1);
         Put (Unsigned_64 (M.Produce.Sheaves), 1);
      end loop;
   end if;
   if Banked then
      for Z in 1 .. N_Zones loop
         if Zones (Z).Kind = Stable_Zone then
            for K in 0 .. Max_Pen_Ring / 8 - 1 loop
               declare
                  Bits : Unsigned_64 := 0;
               begin
                  for J in 0 .. 7 loop
                     if Zones (Z).Banks (8 * K + J + 1) then
                        Bits := Bits + 2 ** J;
                     end if;
                  end loop;
                  Put (Bits, 1);
               end;
            end loop;
         end if;
      end loop;
   end if;
   if Planted then
      for K in 1 .. N_Trees loop
         Put (Unsigned_64 (Trees (K).Planted), 2);
      end loop;
      for I in 1 .. N_Members loop
         Put (Unsigned_64 (Band (I).Row_Z), 2);
      end loop;
   end if;
   if With_Apiary then
      for Z in 1 .. N_Zones loop
         declare
            H : Bee_Yard renames Zones (Z).Hives;
         begin
            Put_B (H.Ordered);
            if H.Ordered then
               Put_B (H.Set);
               Put_B (H.Built);
               Put_V (H.Bench);
               Put_F (H.Yaw);
               Put (Unsigned_64 (H.Skeps), 1);
               Put (Unsigned_64 (H.Occupied), 1);
               Put (Unsigned_64 (H.Cut), 1);
               Put (Unsigned_64 (H.Harvest), 2);
            end if;
         end;
      end loop;
      for K in 1 .. N_Trees loop
         if Trees (K).Swarmed /= 0 then
            Put (Unsigned_64 (K), 2);
            Put (Unsigned_64 (Trees (K).Swarmed), 2);
         end if;
      end loop;
      Put (0, 2);
      for M of Band (1 .. N_Members) loop
         Put (Unsigned_64 (M.Bee_Z), 2);
         if M.Bee_Z /= 0 then
            Put (Bee_Job'Pos (M.Bee_Task), 1);
            Put (Unsigned_64 (M.Bee_Tree), 2);
         end if;
      end loop;
   end if;
   if Heated then
      for H in 1 .. N_Houses loop
         Put ((if Hearth_Hours (H) > 0.0 then Unsigned_64 (Houses (H).Warm_Until) else 0), 4);
      end loop;
      for M of Band (1 .. N_Members) loop
         Put (Unsigned_64 (M.Hearth_H), 2);
      end loop;
   end if;
   if Word.Stage /= No_Word then
      Put (Counsel_Stage'Pos (Word.Stage), 1);
      Put (Unsigned_64 (Word.Day), 4);
      Put (Unsigned_64 (Word.Witness), 1);
      Put (Household_Need'Pos (Word.Need), 1);
      Put (Unsigned_64 (Visit_Tries), 1);
   end if;
   if With_Other_Feed then
      Put (Unsigned_64 (Second), 2);
      Put (Unsigned_64 (Other_Feed.Staged_N), 2);
      Put (Unsigned_64 (Other_Feed.Trough_N), 2);
      Put (Unsigned_64 (Other_Feed.Staged_Hay), 2);
      Put (Unsigned_64 (Other_Feed.Trough_Hay), 2);
      for M of Band (1 .. N_Members) loop
         Put_B (M.Other_Feed);
      end loop;
   end if;
   if Portable.Phase /= At_Rack then
      --  The folded frame has three rungs. A dropped frame needs
      --  only its place (21 bytes). A return keeps the hand and
      --  grip and previous foot position (43 bytes). An outward
      --  trip also keeps the wall (64).
      Put (Bay_Phase'Pos (Portable.Phase), 1);
      Put_V (Portable.Rack.Base);
      Put_Heading (Portable.Rack.Forward);
      if Portable.Phase /= Left_On_Ground then
         Put (Unsigned_64 (Portable.Hand), 1);
         Put (Unsigned_64 (Portable.Lift), 1);
         Put_Heading (Portable.Heading);
         Put_V (Band (Portable.Hand).Prev);
      end if;
      if Portable.Phase in Seeking_Bay .. Carrying_Bay then
         Put (Unsigned_64 (Portable.Wall.Rungs), 1);
         Put_V (Portable.Wall.Base);
         Put_Heading (Portable.Wall.Forward);
      end if;
   elsif Scaffold_Hands > 0 then
      --  A descending hand can already have left the house. Keep its
      --  own direction and rung count, anchored at the saved feet.
      Put (Unsigned_64 (Scaffold_Hands), 1);
      for I in 1 .. N_Members loop
         declare
            M : Member renames Band (I);
         begin
            if M.Stage_Tick > 0 then
               Put (Unsigned_64 (I), 1);
               Put (Unsigned_64 (M.Stage.Rungs), 1);
               Put (Unsigned_64 (M.Stage_Tick - (if With_Setup or else With_Deck then 0 else Scaffold_Setup_Ticks)), 1);
               Put_Heading (M.Stage.Forward);
               if With_Deck then
                  Put ((if M.Wing = -1 then 1 else 2), 1);
                  Put (Unsigned_64 (M.Side_Tick), 1);
                  Put (Unsigned_64 (M.Prev_Side), 1);
                  Put (Unsigned_64 (M.Side_Goal), 1);
               end if;
            end if;
         end;
      end loop;
   end if;
   if Loan.Cart > 0 or else Retry_Early > Tick_N then
      Put (Unsigned_64 (Loan.Cart), 1);
      Put (Unsigned_64 (Natural'Max (Tick_N, Retry_Early) - Tick_N), 2);
      if Loan.Cart /= 0 then
         Put (Unsigned_64 (Loan.Slot), 1);
         Put_V (Loan.Berth);
         Put_F (Loan.Turn);
         if Loan.Slot = 0 then
            Put_V (Loan.Post);
            Put_V (Loan.Head);
            Put (Unsigned_64 (Loan.N), 1);
            for J in 1 .. Loan.N loop
               Put_V (Loan.Crumbs (J));
            end loop;
         else
            for C of Loan.Logs loop
               Put (Unsigned_64 (C), 2);
            end loop;
         end if;
      end if;
   end if;
   declare
      Result : constant Bytes := Buf (0 .. Size - 1);
   begin
      Free (Buf);
      return Result;
   end;
end Save;
