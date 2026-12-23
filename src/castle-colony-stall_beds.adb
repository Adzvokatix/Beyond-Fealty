separate (Castle.Colony)
package body Stall_Beds is
   --  The first bays of an extension already have straw. Old level
   --  pens (Bays = 0) keep their original completion rule.
   function Left (Z : Positive) return Natural is
     (if Zones (Z).Built or else Zones (Z).Leaving then 0
      else Zones (Z).Bays - Zones (Z).Growing_From - Zones (Z).Straw_Down);

   --  Call only after grading, enclosure and removal of the old end.
   procedure Open_If_Ready (Z : Positive) is
   begin
      if not Zones (Z).Built and then not Zones (Z).Leaving and then Left (Z) = 0 then
         Zones (Z).Built := True;
         Zones_Ver := Zones_Ver + 1;
         Stable_Stands (Z);
      end if;
   end Open_If_Ready;

   function Place (Z, Bay : Positive; Stand : Boolean := False) return Vec3 is
      H : constant CB.House := Shelter_Of (Z);
      P : constant Vec3 := Point_Of
        (H, 6.5 + (if Stand then 2.6 else 0.0), Float (CB.Stall_B) * (Float (Bay) + 0.5));
   begin
      return (P.X, P.Y, Float (H.Pad) * 0.25);
   end Place;

   function Next_Bed (Z : Positive; Stand : Boolean := False) return Vec3 is
     (Place (Z, Zones (Z).Growing_From + Zones (Z).Straw_Down + 1, Stand));

   --  A route can succeed on a nearby floor, even across a partition.
   --  The centre of a half-metre walking cell can be 0.354 m from the
   --  requested point. The floor must still be at stall height.
   function Endpoint (M : Member) return Vec3 is
     (if M.State = Tamping or else M.Leg >= M.Route.N or else M.Route.N < 2 then M.Pos
      else M.Route.Pts (M.Route.N).P);

   function Reaches (M : Member; Stand : Vec3) return Boolean is
      Feet : constant Vec3 := Endpoint (M);
   begin
      return Flat_Dist (Feet, Stand) <= 0.36 and then abs (Feet.Z - Stand.Z) < 0.125;
   end Reaches;

   function Assign (I, Z : Positive) return Boolean is
      M : Member renames Band (I);
   begin
      --  One open stall at a time. Include the trip to the store and
      --  the brief idle interval after picking up its sheaf.
      if Left (Z) = 0 or else
        (for some J in 1 .. N_Members =>
           J /= I and then not Band (J).Is_Dead and then Bedding (Band (J)) and then Band (J).Patch = Litter_Trip
           and then (Band (J).State in To_Take | Taking | To_Patch | Tamping or else Band (J).Carried > 0))
      then
         return False;
      end if;
      if M.Carried = 0 then
         if Free_For_Building (Straw) > 0 and then Go_Take (I, Straw, 1, For_Pen) then
            M.Patch := Litter_Trip;
            return True;
         end if;
      elsif Bedding (M) and then M.Carry = Straw and then M.Carried = 1 then
         if Route_To (M, Next_Bed (Z, Stand => True), Stall_Near_M)
           and then Reaches (M, Next_Bed (Z, Stand => True))
         then
            Release (M, I);
            M.Use_For := For_Pen;
            M.Patch := Litter_Trip;
            M.Spot := Next_Bed (Z);
            M.State := To_Patch;
            return True;
         end if;
         Remember_Failure (M, Pen_Fail, Seconds => 120);
      end if;
      return False;
   end Assign;

   function Night_Index return Positive is
     (1 + Natural (Long_Float'Floor ((Now_Hours + 24.0 - Bed_Hour) / 24.0)));

   procedure Occupied (Z : Positive; Bay : Stall_Index) is
      Zn : Zone_Rec renames Zones (Z);
      --  A night is named for the morning it ends. Re-entry, a
      --  late turnout and a save over midnight all count just once.
      Night : constant Positive := Night_Index;
   begin
      if Zn.Last_Night (Bay) < Night then
         Zn.Last_Night (Bay) := Night;
         Zn.Wear (Bay) := Natural'Min (Litter_Nights, Zn.Wear (Bay) + 1);
         Zn.Dirty (Bay) := True;
         Zones_Ver := Zones_Ver + 1;
      end if;
   end Occupied;

   function Beside (Feet, Load : Vec3; Full : Boolean) return Boolean is
      Gap : constant Float := Flat_Dist (Feet, Load);
   begin
      return (if Full then Gap in 0.78 .. 1.36 and then abs (Feet.Z - Load.Z) < 0.3
              else Gap in 0.32 .. 0.98 and then abs (Feet.Z - Load.Z) < 0.16);
   end Beside;

   --  Check the actual route end again after repairs. A stand on top
   --  of a rail or on the wrong tread cannot serve the heap.
   function In_Reach (M : Member) return Boolean is
     (if Cleanout (M) then Beside (Endpoint (M), M.Spot, M.Patch in To_Heap)
      elsif Stall_Care (M) then Reaches (M, Place (Bed_Yard (M.Patch), Bed_Bay (M.Patch), Stand => True))
      else Reaches (M, Next_Bed (Build_Stable, Stand => True)));

   function Day_Shift return Boolean is
     (Hour_Of_Day >= Wake_Hour and then Hour_Of_Day < Bed_Hour - Round_Evening_H);

   function Needs_Care (Z : Positive; Bay : Stall_Index) return Boolean is
     (Zones (Z).Dirty (Bay) or else Zones (Z).Wear (Bay) = Litter_Nights
      or else Zones (Z).Dung.Sweepings (Bay).Day > 0);

   function Due_At (Z : Natural) return Boolean is
     (Z > 0 and then Zones (Z).Boarded_Stalls and then
        (for some Bay in 1 .. Open_Stalls (Z) => Needs_Care (Z, Bay)));

   function Due return Boolean is
     (Stable_Night_On and then Day_Shift and then (Due_At (Stable) or else Due_At (Spare_Stable)));

   function Ready (Z : Natural; Bay : Stall_Index; Clean : Boolean) return Boolean is
      Centre : Vec3;
   begin
      if Bay > Open_Stalls (Z)
        or else not Day_Shift or else not Stable_Night_On
        or else Zones (Z).Dirty (Bay) /= Clean
        or else (not Clean and then Zones (Z).Wear (Bay) /= Litter_Nights)
      then
         return False;
      end if;
      --  A stockhand can have hold of a horse before its night
      --  walk is over. Check the actual work space as well.
      Centre := Place (Z, Bay);
      for K in 1 .. N_Horses loop
         if Horses (K).Here and then
           ((Horses (K).Night /= 0 and then Stall_Home (K) = Z and then Local_Stall (Z, K) = Bay)
            or else Flat_Dist (Horses (K).P, Centre) < 1.6)
         then
            return False;
         end if;
      end loop;
      return True;
   end Ready;

   function Spare_Sheaf return Boolean is
      Available : constant Natural := Free_Stock (Straw);
   begin
      --  Leave two feed rounds, less the hay available for them.
      --  Neither a staged bundle nor a reserved pickup is free stock.
      if Available = 0 or else Pen_Wanted or else Manger_Wants > 0 then
         return False;
      end if;
      return Available > Base_Once (Straw) + Reserves (Straw) + Litter_Buffer;
   end Spare_Sheaf;

   function Claimed (Z : Positive; Bay : Stall_Index) return Boolean is
     (for some M of Band (1 .. N_Members) =>
        not M.Is_Dead and then Stall_Care (M) and then Bed_Bay (M.Patch) = Bay and then Bed_Yard (M.Patch) = Z);

   function Go_To_Bay (I, Z, Patch : Positive) return Boolean is
      M : Member renames Band (I);
      Bay : constant Stall_Index := Bed_Bay (Patch);
   begin
      if Route_To (M, Place (Z, Bay, Stand => True), Stall_Near_M)
        and then Reaches (M, Place (Z, Bay, Stand => True))
      then
         Release (M, I);
         Drop_Stretch (M);
         M.Use_For := For_Pen;
         M.Patch := Patch;
         M.Spot := Place (Z, Bay);
         M.State := To_Patch;
         return True;
      end if;
      Remember_Failure (M, Bed_Fail (Patch), Seconds => 120);
      return False;
   end Go_To_Bay;

   --  A horse is longer than it is broad. Leave room at the head
   --  and for the shovel, without walling off a whole row of horses.
   function Through_Yard (Z : Positive; Target : Vec3; Wide : Boolean := False) return Castle.Nav.Footprints is
      A : Castle.Nav.Footprints (1 .. N_Horses + 1);
      T : constant Manger_View := Manger_At (Z);
      N : Natural := 0;
      Way : Vec3;
   begin
      --  The walking grid permits a half-metre step onto the trough.
      --  Keep the load out of the feed on either heading.
      if T.Here then
         N := 1;
         A (N) := (T.Top, (Cos (T.Out_Turn), Sin (T.Out_Turn), 0.0), T.Deep * 0.5 + 0.20, T.Long * 0.5 + 0.20);
      end if;
      for H of Horses (1 .. N_Horses) loop
         if H.Here and then Flat_Dist (H.P, Target) < 22.0 then
            Way := (Cos (H.Turn), Sin (H.Turn), 0.0);
            N := N + 1;
            A (N) := (H.P + Way * 0.12, Way, (if Wide then 1.29 else 1.05), (if Wide then 0.60 else 0.50));
         end if;
      end loop;
      return A (1 .. N);
   end Through_Yard;

   procedure Check_Approach (M : in out Member; Ok : out Boolean) is
   begin
      if M.Replan or else Tick_N >= M.Check_Tick then
         declare
            A : constant Castle.Nav.Footprints := Through_Yard (Bed_Yard (M.Patch), M.Spot);
         begin
            if M.Leg < M.Route.N and then
              (for some H of A => not Castle.Nav.Clear_Of (M.Pos, M.Route.Pts (M.Leg + 1).P, H))
            then
               M.Replan := True;
            end if;
            Keep_Route_Good (M, Ok, Obstacles => A);
         end;
      else
         Ok := True;
      end if;
   end Check_Approach;

   --  Stand on the pasture side when possible. Keep the short face
   --  towards the shed available for the hand taking rested manure.
   --  Several stalls can finish together, each with its own approach.
   function Approach (I, Z : Positive; Full : Boolean; Target : Vec3;
                      Probe_From : Vec3 := (0.0, 0.0, 0.0)) return Boolean is
      M : Member renames Band (I);
      V : constant Compost_View := Compost_At (Z);
      --  Try wide turns before using a gap between two horses. Even
      --  the closer route must clear every body and the feeding place.
      A : Castle.Nav.Footprints := Through_Yard (Z, Target, Wide => True);
      --  Probe the short trip inside the pen locally. A sealed corner
      --  should not trigger a search of every floor in the settlement.
      Budget : constant Positive := (if Full then 3_000 else 15_000);
      Sides : constant array (1 .. 8) of Agr.Bearing := [2, 0, 3, 1, 4, 5, 7, 6];
      Axis, Stand, Feet : Vec3;

      function Reach return Boolean is
      begin
         if Probe_From.Z > 0.0 then
            declare
               Goal : constant Vec3 := (if Any_Cart_Set then Off_Cart (Stand) else Stand);
               R : constant Castle.Nav.Route := Castle.Nav.Plan
                 (Probe_From, Goal, Within => Own_Region, Refuse => True, Budget => Budget, Obstacles => A);
            begin
               Feet := (if R.N < 2 then Probe_From else R.Pts (R.N).P);
               return R.Result = Castle.Nav.Found;
            end;
         end if;
         if not Route_To (M, Stand, Refuse => True, Budget => Budget, Obstacles => A) then
            return False;
         end if;
         Feet := (if M.Route.N < 2 then M.Pos else M.Route.Pts (M.Route.N).P);
         return True;
      end Reach;
   begin
      for Close in Boolean loop
         if Close then
            A := Through_Yard (Z, Target);
         end if;
         for Side of Sides loop
            Axis := Agr.Along (Side);
            Stand := Target + (V.Along * Axis.X + V.Across * Axis.Y) * (if Full then 1.04 else 0.65);
            Stand := On_Ground (Stand.X, Stand.Y);
            if Beside (Stand, Target, Full) and then Reach and then Beside (Feet, Target, Full)
              and then (for all H of A => Castle.Nav.Clear_Of (Feet, Target, H))
              and then (for all J in 1 .. N_Members =>
                         J = I or else not Cleanout (Band (J)) or else Flat_Dist (Endpoint (Band (J)), Feet) >= 0.8)
            then
               return True;
            end if;
         end loop;
      end loop;
      return False;
   end Approach;

   function Lift (I : Positive) return Boolean is
      M : Member renames Band (I);
      Z : constant Positive := Bed_Yard (M.Patch);
      Bay : constant Stall_Index := Bed_Bay (M.Patch);
      Heap : constant Vec3 := Compost_At (Z).Centre;
      Open : constant Boolean := Approach (I, Z, True, Heap);
   begin
      if not Open then
         Remember_Failure (M, Bed_Fail (M.Patch), Seconds => 120);
         --  A failed retry cannot move the spill or renew its age.
         if not Mucking (M) then
            return False;
         end if;
      end if;
      if Mucking (M) then
         Zones (Z).Dirty (Bay) := False;
      else
         Zones (Z).Dung.Sweepings (Bay) := (others => <>);
      end if;
      Zones_Ver := Zones_Ver + 1;
      M.Patch := To_Heap'First + (M.Patch - First_Clean) mod (2 * Yard_Size);
      M.Spot := Heap;
      M.Work := 0.0;
      if Open then
         M.State := To_Patch;
         return True;
      end if;
      --  A new obstacle must never undo a completed sweep. Leave
      --  the load here for another attempt, even when the heap is full.
      Leave_Sweepings (M);
      return False;
   end Lift;

   function Recover (I, Z, Patch : Positive) return Boolean is
      M : Member renames Band (I);
      P : constant Vec3 := Zones (Z).Dung.Sweepings (Bed_Bay (Patch)).Point;
   begin
      if Approach (I, Z, False, P) and then
        Approach (I, Z, True, Compost_At (Z).Centre, Probe_From => Endpoint (M))
      then
         Release (M, I);
         Drop_Stretch (M);
         M.Use_For := For_Pen;
         M.Patch := Patch;
         M.Spot := P;
         M.State := To_Patch;
         return True;
      end if;
      Remember_Failure (M, Bed_Fail (Patch), Seconds => 120);
      return False;
   end Recover;

   function Offer (I : Positive) return Boolean is
      M : Member renames Band (I);
      Tried_Straw : Boolean := False;
   begin
      if M.Carried > 0 then
         return False;
      end if;
      for Other in Boolean loop
         declare
            Z : constant Natural := Feed_Zone (Other);
            Offset : constant Natural := (if Other then Yard_Size else 0);
         begin
            if Due_At (Z) then
               for Bay in 1 .. Open_Stalls (Z) loop
                  if Needs_Care (Z, Bay)
                    and then not Claimed (Z, Bay)
                    and then not Failed (M, Bed_Fail (First_Clean + Offset + Bay - 1))
                  then
                     if Zones (Z).Dung.Sweepings (Bay).Day > 0 then
                        if Can_Dig (M) and then Recover (I, Z, Reclaim_Litter'First + Offset + Bay - 1) then
                           return True;
                        end if;
                     elsif Ready (Z, Bay, True) and then Can_Dig (M) then
                        if Go_To_Bay (I, Z, First_Clean + Offset + Bay - 1) then
                           return True;
                        end if;
                     elsif not Tried_Straw and then Ready (Z, Bay, False) then
                        Tried_Straw := True;
                        if Spare_Sheaf and then Go_Take (I, Straw, 1, For_Pen) then
                           Drop_Stretch (M);
                           M.Patch := First_Top_Up + Offset + Bay - 1;
                           return True;
                        end if;
                     end if;
                  end if;
               end loop;
            end if;
         end;
      end loop;
      return False;
   end Offer;

   --  Check the saved claim independently of the clock. Turnout,
   --  illness and a new extension can change whether work may resume.
   function Valid (I : Positive) return Boolean is
      M : Member renames Band (I);
      Z : constant Natural := Bed_Yard (M.Patch);
      Bay : constant Stall_Index := Bed_Bay (M.Patch);
   begin
      if M.Is_Dead or else M.Other_Feed or else M.Site_M /= 0
        or else Z = 0 or else not Zones (Z).Boarded_Stalls or else Bay > Open_Stalls (Z)
        or else (for some J in 1 .. I - 1 =>
                   Stall_Care (Band (J)) and then Bed_Bay (Band (J).Patch) = Bay and then Bed_Yard (Band (J).Patch) = Z)
      then
         return False;
      elsif Cleanout (M) then
         return M.State in To_Patch | Tamping and then M.Carried = 0 and then M.Farm_Z = 0
           and then Zones (Z).Wear (Bay) > 0 and then Wanted (M);
      elsif Zones (Z).Dung.Sweepings (Bay).Day > 0 then
         return False;
      elsif Mucking (M) then
         return Zones (Z).Dirty (Bay) and then M.Carried = 0 and then M.State in To_Patch | Tamping;
      end if;
      return Zones (Z).Wear (Bay) = Litter_Nights
        and then (if M.State in To_Take | Taking then
                     M.Cell in 1 .. N_Cells and then Cells (M.Cell).Kind = Straw and then M.Due = 1
                       and then M.Carried = 0
                  else M.State in Idle | To_Patch | Tamping | To_Eat | To_Seat | Eating
                    and then M.Carry = Straw and then M.Carried = 1);
   end Valid;

   function Deliver (I : Positive) return Boolean is
      M : Member renames Band (I);
      Z : constant Natural := Bed_Yard (M.Patch);
   begin
      return M.Patch in Top_Up and then M.Carry = Straw and then M.Carried = 1
        and then Ready (Z, Bed_Bay (M.Patch), False) and then Go_To_Bay (I, Z, M.Patch);
   end Deliver;

   function Wanted (M : Member) return Boolean is
      Z : constant Natural := (if Stall_Care (M) then Bed_Yard (M.Patch) else Build_Stable);
   begin
      if Cleanout (M) then
         if not Stable_In_Service (Z) or else M.Carried > 0 or else (Site_Tools and then not M.Gear (EQ.Shovel)) then
            return False;
         end if;
         declare
            L : Loose_Litter renames Zones (Z).Dung.Sweepings (Bed_Bay (M.Patch));
         begin
            return (if M.Patch in To_Heap then L.Day = 0 and then M.Spot = Compost_At (Z).Centre
                    else L.Day > 0 and then M.Spot = L.Point);
         end;
      elsif Stall_Care (M) then
         return Ready (Z, Bed_Bay (M.Patch), Mucking (M))
           and then (if Mucking (M) then M.Carried = 0 and then (not Site_Tools or else M.Gear (EQ.Shovel))
                     else M.Carry = Straw and then M.Carried = 1)
           and then Flat_Dist (M.Spot, Place (Z, Bed_Bay (M.Patch))) < 0.05;
      end if;
      return Z > 0 and then Left (Z) > 0 and then M.Carry = Straw and then M.Carried = 1
        and then Flat_Dist (M.Spot, Next_Bed (Z)) < 0.05;
   end Wanted;

   --  Let each batch settle overnight. A loose spadeful left after
   --  an interruption can be collected again through the following
   --  day. After that it has weathered into the ground where it fell.
   procedure Settle is
      Today : constant Positive := Farm_Day + 1;
   begin
      for Other in Boolean loop
         declare
            Z : constant Natural := Feed_Zone (Other);
         begin
            if Z > 0 then
               declare
                  D : Muck_Store renames Zones (Z).Dung;
               begin
                  if D.Fresh > 0 and then D.Day < Today then
                     D.Ripe := D.Ripe + D.Fresh;
                     D.Fresh := 0;
                     D.Day := 0;
                     Zones_Ver := Zones_Ver + 1;
                  end if;
                  for Bay in D.Sweepings'Range loop
                     if D.Sweepings (Bay).Day > 0 and then Today > D.Sweepings (Bay).Day + 1
                       and then not Claimed (Z, Bay)
                     then
                        D.Sweepings (Bay) := (others => <>);
                        Zones_Ver := Zones_Ver + 1;
                     end if;
                  end loop;
                  if D.Dropped > 0 and then Today > D.Dropped + 1
                    and then (for all M of Band (1 .. N_Members) => M.Muck_From /= Z)
                  then
                     D.Dropped := 0;
                     D.Loose := (0.0, 0.0, 0.0);
                     Zones_Ver := Zones_Ver + 1;
                  end if;
               end;
            end if;
         end;
      end loop;
   end Settle;

   procedure Spread (I : Positive) is
      Z : constant Positive := (if Stall_Care (Band (I)) then Bed_Yard (Band (I).Patch) else Build_Stable);
      M : Member renames Band (I);
   begin
      if Cleanout (M) then
         --  Only the throw at the rail credits the heap. Once full,
         --  surplus is trampled into the pasture as before.
         declare
            D : Muck_Store renames Zones (Z).Dung;
         begin
            if D.Fresh + D.Ripe < Heap_Limit then
               D.Fresh := D.Fresh + 1;
               D.Day := Farm_Day + 1;
            end if;
         end;
         Zones_Ver := Zones_Ver + 1;
         return;
      end if;
      --  Step_Build has checked the bay. Keep the sheaf in hand to
      --  the last stroke so an interruption cannot consume it twice.
      M.Carry := Nothing;
      M.Carried := 0;
      if Stall_Care (M) then
         Zones (Z).Wear (Bed_Bay (M.Patch)) := 0;
         Zones (Z).Last_Night (Bed_Bay (M.Patch)) := 0;
      else
         Zones (Z).Straw_Down := Zones (Z).Straw_Down + 1;
         Open_If_Ready (Z);
      end if;
      Zones_Ver := Zones_Ver + 1;
   end Spread;
end Stall_Beds;
