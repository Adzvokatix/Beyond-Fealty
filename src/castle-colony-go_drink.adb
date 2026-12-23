separate (Castle.Colony)
function Go_Drink (I : Positive) return Boolean is
   M : Member renames Band (I);
begin
   --  One person at the dipper. Let others get on with their day.
   for Attempt in 1 .. 3 loop
      declare
         Best : Natural := 0;
         Distance : Float := Float'Last;
      begin
         for K in 1 .. N_Cells loop
            if Can_Pour (Cells (K)) and then not Failed (M, Cell_Base + K) and then not Under_Cart (K)
              and then (for all J in 1 .. N_Members => Band (J).State not in To_Drink | Drinking
                        or else Band (J).Cell /= K)
            then
               declare
                  --  Finish an open pail in the old store before leaving.
                  D : constant Float := Flat_Dist (M.Pos, Cells (K).Centre)
                    - (if Cells (K).Served > 0 and then Cells (K).Closed then Overflow_Last else 0.0);
               begin
                  if D < Distance then
                     Best := K;
                     Distance := D;
                  end if;
               end;
            end if;
         end loop;
         exit when Best = 0;
         if Route_From_Site (M, Cells (Best).Centre, 0.65) then
            M.Cell := Best;
            M.State := To_Drink;
            return True;
         end if;
         Remember_Failure (M, Cell_Base + Best);
      end;
   end loop;
   return False;
end Go_Drink;
