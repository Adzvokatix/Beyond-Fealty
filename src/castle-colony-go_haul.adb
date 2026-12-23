separate (Castle.Colony)
function Go_Haul (I, First : Positive) return Boolean is
   M : Member renames Band (I);
begin
   for Attempt in 1 .. 3 loop
      declare
         Best : constant Natural := (if Attempt = 1 then First else Nearest_Log (I));
      begin
         if Best = 0 then
            M.Why := No_Way;
            return False;
         end if;
         if Route_To (M, Piles (Best).Centre, 1.0) then
            Release (M, I);
            M.Pile := Best;
            Piles (Best).Claimed := Piles (Best).Claimed + 1;
            --  A second forester may lift a log for site clearance
            --  without taking over the cutter's remaining stack.
            if not Loose_Timber.Needed (Best) then
               Piles (Best).Owner := I;
            end if;
            M.State := To_Pile;
            return True;
         end if;
         Remember_Failure (M, Pile_Base_Id + Best);
         M.Why := No_Way;
      end;
   end loop;
   return False;
end Go_Haul;
