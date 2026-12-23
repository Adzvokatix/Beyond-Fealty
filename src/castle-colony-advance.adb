separate (Castle.Colony)
procedure Advance (Seconds : Float; Hours : Long_Float; After_Tick : access procedure := null) is
   First_Ground : constant Boolean := Ground_In = 0.0;

   --  A human door or a wall with deliberately slow passage is no way
   --  for a deer. Keep the actual frame clear from the first posts until
   --  only floor remains. A granary closes its ground at Pad_Done.
   procedure Wildlife_Frames is
      List : Castle.Herds.Frames (1 .. N_Houses);
   begin
      for H in List'Range loop
         declare
            S : House_Rec renames Houses (H);
            F : CB.House renames S.F;
         begin
            if S.Built or else (S.Pad_Done and then (S.Placed > S.Floor_N or else Is_Granary (F))) then
               List (H) := (Drawn_Point (F, Float (F.W - 1) * 0.5, Float (F.D - 1) * 0.5),
                            Float (F.W + F.D) * 0.125);
            end if;
         end;
      end loop;
      Castle.Herds.Set_Frames (List, House_Drawn_On'Access);
   end Wildlife_Frames;
begin
   Now_Hours := Hours;
   Left_Over := Left_Over + Float'Max (0.0, Seconds);
   if Trees_Pending and then Left_Over >= Tick_S then
      Trees_Pending := False;
      for X in Indexed'Range (1) loop
         for Y in Indexed'Range (2) loop
            if Indexed (X, Y) then
               Index_Trees (X, Y);
            end if;
         end loop;
      end loop;
   end if;
   --  A status query after Load can see air where the stable's blocks
   --  have yet to stream in. Recount on the first call with ground,
   --  even when paused and the tick number will stay the same.
   if First_Ground and then Stable /= 0 then
      Stable_Ground_Moved;
   end if;
   Ground_In := Ground_Reach_M;        --  (the host has that much of the ground in before it calls)
   Castle.Nav.Set_Path_Pull (if Path_Pull_On then Path_Pull_X else 1.0);   --  (a laid path's pull: the band's plans)
   Castle.Herds.Set_Ground (Own_Region);
   if First_Ground then
      Wildlife_Frames;  --  including the first paused view of an old save
   end if;
   while Left_Over >= Tick_S loop
      Left_Over := Left_Over - Tick_S;
      Tick_N := Tick_N + 1;
      if Household_Start then
         Growing.Morning;
      end if;
      if Stake_Set and then not Cart_Tried then
         if Arrival_On then
            Cart_Tried := True;                     --  (the band on its way in, its carts and horses with it)
            Begin_Arrival;
         elsif Curing_On then
            Cart_Tried := True;                     --  (the lord's cart, come with the band)
            Place_Cart;
         end if;
      end if;
      if Tick_N mod Tick_Hz = 1 and then (for some P of Outer_Pitches => P.Z > 0.0) then
         Set_Pitches (First => False);
      end if;
      Keep_Off_Turned;                               --  (the walking map told of a turned hovel that stands,
      Walk_Drawn;                                    --  and of a storehouse walked where it is drawn)
      if Bed_Free_Tick >= 0 and then Tick_N > Bed_Free_Tick then
         Free_By_Bed;                                --  (nobody shut in by a cart set down the step before)
      end if;
      Index_Some (2);
      if Tick_N mod Tick_Hz = 0 then
         Regrow;
      end if;
      if Tick_N mod Tick_Hz = 1 and then Fisheries.Present then
         Lake_Posts.Fill;
      end if;
      if N_Housing > 0 and then Tick_N mod Tick_Hz = 1 then
         Begin_Houses;                              --  a house begun for whoever has none
      end if;
      if Camp_Built and then Tick_N mod Tick_Hz = 1 and then N_Houses < Max_Houses then
         Begin_Huts;
      end if;
      if Stock_Stale or else Tick_N mod Tick_Hz = 1 then   --  once a second, and on the very first step
         Take_Stock;
         Stock_Stale := False;
      end if;
      if Camp_Set and then not Camp_Built and then Tick_N mod Tick_Hz = 1 then
         Check_Built;                               --  (and how much of its ground is still to do)
      end if;
      if Labour_On and then (Paths_Stale or else Tick_N mod Tick_Hz = 1) then
         Refresh_Paths;                             --  what of the planned paths is still to lay
         Look_Near_Again;
      end if;
      --  (what of the square's walls is still to lay: counted at once when its ground has moved,
      --  which whatever of the band's moves it says, and once a minute besides, to see what the
      --  player has dug: counted every second, thirty days on a walled square cost half as much
      --  again, and a wall that waits for stone would cost that for good)
      if Camp_Square and then Walls_On and then Labour_On and then Camp_Zone_N > 0
        and then Zones (Camp_Zone_N).Built
        and then (Walls_Stale or else Tick_N mod (60 * Tick_Hz) = 4)
      then
         Count_Walls;
      end if;
      if Beds_On and then Tick_N mod (60 * Tick_Hz) = 7 then
         Keep_Beds;                                 --  (a place by the fire that has been built or dug on)
      end if;
      Keep_Cart;
      Rack_Crew.Check_Site;
      Bay_In_Use := (for some J in 1 .. N_Members => Band (J).Stage_Tick > 0);
      for I in 1 .. N_Members loop
         Step_Member (I);
      end loop;
      if Arrival_On then
         Step_Trains;                               --  (horses and carts on their way in, behind their leaders)
         Step_Night_Horses;                         --  (into their stalls at night, out in the morning when fed)
         if Tick_N mod Tick_Hz = 6 and then N_Horses > 0 then
            Keep_Horses;                            --  (a horse left standing keeps off what is marked and built)
            Feed_Horses;                            --  (and in the stable, eats from its manger)
         end if;
         if Full_Caravan and then N_Horses > 0 then
            Step_Tethers.Walk;
         end if;
         if All_In_At < 0.0 and then Cart_Tried
           and then (for all J in 1 .. N_Members => Band (J).State not in Arriving | Leading)
         then
            All_In_At := Now_Hours;                 --  (a measure: when the last of the band was at its place)
         end if;
      end if;
      Keep_Cart;                                    --  (the lord's cart in one place, pulled or standing)
      if Tick_N mod Tick_Hz = 0 then                --  (a measure: the overflow places in use)
         declare
            N : Natural := 0;
         begin
            for K in 1 .. N_Cells loop
               if Cells (K).Overflow and then Cells (K).Kind /= Nothing then
                  N := N + 1;
               end if;
            end loop;
            Store_Now.Overflow_Most := Natural'Max (Store_Now.Overflow_Most, N);
            if N > 0 then
               Store_Now.Busy_S := Store_Now.Busy_S + 1.0;
            end if;
         end;
      end if;
      for I in 1 .. N_Members loop                  --  (a measure: who stands for want of room)
         if not Band (I).Is_Dead and then Band (I).State in Idle | Strolling and then Band (I).Why in No_Room | Nearly_Full then
            if Band (I).Carried > 0 then
               Store_Now.Holding_S := Store_Now.Holding_S + Tick_S;
               Store_Now.Holding_Of (Band (I).Carry) := Store_Now.Holding_Of (Band (I).Carry) + Tick_S;
            else
               Store_Now.Roomless_S := Store_Now.Roomless_S + Tick_S;
            end if;
         end if;
      end loop;
      if Tick_N mod (60 * Tick_Hz) = 9 then
         Apple_Rows.Grow;
      end if;
      if Tick_N mod Tick_Hz = 8 then
         Stall_Beds.Settle;
      end if;
      if Farm_Strips and then Tick_N mod Tick_Hz = 8 then
         Tillage.Survey;
      end if;
      Tend_Fire;
      Tend_Yard_Fires;                              --  (the lumber yards' campfires)
      if Tick_N mod Tick_Hz = 0 then
         Choose_Cook;
      end if;
      if Store_On and then Store_House = 0 and then Tick_N mod Tick_Hz = 2 then
         Ask_Storehouse;                            --  (the second morning's request: the advisor's, simulated)
      end if;
      if Tick_N mod Tick_Hz = 5 then
         Drop_Emptied;                              --  (a stockpile ordered removed, once it is empty)
         Tend_Corners;                              --  (the places in the square's corners: open, closed, gone)
         Drop_Stable;                               --  (a stable ordered removed, once it is taken down)
      end if;
      if Tick_N mod Tick_Hz = 4 then
         Pile_Ground.Level_Places;                  --  (a stockpile's place made level when something is first put on it)
      end if;
      if Store_House > 0 and then Tick_N mod Tick_Hz = 3 then
         Choose_Keeper;                             --  (a stockman, once the storehouse stands,
         Choose_Hands;                              --  its stockhands
         Choose_Carpenter;                          --  and a carpenter)
      end if;
      --  the deer, startled by anyone too near
      declare
         Near : Castle.Herds.People (1 .. Living);
         N    : Natural := 0;
      begin
         for I in 1 .. N_Members loop
            if not Band (I).Is_Dead then
               --  a hunter at its hunt (creeping, drawing, standing still) is hard to see;
               --  and one who has not moved over the ground in this step frightens no herd
               --  (John, 2026-11-13: "a person standing still doesn't frighten a herd")
               N := N + 1;
               Near (N) := (P => Band (I).Pos,
                            Stalking => Band (I).Job = Hunter and then Band (I).State in Stalking | Aiming | Recovering,
                            Still => Band (I).Pos.X = Band (I).Prev.X and then Band (I).Pos.Y = Band (I).Prev.Y);
            end if;
         end loop;
         Wildlife_Frames;
         Castle.Herds.Step (Tick_S, Now_Hours, Near);
      end;
      Age_Arrows;
      if After_Tick /= null then
         After_Tick.all;
      end if;
   end loop;
end Advance;
