separate (Castle.Colony)
function Kitchen_And_Kit (I : Positive) return EQ.Hand_Work is
   M : Member renames Band (I);
   W : EQ.Hand_Work;
   function At_Peg return Vec3 is
     (if not RD.Standing (Rack_Move) and then Next_Tool (M) = EQ.Bucket
      then RD.Pail_At (Rack_Move.Target, Train_Goods.Pail_1) + (0.0, 0.0, Train_Goods.Rack_Grip (Train_Goods.Pail_1))
      else M.Spot - Cross ((0.0, 0.0, 1.0), Rack_Across) * EQ.Rack_Y);
   K : Item_Kind := M.Carry;
   function Phase (Seconds : Float) return Float is
     (Float'Min (1.0, (M.Work + Blend * Tick_S * Work_Rate (M, Handling)) / Seconds));
   --  Keep the tray or sheaf on the same side throughout the visit, even
   --  as Next_Near changes the block being worked. The approach
   --  stops just short of the route's goal beside the rock.
   function Beside_Work return Vec3 is
      use type Castle.Bodies.Side;
      D : constant Vec3 := (M.Goal.X - M.Pos.X, M.Goal.Y - M.Pos.Y, 0.0);
      Ahead : constant Vec3 := (if Dot (D, D) < 0.0001 then (1.0, 0.0, 0.0) else Normalize (D));
      Across : constant Vec3 := (-Ahead.Y, Ahead.X, 0.0) * (if M.G.Hand = Castle.Bodies.Right then 1.0 else -1.0);
      Side : constant Vec3 := M.Pos + Across * 0.42 + Ahead * 0.16;
      Z : constant Integer := B (M.Pos.Z + 0.04);
      function Level (P : Vec3) return Boolean is
        (Class_Of (Mat (B (P.X), B (P.Y), Z)) /= Solid
         and then Class_Of (Mat (B (P.X), B (P.Y), Z - 1)) = Solid);
   begin
      if Level (Side) then
         return Side;
      elsif Level (M.Pos - Across * 0.42 + Ahead * 0.16) then
         return M.Pos - Across * 0.42 + Ahead * 0.16;
      else
         return M.Pos - Ahead * 0.42;
      end if;
   end Beside_Work;

   function At_Wall return Vec3 is
      D : constant Vec3 := (M.Spot.X - M.Pos.X, M.Spot.Y - M.Pos.Y, 0.0);
   begin
      return M.Pos + (if Dot (D, D) < 0.0001 then (0.38, 0.0, 0.0) else Normalize (D) * 0.38);
   end At_Wall;

   function Stone_Top (J : Positive; Taken : Natural := 0) return Vec3 is
     (Stack_At (J).Centre + (0.0, 0.0, Castle.Piles.Stone_Height (Cells (J).Count + Taken)));

   --  Withdrawal releases M.Cell. Recover the height just before it
   --  by putting the load back into the count for this pose only.
   function Lift_From_Stack return Vec3 is
   begin
      for J in 1 .. N_Cells loop
         if Cells (J).Centre = M.Spot then
            return Stone_Top (J, M.Carried);
         end if;
      end loop;
      return M.Spot;
   end Lift_From_Stack;

   function Food_At (C : Cell) return Vec3 is
     (if C.Fit = Crib then At_Sill (C.Centre)          --  (over a granary's sill)
      --  Eight lie on the boards. The pair in the hands counts too, so
      --  the reach keeps its height as it is lifted or set down.
      elsif K = Fish then C.Centre + (0.0, 0.0, (if C.Count + M.Carried > 8 then 0.09 else 0.04))
      elsif K = Honey then
         C.Centre + Castle.Piles.Hive_Offset
           (Positive'Max (1, C.Count + (if M.State = Taking then 0 else M.Carried)), C.Turn, Honey => True)
           + (0.0, 0.0, Castle.Piles.Jar_Grip_M)
      else C.Centre + (0.0, 0.0,
        (if C.Fit = Meat_Barrel then 0.8
         elsif K /= Meat then 0.23
         --  On the way back up, the last joint has already left the rail.
         elsif (if M.State = Taking then Cuts.Pounds (C.Fresh) else Cuts.Pounds (M.Fresh)) > 0 then EQ.Rail_Grip_M
         else EQ.Tub_Grip_M)));

   --  Whole fish are in both hands of whoever moves them, for the pot or
   --  not. Only the keeper of a rod has them on its string instead
   --  (Castle.Serfs.Work_Rod), so they are never shown twice.
   function Loose_Fish return Boolean is
     ((if M.State = Taking then M.Cell in 1 .. N_Cells and then Cells (M.Cell).Kind = Fish
       else M.Carry = Fish and then M.Carried > 0)
      and then AG.Held_By (Poles, I) = 0);

   --  Raised is 0 with the palms at Where and 1 with the pair before the
   --  chest. Setting it down runs the lift backward. Near the Cart of a
   --  trip the pair comes up over its side board.
   function Fish_Held (Where : Vec3; Raised : Float; Cart : Vec3 := (0.0, 0.0, 0.0)) return EQ.Hand_Work is
     (Kind => EQ.Carry_Food, Food => EQ.River_Fish, Amount => M.Carried, Target => Where, Tray => Cart,
      Progress => Float'Max (0.0, Float'Min (1.0, Raised)), others => <>);

   --  A withdrawal releases M.Cell. Between the heights of the two layers
   --  the palms start within 3 cm of either, with no search for the pile.
   function Off_The_Pile return Vec3 is (M.Spot + (0.0, 0.0, 0.065));
begin
   if M.State = Gathering and then M.Fetch = Fish then
      return (Kind => EQ.Lift_Food, Target => M.Spot, Food => EQ.River_Fish, Amount => Lake_Collections.Lifting (M),
              Progress => Phase (Take_S), others => <>);
   end if;
   if M.State = At_Hearth and then not M.Is_Dead then
      return (Kind => EQ.Bank_Hearth, Target => M.Spot, Tray => Bench_Across (M.Hearth_H),
              Progress => Home_Fires.Phase (I), Amount => 1, others => <>);
   end if;
   if M.State = Leading and then not M.Is_Dead then
      for T of Trains loop
         if T.Leader = I and then T.Cart in 1 .. N_Carts and then Cargo_Steps
           and then T.Leg in 33 | 36 and then T.Phase in 2 .. 4
         then
            --  A cart trip keeps the leader in Leading even while on
            --  foot. Use the same tray at the stack, the rail and the door.
            if T.Leg = 33 and then T.Phase = 2 and then M.Cell in 1 .. N_Cells
              and then Cells (M.Cell).Kind = Stone
            then
               return (Kind => EQ.Lift_Stones, Target => Stone_Top (M.Cell),
                       Progress => Phase (Take_S), others => <>);
            elsif T.Leg = 36 and then T.Phase = 4 and then M.Carry = Stone then
               return (Kind => EQ.Set_Stones, Amount => M.Carried, Progress => Phase (Store_S),
                       Target => (if T.Haul /= 4 and then M.Cell in 1 .. N_Cells
                                  then Stone_Top (M.Cell) else M.Spot), others => <>);
            elsif M.Carry = Stone and then M.Carried > 0 then
               if T.Leg = 33 and then T.Phase = 3 and then M.Leg in 1 .. M.Route.N
                 and then Flat_Dist (M.Pos, M.Spot) < 1.10
               then
                  --  The first half metre of the return walk raises
                  --  the loaded tray from the pile. No extra work tick.
                  declare
                     Travel : constant Float := M.Route.Pts (M.Leg).D + M.Along + Blend * M.Pace * Tick_S;
                  begin
                     if Travel in 0.0 .. 0.50 then
                        return (Kind => EQ.Lift_Stones, Target => Lift_From_Stack, Amount => M.Carried,
                                Progress => Travel / 0.50, others => <>);
                     end if;
                  end;
               end if;
               return (Kind => EQ.Carry_Stones, Target => M.Goal, Amount => M.Carried,
                       Tray => Carts (T.Cart).P, others => <>);
            elsif T.Leg = 33 and then T.Phase = 2 and then M.Cell in 1 .. N_Cells
              and then Cells (M.Cell).Kind = Fish
            then
               K := Fish;
               return (Kind => EQ.Lift_Food, Food => EQ.River_Fish, Target => Food_At (Cells (M.Cell)),
                       Amount => Natural'Min (Carry_Limit (Fish), Cells (M.Cell).Count),
                       Progress => Phase (Take_S), others => <>);
            elsif M.Carry = Fish and then M.Carried > 0 then
               --  In the hands from the pile to the rail and from the rail
               --  to the pile. At the rail the game passes them over the
               --  side board (Castle.Serfs.Work_With_Fish).
               if T.Leg = 33 and then T.Phase = 3 and then M.Leg in 1 .. M.Route.N
                 and then Flat_Dist (M.Pos, M.Spot) < 1.10
               then
                  return Fish_Held (Off_The_Pile,
                                    (M.Route.Pts (M.Leg).D + M.Along + Blend * M.Pace * Tick_S) / 0.50,
                                    Carts (T.Cart).P);
               elsif T.Leg = 36 and then T.Phase = 4 and then M.Cell in 1 .. N_Cells then
                  return Fish_Held (Food_At (Cells (M.Cell)), 1.0 - Phase (Store_S), Carts (T.Cart).P);
               end if;
               return Fish_Held (M.Goal, 1.0, Carts (T.Cart).P);
            end if;
         elsif T.Leader = I and then T.Cart in 1 .. N_Carts
           and then (T.Leg in 51 .. 52 or else (T.Leg = 33 and then T.Phase in 8 | 10 | 11))
         then
            declare
               C : Cart_Rec renames Carts (T.Cart);
               D : constant Vec3 := (Cos (C.Turn), Sin (C.Turn), 0.0);
               function Fraction (Seconds : Float) return Float is
                 (Float'Min (1.0, (T.Hold + Blend * Tick_S * Work_Rate (M, Handling)) / Seconds));
            begin
               if T.Leg = 51 and then T.Phase = 1 and then Crock_Steps then
                  W.Kind := EQ.Fill_Crock;
                  W.Progress := Fraction (Take_S);
                  W.Target := Camp_At + (0.0, 0.0, 0.78);
               elsif (T.Leg = 52 and then T.Phase = 1) or else (T.Leg = 33 and then T.Phase = 10) then
                  W.Kind := (if T.Leg = 52 then EQ.Stow_Crock else EQ.Unload_Crock);
                  W.Progress := Fraction (if T.Leg = 52 then Store_S else Take_S);
                  W.Tray := EQ.Crock_On_Bed (C.P, D);
                  W.Target := W.Tray + (0.0, 0.0, EQ.Crock_Grip_M);
               elsif T.Leg = 33 and then T.Phase = 11 and then T.Pile in 1 .. N_Zones then
                  declare
                     Z : Zone_Rec renames Zones (T.Pile);
                     A : constant Float := Z.Turn + Ada.Numerics.Pi / 4.0;
                  begin
                     W.Kind := EQ.Set_Crock;
                     W.Progress := Fraction (Store_S);
                     W.Tray := EQ.Crock_At_Fire (Z.Fire.Spot, (Cos (A), Sin (A), 0.0));
                     W.Target := W.Tray + (0.0, 0.0, EQ.Crock_Grip_M);
                  end;
               elsif Crock_Of (I) > 0 then
                  W.Kind := EQ.Carry_Crock;
                  W.Target := M.Goal;
                  W.Tray := EQ.Crock_On_Bed (C.P, D);
               end if;
               W.Amount := (if T.Leg = 33 then C.Stew else M.Carried_Stew);
               return W;
            end;
         end if;
      end loop;
   end if;
   if M.Is_Dead then
      return EQ.At_Rest;
   elsif Site_Tools and then M.State = Raising and then M.Carried = 0
     and then M.Site in 1 .. N_Houses and then M.Site_Patch = Spare_Stone_Patch and then Survey_Banks (M.Site)
   then
      return (Kind => EQ.Lift_Stones, Target => M.Spot, Progress => Phase (Take_S),
              Amount => Natural'Min (Carry_Limit (Stone), Spare_Blocks (M.Site) / Wall_Per_Stone), others => <>);
   elsif Site_Tools and then M.State = Raising and then M.Carried = 0
     and then M.Site in 1 .. N_Houses and then M.Site_Patch > 0 and then Far_Bank (M.Site, M.Site_Patch)
   then
      --  Lift a cap to the tray with both hands. At a footing run
      --  the stroke the other way, down to the first exposed row.
      declare
         Face : constant Bank_Stroke := Stone_Face (M.Site, M.Site_Patch);
      begin
         if Face.Row >= 0 and then (Face.Lift or else Houses (M.Site).Lying (Stone) > 0) then
            W.Target := (M.Spot.X, M.Spot.Y, 0.25 * Float (Face.Row));
            W.Kind := EQ.Lay_Stone;
            W.Tray := At_Wall;
            W.Amount := 1;
            W.Progress := Float'Min (1.0, (M.Work + Blend * Tick_S * Work_Rate (M, Site_Work)) / Tamp_S);
            if Face.Lift then
               W.Progress := 1.0 - W.Progress;
            end if;
         end if;
         return W;
      end;
   elsif M.Row_Z > 0 and then M.State in Taking | To_Orchard then
      return (Kind => (if M.State = Taking then EQ.Fill_Pouch else EQ.Carry_Pouch),
              Target => M.Spot + (0.0, 0.0, 0.43), Progress => (if M.State = Taking then Phase (Take_S) else 0.0),
              Food => EQ.Fruit, Amount => 1, others => <>);
   elsif M.State = Pulling_Roots then
      return (Kind => EQ.Lift_Food, Target => M.Spot + (0.0, 0.0, 0.16), Food => EQ.Greens, Amount => 1,
              Progress => Float'Min (1.0, (M.Work + Blend * Tick_S * Work_Rate (M, Picking)) / Pull_S),
              others => <>);
   elsif M.Produce.Farm > 0 and then M.Carried > 0 and then M.Carry in Grain | Vegetables
     and then M.State in Idle | To_Store | Storing
   then
      return (Kind => (if M.State = Storing then EQ.Tip_Food else EQ.Carry_Food),
              Target => (if M.Cell in 1 .. N_Cells then Food_At (Cells (M.Cell)) else M.Spot),
              Progress => (if M.State = Storing then Phase (Store_S) else 1.0),
              Food => (if M.Carry = Grain then EQ.Grain else EQ.Greens), Amount => M.Carried, others => <>);
   elsif M.State in Mowing | Cutting_Grain and then M.Gear (EQ.Sickle) then
      return (Kind => EQ.Reap_Straw, Which => EQ.Sickle, Target => M.Spot + (0.0, 0.0, 0.17),
              Food => (if M.State = Cutting_Grain then EQ.Grain else EQ.Greens),
              Progress => Float'Min (1.0, (M.Work + Blend * Tick_S * Work_Rate (M, Reaping)) / Mow_S),
              others => <>);
   elsif M.Farm_Z > 0 and then M.State = Taking and then M.Cell in 1 .. N_Cells then
      return (Kind => EQ.Fill_Pouch, Target => M.Spot + (0.0, 0.0, 0.43), Progress => Phase (Take_S),
              Food => (if Cells (M.Cell).Kind = Seed_Grain then EQ.Grain else EQ.Greens), Amount => M.Due, others => <>);
   elsif M.Farm_Z > 0 and then M.Carry in Sowing_Seed then
      return (Kind => (if M.State = Casting_Seed then EQ.Scatter_Seed else EQ.Carry_Pouch), Target => M.Spot,
              Progress => (if M.State = Casting_Seed then Sowing_Pose (I) else 0.0),
              Food => (if M.Carry = Seed_Grain then EQ.Grain else EQ.Greens), Amount => M.Carried, others => <>);
   elsif M.State = Erecting_Table and then Bundle.Home > 0 and then Bundle.Kind = EQ.Make_Shelves then
      return (Kind => EQ.Fit_Shelf, Target => M.Spot, Progress => Phase (Assemble_S), others => <>);
   elsif M.State in Bedside and then M.Work < Rise_Time (M) then
      return EQ.At_Rest;
   elsif M.State in Bedside then
      declare
         H : constant Positive := Home_Of (I);
         T : constant EQ.Tool := Bedside_Tool (M);
      begin
         return (Kind => (if M.State = Hanging_Kit then EQ.Hang_Tool else EQ.Unhook_Tool),
                 Target => Shelf_Hook (H, Houses (H).Bunkmate = I, T),
                 Progress => Float'Min (1.0, (M.Work - Rise_Time (M) + Blend * Tick_S) / Take_S), Which => T, others => <>);
      end;
   elsif M.State = Servicing then
      return (Kind => EQ.Service_Tool, Target => At_Peg,
              Progress => Float'Min (1.0, (M.Work + Blend * Tick_S) / EQ.Service_S),
              Which => Next_Tool (M), others => <>);
   elsif M.State in Passing_Kit | Awaiting_Kit then
      declare
         J : constant Natural := (if M.State = Passing_Kit then I else Courier (I));
      begin
         if J = 0 or else Band (J).State /= Passing_Kit then
            return EQ.At_Rest;
         end if;
         return (Kind => (if J = I then EQ.Give_Tool else EQ.Receive_Tool), Target => Band (J).Spot,
                 Progress => Float'Min (1.0, (Band (J).Work + Blend * Tick_S) / Take_S),
                 Which => Band (J).Parcel.Which, others => <>);
      end;
   elsif M.State = Exchanging then
      return (Kind => (if Giving_Back (M) then EQ.Return_Tool else EQ.Take_Tool),
              Target => At_Peg, Progress => Float'Min (1.0, (M.Work + Blend * Tick_S) / Take_S),
              Quiver => (if Next_Tool (M) = EQ.Bow then EQ.Quiver_At (At_Peg, Rack_Across) else (0.0, 0.0, 0.0)),
              Which => Next_Tool (M), others => <>);
   elsif M.Parcel.In_Hand and then M.State in To_Worker | To_Kit | Idle then
      return (Kind => EQ.Carry_Tool, Target => M.Spot, Which => M.Parcel.Which, others => <>);
   elsif M.State = Gathering and then (M.Fetch in Stone | Water or else (Sickles and then M.Fetch = Straw)) then
      --  Next_Near can select another block without walking. Start a
      --  fresh stroke on that block, using the same clock as Step_Fetch.
      W.Which := (if M.Fetch = Stone then EQ.Pickaxe elsif M.Fetch = Straw then EQ.Sickle else EQ.Bucket);
      if not M.Gear (W.Which) or else M.Shelved (W.Which) then
         return EQ.At_Rest;
      end if;
      W.Kind := (if M.Fetch = Stone then EQ.Strike_Stone elsif M.Fetch = Straw then EQ.Reap_Straw else EQ.Dip_Bucket);
      W.Progress := Float'Min (1.0, (M.Work + Blend * Tick_S * Work_Rate (M, Work_For (M.Fetch))) / Fetch_S (M.Fetch));
      W.Target := (if M.Fetch = Straw then Centre_Of (Cut_Block (M.Tgt))
                   else Centre_Of (M.Tgt) + (0.0, 0.0, 0.125));
      W.Amount := M.Carried;
      if M.Fetch = Straw and then Mat (Integer (M.Tgt.X), Integer (M.Tgt.Y), Integer (M.Tgt.Z)) = Wild_Grain then
         W.Food := EQ.Grain;
      end if;
      if M.Fetch in Stone | Straw then
         W.Tray := Beside_Work;
      end if;
      return W;
   elsif M.State = Taking and then M.Cell in 1 .. N_Cells and then Cells (M.Cell).Kind = Stone then
      --  A claim is still on the pile. The tray fills at withdrawal.
      return (Kind => EQ.Lift_Stones, Target => Stone_Top (M.Cell),
              Progress => Phase (Take_S), others => <>);
   elsif M.Carry = Stone and then M.Carried > 0 then
      W.Amount := M.Carried;
      W.Target := M.Spot;
      case M.State is
         when Idle =>
            W.Kind := EQ.Lift_Stones;
            W.Progress := Float'Max (0.0, 1.0 - Float'Max (0.0, M.Wait) / 0.20);
            if M.Use_For in For_Wall | For_Pile_Wall and then M.Work >= Tamp_S then
               W.Target := At_Wall;
            elsif M.Gear (EQ.Pickaxe) and then M.Fetch = Stone then
               W.Target := Beside_Work;
               W.Progress := Float'Max (0.0, 1.0 - Float'Max (0.0, M.Wait) / 0.30);
            elsif W.Progress < 1.0 then
               W.Target := Lift_From_Stack;
            end if;
         when To_Store | To_Take | To_Camp | To_Patch | To_Source | To_Site =>
            W.Kind := EQ.Carry_Stones;
            W.Target := M.Goal;
         when Storing | Putting_In =>
            W.Kind := EQ.Set_Stones;
            if M.State = Storing and then M.Cell in 1 .. N_Cells then
               W.Target := Stone_Top (M.Cell);
            elsif Hand_Drops and then M.Use_For = For_Door then
               declare
                  D : constant Hand_Delivery := Door_Load (I);
               begin
                  if D.Direct then
                     W.Target.Z := W.Target.Z + Castle.Piles.Stone_Height
                       ((Site_Stack_At (D.Site, Castle.Piles.Stones).Blocks + Wall_Per_Stone - 1) / Wall_Per_Stone);
                  end if;
               end;
            end if;
            W.Progress := Phase (if M.State = Storing then Store_S else Put_In_S);
         when Tamping =>
            W.Kind := EQ.Lay_Stone;
            W.Tray := At_Wall;
            W.Progress := Float'Min (1.0, (M.Work + Blend * Tick_S * Work_Rate (M, Site_Work)) / Tamp_S);
         when others =>
            return EQ.At_Rest;
      end case;
      return W;
   elsif M.State = Cooking and then M.Gear (EQ.Ladle) then
      return (Kind => EQ.Stir_Pot, Target => Camp_At + (0.0, 0.0, 0.775),
              Progress => Float'Remainder (M.Work + Blend * Tick_S * Work_Rate (M, Camp_Keeping), 2.0) * 0.5 + 0.5,
              Which => EQ.Ladle, others => <>);
   elsif M.State in To_Store | Storing and then Loose_Fish then
      if M.State = To_Store and then M.Fetch = Fish and then M.Leg in 1 .. M.Route.N
        and then Flat_Dist (M.Pos, M.Spot) < 1.20
      then
         --  Go_Store keeps the hook or ground pickup in Spot until
         --  arrival. Start with both palms where Lift_Food left them.
         --  Use the same first half metre as a cart withdrawal.
         return Fish_Held (M.Spot, (M.Route.Pts (M.Leg).D + M.Along + Blend * M.Pace * Tick_S) / 0.50);
      end if;
      return Fish_Held ((if M.Cell in 1 .. N_Cells then Food_At (Cells (M.Cell)) else M.Spot),
                        (if M.State = Storing then 1.0 - Phase (Store_S) else 1.0));
   elsif M.Use_For /= For_Pot and then M.State = Idle and then Loose_Fish then
      --  The moment after a pickup, as the cook's below. A longer wait, or
      --  one away from the pile, is with the pair held at the chest.
      return Fish_Held (Off_The_Pile,
                        (if M.Wait <= 0.2 and then Flat_Dist (M.Pos, M.Spot) < 1.10
                         then 1.0 - (M.Wait - Blend * Tick_S) / 0.2 else 1.0));
   elsif M.Use_For /= For_Pot and then not (M.State = Taking and then Loose_Fish) then
      return EQ.At_Rest;
   elsif M.State = Taking and then M.Cell in 1 .. N_Cells then
      declare
         C : Cell renames Cells (M.Cell);
      begin
         K := C.Kind;
         W.Kind := EQ.Lift_Food;
         W.Amount := Natural'Min (C.Count, M.Due);
         W.Progress := Phase (Take_S);
         W.Target := Food_At (C);
      end;
   elsif M.Carried > 0 and then M.State in Idle | To_Camp | Putting_In then
      W.Amount := M.Carried;
      if M.State = Putting_In then
         W.Kind := EQ.Tip_Food;
         W.Target := Camp_At + (0.0, 0.0, 0.775);
         W.Progress := Phase (Put_In_S);
      else
         W.Kind := EQ.Carry_Food;
         W.Target := Camp_At;
         W.Progress := 1.0;
         if M.State = Idle then
            --  Taking clears the reservation. During the short rise use
            --  the level the food was at before it came off the pile.
            W.Progress := Float'Max (0.0, 1.0 - Float'Max (0.0, M.Wait - Blend * Tick_S) / 0.2);
            W.Target := M.Spot + (0.0, 0.0, 0.15);
            for J in 1 .. N_Cells loop
               if Cells (J).Centre = M.Spot then
                  W.Target := Food_At (Cells (J));
                  exit;
               end if;
            end loop;
         end if;
      end if;
   end if;
   if W.Amount = 0 then
      return EQ.At_Rest;
   end if;
   W.Food := (case K is
                 when Meat => EQ.Red_Meat, when Fish => EQ.River_Fish, when Apples | Berries => EQ.Fruit,
                 when Grain => EQ.Grain, when Honey => EQ.Honey, when others => EQ.Greens);
   return W;
end Kitchen_And_Kit;
