separate (Castle.Colony)
package body Anglers is
   package Geometry renames Castle.Angling_Geometry;
   use type AG.Step;
   use type Castle.Bodies.Side;
   use type FB.Finding;
   use type FG.Outcome;
   subtype Frame is Castle.Poses.Frame;
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Fishing_Fail : constant := 31_107;
   Search_Limit : constant := 12_000;

   function Duration (Doing : AG.Step) return Float is
     (case Doing is
         when AG.Taking | AG.Picking_Up | AG.Putting_Back => 1.8,
         when AG.Casting => 2.4,
         when AG.Watching => 42.0,
         when AG.Landing | AG.Reeling_In => 3.4,
         when AG.Hanging => Store_S,
         when others => 0.0);

   function Hands (M : Member; R : AG.Loan) return Float is
     (if Duration (R.Doing) = 0.0 then 0.0 else Float'Min (1.0, M.Work / Duration (R.Doing)));

   function On_Rack return Frame is
      X : constant Vec3 := Rack_Across;
      P : constant Vec3 := Kit_Rack;
   begin
      return Geometry.On_Sill ((X, Cross (Up, X), Up, P), Fishing.Behind (P));
   end On_Rack;

   function Stance (I : Positive; Which : AG.Slot) return Vec3 is
     (Geometry.Rack_Feet (On_Rack, Which, Band (I).G.Hand = Castle.Bodies.Right));

   --  Lift the tip inside the room, away from the iron and hood.
   --  Lower it again before reaching the lintel. A return no longer
   --  owns the hut so use the actual position in both directions.
   function Raise_Pole (P : Vec3) return Float is
   begin
      for H in 1 .. N_Houses loop
         if Houses (H).Smoking_Rack
           and then Flat_Dist (P, Zones (Houses (H).Zone).Shore.Centre) < 3.0
         then
            declare
               S : constant Vec3 := Fisheries.Layout (H).Rack_Stand;
            begin
               if abs (S.Z - P.Z) < 0.25 then
                  return Float'Min (1.0, Float'Max (0.0, 1.75 - Flat_Dist (P, S)));
               end if;
            end;
         end if;
      end loop;
      return 0.0;
   end Raise_Pole;

   function View (Which : AG.Slot) return Fishing.Rod_View is
      R : AG.Loan renames Poles (Which);
      V : Fishing.Rod_View;
   begin
      V.State := R;
      if AG.On_Line (R) then
         V.Lake_Fish := Lake_Work.Remaining (R);
      end if;
      if R.Doing in AG.Dropped .. AG.Picking_Up then
         V.Base := Geometry.On_Ground (R.Loose, Which);
      elsif R.Doing in AG.Taking | AG.Putting_Back then
         V.Base := On_Rack;
      elsif R.Doing = AG.Hanging then
         declare
            H : constant Positive := Fisheries.Hut_At (R.Lake);
         begin
            V.Base := Castle.Fisher_Huts.On_Hook (Fisheries.Layout (H), Houses (H).Hooked + 1);
         end;
      end if;
      if R.Hand /= 0 then
         declare
            M : Member renames Band (R.Hand);
         begin
            V.Progress := Hands (M, R);
            if R.Doing in AG.To_Hooks | AG.Returning then
               V.Raise_By := Raise_Pole (M.Pos);
            end if;
            V.Target := M.Spot;
            V.Catch := R.Doing = AG.Landing or else (M.Carry = Fish and then M.Carried > 0);
            if M.State = Storing then
               V.Progress := Float'Min (1.0, (M.Work + Blend * Tick_S * Work_Rate (M, Handling)) / Store_S);
               V.Target := M.Spot + Up * 1.05;
            end if;
         end;
      end if;
      return V;
   end View;

   function Status (I : Positive) return String is
     (case Poles (AG.Held_By (Poles, I)).Doing is
         when AG.To_Rack => "going for a fishing rod",
         when AG.Taking => "taking a fishing rod",
         when AG.To_Bank => "walking to the fishing bank",
         when AG.Casting => "casting a line",
         when AG.Watching => "watching the float",
         when AG.Landing =>
           (if Poles (AG.Held_By (Poles, I)).Lake /= 0 then "landing five fish" else "landing two fish"),
         when AG.To_Lake => "taking the rod to the lake hut",
         when AG.To_Door | AG.To_Hooks => "bringing the catch to the hut",
         when AG.Hanging => "hanging a fish on the rack",
         when AG.Reeling_In => "bringing in an empty line",
         when AG.Delivering =>
           (if Band (I).Carried > 0 then "bringing fish to the store" else "returning the fishing rod"),
         when AG.Returning | AG.Putting_Back => "returning the fishing rod",
         when AG.To_Dropped | AG.Picking_Up => "recovering a fishing rod",
         when AG.Dropped | AG.On_Rack => raise Program_Error);

   function Valid return Boolean is
   begin
      if not AG.Valid (Poles, Fishing_Land, N_Members)
        or else (not AG.All_In (Poles) and then RD.Pending (Rack_Move))
      then
         return False;
      end if;
      for R of Poles loop
         if R.Lake > 0 and then not Lake_Work.Checked (R) then
            return False;
         end if;
      end loop;
      for I in 1 .. N_Members loop
         declare
            M : Member renames Band (I);
            K : constant Natural := AG.Held_By (Poles, I);
         begin
            if not Lake_Collections.Valid (I) then
               return False;
            elsif K = 0 then
               if M.State = Angling_Trip then
                  return False;
               end if;
            elsif M.Is_Dead or else M.Role = Young_Child or else M.Parcel.In_Hand
              or else M.Carried_Stew > 0
              or else (M.Carried > 0 and then M.Carry /= Fish)
            then
               return False;
            elsif Poles (K).Doing in AG.To_Door .. AG.Hanging then
               if M.State /= Angling_Trip or else M.Carried /= Lake_Work.Remaining (Poles (K))
                 or else not (M.Work in 0.0 .. Duration (Poles (K).Doing))
               then
                  return False;
               end if;
            elsif Poles (K).Doing = AG.Delivering then
               if M.Carried > AG.Catch_Size or else M.State not in Idle | To_Store | Storing
                 or else (M.State /= Idle and then M.Carried /= AG.Catch_Size)
               then
                  return False;
               end if;
            elsif M.State /= Angling_Trip or else M.Carried > 0
              or else not (M.Work in 0.0 .. Duration (Poles (K).Doing))
            then
               return False;
            end if;
         end;
      end loop;
      return True;
   end Valid;

   procedure Abandon (I : Positive) is
      K : constant Natural := AG.Held_By (Poles, I);
   begin
      if K > 0 then
         if AG.On_Line (Poles (K)) then
            --  Any unplaced fish stay with the pole. A recovering
            --  hand will finish the same delivery at the same hut.
            Band (I).Carried := 0;
            Band (I).Carry := Nothing;
         end if;
         AG.Let_Go (Poles (K), Band (I).Pos, Hands (Band (I), Poles (K)));
      end if;
   end Abandon;

   procedure Reassign (I : Positive) is
      R : AG.Loan renames Poles (AG.Held_By (Poles, I));
   begin
      R.Bank := 0;
      R.Place := 0;
      if AG.Seeking (R.Doing) then
         R.Lake := 0;
      end if;
   end Reassign;

   --  Two permits can share the bank. Take turns at the narrow end of
   --  the rack. Let a return finish first, including after a job change.
   function At_Post (Except : Natural := 0) return Boolean is
     (for some R of Poles => R.Hand /= Except and then R.Doing in AG.To_Rack | AG.Taking | AG.Putting_Back);

   function Expected return Natural is
      Due : Natural := 0;
   begin
      for R of Poles loop
         if AG.Seeking (R.Doing) or else R.Doing = AG.Landing then
            Due := Due + (if R.Lake > 0 then Castle.Recipes.Lake_Catch else AG.Catch_Size);
         end if;
      end loop;
      return Due;
   end Expected;

   function Waiting (H : Positive) return String is
     (if Houses (H).Hooked > 0 then "waiting for the rack to be cleared"
      elsif not Lake_Work.Open (H) then "waiting for the catch to come in"
      elsif Fishing.Frozen (Zones (Houses (H).Zone).Shore.Stand.Target) then "waiting for the lake to thaw"
      elsif not Has_Cook then "waiting for a cook"
      elsif not Room_To_Set_Out (Fish) then "waiting for space to store fish"
      elsif not Lake_Work.Wanted (Expected) then "enough fish for the kitchen"
      elsif At_Post or else (for all R of Poles => R.Doing /= AG.On_Rack) then "waiting for a fishing rod"
      else "resting between fishing trips");

   function Approach (M : in out Member; P : Vec3; Rise : Float := 0.25) return Boolean is
      function Reaches (Q : Vec3) return Boolean is
        (Flat_Dist (Q, P) <= 0.08 and then abs (Q.Z - P.Z) <= Rise);
      function Same_Cell (A, B : Float) return Boolean is
        (Float'Floor (2.0 * A) = Float'Floor (2.0 * B));
   begin
      M.Spot := P;
      M.Route.N := 0;
      M.Leg := 1;
      M.Along := 0.0;
      M.Replan := False;
      if Reaches (M.Pos) then
         return True;
      elsif not Route_To (M, P, Near => 0.71, Refuse => True, Budget => Search_Limit)
        or else M.Route.Result /= Castle.Nav.Found
      then
         return False;
      elsif M.Route.N > 0 then
         return Reaches (M.Route.Pts (M.Route.N).P);
      end if;

      --  Turning back on the first stride can leave the borrower in
      --  the very same half-metre cell. Nav found a single point.
      --  Walk the remaining inches on that floor, keeping its stamps.
      if M.Goal /= P or else M.Route.Pts (1).P /= M.Pos
        or else not Same_Cell (P.X, M.Pos.X) or else not Same_Cell (P.Y, M.Pos.Y)
        or else abs (M.Pos.Z - P.Z) > Rise
      then
         return False;
      end if;
      declare
         D : constant Float := Flat_Dist (P, M.Pos);
      begin
         M.Route.N := 2;
         M.Route.Pts (2) := ((P.X, P.Y, M.Pos.Z), D / Castle.Nav.Walk_Speed, D);
      end;
      return True;
   end Approach;

   --  Crouch on the same floor as the pole, clear of the shaft.
   --  The saved spot is the selected stance until the hands take over.
   function Reach_Fallen (M : in out Member; P : Vec3) return Boolean is
      Right : constant Boolean := M.G.Hand = Castle.Bodies.Right;
   begin
      return Approach (M, Geometry.Ground_Feet (P, Right), Rise => 0.0)
        or else Approach (M, Geometry.Ground_Feet (P, Right, Opposite => True), Rise => 0.0);
   end Reach_Fallen;

   function Offer (I : Positive; Recover_Only : Boolean := False) return Boolean is
      M : Member renames Band (I);
      Home : Natural := 0;
      Due : Natural;
      Bank : Natural := 0;
      Place : Natural := 0;
      Score : Float := Float'Last;
      Hut : constant Natural := (if not Recover_Only and then M.Job = Hunter then Fisheries.Post_Of (I) else 0);
   begin
      if (if Recover_Only then (for all R of Poles => R.Doing /= AG.Dropped)
          else Hut = 0 and then (for all G of Fishing_Land => G.Count = 0))
        or else M.Role not in Core_Serf | Working_Spouse | Grown_Child or else M.Job = Unassigned
        or else M.Carried /= 0 or else M.Carried_Stew /= 0 or else M.Parcel.In_Hand
        or else M.Use_For /= For_Store or else M.Produce.Farm /= 0 or else M.Fends
        or else RD.Pending (Rack_Move) or else Failed (M, Fishing_Fail)
        or else (Needs_On and then (Bedtime (M) or else M.Fed < Hungry_At))
      then
         return False;
      end if;

      if Recover_Only then
         for K in AG.Slot loop
            if Poles (K).Doing = AG.Dropped then
               if Reach_Fallen (M, Poles (K).Loose) then
                  Poles (K).Doing := AG.To_Dropped;
                  Poles (K).Hand := I;
                  M.State := Angling_Trip;
                  M.Work := 0.0;
                  return True;
               end if;
               Remember_Failure (M, Fishing_Fail, Seconds => 30);
            end if;
         end loop;
         return False;
      end if;

      if M.Job /= Hunter or else not Camp_Built or else not Has_Cook or else At_Post
        or else (Rack_Move.Phase = RD.Installed and then Flat_Dist (Kit_Rack, Proposed_Rack) > 0.05)
      then
         return False;
      end if;
      for K in AG.Slot loop
         if Poles (K).Doing = AG.On_Rack and then Home = 0 then
            Home := K;
         end if;
      end loop;
      Due := Expected;
      if Hut /= 0 then
         --  A trip must have an empty rack of its own. A full one
         --  waits for collection, even if more fish are wanted.
         if Home = 0 or else not Lake_Work.Open (Hut) or else not Lake_Work.Wanted (Due)
           or else Fishing.Frozen (Zones (Houses (Hut).Zone).Shore.Stand.Target)
           or else not Lake_Work.At_Lake ((Lake => Houses (Hut).Zone, others => <>))
           or else not Approach (M, Stance (I, Home))
         then
            if Home /= 0 then
               Remember_Failure (M, Fishing_Fail, Seconds => 12);
            end if;
            return False;
         end if;
         Poles (Home) := (Doing => AG.To_Rack, Hand => I, Lake => Houses (Hut).Zone, others => <>);
         M.State := Angling_Trip;
         M.Work := 0.0;
         return True;
      end if;
      --  Top up a pair of catches for the cook. A shortage can fill a
      --  whole place. The lord may order a larger surplus.
      if Home = 0 or else Lake_Work.Supply + Due >=
        Natural'Max (Reserves (Fish), (if Chain_On and then Food_Asking then Cell_Limit (Fish) else 2 * AG.Catch_Size))
        or else not Room_To_Set_Out (Fish) or else Ordinary_Loads (Fish) <= Due / AG.Catch_Size
      then
         return False;
      end if;
      for Id in FG.Ground_Id loop
         for J in 1 .. Fishing_Land (Id).Count loop
            if AG.Free (Poles, Id, J) then
               declare
                  D : constant Float := Flat_Dist (Kit_Rack, Fishing_Land (Id).Rods (J).Feet);
               begin
                  if D < Score and then not Fishing.Frozen (Fishing_Land (Id).Rods (J).Target)
                    and then Fishing.Confirm (Id, J) = FB.Ready
                    and then not Failed (M, Fishing_Fail + Id)
                  then
                     Score := D;
                     Bank := Id;
                     Place := J;
                  end if;
               end;
            end if;
         end loop;
      end loop;
      if Bank = 0 then
         return False;
      end if;
      if not Approach (M, Stance (I, Home)) then
         Remember_Failure (M, Fishing_Fail, Seconds => 12);
         return False;
      end if;
      declare
         Start : constant Vec3 := (if M.Route.N > 0 then M.Route.Pts (M.Route.N).P else M.Pos);
      begin
         if FG.Check_Access (Fishing_Land, Bank, Place, River_Map, Start, Own_Region).Result /= FG.Granted then
            Remember_Failure (M, Fishing_Fail + Bank, Seconds => 30);
            M.Route.N := 0;
            return False;
         end if;
      end;
      Poles (Home) := (Doing => AG.To_Rack, Hand => I, Bank => Bank, Place => Place, others => <>);
      M.State := Angling_Trip;
      M.Work := 0.0;
      return True;
   end Offer;

   procedure Step (I : Positive) is
      M : Member renames Band (I);
      K : constant AG.Slot := AG.Held_By (Poles, I);
      R : AG.Loan renames Poles (K);
      Ok : Boolean;

      procedure Finish (Failed_Route : Boolean := False) is
      begin
         if Failed_Route then
            Abandon (I);
            Remember_Failure (M, Fishing_Fail, Seconds => 20);
            M.Why := No_Way;
         else
            R := (others => <>);
         end if;
         M.Route.N := 0;
         M.Work := 0.0;
         M.State := Idle;
         M.Wait := 0.3;
      end Finish;

      procedure Turn_Back is
      begin
         R.Bank := 0;
         R.Place := 0;
         R.Lake := 0;
         M.State := Angling_Trip;
         M.Work := 0.0;
         R.Loose := (0.0, 0.0, 0.0);
         R.Doing := AG.Returning;
         if not Approach (M, Stance (I, K)) then
            Finish (Failed_Route => True);
         end if;
      end Turn_Back;

      procedure Stop_Fishing is
      begin
         R.Bank := 0;
         R.Place := 0;
         R.Lake := 0;
         case R.Doing is
            when AG.To_Rack | AG.Taking =>
               if not AG.In_Hand (R.Doing, Hands (M, R)) then
                  Finish;
               else
                  R.Doing := AG.Putting_Back;
                  M.Work := Duration (AG.Putting_Back) - M.Work;
               end if;
            when AG.Casting | AG.Watching =>
               M.Work := (if R.Doing = AG.Watching then 0.0
                          else (1.0 - Hands (M, R)) * Duration (AG.Reeling_In));
               R.Doing := AG.Reeling_In;
            when AG.To_Lake | AG.To_Bank => Turn_Back;
            when others => null;
         end case;
      end Stop_Fishing;

      function Cast return FB.Spot is
        (if R.Lake > 0 then Zones (R.Lake).Shore.Stand else Fishing_Land (R.Bank).Rods (R.Place));

      function Ready return Boolean is
        ((if R.Lake > 0 then Lake_Work.At_Lake (R)
          else R.Bank > 0 and then Fishing.Confirm (R.Bank, R.Place) = FB.Ready)
         and then not Fishing.Frozen (Cast.Target));

      procedure Reach_Hook is
         H : constant Positive := Fisheries.Hut_At (R.Lake);
         Plan : constant Castle.Fisher_Huts.Plan := Fisheries.Layout (H);
         Hook : constant Positive := Houses (H).Hooked + 1;
      begin
         M.Work := 0.0;
         R.Loose := (0.0, 0.0, 0.0);
         R.Doing := AG.To_Hooks;
         if not Approach (M, Castle.Fisher_Huts.At_Rail (Plan, Hook), Rise => 0.0) then
            Finish (Failed_Route => True);
         end if;
      end Reach_Hook;
   begin
      if R.Doing = AG.Delivering then
         --  Regular store reservations own the load from here. If the
         --  reserved route fails, Step_Gather gives the catch back to
         --  these hands. Try another place before resuming the trade.
         if M.Carried = 0 then
            Turn_Back;
         elsif not Go_Store (I) then
            Finish (Failed_Route => True);
         end if;
         return;
      end if;

      if AG.Seeking (R.Doing) and then
        ((R.Bank = 0 and then R.Lake = 0) or else M.Job /= Hunter
         or else (Needs_On and then (Bedtime (M) or else M.Fed < Very_Hungry))
         or else (Tick_N mod Tick_Hz = 0 and then
                   (if R.Doing in AG.Casting | AG.Watching then not Ready
                    else Fishing.Frozen (Cast.Target))))
      then
         Stop_Fishing;
         return;
      end if;

      if R.Doing in AG.To_Rack | AG.To_Lake | AG.To_Bank | AG.Returning | AG.To_Dropped | AG.To_Door | AG.To_Hooks then
         Keep_Route_Good (M, Ok);
         if not Ok then
            if R.Doing in AG.To_Lake | AG.To_Bank then
               Turn_Back;
            else
               Finish (Failed_Route => True);
            end if;
         elsif Walk_On (M, 0.0) then
            M.Work := 0.0;
            if R.Doing = AG.To_Lake then
               if not Lake_Work.By_Water (M, R) then
                  Turn_Back;
               end if;
            elsif R.Doing = AG.To_Door then
               Reach_Hook;
            elsif R.Doing = AG.To_Hooks then
               if Flat_Dist (M.Pos, M.Spot) > 0.08 or else M.Pos.Z /= M.Spot.Z then
                  Finish (Failed_Route => True);
               else
                  declare
                     H : constant Positive := Fisheries.Hut_At (R.Lake);
                  begin
                     R.Doing := AG.Hanging;
                     M.Spot := Castle.Fisher_Huts.Hook (Fisheries.Layout (H), Houses (H).Hooked + 1);
                  end;
               end if;
            elsif R.Doing = AG.To_Bank then
               if Ready and then M.Pos = Cast.Feet then
                  R.Doing := AG.Casting;
                  M.Spot := Cast.Target;
               else
                  Turn_Back;
               end if;
            elsif R.Doing = AG.To_Dropped then
               if Flat_Dist (M.Pos, M.Spot) > 0.08 or else M.Pos.Z /= R.Loose.Z then
                  Finish (Failed_Route => True);
               else
                  M.Spot := R.Loose;
                  R.Doing := AG.Picking_Up;
               end if;
            elsif Flat_Dist (M.Pos, Stance (I, K)) > 0.08
              or else abs (M.Pos.Z - Kit_Rack.Z) > 0.25
            then
               if not Approach (M, Stance (I, K)) then
                  Finish (Failed_Route => True);
               end if;
            elsif not At_Post (I) then
               R.Doing := (if R.Doing = AG.Returning then AG.Putting_Back else AG.Taking);
               M.Spot := M.Pos + On_Rack.Y;
            end if;
         end if;
         return;
      end if;

      M.Work := M.Work + Tick_S * Work_Rate (M, Stalking_Game);
      if M.Work < Duration (R.Doing) then
         return;
      end if;
      case R.Doing is
         when AG.Taking =>
            if R.Lake > 0 then
               if Lake_Work.Set_Out (M, R.Lake) then
                  R.Doing := AG.To_Lake;
               else
                  Remember_Failure (M, Fishing_Fail, Seconds => 30);
                  Turn_Back;
               end if;
               return;
            end if;
            declare
               P : FB.Spot renames Fishing_Land (R.Bank).Rods (R.Place);
               Why : FB.Finding;
            begin
               FB.Approach (River_Map, M.Pos, P, Own_Region, M.Route, Why, Search_Limit);
               if Why /= FB.Ready then
                  Turn_Back;
                  return;
               end if;
               M.Work := 0.0;
               M.Leg := 1;
               M.Along := 0.0;
               M.Check_Tick := Tick_N + Tick_Hz / 2;
               M.Goal := P.Feet;
               M.Spot := P.Target;
               M.Replan := False;
               R.Doing := AG.To_Bank;
            end;
         when AG.Casting =>
            R.Doing := AG.Watching;
            M.Work := 0.0;
         when AG.Watching =>
            --  Commit the hook only at a live, authorised spot. A
            --  withdrawal after this point cannot undo an earned catch.
            if R.Lake > 0 then
               if Ready and then Lake_Work.Checked (R) then
                  R.Doing := AG.Landing;
               else
                  R.Doing := AG.Reeling_In;
                  R.Lake := 0;
               end if;
            else
               R.Doing := (if Ready and then Room_For (Fish) then AG.Landing else AG.Reeling_In);
            end if;
            R.Bank := 0;
            R.Place := 0;
            M.Work := 0.0;
         when AG.Hanging =>
            declare
               H : constant Positive := Fisheries.Hut_At (R.Lake);
               Hut : House_Rec renames Houses (H);
            begin
               if Hut.Hooked = 0 then
                  Hut.Catch_Tick := Tick_N;
               end if;
               Hut.Hooked := Hut.Hooked + 1;
               M.Carried := M.Carried - 1;
               Zones_Ver := Zones_Ver + 1;
               if M.Carried = 0 then
                  M.Carry := Nothing;
                  Turn_Back;
               else
                  Reach_Hook;
               end if;
            end;
         when AG.Landing | AG.Picking_Up =>
            if R.Lake > 0 then
               M.Carry := Fish;
               M.Carried := Lake_Work.Remaining (R);
               M.Use_For := For_Store;
               if R.Doing = AG.Picking_Up then
                  Reach_Hook;
               elsif not Lake_Work.At_Door (M, R) then
                  Finish (Failed_Route => True);
               end if;
               return;
            elsif R.Doing = AG.Picking_Up then
               Turn_Back;
               return;
            end if;
            M.Carry := Fish;
            M.Carried := AG.Catch_Size;
            M.Use_For := For_Store;
            M.Work := 0.0;
            M.State := Idle;
            M.Wait := 0.0;
            R.Doing := AG.Delivering;
         when AG.Reeling_In => Turn_Back;
         when AG.Putting_Back => Finish;
         when others => raise Program_Error;
      end case;
   end Step;
end Anglers;
