separate (Castle.Colony)
function Go_Eat (I : Positive) return Boolean is
   M : Member renames Band (I);
   Desperate : constant Boolean := M.Fed < Very_Hungry and then (Failed (M, Fend_Id) or else Winter_Now);
   --  (what the winter store holds and what the cook keeps for the pot are
   --  left alone, but not by the starving with nothing to gather)
   Limit : constant Per_Kind := Food_Stores.Ready_To_Eat (Desperate);
   --  (Set_Rely_Food: a stockyard's places are not its to eat from; what lies there is brought to it)
   Yard_Shut : constant Boolean := not Desperate and then Give_Shut (I, For_Meal);
begin
   for K of Raw_Order loop
      for Attempt in 1 .. 3 loop
         declare
            Best   : Natural := 0;
            Best_D : Float := Float'Last;
         begin
            --  the winter store is left alone, but not by the starving with nothing to gather
            exit when Limit (K) = 0;
            for C in 1 .. N_Cells loop
               if Cells (C).Kind = K and then Cells (C).Count > Cells (C).Outgoing
                 and then not Failed (M, Cell_Base + C)
                 and then not (Yard_Shut and then Cells (C).Zone in 1 .. N_Zones and then Zones (Cells (C).Zone).Yard)
               then
                  declare
                     D : constant Float :=   --  (from an overflow place first)
                       Flat_Dist (M.Pos, Cells (C).Centre) - (if Cells (C).Overflow or else Cells (C).Closed then Overflow_Last else 0.0);
                  begin
                     if D < Best_D then
                        Best_D := D;
                        Best := C;
                     end if;
                  end;
               end if;
            end loop;
            exit when Best = 0;
            if Route_From_Site (M, Cells (Best).Centre, 0.6) then
               declare
                  C   : Cell renames Cells (Best);
                  Per : constant Positive := Raw_Food (K);
                  N   : constant Natural :=
                    Natural'Min (Limit (K), Natural'Min (C.Count - C.Outgoing, Items_For (Want_Points (M), Per)));
               begin
                  M.Cell := Best;
                  M.Ration := N * Per;
                  M.From_Pot := False;
                  C.Outgoing := C.Outgoing + N;
               end;
               M.State := To_Eat;
               Note_Take (I, Best, Eat_Use);
               return True;
            end if;
            Remember_Failure (M, Cell_Base + Best);
         end;
      end loop;
   end loop;
   return False;
end Go_Eat;
