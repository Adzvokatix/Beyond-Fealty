separate (Castle.Colony)
procedure Prepare_Tools (I : Positive) is
   M : Member renames Band (I);
   Duty : Duty_Kind;
   Extra : Boolean;
   Dig : constant Duty_Kind := (if Site_Tools then Level_Ground else Hands_Free);
   Quarry : constant Boolean := M.State = To_Source and then M.Fetch = Stone and then Crew_Stone (M.Use_For);

   --  Keep the ladle through a batch, including tending its fire.
   --  A trip for firewood alone never starts a fresh loan.
   function For_Cooking return Boolean is
     (M.Job = Cook and then
        (if Night_Rack then M.Use_For = For_Pot or else M.State = Cooking
           or else (M.Use_For in For_Fire | For_Stoke and then M.Gear (EQ.Ladle))
         else M.State in To_Camp | Cooking | Stoking or else M.Use_For in For_Pot | For_Fire | For_Stoke));

   --  A trade may use several shared tools. A filled order ends the
   --  loan even for the porter or forester who normally uses the tool.
   function Finished_Supply return Boolean is
     (Idle_Returns and then M.Duty in Break_Stone | Draw_Water | Cut_Wood | Join_Timber
      and then M.Why in Stocks_Full | Enough_Wood | No_Room | Nearly_Full | No_Source | No_Tree | Trees_Spared);
