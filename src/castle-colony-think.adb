separate (Castle.Colony)
procedure Think (I : Positive) is
   M : Member renames Band (I);
   Gathers : constant Boolean := M.Job = Gatherer or else (M.Job = Cook and then M.Use_For = For_Store);
   --  a part load of what its job brings in: get more before going home
   --  A load in its arms is taken where it was going first, and then it
   --  eats (John, 2026-11-13: "people carrying items to the stockpile will
   --  stop and eat instead of completing their task and then eating, this
   --  creates an oddity where foresters carrying logs back to the stockpile
   --  have a log on their sholder while they are eating"): not when it
   --  fends (what it carries is its meal), nor when it is down to its last
   --  (Very_Hungry: what it carries has had hours to go where it was
   --  going), nor with nowhere in the stockpiles to put it; and food of its
   --  own gathering it eats from where it is, as before, when there is no
   --  stew to be had.  (Taken home first, that food went to the stores,
   --  where the cook keeps a pot's fill: on a first day with nothing cooked
   --  yet the band went hungry beside it, fended, and the cook with them,
   --  and nothing was cooked until the next morning.)
   function Load_First return Boolean is
     (Needs_On and then M.Carried > 0 and then not M.Fends and then M.Fed >= Very_Hungry
      and then (M.Use_For /= For_Store or else Can_Store (M))
      and then not (Raw_Food (M.Carry) > 0 and then M.Use_For = For_Store
                    and then (Stew_Free = 0 or else Failed (M, Camp_Id))));

   --  (not when night has come, nor when it is hungry with a load to take home first)
   Topping_Up : constant Boolean :=
     M.Produce.Farm = 0 and then M.Carried > 0 and then M.Carried < Carry_Limit (M.Carry)
     and then ((Gathers and then M.Carry in Berries | Vegetables | Apples)
               or else (M.Job = Porter and then M.Carry in Straw | Stone | Water and then M.Carry = M.Fetch))
     and then not Bedtime (M)
     and then not (M.Fed < Hungry_At and then Load_First);

   --  Needs first: eat if hungry (stew, else what it carries, else from
   --  the stockpile), and at night, once its hands are free, to bed.
   --  Getting hungry (the spec, "Eating ahead of hunger"), stew while the
   --  pot has any; raw food only once hungry, as before.
   --  True: it is seeing to one of them.
   function Sees_To_Needs return Boolean is
      Wants_Raw  : constant Boolean := M.Fed < (if Bedtime (M) then Supper_At else Hungry_At);
      Wants_Food : constant Boolean := Wants_Raw or else (not Bedtime (M) and then Getting_Hungry (M));
      Loaded     : constant Boolean := Load_First;
   begin
      if Wants_Food and then not Loaded then
         if Go_Eat_Stew (I) or else (Wants_Raw and then Eat_Carried (M)) then
            return True;
         end if;
         if Wants_Raw and then M.Carried = 0 and then Go_Eat (I) then
            return True;
         end if;
         --  what lies in the stockyard is brought to it (Set_Rely_Food): to the camp, and there it waits,
         --  while it is not starving
         if Wants_Raw and then M.Carried = 0 and then M.Fed >= Very_Hungry and then Give_Comes (I, For_Meal) then
            M.Why := Meal_Coming;
            if Camp_Set and then Flat_Dist (M.Pos, Camp_At) > Meal_Near_M and then not Failed (M, Camp_Id)
              and then Route_To (M, Camp_At, 3.0)
            then
               M.Wait := 0.5;
               M.State := Strolling;
            else
               M.Wait := Give_Wait_S;
               M.State := Idle;
            end if;
            return True;
         end if;
         --  nothing to be had and starving: it fends for itself
         --  (its hands full of something else: that first)
         if M.Fed < Very_Hungry and then Can_Work (I) and then not Bedtime (M) and then not Failed (M, Fend_Id) then
            if M.Carried = 0 and then Go_Fend (I) then
               return True;
            end if;
            Remember_Failure (M, Fend_Id, Seconds => (if M.Carried = 0 then 60 else 20));
         end if;
      end if;
      --  Leave a delivery, a hungry worker and the night routine alone.
      if Thirsty (I) and then not Wants_Raw and then not Bedtime (M)
        and then M.Carried = 0 and then M.Use_For = For_Store and then M.Carried_Stew = 0
        and then not M.Parcel.In_Hand and then Go_Drink (I)
      then
         return True;
      end if;
      if M.Carried = 0 and then Bedtime (M) then
         --  the cook sees to the fire for the night before it lies down
         if M.Job = Cook and then Labour_On and then Camp_Built and then Fire_Wants (Cooking => False)
           and then Tend_By_Hand (I, Cooking => False)
         then
            return True;
         end if;
         --  A resident with a bedside shelf hangs up the actual loan
         --  at home. Everyone else leaves the tool at its shared hook.
         --  Never delay sleep for an unreachable rack or a missing tool.
         if Task_Tools and then Night_Rack and then M.Gear /= EQ.Empty and then not M.Parcel.In_Hand
           and then not Failed (M, Night_Rack_Fail)
           and then not Has_Own_Shelf (I)
         then
            M.Duty := Hands_Free;
            Seek_Kit (I, In_Person => True);
            if M.State = To_Kit then
               M.After_Rack := Before_Sleep;
               return True;
            end if;
         end if;
         if not Go_Bed (I) then
            M.Wait := 5.0;
            M.State := Idle;
         end if;
         return True;
      end if;
      return False;
   end Sees_To_Needs;

   function Sees_To_Bed return Boolean is
   begin
      --  its place by the fire, the first time it thinks once the camp stands
      if Beds_On and then not M.Placed and then Camp_Built and then not (N_Houses > 0 and then Housed (I)) then
         --  Mark out the whole camp before a pole can go up in
         --  another sleeper's approach. Keep older, occupied camps.
         if Tent_Camp and then (for all J in 1 .. N_Members => not Band (J).Placed) then
            Set_Pitches (First => True);
            for J in 1 .. N_Members loop
               if not Band (J).Is_Dead and then not Housed (J) then
                  Place_Bed (J);
               end if;
            end loop;
         else
            Place_Bed (I);
         end if;
      end if;
      --  its bed, once the camp stands (and again when a house is its own):
      --  straw for it, and to where it sleeps with that.  Before the band's
      --  building as before its job (John, 2026-11-12: "basic needs take
      --  priority"); what it has in its hands for the camp is seen to first.
      if Pitch_By_Hand and then Camp_Built and then M.Placed and then Can_Work (I)
        and then M.Carried = 0 and then not M.Parcel.In_Hand and then not Giving_Back (M)
        and then Packs.Send (I)
      then
         Drop_Stretch (M);
         return True;
      end if;
      if (Beds_On or else M.Use_For = For_Bed) and then Think_Bed (I) then
         Drop_Stretch (M);
         return True;
      end if;
      return False;
   end Sees_To_Bed;
begin
   --  Unpack at the farm one kind at a time. A change of job can
   --  interrupt the walk, never turn a tied load into loose stock.
   if M.Produce.Farm > 0 and then M.Carried = 0 then
      M.Use_For := For_Store;
      if M.Produce.Pips > 0 then
         M.Carry := (if M.Produce.Pips = 2 then Vegetable_Seed else Seed_Grain);
         M.Carried := M.Produce.Pips;
         M.Produce.Pips := 0;
      elsif M.Produce.Sheaves > 0 then
         M.Carry := Straw;
         M.Carried := M.Produce.Sheaves;
         M.Produce.Sheaves := 0;
      else
         M.Produce.Farm := 0;
      end if;
   end if;
   M.Thoughts := M.Thoughts + 1;
   M.Why := Nothing_Yet;
   if M.Carried = 0 and then M.Use_For in For_Staging | For_Door | For_Bedding | For_Joiner | For_Roofer | For_Meal then
      M.Use_For := For_Store;                   --  (a stockhand's load put down: what it takes up next is as ever)
   end if;
   if Needs_On and then M.Carry /= Carcass and then Sees_To_Needs then
      M.Row_Z := 0;
      M.Hearth_H := 0;
      M.Bee_Z := 0;
      M.Bee_Tree := 0;
      M.Bee_Task := No_Bees;
      M.Farm_Z := 0;
      M.Pass := 0;
      Free_Ladder_Log (M);
      Drop_Stretch (M);                         --  (a stretch of path it had is given up)
      return;
   end if;
   --  Everyone eats and sleeps. Non-workers can bring straw from
   --  the stores to their own bed but never take a sickle or join
   --  the extra hands on the square.
   if not Can_Work (I) then
      if not Sees_To_Bed then
         if M.Carried = 0 then
            if Word.Stage not in On_Rounds | Returning_Word or else not Visits.Attend (I) then
               Stroll (I);
            end if;
         elsif not Go_Store (I) then          --  spare straw from a delivery
            M.Wait := 5.0;
            M.State := Idle;
         end if;
      end if;
      return;
   end if;
   if not AG.All_In (Poles) and then Anglers.Offer (I, Recover_Only => True) then
      return;
   end if;
   if Rack_Move.Phase /= RD.Established and then Rack_Move.Relief = 0
     and then Rack_Crew.Send (I)
   then
      Drop_Stretch (M);
      return;
   end if;
   --  Finish putting away the tied load before taking the duties
   --  of a new trade, even if it too handles straw or vegetables.
   if M.Produce.Farm > 0 then
      if not Go_Store (I) then
         M.Wait := 5.0;
         M.State := Idle;
      end if;
      return;
   end if;
   if M.Hearth_H > 0 and then Home_Fires.Offer (I) then
      return;
   end if;
   if M.Bee_Z > 0 and then Apiaries.Offer (I) then
      return;
   end if;
   if M.Row_Z > 0 and then Apple_Rows.Offer (I) then
      return;
   end if;
   --  This log was felled for the roof. It stays on the stack and
   --  counts as outgoing until its cutter returns with the builder's roll.
   if M.Ladder_Log > 0 then
      if Wants_Ladder_Log (I) then
         if Needs_Kit (M) then
            Seek_Kit (I, In_Person => True);
            if M.State = To_Kit then
               return;
            end if;
         elsif Route_To (M, Cells (M.Ladder_Log).Centre, 0.6) then
            --  Transfer the existing reservation into the usual pickup.
            M.Cell := M.Ladder_Log;
            M.Ladder_Log := 0;
            M.Due := Ladder_Wood;
            M.Use_For := For_Ladder;
            M.State := To_Take;
            Note_Take (I, M.Cell, Camp_Use'Pos (For_Ladder) + 1);
            return;
         else
            Remember_Failure (M, Cell_Base + M.Ladder_Log);
         end if;
      end if;
      --  Another ladder arrived, the roof went away, or the log or
      --  tool cannot be reached. Do not keep timber from other workers.
      Release (M, I);
      M.Duty := (if M.Gear (EQ.Axe) then Cut_Wood else Hands_Free);
   end if;
   --  Someone can take the last spare while a helper is returning
   --  another tool. Free the load so a worker with a pick can take it.
   if Pick_Trip (M) and then not Can_Quarry (M) then
      Release (M, I);
      M.Use_For := For_Store;
   end if;
   --  A helper can lose the tree reservation while queuing at the
   --  rack. Do not wait for the next axe without a tree to use it on.
   if Lost_Tree (M) then
      Release (M, I);
      M.Duty := Hands_Free;
   end if;
   --  A bed can take straw from stock while someone else has the
   --  last sickle. Only another cut requires the tool.
   if M.Duty = Cut_Straw and then not Can_Reap (M) then
      M.Duty := Hands_Free;
      M.After_Rack := Reconsider;
   end if;
   --  While someone else has the last shovel, reconsider the job
   --  before reserving another place on the crew.
   if M.Duty = Level_Ground and then not Can_Dig (M) then
      M.Duty := Hands_Free;
      M.After_Rack := Reconsider;
   end if;
   --  A fifth woodcutter can still prepare a site and build with the
   --  logs in store. Choose a specific errand before asking for a roll.
   if M.Job = Forester and then M.Duty = Cut_Wood and then M.Tree = 0 and then M.Carried = 0
     and then not M.Gear (EQ.Axe) and then not Available (EQ.Axe)
     and then (N_Houses > 0 or else Is_Carpenter (I))
   then
      M.Duty := (if M.Gear (EQ.Builders_Roll) then Join_Timber else Hands_Free);
   end if;
   if Salt_Before_Bow (M) then
      M.Duty := Hands_Free;
   end if;
   --  Deliver a load already in hand before exchanging tools. A hunter
   --  with a kill still takes it to the butcher below. Meals and sleep
   --  take priority over an errand, including a wait for the last axe.
   if (Needs_Kit (M) or else M.Parcel.In_Hand) and then M.Carry /= Carcass then
      --  Give back surplus tools promptly. A worker waiting for a new
      --  tool can still cut straw and finish a bed without that tool.
      if not Giving_Back (M) and then M.Duty /= Cut_Straw and then Sees_To_Bed then
         return;
      end if;
      --  A woodworker can use the roll at the bench without a felling
      --  axe. A fifth porter can draw water while all the picks are out.
      --  Check again between loads so a returned tool can be collected.
      if Tool_Making_On and then Store_Stands and then not Giving_Back (M) then
         if Is_Carpenter (I) and then M.Gear (EQ.Builders_Roll)
           and then (M.Use_For = For_Fitting or else not Available (EQ.Axe))
           and then Think_Carpenter (I)
         then
            return;
         elsif M.Job = Porter and then M.Gear (EQ.Bucket) and then M.Carried = 0
           and then not Available (EQ.Pickaxe) and then Water_Is_On
           and then Room_To_Set_Out (Water) and then not Failed (M, Kind_Id (Water))
           and then Go_Fetch (I, Water)
         then
            return;
         end if;
      end if;
      --  Six rolls and four axes on the first cart. A builder can lay
      --  timber from stores while waiting, and finish a load already taken.
      if M.Job = Forester and then M.Gear (EQ.Builders_Roll) and then not Giving_Back (M)
        and then not Is_Carpenter (I) and then N_Houses > 0
        and then (M.Carried > 0 or else not Available (EQ.Axe)) and then Think_House (I)
      then
         return;
      end if;
      if M.Carried = 0 then
         Seek_Kit (I);
      elsif not Go_Store (I) then
         M.Wait := 4.0;
      end if;
      return;
   end if;
   --  a stockhand's load off a stockpile: to the staging with it, or it waits for room there
   if M.Farm_Z > 0 and then Tillage.Offer (I) then
      return;
   end if;
   if M.Carried > 0 and then M.Use_For = For_Staging then
      if not Go_Store (I) then
         M.Wait := 4.0;
         M.State := Idle;
      end if;
      return;
   end if;
   --  the stockman's or a stockhand's load for the camp (Go_Bring): there with it
   if Rely and then Store_Stands and then M.Carried > 0 and then M.Use_For in For_Pot | For_Fire and then M.Job /= Cook then
      if Go_Camp (I) then
         return;
      end if;
      M.Use_For := For_Store;                   --  (no way to the camp: it is put back, as any load)
   end if;
   --  its load by hand for a house being built, or for another's bed (Go_Bring_Out): there with it
   if M.Carried > 0 and then M.Use_For in For_Door | For_Bedding | For_Joiner | For_Roofer | For_Meal then
      if Go_Out_With (I) then
         return;
      end if;
      M.Use_For := For_Store;                   --  (nobody wants it now, or no way there: put back)
   end if;
   --  The road crew cannot dig under a dropped piece. Finish that
   --  carry before taking on another delivery or clearing more ground.
   if Loose_Furniture and then M.Carried = 0
     and then ((Is_Hand (I) and then May_Hold (I, As_Stockhand))
               or else (Is_Keeper (I) and then May_Hold (I, As_Stockman)))
     and then Go_Table (I)
   then
      return;
   end if;
   if M.Carried = 0 and then M.Use_For = For_Store and then Home_Fires.Offer (I) then
      return;
   end if;
   --  A stockhand takes a load out of a stockpile ordered removed before a porter's work.
   if May_Hold (I, As_Stockhand) and then Is_Hand (I) and then Think_Hand (I) then
      return;
   end if;
   --  a stockpile the player has ordered removed: a porter with empty hands takes a load out of it
   --  before anything else of its work
   --  (and out of the square's corners once the storehouse stands, as out of one ordered removed)
   if M.Job = Porter and then M.Carried = 0
     and then ((for some Z in 1 .. N_Zones => Zones (Z).Leaving) or else Corner_Going (Camp_Zone_N))
     and then Go_Move_In (I)
   then
      return;
   end if;
   if M.Carried = 0 and then not M.Parcel.In_Hand and then Go_Clear_Cart (I) then
      return;
   end if;
   if Household_Start and then M.Job = Porter and then M.Carried = 0 and then Bring_Provisions (I) then
      return;
   end if;
   if M.Job = Porter and then M.Carried = 0 and then (Seeds.Send (I) or else Granaries.Send (I)) then
      return;
   end if;
   if Early_Hauls.Offer (I) then
      return;
   end if;
   if M.Carry = Carcass then                    --  home with it, or (no hunter now) put it down
      --  (given another job with a deer on its shoulders, it brings the deer home and butchers it
      --  first: Kill_Home_On; else, and with nowhere to butcher it, it puts it down where it stands)
      if M.Job /= Hunter and then not Kill_Home_On then
         Note_Drop (M, No_Hunter_Now);
         Drop_Carcass (M);
      elsif Go_Butcher (I) then
         return;
      elsif Kill_Home_On and then Labour_On
        and then (On_Order (Carcasses (M.Prize).Centre, Carcass_Radius) or else On_Order (M.Pos, Carcass_Radius))
        and then Safe_Ground.Send (I)
      then
         return;
      elsif M.Job /= Hunter then
         Remember_Failure (M, Prey_Base_Id + 1_000 + M.Prize);
         Note_Drop (M, (if M.Why = No_Way then No_Way_Home else No_Room_For_It));
         Drop_Carcass (M);
      elsif Needs_On and then (M.Fed < Hungry_At or else Bedtime (M)) then
         --  nowhere to butcher it, and it is hungry or night has come: it
         --  puts its kill down and sees to itself (a serf won't let itself
         --  starve: it stood with the deer in its arms until there was room,
         --  which at the pace of 2026-11-12 the reference band's one
         --  stockpile ran out of); the kill lies there until there is room
         Note_Drop (M, (if M.Why = No_Way then No_Way_Home else No_Room_For_It));
         Drop_Carcass (M);
         if Sees_To_Needs then
            return;
         end if;
      else
         M.Wait := 5.0;
         M.State := Idle;
         return;
      end if;
   end if;
   if Needs_Kit (M) or else M.Parcel.In_Hand then
      Seek_Kit (I);                          --  after dropping a carcass
      return;
   end if;
   if Pick_Trip (M) then
      --  The boulder is still reserved. Find the approach again from
      --  the hook, and release a source that changed during the walk.
      declare
         P : Block_Pos renames M.Tgt;
         Stand : Vec3;
      begin
         if Stone_Stand (Integer (P.X), Integer (P.Y), Integer (P.Z), Stand)
           and then Route_To (M, Stand, 0.3)
         then
            M.State := To_Source;
            return;
         end if;
         Remember_Failure (M, Source_Id (P));
         Release (M, I);
         M.Use_For := For_Store;
      end;
   end if;
   if M.Duty = Cut_Wood and then M.Tree /= 0 and then M.Gear (EQ.Axe) then
      --  Finish the trip that sent this worker to the rack. A removed
      --  stump or a blocked route is handled as any other tree trip.
      if Route_To (M, Tree_Base (M.Tree), Half_W (M.Tree) + 0.9) then
         M.State := To_Tree;
         return;
      end if;
      Remember_Failure (M, Tree_Base_Id + M.Tree);
      Release (M, I);
   end if;
   if Sees_To_Bed then
      return;
   end if;
   --  a log taken to make a ladder of: made where it stands with it, at the
   --  stockpile (taken for that and come to nothing: no errand any more)
   if M.Use_For = For_Ladder then
      if M.Carry = Wood and then M.Carried >= Ladder_Wood
        and then (not Ladder_Logs or else M.Gear (EQ.Builders_Roll))
      then
         Begin_Ladder (M);
         return;
      end if;
      M.Use_For := For_Store;
   end if;
   if Labour_On and then Kill_Home_On and then N_Carcasses > 0
     and then M.Job in Porter | Gatherer and then M.Carried = 0 and then M.Use_For = For_Store
     and then (not Task_Tools or else M.Gear = EQ.Empty) and then Go_Carcass (I, Clearing => True)
   then
      Drop_Stretch (M);
      return;
   end if;
   if Labour_On and then Camp_Built and then Loose_Timber.Send (I) then
      Drop_Stretch (M);
      return;
   end if;
   --  the band builds what is marked (its camp, then the paths) before
   --  anyone goes about its job (and anyone left holding something meant
   --  for the camp puts that right)
   if Labour_On and then M.After_Rack /= Resume_Trade
     and then ((Camp_Set and then Camp_Zone_N > 0
                and then (not Zones (Camp_Zone_N).Built or else Seats_Laid < Seat_Logs))
               or else Paths_Left_M > 0
               or else (M.Carry = Earth and then M.Carried > 0)
               or else Cart_To_Pull
               or else Box_Trees_Standing > 0    --  (a tree to fell in a stockpile put down whole)
               or else Path_Trees_N > 0          --  (a tree or a stump to take off a path's strip)
               or else Path_Rocks_N > 0          --  (stone to prise off a boulder on one)
               or else Pen_Work > 0              --  (the stable's pen to fence)
               or else Unpen_Wanted              --  (a stable ordered removed to take down)
               or else Carts_To_Stable > 0       --  (a cart to draw into it)
               or else Horses_To_Stable > 0      --  (a horse to lead into it)
               or else Stall_Beds.Due
               or else Manger_Wants > 0          --  (straw to bring to its manger)
               or else M.Use_For = For_Pen       --  (a log in hand for it, whoever holds it)
               or else Wall_Left_N > 0           --  (the square's walls to lay)
               or else M.Use_For = For_Wall      --  (stone in hand for them, whoever holds it)
               or else Yard_Fire_Work (I)        --  (a lumber yard's campfire to build, or one near it to feed)
               or else M.Use_For = For_Yard_Fire --  (stone or a log in hand for one, whoever holds it)
               or else Pile_Walls_Left > 0       --  (a stockpile's walls to lay)
               or else Pile_Ground_Left > 0      --  (a stockpile's ground to make level)
               or else M.Use_For = For_Pile_Wall --  (stone in hand for them, whoever holds it)
               or else (M.Job /= Cook and then M.Use_For not in For_Store | For_House | For_Bed | For_Ladder | For_Fitting))
   then
      if Think_Build (I) then
         return;
      end if;
   else
      Drop_Stretch (M);                         --  (no path left to lay)
   end if;
   if M.Carried = 0 and then M.Tree = 0 and then M.Farm_Z = 0 and then Apiaries.Offer (I) then
      return;
   end if;
   if M.Job = Cook then
      Think_Cook (I, Topping_Up);
      return;
   end if;
   --  a load for the house it is building: there with it
   if M.Carried > 0 and then M.Use_For = For_House and then Think_House (I) then
      return;
   end if;
   --  a log for the carpenter's next shelf or barrel: there with it
   if M.Carried > 0 and then M.Use_For = For_Fitting and then Think_Carpenter (I) then
      return;
   end if;
   if M.Carried > 0 and then not Topping_Up then
      if Go_Store (I) then
         return;
      end if;
      M.Wait := 5.0;
      M.State := Idle;
      return;
   end if;
   if M.Job = Gatherer then
      if Field_Work_On and then M.Carried = 0 and then Tillage.Offer (I) then
         return;
      end if;
      if M.Carried = 0 and then Orchards.Offer (I) then
         return;
      end if;
      if not (for some G of Gathered => Asked_For (G)) then
         --  nothing it brings in is asked for: home with what it has, then rest
         if M.Carried > 0 and then Go_Store (I) then
            return;
         end if;
         M.Why := (if M.Carried > 0 and then M.Why = No_Room then No_Room else Enough_Food);
         Rest (I);
         return;
      end if;
      Think_Gather (I, Topping_Up, Asked_Only => True);
      return;
   end if;
   if M.Job = Forester then
      if M.Carried = 0 and then Apple_Rows.Offer (I) then
         return;
      end if;
      --  Compare two errands before reserving either. If the site is
      --  blocked, try the log. Never fell a second tree over loose logs.
      declare
         P : constant Natural := Nearest_Log (I);
      begin
         if P = 0 then
            M.Why := Nothing_To_Haul;
         elsif not Room_For (Wood) then
            M.Why := No_Room;
         elsif Camp_Choices and then M.Carried = 0 and then N_Houses > 0
           and then not Is_Carpenter (I) and then Try_Camp_Work (I, P)
         then
            return;
         elsif Go_Haul (I, P) then
            return;
         end if;
      end;
      --  the carpenter: the storehouse's shelves and barrels, and no house
      if Is_Carpenter (I) and then Think_Carpenter (I) then
         return;
      end if;
      --  a builder: its house, while there is something to build it with
      declare
         Waits : Why_Idle := Nothing_Yet;
      begin
         if N_Houses > 0 and then not Is_Carpenter (I) then
            if Think_House (I) then
               return;
            end if;
            Waits := M.Why;
            if Waits in Stock_Coming | Ladder_Coming then   --  (what its house lays next is coming from the stockyard:
               M.Wait := 4.0;                   --  it waits for it where it is: Set_Rely_Build)
               M.State := Idle;
               return;
            end if;
         end if;
         if Own_Logs (I) = 0 and then (not Task_Tools or else M.Gear (EQ.Axe) or else Available (EQ.Axe))
           and then Go_Fell (I)
         then
            return;
         end if;
         --  (what it says it waits for is its house's: straw, whatever kept it
         --  from felling meanwhile; wood, when the stores have enough for all but building)
         if Waits in No_Thatch | No_Stone or else (Waits = No_Timber and then M.Why = Enough_Wood) then
            M.Why := Waits;
            Rest (I);
            return;
         end if;
      end;
      if M.Why = Enough_Wood then
         Rest (I);
      elsif Room_Gated and then M.Why in No_Room | Nearly_Full and then M.Carried = 0 then
         Wait_For_Room (I);
      else
         M.Wait := 4.0;
         M.State := Idle;
      end if;
      return;
   end if;
   --  the stockman: the storehouse's work before a porter's
   if May_Hold (I, As_Stockman) and then Is_Keeper (I) and then Think_Keeper (I) then
      return;
   end if;
   if M.Job = Porter then
      if M.Carried > 0 then                       --  topping up
         if Go_Fetch (I, M.Carry) then
            return;
         end if;
         declare
            Why : constant Why_Idle := M.Why;
         begin
            if Go_Store (I) then
               return;
            end if;
            M.Why := (if M.Why = No_Room then No_Room else Why);
         end;
         M.Wait := 4.0;
         M.State := Idle;
         return;
      end if;
      if Lake_Collections.Offer (I) then
         return;
      end if;
      --  porters never carry wood: what the colony is short of, first things first
      --  One load straight from the field to a waiting camp roof. A porter
      --  already cutting or carrying it counts in Have_Or_Coming.
      if Node_Stores_On and then Rely_On and then Rely_Build_On and then not Store_Stands
        and then Waiting_Camp (M) > 0 and then not Failed (M, Kind_Id (Straw))
        and then Have_Or_Coming (Straw) = 0 and then not Room_To_Set_Out (Straw)
        and then Go_Fetch (I, Straw)
      then
         M.Use_For := For_Door;
         if not Sickles or else M.Gear (EQ.Sickle) then
            Door_Brought_N := Door_Brought_N + 1;
         end if;
         return;
      end if;
      declare
         K : constant Item_Kind := Wanted (M);
         Short, Roomless : Boolean := False;
      begin
         if K /= Nothing then
            if Go_Fetch (I, K) then
               return;
            end if;
         else
            --  why nothing is wanted: all there is to be had, nowhere to
            --  put what is short, or none of it found lately
            for F of Fetch_Order loop
               if Asked_For (F) then
                  Short := True;
                  if (if Last_N > 0 then not Room_To_Set_Out (F) else not Room_For (F)) then
                     Roomless := True;
                  elsif Failed (M, Kind_Id (F)) then
                     M.Fetch := F;
                  end if;
               end if;
            end loop;
            M.Why := (if not Short then Stocks_Full elsif Roomless then Full_Why else No_Source);
         end if;
      end;
      if M.Why in Stocks_Full | No_Source and then Go_Move_In (I) then
         return;                                --  (nothing to fetch: a load out of the old stockpile)
      end if;
      if Is_Hand (I) then                       --  (a stockhand, with nothing to fetch: the stockman's sorting,
         declare                                --  then a load off a stockpile for the staging)
            Why : constant Why_Idle := M.Why;
         begin
            if Think_Hand_After (I) then
               return;
            end if;
            M.Why := Why;
         end;
      end if;
      if M.Why = Stocks_Full then
         Rest (I);
      elsif Room_Gated and then M.Why in No_Room | Nearly_Full then
         Wait_For_Room (I);
      else
         M.Wait := 4.0;
         M.State := Idle;
      end if;
      return;
   end if;
   if M.Job = Hunter then
      --  salt for its kills first, a sackful from the lord's cart when the stores are low of it
      if Go_Cart (I) then
         return;
      end if;
      --  a kill lying out there first (while there is somewhere to butcher it)
      if (not Needs_On or else (Room_For (Meat) and then Room_For (Hide))) and then Go_Carcass (I) then
         return;
      end if;
      if Anglers.Offer (I) then
         return;
      end if;
      declare
         H : constant Natural := Fisheries.Post_Of (I);
      begin
         if H > 0 then
            --  Clear one's own winter catch. A posted hunter can
            --  finish an existing kill but never sets out for another.
            if not Lake_Collections.From_Post (I, H) then
               M.Why := Enough_Food;
               Rest (I);
            end if;
            return;
         end if;
      end;
      if Deer_Safe then
         M.Why := Deer_Spared;
      elsif not Asked_For (Meat) or else Spare_Unsalted_Deer then
         M.Why := Enough_Meat;
         Rest (I);
         return;
      elsif (if Last_N > 0 then not Room_To_Set_Out (Meat) or else not Room_To_Set_Out (Hide)
             else not Room_For (Meat) or else not Room_For (Hide))
      then
         M.Why := Full_Why;
         if Room_Gated then
            Wait_For_Room (I);
            return;
         end if;
      elsif Go_Hunt (I) then
         return;
      elsif M.Why = Rail_Full then
         Rest (I);
         return;
      end if;
      M.Wait := 4.0;
      M.State := Idle;
      return;
   end if;
   Stroll (I);
end Think;
