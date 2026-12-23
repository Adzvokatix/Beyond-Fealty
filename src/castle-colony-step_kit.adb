separate (Castle.Colony)
procedure Step_Kit (I : Positive) is
   M : Member renames Band (I);
   T : constant EQ.Tool := Next_Tool (M);
   J : constant Natural := M.Parcel.Recipient;
   P : constant Vec3 := Kit_Hook (T) - (0.0, 0.0, EQ.Rack_Z);
   Ok : Boolean;
   Start_Errand : Boolean := False;

   procedure No_Route is
   begin
      if M.After_Rack = Before_Sleep then
         Remember_Failure (M, Night_Rack_Fail, Seconds => 600);
      end if;
      Interrupt (M, I);
      M.Why := No_Way;
      M.Wait := 4.0;
   end No_Route;

   function Recheck_Errand return Boolean is
      --  The last missing load may already be in store. A pick for
      --  a particular wall has a reserved source, not a stock target.
      --  Stockhands may also have been called to a horse or a delivery
      --  while walking to the hook, even with room for another load.
      Check_Stores : constant Boolean :=
        Site_Tools and then M.Job = Porter and then M.After_Rack = Resume_Trade
        and then M.Duty in Break_Stone | Draw_Water | Cut_Straw and then M.Gear = EQ.Empty
        and then (Wanted (M) /= M.Fetch
                  or else (Rack_Orders and then Store_Stands and then (Is_Hand (I) or else Is_Keeper (I))));
      Cancel_Felling : constant Boolean := Rack_Orders and then M.Gear (T) and then Lost_Tree (M);
      --  The pen may have its last timber by the time a helper reaches
      --  the rack. Another builder can also finish a house before a
      --  forester returns. Keep promised ladder logs and bench orders.
      Check_Roll : constant Boolean :=
        T = EQ.Builders_Roll and then Work_Crews and then Site_Tools
        and then (M.After_Rack = Help_Crew or else (M.Gear (T) and then M.Duty = Hands_Free)
                  or else (M.After_Rack in Reconsider | Resume_Trade and then M.Duty = Join_Timber
                           and then M.Gear = EQ.Empty
                           and then not Wants_Ladder_Log (I) and then not Is_Carpenter (I)));
      --  Another cutter can leave a log during the walk to the rack.
      --  Decide between hauling it and joining the frame before taking
      --  the roll. A promised ladder log already has an errand.
      Check_Build : constant Boolean :=
        Rack_Orders and then Camp_Choices and then T = EQ.Builders_Roll
        and then M.Duty = Join_Timber and then M.Gear = EQ.Empty and then M.Job = Forester
        and then not Is_Carpenter (I) and then not Wants_Ladder_Log (I)
        and then Nearest_Log (I) /= 0 and then Room_For (Wood);
   begin
      --  The last patch can disappear on the walk or during the
      --  reach. Reconsider with the actual tool on the belt, keeping
      --  reserved trees, promised stone and service orders intact.
      if Task_Tools and then M.After_Rack /= Before_Sleep
        and then J = 0 and then not M.Parcel.In_Hand and then not Worn (M, T)
        and then (Cancel_Felling or else Check_Stores or else Check_Build or else Check_Roll
                   or else Salt_Before_Bow (M) or else
                   (M.Duty in Hands_Free | Level_Ground
                    and then (T in EQ.Shovel | EQ.Sickle or else
                                (M.Gear (T) and then (Kit_For (M.Job) (T) or else (Site_Tools and then T = EQ.Axe))))))
      then
         if Cancel_Felling then
            Release (M, I);
         end if;
         M.Duty := (if not M.Gear (T) then Hands_Free else
                      (case T is
                          when EQ.Axe => Cut_Wood, when EQ.Builders_Roll => Join_Timber,
                          when EQ.Bucket => Draw_Water, when EQ.Pickaxe => Break_Stone,
                          when EQ.Shovel => Level_Ground, when EQ.Sickle => Cut_Straw,
                          when EQ.Ladle | EQ.Bow => Whole_Trade));
         M.State := Idle;
         M.Wait := 0.0;
         M.Route.N := 0;
         Choose_Work (I);
         if M.State /= To_Kit or else M.Parcel.Recipient /= J or else Next_Tool (M) /= T then
            return False;
         end if;
      end if;
      return True;
   end Recheck_Errand;

   procedure Pass_Tool is
      Other : Member renames Band (J);
      Swap : constant Boolean := Other.Gear (T);
      Old : constant Natural := Other.Uses (T);
   begin
      if M.State = To_Worker then
         Keep_Route_Good (M, Ok);
         if not Ok then
            No_Route;
            return;
         elsif not Walk (M, Other.Pos, 0.70) then
            return;
         end if;
         M.State := Passing_Kit;
         M.Work := 0.0;
      end if;
      if Flat_Dist (M.Pos, Other.Pos) > 0.9 or else abs (M.Pos.Z - Other.Pos.Z) > 0.55 then
         No_Route;
         return;
      end if;
      M.Spot := (M.Pos + Other.Pos) * 0.5 + (0.0, 0.0, 1.0);
      M.Work := M.Work + Tick_S;
      if M.Work >= Take_S then
         Other.Gear (T) := True;
         Other.Uses (T) := M.Parcel.Uses;
         M.Parcel := (Recipient => 0, Which => T, In_Hand => Swap, Uses => Old);
         Deliveries_By_Hand := Deliveries_By_Hand + 1;
         Other.State := Idle;
         Other.Wait := 0.0;
         M.State := Idle;
         M.Wait := 0.0;
      end if;
   end Pass_Tool;
