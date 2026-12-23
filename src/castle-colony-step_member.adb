separate (Castle.Colony)
procedure Step_Member (I : Positive) is
   M  : Member renames Band (I);

   --  One concern for each parent, even when several children go hungry.
   --  The family still shares it before anyone has a house.
   function Hungry_Child return Boolean is
     (M.Household /= 0 and then M.Role in Core_Serf | Working_Spouse
      and then (for some J in 1 .. N_Members =>
                  Band (J).Role = Young_Child and then Band (J).Household = M.Household and then Hungry (J)));
begin
   M.Prev := M.Pos;
   M.Prev_Climb := M.Climb_Tick;
   M.Prev_Stage := M.Stage_Tick;
   M.Prev_Side := M.Side_Tick;
   if M.Is_Dead then
      return;
   end if;
   if Needs_On then
      M.Fed := Float'Max (0.0, M.Fed - Tick_S / (Belly_Hours * 60.0)
                                      * (if M.State = Sleeping and then not Cold (I) then 0.5 else 1.0)
                                      * (if Slower_Hunger_On then Hunger_Rate else 1.0));   --  (Slower_Hunger)
      --  its mood eases toward how it is living
      declare
         Fed_Mood : constant Float :=
           (if M.Fends then 0.0
            elsif M.Role = Young_Child and then M.Fed < Hungry_At then Mood_Raw
            elsif M.Fed <= 0.0 then Mood_Starving
            elsif M.Fed < Hungry_At or else Hungry_Child then Mood_Hungry
            elsif M.Had_Stew then Mood_Stew else Mood_Raw);
         Comfortable : constant Boolean := M.Fed >= Hungry_At and then Fed_Mood >= Mood_Raw;
         Home : constant Natural := Home_Of (I);
         Target : constant Float :=
           (if Cold (I) then Float'Min (Fed_Mood, Mood_Cold)
            elsif Home /= 0 and then Has_Table (Home) and then Comfortable then Fed_Mood + Mood_Table
            else Fed_Mood);
      begin
         M.Mood := M.Mood + (Target - M.Mood +
             (if Home > 0 and then Comfortable and then Home_Fires.Settled (I) then Mood_Embers else 0.0))
           * (Tick_S / (Mood_Hours * 60.0));
      end;
      --  Young children still eat and need warmth. Never carry a winter
      --  starvation timer into adulthood, even after loading an older save.
      if M.Fed > 0.0 or else M.Role = Young_Child then
         M.Empty_H := 0.0;
      elsif Winter_Now then
         M.Empty_H := M.Empty_H + Tick_S / 60.0;
         if M.Empty_H >= Death_Hours then
            Die (I);
            return;
         end if;
      end if;
      --  night, or very hungry with food to be had (or, with none, to go
      --  and fend for itself): leave off at once (but a load on its way to
      --  a house is carried there first, as any load in its arms is: left
      --  off, it would be taken up again the same moment, all night)
      if Interruptible (M.State)
        and then not (M.State in To_Site | To_Bench | At_Bench and then M.Carried > 0)
        and then not (M.State in To_Patch | Tamping and then M.Carried > 0
                      and then M.Use_For in For_Wall | For_Pen | For_Pile_Wall)
        and then not (Floor_Load_On and then M.State in To_Patch | Tamping and then M.Carried > 0
                      and then M.Carry = Earth and then M.Use_For = For_Floor)
        --  Supper has already had its turn. Hunger should not cancel
        --  the return or the last log for the night on every tick.
        and then not (M.After_Rack = Before_Sleep and then M.State in To_Kit | Exchanging)
        and then not (Task_Tools and then Night_Rack and then M.Job = Cook and then M.State = To_Take
                      and then M.Use_For = For_Fire and then Bedtime (M))
        and then (Bedtime (M)
                  or else (M.Fed < Very_Hungry and then not M.Fends
                           and then ((Raw_Food (M.Carry) > 0 and then M.Use_For = For_Store)
                                     or else Food_In_Store or else not Failed (M, Fend_Id))))
      then
         Interrupt (M, I);
      end if;
   end if;
   if (Portable.Hand = I or else M.Stage_Tick /= 0 or else (M.State = Raising and then M.Work = 0.0))
     and then Scaffolds.Step (I)
   then
      return;
   end if;
   if M.Lift_Tick > 0 then
      Step_House (I);
      return;
   end if;
   if Climbing and then (M.Rung_Site /= 0 or else M.State = Raising) and then Step_Ladder (I) then
      return;
   end if;
   --  an hour on the job is an hour of practice in the work's skill
   if Skills_On then
      Practise (M, Work_Now (M));
   end if;
   case M.State is
      when Idle =>
         if M.Wait > 0.0 then
            M.Wait := M.Wait - Tick_S;
         else
            Choose_Work (I);
         end if;

      when Strolling =>
         --  A tent coming back to the fire reserves its new posts
         --  while the kit is on the way. Recheck even a casual walk
         --  that began before the entrance and aisles changed.
         declare
            Ok : Boolean := True;
            Meeting : constant Boolean := Visits.Walking (I);
            Stop : constant Vec3 := (if Meeting then M.Goal else (0.0, 0.0, 0.0));
         begin
            --  A walk begun across bare ground can now cross the
            --  walls marked out for a new granary.
            if M.Replan and then (Meeting or else Granaries.Present or else
                (Pitch_By_Hand and then (for some T of Bindings => T.Transfer = Carry_Pitch))) then
               declare
                  Beds : constant Site_Areas := Stacks_Of (M.Site);
               begin
                  Keep_Route_Good (M, Ok, Beds (1), Beds (2));
               end;
            end if;
            --  Stop short only on the final approach. At a bend the
            --  destination may be close on the other side of a wall.
            if not Ok or else Walk (M, Stop,
              (if Meeting and then M.Leg in 1 .. M.Route.N
                 and then M.Route.Pts (M.Route.N).D - M.Route.Pts (M.Leg).D - M.Along <= 1.2
               then 0.95 else 0.0)) then
               M.State := Idle;
            end if;
         end;

      when To_Drink | Drinking | To_Eat | Eating | To_Seat | To_Bed | Sleeping | Bedside =>
         Step_Needs (I);
      when To_Take | Taking | To_Camp | Putting_In | Cooking | Stoking =>
         Step_Camp (I);
      when To_Kit | Exchanging | Servicing | Awaiting_Kit | To_Worker | Passing_Kit =>
         Step_Kit (I);
      when To_Bush | Picking | To_Store | Storing =>
         Step_Gather (I);
      when To_Tree | Chopping | To_Pile | Lifting =>
         Step_Wood (I);
      when To_Source | Gathering =>
         Step_Fetch (I);
      when To_Patch | Tamping =>
         Step_Build (I);
      when To_Site | Raising | Making | To_Ladder =>
         Step_House (I);
      when Stalking | Aiming | Recovering | To_Carcass | Lifting_Carcass | To_Butcher | Butchering
         | To_Cart | At_Cart =>
         Step_Hunt (I);
      when To_Tow | Towing =>
         Step_Tow (I);
      when To_Fitting | Fitting_Out =>
         Step_Fitting (I);
      when Tent_Job =>
         Packs.Tend (I);
      when Rack_Trip =>
         Rack_Crew.Step (I);
      when To_Lodge | To_Lookout =>
         Lodges.Step (I);
      when Angling_Trip =>
         Anglers.Step (I);
      when Camp_Trip =>
         Packs.Step (I);
      when Table_Trip =>
         Step_Table (I);
      when To_Hearth | At_Hearth =>
         Home_Fires.Step (I);
      when To_Hive | At_Hive =>
         Apiaries.Step (I);
      when To_Orchard | Planting =>
         Apple_Rows.Step (I);
      when Field_Trip =>
         Tillage.Step (I);
      when Verge_Trip =>
         Safe_Ground.Step (I);
      when To_Bench | At_Bench =>
         Step_Bench (I);
      when Arriving | Leading =>
         Step_Arrival (I);
   end case;
   --  (nobody stands in the air: Set_Feet_Down)
   if Feet_Down_On and then M.Pos = M.Prev then
      Feet_Down (I);
   end if;
end Step_Member;
