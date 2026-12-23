separate (Castle.Colony)
procedure Step_Needs (I : Positive) is
   M  : Member renames Band (I);
   Was_Resting : constant Boolean := M.State in To_Bed | Sleeping | Bedside;
   Ok : Boolean;

   --  Claim the stool only with a filled bowl and a complete way in.
   --  The fire seat stays reserved until then, even for a shared home.
   function Take_Stew_Home return Boolean is
      H : constant Natural := Home_Of (I);
   begin
      if H = 0 or else not Has_Stool (H) or else Houses (H).Raze or else Diner (H) /= 0
        or else M.Fed <= Very_Hungry or else M.Ration = 0
        or else not Route_To (M, Table_Stance (H), Refuse => True)
      then
         return False;
      end if;
      M.Seat := Dining_Seat;
      return True;
   end Take_Stew_Home;

   procedure Eat_Here is
   begin
      M.Seat := 0;
      Start_Eating (M, M.Ration);
   end Eat_Here;
begin
   case M.State is
      when To_Drink =>
         Keep_Route_Good (M, Ok);
         if not Ok or else M.Cell not in 1 .. N_Cells or else not Can_Pour (Cells (M.Cell)) then
            M.Cell := 0;
            M.State := Idle;
            M.Wait := 0.5;
         elsif Walk (M, Cells (M.Cell).Centre, 0.60) then
            declare
               C : Cell renames Cells (M.Cell);
            begin
               if Flat_Dist (M.Pos, C.Centre) not in 0.35 .. 0.75 or else abs (M.Pos.Z - C.Centre.Z) > 0.45 then
                  Remember_Failure (M, Cell_Base + M.Cell);
                  M.Cell := 0;
                  M.State := Idle;
                  return;
               end if;
               --  An opened pail stays in the barrel until the last
               --  cup. A stockhand can still move the full ones.
               if C.Served = 0 then
                  C.Outgoing := C.Outgoing + 1;
               end if;
               if C.Served = Cups_Per_Pail - 1 then
                  C.Outgoing := C.Outgoing - 1;
                  C.Count := C.Count - 1;
                  C.Served := 0;
                  if C.Count = 0 and then C.Incoming = 0 then
                     C.Kind := Nothing;
                  end if;
               else
                  C.Served := C.Served + 1;
               end if;
               M.Spot := C.Centre;
               M.Drinks := M.Drinks + 1;
               M.Drink_At := Tick_N + 12 * 60 * Tick_Hz;
               M.State := Drinking;
               M.Work := 0.0;
            end;
         end if;

      when Drinking =>
         M.Work := M.Work + Tick_S;
         if M.Work >= Drink_S then
            M.Cell := 0;
            M.State := Idle;
            M.Wait := 0.3;
         end if;

      when To_Eat =>
         Keep_Route_Good (M, Ok);
         if M.From_Pot then
            if M.Meal_Zone /= 0 then
               declare
                  F : Yard_Fire_Rec renames Zones (M.Meal_Zone).Fire;
               begin
                  if not Ok or else not F.Built or else F.Reserved < M.Ration then
                     Unreserve_Food (M);
                     M.State := Idle;
                     M.Wait := 1.0;
                  elsif Walk_On (M, 0.3) then
                     F.Reserved := F.Reserved - M.Ration;
                     F.Stew := F.Stew - M.Ration;
                     M.Meal_Zone := 0;
                     M.Spot := F.Spot;
                     Start_Eating (M, M.Ration);
                  end if;
               end;
            elsif not Ok or else not Camp_Set then
               Unreserve_Food (M);
               Remember_Failure (M, Camp_Id, Seconds => 20);
               M.State := Idle;
               M.Wait := 1.0;
            elsif Walk_On (M, 0.3) then                 --  at the pot: a bowl of it
               Pot_Out := Pot_Out - Natural'Min (Pot_Out, M.Ration);
               M.Ration := Natural'Min (M.Ration, Pot_Stew);
               Pot_Stew := Pot_Stew - M.Ration;
               M.Spot := Camp_At + (0.0, 0.0, 0.45);
               if Take_Stew_Home or else (M.Seat > 0 and then Route_To (M, Seat_Place (M.Seat), 0.3)) then
                  M.State := To_Seat;
               else
                  Eat_Here;
               end if;
            end if;
         elsif not Ok or else M.Cell = 0 then
            Unreserve_Food (M);
            M.State := Idle;
            M.Wait := 1.0;
         elsif Walk (M, Cells (M.Cell).Centre, 0.55) then   --  at its edge, to reach in
            declare
               C   : Cell renames Cells (M.Cell);
               K   : constant Item_Kind := C.Kind;
               Per : constant Positive := Positive'Max (1, Raw_Food (K));
               Due : constant Natural := Items_For (M.Ration, Per);   --  set aside for it
               N   : constant Natural := Natural'Min (Due, C.Count);
            begin
               C.Outgoing := C.Outgoing - Natural'Min (C.Outgoing, Due);
               C.Count := C.Count - N;
               if C.Count = 0 and then C.Incoming = 0 and then C.Outgoing = 0 then
                  C.Kind := Nothing;
               end if;
               Raw_Eaten_N (K) := Raw_Eaten_N (K) + N;
               M.Spot := C.Centre;
               M.Cell := 0;
               if N = 0 then
                  M.Ration := 0;
                  M.State := Idle;
                  M.Wait := 0.5;
               else
                  Start_Eating (M, N * Per);
               end if;
            end;
         end if;

      when To_Seat =>
         Keep_Route_Good (M, Ok);
         if not Ok then
            Eat_Here;
         elsif M.Seat = Dining_Seat then
            declare
               H : constant Natural := Home_Of (I);
            begin
               if H = 0 or else not Has_Stool (H) or else Houses (H).Raze or else M.Fed <= Very_Hungry then
                  Eat_Here;
               elsif Walk_On (M, 0.0) then
                  if Flat_Dist (M.Pos, Table_Stance (H)) > 0.30 or else abs (M.Pos.Z - Table_Stance (H).Z) > 0.30 then
                     Eat_Here;
                  else
                     M.Pos := Table_Stance (H);
                     M.Spot := Table_Place (H) + (0.0, 0.0, 0.77);
                     Start_Eating (M, M.Ration);
                  end if;
               end if;
            end;
         elsif Walk (M, Seat_Place (M.Seat), 0.0) then
            if Flat_Dist (M.Pos, Seat_Place (M.Seat)) < 0.6 then
               M.Pos := (Seat_Place (M.Seat).X, Seat_Place (M.Seat).Y, M.Pos.Z);
            end if;
            M.Spot := Camp_At + (0.0, 0.0, 0.3);
            Start_Eating (M, M.Ration);
         end if;

      when Eating =>
         declare
            Dur : constant Float := Eat_Base_S + Eat_Per_Point_S * Float (M.Ration);
         begin
            M.Work := M.Work + Tick_S;
            M.Fed := Float'Min (1.0, M.Fed + Float (M.Ration) * (if M.From_Pot then Stew_Fills else 1.0)   --  (Fuller_Stew)
                                            / Belly_Points (M) * Tick_S / Dur);
            if M.Work >= Dur then
               M.Ration := 0;
               M.From_Pot := False;
               M.Seat := 0;
               M.Fends := False;
               --  A stockhand who took a bowl on delivery still has a
               --  team to collect. Resume loading, even across a save.
               for T of Trains loop
                  if T.Leader = I and then At_Camp_Meal (T) then
                     T.Phase := 0;
                     M.State := Leading;
                     return;
                  end if;
               end loop;
               M.State := Idle;
               M.Wait := 0.3;
            end if;
         end;

      when To_Bed =>
         Keep_Route_Good (M, Ok);
         if not Ok then
            M.State := Idle;
            M.Wait := 2.0;
         elsif Walk (M, Bed_Spot (I), 0.3) then
            Settle_In (I);
         end if;

      when Bedside =>
         M.Work := M.Work + Tick_S;
         if M.Work >= Rise_Time (M) + Take_S then
            M.Shelved (Bedside_Tool (M)) := M.State = Hanging_Kit;
            M.Work := 0.0;
            if M.State = Hanging_Kit and then M.Shelved = M.Gear then
               M.State := Sleeping;
            elsif M.State = Reclaiming_Kit and then M.Shelved = EQ.Empty then
               M.State := Idle;
               M.Wait := 0.5 + 2.0 * Hash01 (M, 5);
            end if;
         end if;

      when Sleeping =>
         if not Bedtime (M) then
            if M.Shelved /= EQ.Empty then
               --  Even after a change of job, fetch the issued tools
               --  before deciding which to return to the stockyard.
               M.State := Reclaiming_Kit;
               M.Work := 0.0;
            else
               M.State := Idle;
               M.Wait := 0.5 + 2.0 * Hash01 (M, 5);
            end if;
         end if;

      when others =>
         null;
   end case;
   if Was_Resting and then M.State not in To_Bed | Sleeping | Bedside and then Fisheries.Present then
      Lake_Posts.Woke (I);
   end if;
end Step_Needs;