begin
   if M.State = Awaiting_Kit then
      M.Work := M.Work + Tick_S;
      --  A busy or lost stockyard must never keep the job waiting
      --  forever. A courier already out has longer to make the trip.
      if not Store_Stands or else not Housed (I) or else M.Work >= 240.0
        or else (M.Work >= 30.0 and then Courier (I) = 0)
      then
         Interrupt (M, I);
         Seek_Kit (I, In_Person => True);
      end if;
      return;
   elsif J /= 0 and then (not Brings (I) or else not Store_Stands or else Band (J).State /= Awaiting_Kit) then
      Interrupt (M, I);
      return;
   elsif M.State in To_Worker | Passing_Kit then
      Pass_Tool;
      return;
   end if;

   if Flat_Dist (M.Spot, P) > 0.01 then
      Interrupt (M, I);  --  the counter moved, replan from here
      return;
   end if;
   M.Spot := P + (0.0, 0.0, EQ.Rack_Z);
   if M.State = To_Kit then
      Keep_Route_Good (M, Ok);
      if not Ok then
         No_Route;
         return;
      elsif Rack_Busy (I)
        or else not (if Task_Tools and then Flat_Dist (M.Goal, P) > 0.3 then Walk_On (M, 0.08)
                     else Walk (M, P, 0.64))
      then
         return;
      end if;
      if not Recheck_Errand then
         return;
      end if;
      M.State := (if not Giving_Back (M) and then Spares_Due (T) then Servicing else Exchanging);
      M.Work := 0.0;
   end if;
   if Flat_Dist (M.Pos, P) > 0.78 or else abs (M.Pos.Z - P.Z) > 0.55 then
      No_Route;
      return;
   end if;
   M.Work := M.Work + Tick_S;
   if M.State = Servicing then
      if M.Work >= EQ.Service_S then
         --  Only one worker can reach this hook. A recovered spare
         --  may have arrived while that worker tended the worn one.
         if Castle.Tool_Wear.Service (Rack_Uses, T, Kit_On_Rack (T), RD.Packed (Rack_Move, T)) then
            Services := Services + 1;
         end if;
         M.Work := 0.0;
         M.State := Exchanging;
      end if;
   elsif M.Work >= Take_S then
      if Site_Tools and then not Recheck_Errand then
         return;
      end if;
      if M.Parcel.In_Hand then
         Put_Back (T, M.Parcel.Uses);
         M.Parcel := (others => <>);
      elsif J /= 0 then
         Take_Off (T, M.Parcel.Uses);
         M.Parcel.In_Hand := True;
         M.Spot := Band (J).Pos;
         if Route_To (M, Band (J).Pos, 0.7) then
            M.State := To_Worker;
         else
            No_Route;
         end if;
         return;
      elsif Giving_Back (M) then
         Put_Back (T, M.Uses (T));
         M.Uses (T) := 0;
         M.Gear (T) := False;
         --  Between returning the axe and collecting the roll the
         --  joiner is at the rack. A log can only be accepted once
         --  the next trip to the bench has actually begun.
         if M.Why = Log_Coming and then not M.Gear (EQ.Builders_Roll) then
            M.Why := Nothing_Yet;
         end if;
         if M.After_Rack = Before_Sleep then
            M.After_Rack := Reconsider;
         end if;
         Start_Errand := Rack_Orders and then M.Duty = Hands_Free and then M.Gear = EQ.Empty
           and then (M.After_Rack = Help_Crew or else (T = EQ.Builders_Roll and then Work_Crews and then Site_Tools));
      else
         Take_Off (T, M.Uses (T));
         M.Gear (T) := True;
         Start_Errand := T = EQ.Builders_Roll and then M.After_Rack = Help_Crew and then Work_Crews;
      end if;
      M.State := Idle;
      M.Wait := 0.0;
      if Start_Errand then
         --  Start the next errand or rest now. Waiting a tick can
         --  lose the claim or send the helper back for the same roll.
         Choose_Work (I);
      end if;
   end if;
end Step_Kit;
