separate (Castle.Colony)
package body Lodges is
   package H renames Castle.Herds;
   package Nav renames Castle.Nav;
   use type HG.Verdict;

   Lodge_Base : constant := Prey_Base_Id + 600;

   --  Joining housing strips removes their old entries from Zones.
   --  No lodge can be one of those entries, but both the destination
   --  and a remembered failed walk after it must follow the new index.
   procedure Housing_Joined (M : in out Member; Removed : Positive) is
   begin
      if M.Hunt_Z > Removed then
         M.Hunt_Z := M.Hunt_Z - 1;
      end if;
      for F of M.Fails loop
         if F.Bush in Lodge_Base + Removed + 1 .. Lodge_Base + Max_Zones then
            F.Bush := F.Bush - 1;
         end if;
      end loop;
   end Housing_Joined;

   function Present return Boolean is
     (Reach > 0.0 or else Lodge_Kill_Due or else (for some R of Zones (1 .. N_Zones) => R.Purpose = Hunting_Lodge));

   function Marked (Z : Natural) return Boolean is
     (Z in 1 .. N_Zones and then Zones (Z).Purpose = Hunting_Lodge and then not Zones (Z).Leaving);

   function Orders return Boolean is
     (H.World_Deer and then (for some Z in 1 .. N_Zones => Marked (Z)));

   function Waiting_For_Ground return Boolean is
     (Orders and then (for all Z in 1 .. N_Zones => not Marked (Z) or else not Zones (Z).Built));

   function Task_Of (I : Positive) return Hunt_View is
      M : Member renames Band (I);
      V : Hunt_View;
   begin
      V.Phase := (case M.State is
                    when To_Lodge => Visiting_Lodge, when To_Lookout => Scouting,
                    when Stalking => In_Pursuit, when Aiming => Bow_Drawn,
                    when To_Carcass => Fetching_Kill, when Lifting_Carcass => Lifting_Kill,
                    when To_Butcher => Taking_Home, when Butchering => Dressing_Kill,
                    when others => Off_Hunt);
      if V.Phase in Visiting_Lodge .. Bow_Drawn then
         V.Lodge := M.Hunt_Z;
         V.Clearing := M.Lead;
         V.Target := M.Prey;
      elsif V.Phase in Fetching_Kill .. Dressing_Kill then
         V.Prize := M.Prize;
         if M.Cell2 > 0 and then M.Cell in 1 .. N_Cells then
            V.Receiver := Cells (M.Cell).Zone;
         end if;
      end if;
      return V;
   end Task_Of;

   function Station (Z : Positive) return Vec3 is ((Zones (Z).Lo + Zones (Z).Hi) * 0.5);

   function Radius (Z : Positive) return Float is
     (Float'Min (Far_Reach_Max_M, Flat_Dist (Stake_At, Station (Z)) + H.Range_M));

   procedure Open (Z : Positive) is
   begin
      --  Both hosts keep all the ground acquired for a settlement.
      --  A family can still be moving through it after withdrawal.
      Reach := Float'Max (Reach, Radius (Z));
      Withdraw (0);                         --  close the original square hunt
   end Open;

   --  A hunter walking to meet a known family already has a claim.
   --  A scout has a clearing only. Neither claim outlives the task.
   function Pursued (Except : Natural) return HG.Claims is
      Busy : HG.Claims := HG.No_Claims;
   begin
      for J in 1 .. N_Members loop
         if J /= Except and then not Band (J).Is_Dead and then Band (J).State in To_Lodge | Stalking | Aiming
           and then Band (J).Prey in Busy'Range
         then
            Busy (Band (J).Prey) := True;
         end if;
      end loop;
      return Busy;
   end Pursued;

   function Survey (Z : Positive; Except : Natural := 0) return HG.Report is
   begin
      if Z > N_Zones or else Zones (Z).Kind /= Stockpile_Zone or else Zones (Z).Yard
        or else Zones (Z).Blocks = 0 or else Zones (Z).Leaving
      then
         return (others => <>);
      end if;
      declare
         R : HG.Report := HG.Survey (Station (Z), Now_Hours, Own_Region, Spare_Last, Pursued (Except));
      begin
         if R.Status = HG.Scout and then
           (for some J in 1 .. N_Members =>
              J /= Except and then Band (J).State in To_Lodge | To_Lookout and then Band (J).Lead = R.Clearing)
         then
            R.Status := HG.Claimed;
            R.Clearing := 0;
         end if;
         return R;
      end;
   end Survey;

   function Room_For_Kill (K : Positive) return Boolean;

   function Permitted (I : Positive) return Boolean is
      M : Member renames Band (I);
   begin
      return Marked (M.Hunt_Z) and then M.Job = Hunter and then M.Prey > 0
        and then HG.Assess (M.Prey, Station (M.Hunt_Z), Own_Region, Spare_Last, Pursued (I)) = HG.Huntable
        and then (M.State /= Aiming or else Room_For_Kill (M.Prey));
   end Permitted;

   procedure Finish (M : in out Member; Blocked : Boolean := False) is
   begin
      if Blocked and then M.Hunt_Z > 0 then
         Remember_Failure (M, Lodge_Base + M.Hunt_Z, Seconds => 45);
      end if;
      M.Hunt_Z := 0;
      M.Lead := 0;
      M.Prey := 0;
      M.State := Idle;
      M.Wait := 1.0;
      M.Route.N := 0;
      M.Work := 0.0;
   end Finish;

   procedure Withdraw (Z : Natural) is
   begin
      for M of Band (1 .. N_Members) loop
         if M.Hunt_Z = Z and then M.State in To_Lodge | To_Lookout | Stalking | Aiming then
            Finish (M);
         end if;
      end loop;
   end Withdraw;

   --  Keep the proven route. A replacement path to a lookout must also
   --  go round the deer, so don't silently repair it with ordinary A*.
   procedure Start (M : in out Member; Walk_To : Task_State; Feet : Vec3) is
   begin
      M.Leg := 1;
      M.Along := 0.0;
      M.Replan := False;
      M.Goal := Feet;
      M.Check_Tick := Tick_N + Tick_Hz / 2;
      M.State := Walk_To;
      M.Work := 0.0;
   end Start;

   function Weight return Float is
     (Nav.Heuristic_Weight * (if Path_Pull then Path_Pull_X else 1.0));

   function Free (P : Vec3) return Boolean is
     ((for all C of Cells (1 .. N_Cells) =>
         (C.Count = 0 and then C.Incoming = 0) or else Flat_Dist (P, C.Centre) >= 1.0)
      and then (for all Wood of Piles (1 .. N_Piles) => Wood.Count = 0 or else Flat_Dist (P, Wood.Centre) >= 1.0)
      and then (for all C of Carcasses (1 .. N_Carcasses) =>
                  not C.Used or else not C.Lying or else Flat_Dist (P, C.Centre) >= Carcass_Radius)
      and then (for all C of Carts (1 .. N_Carts) => not C.Set or else Flat_Dist (P, C.P) >= 2.0));

   function Room_For_Kill (K : Positive) return Boolean is
      View : Rail_Claims;
      Portion : constant Natural := Kitchen_Cut;
      Meat_Place, Hide_Place : Natural;
   begin
      Butcher_Places (H.Where (K), Meat_Of (H.Class_Of (K)), Meat_Place, Hide_Place);
      if Meat_Place = 0 or else Hide_Place = 0 then
         return False;
      elsif not Curing_On then
         return True;
      end if;
      --  At full draw the archer already holds this claim. Test whether
      --  there is room for it now, counting every other claim once.
      Survey_Rails (View, Portion, Except => K);
      return Fits_Rails (K, View, Portion);
   end Room_For_Kill;

   function Available (M : Member; K : Positive) return Boolean is
     (not Failed (M, Prey_Base_Id + K)
      and then not Failed (M, Prey_Base_Id + 500 + H.Herd_Of (K)));

   function Send (I : Positive) return Boolean is
      M : Member renames Band (I);
      Best : Natural := 0;
      D : Float := Float'Last;
      Home : Vec3;
      Stop : HG.Watch;
      Choice : HG.Report;
   begin
      M.Why := No_Prey;
      for Z in 1 .. N_Zones loop
         if Marked (Z) and then Works_At_Node (Z, Hunter) and then not Failed (M, Lodge_Base + Z)
           and then Flat_Dist (M.Pos, Station (Z)) < D
         then
            declare
               R : constant HG.Report := Survey (Z, I);
            begin
               if R.Status = HG.Huntable and then not Available (M, R.Target) then
                  M.Why := Herd_Settling;
               elsif R.Status = HG.Huntable and then not Room_For_Kill (R.Target) then
                  M.Why := Rail_Full;
               elsif R.Status in HG.Huntable | HG.Scout then
                  Best := Z;
                  D := Flat_Dist (M.Pos, Station (Z));
                  Choice := R;
               elsif R.Status in HG.Too_Few | HG.Last_Doe | HG.Fawn then
                  M.Why := Herds_Breeding;
               elsif R.Status in HG.Claimed | HG.In_Flight then
                  M.Why := Herd_Settling;
               end if;
            end;
         end if;
      end loop;
      if Best = 0 or else not Square_Footing (Home) then
         return False;
      end if;
      HG.Arrive (Station (Best), M.Pos, Home, Own_Region, Stop, M.Route, Clear => Free'Access, Weight => Weight);
      if Stop.Status /= HG.Arrived then
         Remember_Failure (M, Lodge_Base + Best, Seconds => 45);
         return False;
      end if;
      M.Hunt_Z := Best;
      M.Prey := Choice.Target;
      M.Lead := (if Choice.Status = HG.Scout then Choice.Clearing else 0);
      Start (M, To_Lodge, Stop.Feet);
      return True;
   end Send;

   procedure Step (I : Positive) is
      M : Member renames Band (I);
      Z : constant Natural := M.Hunt_Z;
      Goal : constant Vec3 := M.Goal;

      procedure Look is
         Stop : HG.Watch;
      begin
         HG.Observe (M.Lead, Station (Z), M.Pos, Now_Hours, Own_Region, Spare_Last, Stop, M.Route, Weight => Weight);
         if Stop.Status = HG.Scout then
            Start (M, To_Lookout, Stop.Feet);
         else
            Finish (M, Blocked => True);
         end if;
      end Look;

      procedure Choose is
         R : constant HG.Report := Survey (Z, I);
      begin
         if R.Status = HG.Huntable and then Available (M, R.Target) and then Room_For_Kill (R.Target) then
            M.Lead := 0;
            M.Prey := R.Target;
            M.State := Stalking;
            M.Route.N := 0;
            M.Work := 0.0;
            M.Check_Tick := Tick_N;
         elsif R.Status = HG.Scout and then M.State = To_Lodge then
            M.Prey := 0;
            M.Lead := R.Clearing;
            Look;
         else
            Finish (M);
         end if;
      end Choose;
   begin
      if not Marked (Z) or else Deer_Safe or else M.Job /= Hunter then
         Finish (M);
         return;
      end if;
      if M.State = To_Lookout and then H.In_Contact (M.Lead) then
         Choose;
         return;
      end if;
      if M.Replan or else Tick_N >= M.Check_Tick then
         M.Check_Tick := Tick_N + Tick_Hz / 2;
         if M.Replan or else (M.Route.N >= 2 and then Nav.Changed (M.Route)) then
            if not M.Replan and then Nav.Still_Good (M.Route, M.Leg) then
               Nav.Restamp (M.Route);
            elsif M.State = To_Lookout then
               Look;
               return;
            else
               Finish (M, Blocked => True);
               return;
            end if;
         end if;
      end if;
      if not Walk (M, Goal, 0.0) then
         return;
      end if;
      if Flat_Dist (M.Pos, M.Goal) > 0.35 or else abs (M.Pos.Z - M.Goal.Z) > 0.26 then
         Finish (M, Blocked => True);
      elsif M.State = To_Lodge then
         Choose;
      elsif M.Work = 0.0 and then HG.Recheck (M.Lead, Station (Z), M.Goal, Now_Hours, Own_Region, Spare_Last) /= HG.Scout then
         Finish (M, Blocked => True);
      else
         --  Wait for the ordinary encounter scan. A permit cannot create a herd.
         M.Work := M.Work + Tick_S;
         if M.Work > 60.0 / H.Contacts_Per_Hour + Tick_S then
            Finish (M, Blocked => True);
         end if;
      end if;
   end Step;

   function Valid return Boolean is
   begin
      if Present and then (not H.World_Deer or else not (Reach in H.Range_M .. Far_Reach_Max_M)) then
         return False;
      end if;
      for Z in 1 .. N_Zones loop
         if Zones (Z).Purpose = Hunting_Lodge and then
           (Zones (Z).Yard or else Zones (Z).Kind /= Stockpile_Zone or else Zones (Z).Blocks = 0
            or else Radius (Z) > Reach)
         then
            return False;
         end if;
      end loop;
      for M of Band (1 .. N_Members) loop
         if M.State in To_Lodge | To_Lookout | Stalking | Aiming and then
           (M.Hunt_Z > 0 or else M.Lead > 0 or else M.State in To_Lodge | To_Lookout or else Orders)
         then
            if not Marked (M.Hunt_Z) or else M.Is_Dead or else M.Job /= Hunter or else M.Carried /= 0
              or else (if M.Prey > 0 then M.Prey > H.Deer_Slots or else M.Lead /= 0 or else M.State = To_Lookout
                       else M.State in Stalking | Aiming
                         or else not HG.Nearby_Clearing (M.Lead, Station (M.Hunt_Z)))
            then
               return False;
            end if;
         end if;
      end loop;
      return True;
   end Valid;
end Lodges;
