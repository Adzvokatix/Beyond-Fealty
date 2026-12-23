separate (Castle.Colony)
function Go_Store (I : Positive) return Boolean is
   M : Member renames Band (I);
   Hauls  : constant Boolean := M.Use_For = For_Staging;   --  a stockhand's load off a stockpile: the staging alone
   --  the stockman, and a stockhand with anything else: a place fitted out for it first
   Keeper : constant Boolean := (Is_Keeper (I) or else Is_Hand (I)) and then not Hauls;
   --  Send seed to an undersupplied farm and nearby logs to the woodcutter's yard.
   --  If the route fails, retry by distance so a reachable mixed pile still works.
   Seed_Cell : constant Natural :=
     (if M.Use_For = For_Store and then M.Produce.Farm = 0 and then M.Carry in Sowing_Seed and then M.Carried > 0
      then Seeds.Place (I, M.Carry, M.Carried) else 0);
   --  The fetch target survives release of the tree and a save with
   --  a part basket. Recheck ownership in case the player changed it.
   Fruit_Zone : constant Natural :=
     (if not Keeper and then M.Use_For = For_Store and then M.Carry = Apples and then M.Fetch = Apples
      then Orchards.Nearest (Integer (M.Tgt.X), Integer (M.Tgt.Y)) else 0);
   Local_Log : constant Boolean :=
     Node_Stores_On and then not Keeper and then M.Use_For = For_Store and then M.Carry = Wood;
begin
   for Attempt in 1 .. 3 loop
      declare
         Best : Natural := 0;
         Best_D : Float := Float'Last;
         Best_Local : Boolean := False;
      begin
         for K in 1 .. N_Cells loop
            declare
               C : Cell renames Cells (K);
            begin
               if ((K = Seed_Cell and then Attempt = 1)
                   or else Takes (K, M.Carry, M.Carried, Keeper, Only_Staging => Hauls)
                   or else (Keeper and then Keeps (K, M.Carry, M.Carried)))
                 and then not Failed (M, Cell_Base + K)
               then
                  declare
                     Local : constant Boolean :=
                       Attempt = 1 and then (K = Seed_Cell
                         or else (Fruit_Zone > 0 and then C.Zone = Fruit_Zone and then not C.Overflow)
                         or else ((M.Carry = Hay or else M.Produce.Farm = C.Zone) and then Seeds.Farm (C.Zone))
                         --  (whoever has it on the granary's own lot, wherever it was taken up; but seed for a
                         --  farm that is short of it goes there, or whoever lifted it at the hatch put it back)
                         or else (C.Fit = Crib and then Seed_Cell = 0
                          and then Lot_Distance (B (M.Pos.X), B (M.Pos.Y), Zones (C.Zone)) <= Crib_Near_M)
                         or else (Local_Log and then not C.Overflow and then Works_At_Node (C.Zone, M.Job)
                          and then Lot_Distance (B (M.Pos.X), B (M.Pos.Y), Zones (C.Zone)) <= Yard_Wood_M));
                     --  (an overflow place only when no ordinary place takes it)
                     --  (and an empty place in the square's corners only when no place there that holds its kind
                     --  has room: they are few, and a kind laid down a load to a place has them all in three days)
                     --  (and of a farm's places its granary's own before the open ground)
                     D : constant Float := Flat_Dist (M.Pos, C.Centre) + (if C.Overflow then Overflow_Last else 0.0)
                       - (if (Keeper and then C.Fit not in Ground | Crib) or else (Local and then C.Fit = Crib)
                          then Overflow_Last else 0.0)
                       + (if C.Zone > 0 and then C.Zone = Camp_Zone_N and then C.Kind = Nothing then Corner_Gather_M
                          else 0.0);
                  begin
                     if (if Local /= Best_Local then Local else D < Best_D) then
                        Best_D := D;
                        Best := K;
                        Best_Local := Local;
                     end if;
                  end;
               end if;
            end;
         end loop;
         if Best = 0 then
            if Store_Now.First_Full < 0.0 then
               Store_Now.First_Full := Now_Hours;      --  (a measure)
            end if;
            M.Why := No_Room;
            return False;
         end if;
         if Route_To (M, Cells (Best).Centre, 0.6) then
            if Cells (Best).Overflow then
               Store_Now.Overflow_Loads := Store_Now.Overflow_Loads + 1;   --  (a measure)
            end if;
            --  (measures: what the band brings to a stockyard, by where it is to put it)
            if not Keeper and then Cells (Best).Zone in 1 .. N_Zones and then Zones (Cells (Best).Zone).Yard then
               if Cells (Best).Fit = Staging then
                  Staging_In_N := Staging_In_N + 1;
               elsif Cells (Best).Fit /= Water_Barrel then
                  Yard_In_N := Yard_In_N + 1;
               end if;
            end if;
            if Moving_Out (I) then                      --  (a measure: a load out of a stockyard ordered removed)
               if not (Cells (Best).Zone in 1 .. N_Zones and then Zones (Cells (Best).Zone).Yard)
                 or else Cells (Best).Fit = Staging
               then
                  Yard_Astray_N := Yard_Astray_N + 1;
               end if;
               Moving_Out (I) := False;
            end if;
            M.Cell := Best;
            Cells (Best).Kind := M.Carry;
            Cells (Best).Incoming := Cells (Best).Incoming + M.Carried;
            M.State := To_Store;
            return True;
         end if;
         Remember_Failure (M, Cell_Base + Best);
         M.Why := No_Way;
      end;
   end loop;
   return False;
end Go_Store;
