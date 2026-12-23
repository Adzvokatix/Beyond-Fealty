separate (Castle.Colony)
package body Home_Fires is
   Tend_S : constant := 4.0;
   Hearth_Fail : constant := 31_026;
   function Phase (I : Positive) return Float is
     (if Band (I).State = At_Hearth then Float'Min (1.0, (Band (I).Work + Blend * Tick_S) / Tend_S) else 0.0);

   function Settled (I : Positive) return Boolean is
     (Band (I).State = Sleeping and then At_Home (I) and then Has_Bed (I)
      and then Hearth_Hours (Home_Of (I)) > 0.0);

   function Evening return Boolean is
     (Home_Fires_On and then Household_Start and then Camp_Built and then Fire_Warm
      and then Hour_Of_Day in 18.0 .. Bed_Hour - 0.5 and then Winter_Now);

   function Frost (H : Positive) return Boolean is
      Dusk : constant Long_Float := 24.0 * Long_Float'Floor (Now_Hours / 24.0) + Bed_Hour;
   begin
      return Castle.Climate.Temperature_At (Castle.Climate.Weather_At (Climate_Seed, Dusk), Hearth_Place (H).Z) <= 0.0;
   end Frost;

   function Waiting (H : Natural) return Boolean is
     (H in 1 .. N_Houses and then Occupied_Hovel (H) and then Hearth_Hours (H) = 0.0
      and then Hearth_Hand (H) = 0 and then Frost (H));

   --  The family has first call on its own evening. A stockhand can
   --  also serve a neighbour, including a household with no worker.
   function Next (I : Positive) return Natural is
      Mine : constant Natural := Home_Of (I);
      Best : Natural := 0;
      Short : Float := Float'Last;
   begin
      if Waiting (Mine) then
         return Mine;
      elsif Is_Hand (I) or else Is_Keeper (I) then
         for H in 1 .. N_Houses loop
            if Waiting (H) then
               declare
                  D : constant Float := Flat_Dist (Band (I).Pos, Hearth_Place (H));
               begin
                  if D < Short then
                     Best := H;
                     Short := D;
                  end if;
               end;
            end if;
         end loop;
      end if;
      return Best;
   end Next;

   --  Approach an exposed end of an actual stack. The top log stays
   --  there until Taking completes. Give ordinary deliveries priority.
   function Collect (I, H : Positive) return Boolean is
      M : Member renames Band (I);
      Tried : array (1 .. N_Cells) of Boolean := [others => False];
   begin
      for Attempt in 1 .. 4 loop
         declare
            Pl : Natural := 0;
            Short : Float := Float'Last;
         begin
            for C in 1 .. N_Cells loop
               if not Tried (C) and then Cells (C).Kind = Wood and then Cells (C).Count > 0
                 and then Cells (C).Made and then Cells (C).Outgoing = 0 and then Cells (C).Incoming = 0
                 and then not Cells (C).Closed and then not Under_Cart (C)
               then
                  declare
                     D : constant Float := Flat_Dist (M.Pos, Cells (C).Centre) + Flat_Dist (Cells (C).Centre, Hearth_Place (H));
                  begin
                     if D < Short then
                        Pl := C;
                        Short := D;
                     end if;
                  end;
               end if;
            end loop;
            exit when Pl = 0;
            Tried (Pl) := True;
            if Reach_End (M, Stack_At (Pl), Wood, Cells (Pl).Count, Pl, Castle.Nav.No_Footprint) then
               Release (M, I);
               M.Hearth_H := H;
               M.Cell := Pl;
               M.Due := 1;
               Cells (Pl).Outgoing := 1;
               M.Use_For := For_Store;
               M.State := To_Take;
               Note_Take (I, Pl, Camp_Use'Pos (For_Store) + 1);
               return True;
            end if;
         end;
      end loop;
      return False;
   end Collect;

   function Stance (H : Positive) return Vec3 is
     (if WR.Installed (Room_Of (H), EQ.Frame_Passage)
      then Castle.Domestic.Workshop_Stance (Hearth_Place (H), Room_Plan (H))
      else Hearth_Place (H) + Bench_Across (H) * 0.70);

   function Offer (I : Positive) return Boolean is
      M : Member renames Band (I);
      H : Natural := M.Hearth_H;
   begin
      M.Hearth_H := 0;
      if H > 0 and then M.Carried > 0 then
         if M.Carry = Wood and then M.Carried = 1 and then Occupied_Hovel (H) and then Hearth_Hours (H) = 0.0
           and then not Bedtime (M)
           and then Route_To (M, Stance (H), Refuse => True)
         then
            M.Spot := Hearth_Place (H);
            M.Hearth_H := H;
            M.State := To_Hearth;
            M.Work := 0.0;
            return True;
         end if;
         Remember_Failure (M, Hearth_Fail);
         return False;
      end if;
      if not Evening or else M.Carried /= 0 or else M.Job = Cook or else M.Site /= 0
        or else M.Tree /= 0 or else M.Farm_Z /= 0 or else M.Bee_Z /= 0 or else M.Row_Z /= 0
        or else M.Project /= EQ.No_Project or else M.Parcel.In_Hand or else Failed (M, Hearth_Fail)
      then
         return False;
      end if;
      if H = 0 then
         H := Next (I);
      elsif not Waiting (H) then
         return False;
      end if;
      if H = 0 or else Free_For_Building (Wood) <= Reserves (Wood) + Houses_Short (Wood) then
         return False;
      end if;
      if Task_Tools then
         M.Duty := Hands_Free;
         if Needs_Kit (M) then
            Seek_Kit (I, In_Person => True);
            if M.State = To_Kit then
               M.Hearth_H := H;
               return True;
            end if;
            return False;
         end if;
      end if;
      if Collect (I, H) then
         return True;
      end if;
      Remember_Failure (M, Hearth_Fail);
      return False;
   end Offer;

   function Within_Reach (M : Member; H : Positive) return Boolean is
     (abs (M.Pos.Z - M.Spot.Z) <= 0.30
      and then (Flat_Dist (M.Pos, M.Spot + Bench_Across (H) * 0.70) <= 0.22
                or else Flat_Dist (M.Pos, Stance (H)) <= 0.02));

   procedure Step (I : Positive) is
      M : Member renames Band (I);
      H : constant Positive := M.Hearth_H;
      Goal : constant Vec3 := M.Goal;
      Ok : Boolean;
      procedure Stop is
      begin
         Interrupt (M, I);
         Remember_Failure (M, Hearth_Fail);
      end Stop;
   begin
      if not Occupied_Hovel (H) or else Hearth_Hours (H) > 0.0 then
         Stop;
      elsif M.State = To_Hearth then
         Keep_Route_Good (M, Ok);
         if not Ok then
            Stop;
         elsif Walk (M, Goal, 0.0) then
            if not Within_Reach (M, H) then
               Stop;
            else
               M.State := At_Hearth;
               M.Work := 0.0;
            end if;
         end if;
      else
         M.Work := M.Work + Tick_S;
         if M.Work >= Tend_S then
            Houses (H).Warm_Until := Natural (Long_Float'Floor (Now_Hours * 60.0)) + Natural (Log_Hours * 60.0);
            M.Carried := 0;
            M.Carry := Nothing;
            M.Hearth_H := 0;
            M.State := Idle;
            M.Work := 0.0;
            M.Wait := 0.0;
         end if;
      end if;
   end Step;

   function Present return Boolean is
     ((for some I in 1 .. N_Members => Band (I).Hearth_H > 0)
      or else (for some H in 1 .. N_Houses => Hearth_Hours (H) > 0.0));

   function Valid return Boolean is
   begin
      for H in 1 .. N_Houses loop
         if Houses (H).Warm_Until /= 0 and then (not Houses (H).Built or else Houses (H).F.Kind /= CB.Hovel
           or else Hearth_Hours (H) <= 0.0 or else Hearth_Hours (H) > Log_Hours + 0.001)
         then
            return False;
         end if;
      end loop;
      for I in 1 .. N_Members loop
         declare
            M : Member renames Band (I);
            H : constant Natural := M.Hearth_H;
         begin
            if H = 0 then
               if M.State in To_Hearth | At_Hearth then
                  return False;
               end if;
            elsif H > N_Houses or else M.Is_Dead or else not Can_Work (I)
              or else Hearth_Hand (H) /= I or else M.Use_For /= For_Store
              or else M.Bee_Z > 0 or else M.Farm_Z > 0 or else M.Row_Z > 0 or else M.Produce.Farm > 0
              or else Houses (H).F.Kind /= CB.Hovel or else not Houses (H).Built or else Hearth_Hours (H) > 0.0
              or else (case M.State is
                          when To_Hearth | At_Hearth =>
                             M.Carried /= 1 or else M.Carry /= Wood or else M.Cell /= 0 or else M.Due /= 0
                               or else M.Spot /= Hearth_Place (H)
                               or else (M.State = At_Hearth and then
                                  (not (M.Work >= 0.0 and then M.Work < Tend_S) or else not Within_Reach (M, H))),
                          when To_Take | Taking =>
                             M.Carried /= 0 or else M.Cell not in 1 .. N_Cells or else Cells (M.Cell).Kind /= Wood
                               or else M.Due /= 1 or else Cells (M.Cell).Outgoing = 0,
                          when Idle | To_Kit | Exchanging | Servicing => M.Carried /= 0 and then (M.Carry /= Wood or else M.Carried /= 1),
                          when others => True)
            then
               return False;
            end if;
         end;
      end loop;
      return True;
   end Valid;
end Home_Fires;
