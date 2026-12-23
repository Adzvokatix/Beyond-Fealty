separate (Castle.Colony)
package body Apiaries is
   package D renames Castle.Design;
   package Pose renames Castle.Poses;

   Straw_N : constant Positive := D.Recipe_Rows (D.Rec_Make_Skep).Inputs (1).N;
   Level : constant Float := Float (D.Job_Rows (D.Job_Beekeeper).Requires (D.Skill_Gathering)) / 20.0;
   Hive_Fail : constant := 31_025;
   Seconds : constant array (Bee_Job) of Float :=
     [No_Bees => 1.0, Make_Bench => 6.0, Coil_Straw => 8.0, Fetch_Swarm => 5.0, House_Swarm => 3.0, Take_Comb => 6.0];

   function Today return Float is (Castle.Climate.Day_Of_Year (Now_Hours));
   function Morning return Boolean is (Today in 9.0 .. 26.0 and then Hour_Of_Day in 6.0 .. 13.0);
   function Harvest_Time return Boolean is (Today in 27.0 .. 38.0 and then Hour_Of_Day in 7.0 .. 18.0);
   function Season return Positive is (Year_Now + 1);
   function Taken (H : Bee_Yard) return Natural is (if H.Harvest = Season then H.Cut else 0);
   function Forward (H : Bee_Yard) return Vec3 is ((Cos (H.Yaw), Sin (H.Yaw), 0.0));
   function Across (H : Bee_Yard) return Vec3 is ((-Sin (H.Yaw), Cos (H.Yaw), 0.0));
   function Selected (H : Bee_Yard; Task_At : Bee_Job) return Natural is
     (case Task_At is
         when No_Bees | Make_Bench => 0,
         when Coil_Straw => H.Skeps + 1,
         when Fetch_Swarm | House_Swarm => H.Occupied + 1,
         when Take_Comb => Taken (H) + 1);
   function Base (H : Bee_Yard; Task_At : Bee_Job) return Vec3 is
     (H.Bench + Across (H) * (case Selected (H, Task_At) is when 1 => -0.42, when 2 => 0.42, when others => 0.0)
              + (0.0, 0.0, 0.86));

   function Keeper (Z : Positive) return Natural is
   begin
      for I in 1 .. N_Members loop
         if Band (I).Bee_Z = Z then
            return I;
         end if;
      end loop;
      return 0;
   end Keeper;

   function Open (Z : Natural) return Boolean is
     (Z in 1 .. N_Zones and then Zones (Z).Hives.Ordered and then Zones (Z).Purpose = Orchard
      and then Works_At_Node (Z, Gatherer));

   --  Prefer the far verge, facing into the lot. Test the four real
   --  store places together, including traffic promised before the order.
   --  A narrow or full orchard can still go on picking fruit.
   function Fits (Z : Positive; H : Bee_Yard; Siting : Boolean := False) return Boolean is
      N : Natural := 0;
   begin
      for C in 1 .. N_Cells loop
         if Cells (C).Zone = Z and then Bee_Place (H, Cells (C).Centre) then
            if Cells (C).Fit /= Ground or else Cells (C).Overflow or else Cells (C).Outgoing > 0
              or else Cells (C).Kind /= Nothing or else Cells (C).Count + Cells (C).Incoming /= 0
              or else Cells (C).Closed or else not Cells (C).Made
              --  A passing cart matters when first staking the four places.
              --  It cannot invalidate a bench that already stands in a save.
              or else (Siting and then Under_Cart (C))
            then
               return False;
            end if;
            N := N + 1;
         end if;
      end loop;
      return N = 4;
   end Fits;

   procedure Site (Z : Positive) is
      H : Bee_Yard renames Zones (Z).Hives;
      Candidate : Bee_Yard := (Ordered => True, Set => True, Yaw => Zones (Z).Turn - Ada.Numerics.Pi / 2.0, others => <>);
      Best : Float := Float'Last;
      F : constant Vec3 := Forward (Candidate);
      L : constant Vec3 := Across (Candidate);
   begin
      for C in 1 .. N_Cells loop
         if Cells (C).Zone = Z and then not Cells (C).Overflow and then Cells (C).Kind = Nothing then
            Candidate.Bench := Cells (C).Centre + L * 0.5;
            declare
               Score : constant Float := Dot (Candidate.Bench - Zones (Z).Lo, F);
            begin
               if Score < Best and then Fits (Z, Candidate, Siting => True) then
                  H := Candidate;
                  Best := Score;
               end if;
            end;
         end if;
      end loop;
      if H.Set then
         Kept_Key := -1;
      end if;
   end Site;

   --  One wild swarm per mature apple tree and year, shared between
   --  overlapping orchards. A tree stays eligible for ordinary picking.
   function Source (K, Z : Positive) return Boolean is
     (K <= N_Trees and then Trees (K).Swarmed /= Season and then not Sapling (K)
      and then Orchards.Home (K) = Z);

   function Branch (K : Positive) return Vec3 is
      T : Tree_Info renames Trees (K).Info;
   begin
      return (Center_M (T.Bx) + Float (T.Trunk_W - 1) * 0.125, Center_M (T.By) - 0.37,
              Float (T.Bz) * 0.25 + 1.55);
   end Branch;

   function Find_Tree (Z : Positive; I : Natural := 0) return Natural is
   begin
      for K in 1 .. N_Trees loop
         if Source (K, Z) and then (for all M of Band (1 .. N_Members) => M.Bee_Tree /= K)
           and then (I = 0 or else Route_To (Band (I), Branch (K) - (0.0, 0.48, 1.55), Refuse => True))
         then
            return K;
         end if;
      end loop;
      return 0;
   end Find_Tree;

   --  Reserve neither place while the keeper is away. At the last
   --  stroke the entire pair must fit or the comb stays in the skep.
   function Store (Z : Positive; First : Boolean; Put : Boolean := False) return Boolean is
      R : constant D.Recipe_Id := (if First then D.Rec_Take_Wild_Swarm else D.Rec_Keep_Bees);
      Jars : constant Positive := D.Recipe_Rows (R).Outputs (1).N;
      Cakes : constant Positive := D.Recipe_Rows (R).Outputs (2).N;
      function Space (K : Item_Kind; N : Positive; Except : Natural := 0) return Natural is
         Best : Natural := 0;
         Nearest : Float := Float'Last;
      begin
         for C in 1 .. N_Cells loop
            if C /= Except and then Cells (C).Zone = Z and then not Cells (C).Overflow and then Takes (C, K, N) then
               declare
                  Dist : constant Float := Flat_Dist (Cells (C).Centre, Zones (Z).Hives.Bench)
                    + (if Cells (C).Kind = K then 0.0 else 100.0);
               begin
                  if Dist < Nearest then
                     Nearest := Dist;
                     Best := C;
                  end if;
               end;
            end if;
         end loop;
         return Best;
      end Space;
      A : constant Natural := Space (Honey, Jars);
      B : constant Natural := Space (Wax, Cakes, A);
   begin
      if A = 0 or else B = 0 then
         return False;
      elsif Put then
         Cells (A).Kind := Honey;
         Cells (A).Count := Cells (A).Count + Jars;
         Cells (B).Kind := Wax;
         Cells (B).Count := Cells (B).Count + Cakes;
      end if;
      return True;
   end Store;

   function Next (Z : Positive) return Bee_Job is
      H : Bee_Yard renames Zones (Z).Hives;
   begin
      if not H.Set then
         return No_Bees;
      elsif not H.Built then
         return Make_Bench;
      elsif Harvest_Time and then Taken (H) < H.Occupied then
         return Take_Comb;
      elsif H.Occupied < H.Skeps and then Morning then
         return Fetch_Swarm;
      elsif H.Skeps < 2 and then Today <= 38.0 then
         return Coil_Straw;
      end if;
      return No_Bees;
   end Next;

   function Skilled (I : Positive) return Boolean is
     (Band (I).Job = Gatherer and then (not Skills_On or else Skill_Of (I, Gathering) >= Level));

   procedure Clear (M : in out Member) is
   begin
      M.Bee_Z := 0;
      M.Bee_Task := No_Bees;
      M.Bee_Tree := 0;
   end Clear;

   function Start (I, Z : Positive; Job : Bee_Job) return Boolean is
      H : Bee_Yard renames Zones (Z).Hives;
      M : Member renames Band (I);
      K : constant Item_Kind := (case Job is when Make_Bench => Wood, when Coil_Straw => Straw, when others => Nothing);
      N : constant Positive := (if Job = Coil_Straw then Straw_N else 1);
      Tool : constant Duty_Kind := (if Job = Make_Bench then Join_Timber else Hands_Free);
      Mark : constant Vec3 := Base (H, Job);
   begin
      if Job = No_Bees or else (if Job = Make_Bench then M.Job /= Forester else not Skilled (I))
        or else (M.Carried > 0 and then (M.Carry /= K or else M.Carried /= N))
        or else (K /= Nothing and then M.Carried = 0 and then Free_For_Building (K) < N)
        or else (Job in Fetch_Swarm | Take_Comb and then not Store (Z, Job = Fetch_Swarm))
        or else (Job = Fetch_Swarm and then Find_Tree (Z) = 0)
      then
         return False;
      end if;
      if Task_Tools then
         if Job = Make_Bench and then not M.Gear (EQ.Builders_Roll) and then not Available (EQ.Builders_Roll) then
            return False;
         end if;
         M.Duty := Tool;
         if Needs_Kit (M) then
            Seek_Kit (I, In_Person => True);
            if M.State /= To_Kit then
               return False;
            end if;
            M.Bee_Z := Z;
            M.Bee_Task := Job;
            return True;
         end if;
      end if;
      if K /= Nothing and then M.Carried = 0 then
         for C in 1 .. N_Cells loop
            if Cells (C).Kind = K and then Cells (C).Count >= Cells (C).Outgoing + N
              and then not Failed (M, Cell_Base + C) and then Go_Take (I, K, N, For_Store, Source => C)
            then
               M.Bee_Z := Z;
               M.Bee_Task := Job;
               return True;
            end if;
         end loop;
         return False;
      end if;
      if not Route_To (M, Mark + Forward (H) * 0.70 - (0.0, 0.0, 0.86), Refuse => True) then
         return False;
      end if;
      M.Bee_Z := Z;
      M.Bee_Task := Job;
      M.Bee_Tree := 0;
      M.Spot := Mark;
      M.State := To_Hive;
      M.Work := 0.0;
      M.Use_For := For_Store;
      return True;
   end Start;

   function Offer (I : Positive) return Boolean is
      M : Member renames Band (I);
      Z : constant Natural := M.Bee_Z;
      Job : constant Bee_Job := M.Bee_Task;
   begin
      if Z /= 0 then
         Clear (M);
         if Open (Z) and then (Job = Next (Z) or else (Job = Coil_Straw and then Zones (Z).Hives.Skeps < 2))
           and then Start (I, Z, Job)
         then
            return True;
         end if;
         Remember_Failure (M, Hive_Fail);
      elsif M.Carried = 0 and then M.Job in Forester | Gatherer and then not Failed (M, Hive_Fail) then
         for J in 1 .. N_Zones loop
            if Open (J) and then Keeper (J) = 0 then
               if not Zones (J).Hives.Set then
                  Site (J);
               end if;
               if Start (I, J, Next (J)) then
                  return True;
               end if;
            end if;
         end loop;
      end if;
      return False;
   end Offer;

   procedure Step (I : Positive) is
      M : Member renames Band (I);
      Z : constant Positive := M.Bee_Z;
      Goal : constant Vec3 := M.Goal;
      H : Bee_Yard renames Zones (Z).Hives;
      Ok : Boolean;
      procedure Stop is
      begin
         Interrupt (M, I);
         Remember_Failure (M, Hive_Fail);
      end Stop;
   begin
      if not Open (Z) or else (M.Bee_Task in Fetch_Swarm | House_Swarm and then
          (not Morning or else (M.Bee_Tree > 0 and then not Source (M.Bee_Tree, Z))))
        or else (M.Bee_Task = Take_Comb and then not Harvest_Time)
      then
         Stop;
      elsif M.State = To_Hive then
         Keep_Route_Good (M, Ok);
         if not Ok then
            Stop;
         elsif Walk (M, Goal, 0.0) then
            if Flat_Dist (M.Pos, M.Goal) > 0.32 or else abs (M.Pos.Z - M.Goal.Z) > 0.35 then
               Stop;
            elsif M.Bee_Task = Fetch_Swarm and then M.Bee_Tree = 0 then
               --  Pick up an empty skep here, never out at the tree.
               M.Bee_Tree := Find_Tree (Z, I);
               if M.Bee_Tree = 0 then
                  Stop;
               else
                  M.Spot := Branch (M.Bee_Tree);
               end if;
            else
               M.Work := 0.0;
               M.State := At_Hive;
            end if;
         end if;
      else
         M.Work := M.Work + Tick_S * Work_Rate (M, Work_Now (M));
         if M.Work < Seconds (M.Bee_Task) then
            return;
         end if;
         case M.Bee_Task is
            when Make_Bench | Coil_Straw =>
               if M.Bee_Task = Make_Bench then
                  H.Built := True;
                  if Task_Tools then
                     Used_Tool (M, EQ.Builders_Roll);
                  end if;
               else
                  H.Skeps := H.Skeps + 1;
               end if;
               M.Carry := Nothing;
               M.Carried := 0;
            when Fetch_Swarm =>
               M.Spot := Base (H, House_Swarm);
               if not Route_To (M, M.Spot + Forward (H) * 0.70 - (0.0, 0.0, 0.86), Refuse => True) then
                  Stop;
               else
                  M.Bee_Task := House_Swarm;
                  M.State := To_Hive;
                  M.Work := 0.0;
               end if;
               return;
            when House_Swarm | Take_Comb =>
               if not Store (Z, M.Bee_Task = House_Swarm, Put => True) then
                  Stop;
                  return;
               elsif M.Bee_Task = House_Swarm then
                  H.Occupied := H.Occupied + 1;
                  Trees (M.Bee_Tree).Swarmed := Season;
               else
                  H.Cut := Taken (H) + 1;
                  H.Harvest := Season;
               end if;
            when No_Bees => raise Program_Error;
         end case;
         Clear (M);
         M.State := Idle;
         M.Wait := 0.0;
         M.Work := 0.0;
      end if;
   end Step;

   procedure Withdraw (Z : Positive) is
   begin
      for I in 1 .. N_Members loop
         if Band (I).Bee_Z = Z then
            Interrupt (Band (I), I);
         end if;
      end loop;
      if Zones (Z).Hives.Set then
         Kept_Key := -1;
      end if;
      Zones (Z).Hives := (others => <>);
   end Withdraw;

   function Phase (I : Positive) return Float is
      M : Member renames Band (I);
   begin
      return (if M.State = At_Hive then
                Float'Min (1.0, (M.Work + Blend * Tick_S * Work_Rate (M, Work_Now (M))) / Seconds (M.Bee_Task))
              else 0.0);
   end Phase;

   function Action (I : Positive) return Pose.Hive_Work is
      M : Member renames Band (I);
   begin
      return (if M.State = To_Hive and then M.Bee_Tree > 0 then Pose.Carry_Skep
              elsif M.State /= At_Hive then Pose.No_Hive_Work
              else (case M.Bee_Task is
                       when Coil_Straw  => Pose.Bind_Skep,
                       when Fetch_Swarm => Pose.Catch_Swarm,
                       when House_Swarm => Pose.Check_Comb,
                       when Take_Comb   => Pose.Cut_Comb,
                       when others      => Pose.No_Hive_Work));
   end Action;

   function Inspect (Z : Positive) return Apiary_View is
      V : Apiary_View;
   begin
      if Z > N_Zones or else not Zones (Z).Hives.Ordered then
         return V;
      end if;
      declare
         H : Bee_Yard renames Zones (Z).Hives;
         I : constant Natural := Keeper (Z);
      begin
         V.Ordered := True;
         V.Built := H.Built;
         V.X := H.Bench.X;
         V.Y := H.Bench.Y;
         V.Z := H.Bench.Z;
         V.Yaw := H.Yaw;
         V.Skeps := H.Skeps;
         V.Occupied := H.Occupied;
         V.Cut := Taken (H);
         V.Keeper := I;
         V.Flying := H.Occupied > 0 and then Today in 6.0 .. 41.0 and then Hour_Of_Day in 7.0 .. 18.0;
         if I /= 0 then
            declare
               M : Member renames Band (I);
               P : constant Float := Phase (I);
            begin
               if M.Bee_Tree > 0 and then not (M.Bee_Task = House_Swarm and then M.State = At_Hive) then
                  V.Missing := H.Occupied + 1;
                  V.Swarm := M.Bee_Task = Fetch_Swarm;
                  V.Branch := Branch (M.Bee_Tree);
               end if;
               if M.State = At_Hive then
                  V.Selected := Selected (H, M.Bee_Task);
                  V.Tilt := Pose.Hive_Tilt (Action (I), P);
                  if M.Bee_Task = Make_Bench then
                     V.Raising := P;
                  elsif M.Bee_Task = Coil_Straw then
                     V.Weaving := P;
                  end if;
               end if;
            end;
         end if;
      end;
      return V;
   end Inspect;

   function Needs (Z : Positive) return String is
      I : constant Natural := Keeper (Z);
      Job : constant Bee_Job := Next (Z);
   begin
      if not Open (Z) then
         return "Waiting for the orchard";
      elsif I > 0 then
         return Status (I);
      elsif not Zones (Z).Hives.Set then
         return "Needs four open places in a square";
      elsif Job = Make_Bench then
         return (if Free_For_Building (Wood) < 1 then "Needs one log" else "Waiting for a woodworker");
      elsif Job = No_Bees then
         if Today > 38.0 then
            return "Winter stores left in the hives";
         elsif Zones (Z).Hives.Occupied < Zones (Z).Hives.Skeps then
            return "Watch for swarms on warm mornings";
         else
            return (if Taken (Zones (Z).Hives) = Zones (Z).Hives.Occupied then "Comb cut this year"
                    else "Leave the comb until late summer");
         end if;
      elsif Job = Coil_Straw and then Free_For_Building (Straw) < Straw_N then
         return "Needs two sheaves of straw";
      elsif Job = Fetch_Swarm and then Find_Tree (Z) = 0 then
         return "Waiting for a swarm in a mature apple tree";
      elsif Job in Fetch_Swarm | Take_Comb and then not Store (Z, Job = Fetch_Swarm) then
         return "Make room for honey and wax";
      elsif (for all J in 1 .. N_Members => not Can_Work (J) or else not Skilled (J)) then
         return "Needs a gatherer with skill 6";
      end if;
      return "Waiting for a keeper";
   end Needs;

   function Present return Boolean is
     ((for some Z in 1 .. N_Zones => Zones (Z).Hives.Ordered)
      or else (for some K in 1 .. N_Trees => Trees (K).Swarmed /= 0));

   function Valid return Boolean is
   begin
      for Z in 1 .. N_Zones loop
         declare
            H : Bee_Yard renames Zones (Z).Hives;
         begin
            if H.Ordered and then (Zones (Z).Purpose /= Orchard or else Zones (Z).Leaving
              or else (H.Set and then (not Zones (Z).Built or else H.Yaw not in -10.0 .. 10.0
                or else H.Bench.X not in 0.0 .. Float (Size_B) * 0.25 or else H.Bench.Y not in 0.0 .. Float (Size_B) * 0.25
                or else H.Bench.Z not in 0.0 .. Float (Height_B) * 0.25 or else not Fits (Z, H)))
              or else (H.Built and then not H.Set) or else (H.Skeps > 0 and then not H.Built)
              or else H.Occupied > H.Skeps or else H.Cut > H.Occupied or else (H.Harvest = 0) /= (H.Cut = 0))
            then
               return False;
            end if;
         end;
      end loop;
      for K in 1 .. N_Trees loop
         if Trees (K).Swarmed > 0 and then Trees (K).Info.Kind /= Apple then
            return False;
         end if;
      end loop;
      for I in 1 .. N_Members loop
         declare
            M : Member renames Band (I);
            Z : constant Natural := M.Bee_Z;
         begin
            if Z = 0 then
               if M.State in To_Hive | At_Hive then
                  return False;
               end if;
            elsif Z > N_Zones or else M.Is_Dead or else not Zones (Z).Hives.Set
              or else Keeper (Z) /= I or else M.Bee_Task = No_Bees
              or else M.State not in Idle | To_Kit | Exchanging | Servicing | To_Take | Taking | To_Hive | At_Hive
              or else M.Bee_Tree > N_Trees or else (M.Bee_Tree > 0 and then M.Bee_Task not in Fetch_Swarm | House_Swarm)
              or else (M.Bee_Tree = 0 and then (M.Bee_Task = House_Swarm or else
                        (M.Bee_Task = Fetch_Swarm and then M.State = At_Hive)))
              or else (M.Bee_Task = Make_Bench and then Zones (Z).Hives.Built)
              or else (M.Bee_Task /= Make_Bench and then not Zones (Z).Hives.Built)
              or else (M.Bee_Task = Coil_Straw and then Zones (Z).Hives.Skeps = 2)
              or else (M.Bee_Task = Take_Comb and then Zones (Z).Hives.Occupied = 0)
              or else (M.Bee_Task in Fetch_Swarm | House_Swarm and then Zones (Z).Hives.Occupied >= Zones (Z).Hives.Skeps)
              or else (M.State in To_Hive | At_Hive and then
                (case M.Bee_Task is
                    when Make_Bench => M.Carry /= Wood or else M.Carried /= 1
                      or else (Task_Tools and then not M.Gear (EQ.Builders_Roll)),
                    when Coil_Straw => M.Carry /= Straw or else M.Carried /= Straw_N,
                    when others => M.Carried /= 0))
            then
               return False;
            end if;
         end;
      end loop;
      return True;
   end Valid;
end Apiaries;
