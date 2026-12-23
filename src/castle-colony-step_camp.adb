separate (Castle.Colony)
procedure Step_Camp (I : Positive) is
   M  : Member renames Band (I);
   Goal : constant Vec3 := M.Goal;
   Ok : Boolean;
begin
   if M.Use_For = For_Workshop
     and then (not Supply_Live (I) or else M.Cell not in 1 .. N_Cells or else Cells (M.Cell).Kind /= Wood)
   then
      Interrupt (M, I);  --  release the outgoing log before taking it
      return;
   end if;
   case M.State is
      when To_Take =>
         Keep_Route_Good (M, Ok);
         if not Ok or else M.Cell = 0 then
            if M.Cell > 0 then
               Remember_Failure (M, Cell_Base + M.Cell);
            end if;
            Release (M, I);
            M.State := Idle;
            M.Wait := 1.0;
         elsif (if M.Hearth_H > 0 then Walk (M, Goal, 0.0) else Walk (M, Cells (M.Cell).Centre, 0.55)) then
            M.State := Taking;
            M.Work := 0.0;
            M.Spot := Cells (M.Cell).Centre;
         end if;

      when Taking =>
         M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
         if M.Cell = 0 then
            M.State := Idle;
         elsif M.Work >= Take_S then
            declare
               C : Cell renames Cells (M.Cell);
               K : constant Item_Kind := C.Kind;
               N : constant Natural := Natural'Min (M.Due, C.Count);
            begin
               C.Outgoing := C.Outgoing - Natural'Min (C.Outgoing, M.Due);
               if K = Meat then
                  Cuts.Move (C.Fresh, M.Fresh, N, Reserved => (if M.Use_For = For_Pot then 0 else C.Outgoing));
               end if;
               C.Count := C.Count - N;
               if C.Count = 0 and then C.Incoming = 0 and then C.Outgoing = 0 then
                  C.Kind := Nothing;
               end if;
               M.Due := 0;
               M.Cell := 0;
               if N > 0 then
                  M.Carry := K;
                  M.Carried := N;
               end if;
            end;
            M.State := Idle;
            M.Wait := 0.2;
            if M.Use_For = For_Workshop then
               Bring_To_Workshop (I);
            end if;
         end if;

      when To_Camp =>
         if Hand_Drops and then M.Use_For = For_Door then
            declare
               D : constant Hand_Delivery := Door_Load (I);
               A : constant Site_Areas :=
                 (if D.Direct and then (M.Replan or else Tick_N >= M.Check_Tick)
                  then Stacks_Of (D.Site, M.Carry) else [others => Castle.Nav.No_Footprint]);
            begin
               Keep_Route_Good (M, Ok, A (1), A (2));
               if not Ok or else D.Site = 0 then
                  M.Use_For := For_Store;
                  M.State := Idle;
                  M.Wait := 0.5;
               elsif Walk_On (M, (if D.Direct then 0.0 else 0.3)) then
                  M.Work := 0.0;
                  M.State := Putting_In;
               end if;
            end;
            return;
         end if;
         Keep_Route_Good (M, Ok);
         if M.Use_For = For_Bed then                 --  come to where it sleeps, with straw for its bed
            if not Ok then
               Remember_Failure (M, No_Way_Id, Seconds => 600);
               M.Use_For := For_Store;
               M.State := Idle;
               M.Wait := 0.5;
            elsif Walk_On (M, 0.3) then
               if Flat_Dist (M.Pos, Bed_Spot (I)) > Home_M then
                  M.State := Idle;                    --  (where it sleeps has changed on its way: there with it)
                  M.Wait := 0.1;
               else
                  M.Work := 0.0;
                  M.State := Putting_In;
                  M.Spot := Bed_Spot (I) + (0.0, 0.0, 0.1);
               end if;
            end if;
         elsif M.Use_For in For_Door | For_Bedding | For_Joiner | For_Roofer | For_Meal | For_Yard_Fire then   --  the stockman's or a stockhand's load taken out by hand; stone or a log for a lumber yard's campfire
            if not Ok then
               M.Use_For := For_Store;
               M.State := Idle;
               M.Wait := 0.5;
            elsif Walk_On (M, 0.3) then
               M.Work := 0.0;
               M.State := Putting_In;
               M.Spot := M.Pos + (0.0, 0.0, 0.1);
            end if;
         elsif not Ok or else not Camp_Set then
            Remember_Failure (M, Camp_Id, Seconds => 20);
            M.State := Idle;
            M.Wait := 2.0;
         elsif Walk_On (M, 0.3) then
            M.Work := 0.0;
            if M.Carried = 0 and then M.Use_For = For_Stoke then   --  come to put a log on the fire
               M.State := Stoking;
               M.Spot := Camp_At + (0.0, 0.0, 0.1);
            elsif M.Carried = 0 then                  --  come to stir the pot
               M.Use_For := For_Store;
               M.State := (if Pot_Raw > 0 then Cooking else Idle);
               M.Spot := Camp_At + (0.0, 0.0, 0.5);
            else
               M.State := Putting_In;
               M.Spot := (case M.Use_For is
                             when For_Fire => (if M.Carry = Sticks then Camp_At + (0.0, 0.0, 0.1)
                                               else Camp_At + Camp_Off (Stack_Off.X, Stack_Off.Y)),
                             when For_Seat => Seat_Log (Integer'Min (Seat_Logs, Seats_Laid + 1)),
                             when For_Ring | For_Frame | For_Floor | For_House | For_Bed | For_Ladder | For_Fitting
                                | For_Wall | For_Pen | For_Door | For_Bedding | For_Joiner | For_Roofer | For_Meal
                                | For_Workshop | For_Yard_Fire | For_Pile_Wall | For_Pile_Ground =>
                               Camp_At + (0.0, 0.0, 0.1),
                             when For_Pot | For_Store | For_Stoke | For_Staging => Camp_At + (0.0, 0.0, 0.5));
            end if;
         end if;

      when Putting_In =>
         M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
         if M.Work >= Put_In_S and then M.Use_For in For_Ring | For_Frame then
            --  for the hearth: what it is still short of is set down for it,
            --  and the rest (stone, a log) goes on to a stockpile
            declare
               K     : constant Item_Kind := (if M.Use_For = For_Ring then Stone else Wood);
               Used  : constant Natural :=
                 Natural'Min (Hearth_Short (K), (if M.Use_For = For_Ring then M.Carried else 1));
            begin
               if Camp_Zone_N > 0 then
                  Zones (Camp_Zone_N).Got (K) := Zones (Camp_Zone_N).Got (K) + Used;
               end if;
               M.Carried := (if M.Use_For = For_Frame and then Used = 1 then 0
                             elsif M.Carry = Sticks then 0 else M.Carried - Used);
               if M.Carried = 0 then
                  M.Carry := Nothing;
               end if;
            end;
            M.Use_For := For_Store;
            Check_Built;
            M.State := Idle;
            M.Wait := 0.3;
         elsif M.Work >= Put_In_S and then M.Use_For = For_Yard_Fire then
            Yard_Fire_Put (I);                        --  (set down for its building, or put on it; what is over is stored)
            M.State := Idle;
            M.Wait := 0.3;
         elsif M.Work >= Put_In_S and then M.Use_For in For_Door | For_Bedding | For_Joiner | For_Roofer | For_Meal then
            Put_Out (I);                              --  (before the door, or the bed made: what is over is stored)
            M.State := Idle;
            M.Wait := 0.3;
         elsif M.Work >= Put_In_S and then M.Use_For = For_Bed then
            --  its bed is made; what straw is over (and the grain that came
            --  with what it cut) goes on to a stockpile
            declare
               Made : Boolean;
            begin
               Make_Bed (I, Made);
               if Made or else Has_Bed (I) then
                  M.Use_For := For_Store;
               end if;                                --  (else it has it still, for its bed where that is now)
            end;
            M.State := Idle;
            M.Wait := 0.3;
         elsif M.Work >= Put_In_S then
            case M.Use_For is
               when For_Pot =>
                  --  A stockhand may reach the hearth after the cook
                  --  finished. Return the unopened jar to storage.
                  if M.Carry = Honey then
                     if not Can_Sweeten then
                        M.Use_For := For_Store;
                        M.State := Idle;
                        M.Wait := 0.3;
                        return;
                     end if;
                     Sweetened := True;
                  end if;
                  Pot_Raw := Pot_Raw + M.Carried * Stew_Food (M.Carry);
                  if M.Carry = Meat then
                     Cuts.Clear (M.Fresh);
                  end if;
                  if M.Carry in Meat | Fish then
                     Pot_Meat := Pot_Meat + M.Carried * Stew_Food (M.Carry);
                  end if;
                  In_Pot_N (M.Carry) := In_Pot_N (M.Carry) + M.Carried;
               when For_Fire =>
                  if M.Carry = Sticks then
                     Feed_Fire (Sticks_Hours * Float (M.Carried));
                  elsif Labour_On and then Fuel_H <= 0.0 and then M.Carried > 0 then
                     --  the fire is down, or out: this log straight on it, any more to the stack
                     Feed_Fire (Log_Burns);
                     N_Burnt := N_Burnt + 1;
                     Fire_Logs := Fire_Logs + M.Carried - 1;
                  else
                     Fire_Logs := Fire_Logs + M.Carried;
                  end if;
               when For_Seat =>
                  if Seats_Laid < Seat_Logs then
                     Seats_Laid := Seats_Laid + 1;
                  else
                     Fire_Logs := Fire_Logs + M.Carried;
                  end if;
               when For_Store | For_Stoke | For_Ring | For_Frame | For_Floor | For_House | For_Bed | For_Ladder
                  | For_Fitting | For_Wall | For_Pen | For_Staging | For_Door | For_Bedding | For_Joiner | For_Roofer
                  | For_Meal | For_Workshop | For_Yard_Fire | For_Pile_Wall | For_Pile_Ground =>
                  null;
            end case;
            M.Carry := Nothing;
            M.Carried := 0;
            M.Use_For := For_Store;
            M.State := Idle;
            M.Wait := 0.3;
         end if;

      when Cooking =>
         if Pot_Raw = 0 or else not Camp_Set then
            M.State := Idle;
            M.Wait := 0.3;
         elsif Fuel_H <= 0.0 then
            if Fire_Logs = 0 or else Labour_On then   --  out of wood, or the fire to be stoked: that first
               M.State := Idle;
               M.Wait := 0.3;
            end if;                                   --  (else the stack lights it, this step)
         else
            M.Work := M.Work + Tick_S * Work_Rate (M, Camp_Keeping);
            if M.Work >= Cook_Hours * 60.0 then
               declare
                  Mixed : constant Boolean := Pot_Meat > 0 and then Pot_Meat < Pot_Raw;
                  F     : constant Float :=
                    (if Mixed then Balanced_Bonus else 1.0) * Pot_Yield_Of (I);
                  Extra : constant Natural := (if Sweetened then Natural'Min (Honey_Bonus, (Pot_Raw + 3) / 4) else 0);
                  Made  : constant Natural := Natural (Float'Floor (Float (Pot_Raw) * F + 0.5)) + Extra;
               begin
                  Pot_Stew := Pot_Stew + Made;
                  N_Cooked := N_Cooked + Made;
                  Used_Tool (M, EQ.Ladle);
                  Pot_Raw := 0;
                  Pot_Meat := 0;
                  Sweetened := False;
               end;
               M.State := Idle;
               M.Wait := 0.5;
            end if;
         end if;

      when Stoking =>
         M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
         if M.Work >= Put_In_S then
            if Fire_Logs > 0 and then Camp_Set then
               Fire_Logs := Fire_Logs - 1;
               N_Burnt := N_Burnt + 1;
               Feed_Fire (Log_Burns);
            end if;
            M.Use_For := For_Store;
            M.State := Idle;
            M.Wait := 0.3;
         end if;

      when others =>
         null;
   end case;
end Step_Camp;