begin
   --  Think has found real work and a route. Do this before the first
   --  step, so a plot that cannot be reached never causes a tool swap.
   --  Keep the same tool for the whole trip, including fetching inputs
   --  and bringing the result home.
   case M.State is
      when To_Tree =>
         Duty := Cut_Wood;
      when To_Source =>
         Duty := (case M.Fetch is
                     when Water => Draw_Water,
                     when Stone => Break_Stone,
                     when Straw => (if Sickles then Cut_Straw else Hands_Free),
                     when others => Hands_Free);
      when To_Site =>
         if M.Site_Patch = 0 then
            Duty := Join_Timber;
         elsif Site_Tools then
            --  An exposed footing can want stone alone.
            declare
               Earth, Wall : Site_Flags;
               Sum : Site_Sums;
               Left : Natural;
            begin
               Site_Patches (M.Site, Earth, Wall, Sum, Left);
               Duty := (if Earth (M.Site_Patch) and then not Far_Bank (M.Site, M.Site_Patch)
                        then Dig else Hands_Free);
            end;
         else
            Duty := Hands_Free;
         end if;
      when To_Ladder =>
         --  A roofer needs the roll on the next slope. A worker
         --  clearing a spare can take it straight to stores. Finish
         --  an existing loan on the same trip as the ladder.
         Duty := (if not Ladder_Returns or else M.Gear (EQ.Builders_Roll)
                    or else (M.Site in 1 .. N_Houses and then Roof_Next (Houses (M.Site))
                             and then (M.Site = M.Ladder_Of or else Houses (M.Site).Ladder = 0))
                  then Join_Timber else Hands_Free);
      when To_Bench | To_Fitting | Making =>
         Duty := (if M.Use_For = For_Workshop then Hands_Free else Join_Timber);
      when To_Take =>
         --  The planting trip starts with one apple from the store.
         if M.Hearth_H > 0 then
            Duty := Hands_Free;
         elsif M.Bee_Z > 0 then
            return;   --  the bench loan and the keeper's empty hands last through pickup
         elsif M.Row_Z > 0 or else M.Use_For = For_Floor then
            Duty := Dig;
         elsif M.Use_For = For_House and then M.Cell in 1 .. N_Cells and then Cells (M.Cell).Kind = Stone then
            Duty := Hands_Free;
         elsif M.Use_For in For_Fitting | For_House | For_Ladder and then M.Job = Forester then
            Duty := Join_Timber;
         elsif For_Cooking then
            Duty := Whole_Trade;
         else
            Duty := Hands_Free;
         end if;
      when Stalking | To_Lodge | To_Lookout =>
         Duty := Whole_Trade;
      when To_Camp | Cooking | Stoking =>
         Duty := (if For_Cooking then Whole_Trade else Hands_Free);
      when To_Field =>
         --  Tillage has already selected the shovel, sickle or bare hands
         --  before setting out, including the walk to lift cured hay.
         return;
      when To_Patch =>
         --  Stable feed, dismantling and laying the frame use the
         --  same route as digging the yard. Stone travels in a tray.
         Duty := (if Mucking (M) or else Cleanout (M) then Dig
                  elsif Bedding (M) then Hands_Free
                  elsif M.Use_For = For_Pen and then M.Site_M = 0 and then M.Patch = 0 and then Stable_Needs_Roll
                  then Join_Timber
                  elsif Site_Tools and then M.Use_For = For_Pen and then M.Site_M = 0
                    and then (M.Patch /= 0 or else not Stable_Needs_Dig)
                  then Hands_Free else Dig);
      when To_Bush | To_Bundle | To_Tow | To_Cart | To_Baggage | To_Tent =>
         Duty := Hands_Free;
      when Idle | Strolling =>
         --  A helper can finish the last shared job while the pot or
         --  stores are full. Give back the borrowed tool before resting.
         --  A short pause between cuts, a meal or a delivery still in
         --  progress is not the end of a job.
         if M.Why = Rail_Full or else (M.Why = Enough_Meat and then Spare_Unsalted_Deer) then
            --  Wait for the kitchen or for the winter supply to fall.
            Duty := Hands_Free;
         elsif M.Why = Log_Coming and then Is_Carpenter (I) then
            --  A hand delivery fills the carpenter's arms. Exchange
            --  tools before walking out to meet the stockhand, while
            --  both hands are free for the trip to the rack.
            Duty := Join_Timber;
         elsif M.Why not in No_Bush | No_Room | No_Tree | Enough_Wood | Nothing_To_Haul
           | No_Source | Stocks_Full | No_Prey | Enough_Meat | Deer_Spared | No_Camp
           | Pot_Full | Nothing_To_Cook | Winter_Bare | Enough_Food | Herds_Breeding
           | Herd_Settling | Nearly_Full | Bushes_Taken | Trees_Spared
           or else ((M.Gear and not Kit_For (M.Job)) = EQ.Empty and then not M.Gear (EQ.Sickle)
                    and then not Finished_Supply)
         then
            return;
         else
            Duty := Hands_Free;
         end if;
      when To_Carcass =>
         --  The hunter can keep the bow to collect a kill. Tools
         --  borrowed to clear a site have no part in the hunt.
         Duty := (if M.Gear (EQ.Bow) then Whole_Trade else Hands_Free);
      when To_Pile =>
         --  Fetching the rest of a felled tree is still a cutting trip.
         Duty := (if M.Job = Forester and then M.Gear (EQ.Axe) then Cut_Wood else Hands_Free);
      when others =>
         --  Needs, tool errands and work already under way take priority.
         return;
   end case;

   if Duty = M.Duty then
      return;
   end if;
   M.Duty := Duty;
   if not Needs_Kit (M) then
      return;
   end if;

   --  A tree is an exclusive assignment. Keep the existing reservation
   --  through an exchange, or several helpers will leave for axes for
   --  the very same stump. The normal interrupt path gives it back.
   --  A cook normally stays free to tend the pot. Borrowing the
   --  builder's roll for the pen is a specific crew assignment too.
   Extra := Quarry or else At_Extra_Task (I)
     or else (M.State = To_Patch and then Duty = Join_Timber and then Work_Crews);
   if M.State = To_Tree then
      M.Route.N := 0;
      M.State := Idle;
      M.Wait := 0.0;
   else
      Interrupt (M, I);
      if not Quarry then
         M.Use_For := For_Store;
      end if;
   end if;
   Seek_Kit (I, In_Person => True);
   if M.State = Idle then
      Release (M, I);
   else
      --  Give a worker who just went out of the way for a trade
      --  tool one chance to use it before filling a new crew vacancy.
      M.After_Rack :=
        (if Extra then Help_Crew
         elsif Duty in Whole_Trade | Join_Timber | Draw_Water | Break_Stone
           or else (Duty = Cut_Straw and then M.Job = Porter)
           or else (Duty = Level_Ground and then M.Job = Forester and then M.Site > 0)
         then Resume_Trade
         else Reconsider);
   end if;
end Prepare_Tools;
