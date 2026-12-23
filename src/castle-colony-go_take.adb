separate (Castle.Colony)
function Go_Take
  (I : Positive; K : Item_Kind; N : Positive; For_Use : Camp_Use; Source : Natural := 0) return Boolean is
   M : Member renames Band (I);
begin
   for Attempt in 1 .. 3 loop
      declare
         Best : constant Natural := (if Source > 0 then Source else Take_From (I, K, For_Use));
      begin
         if Best = 0 then
            return False;
         end if;
         if (if Work_Crews and then M.Site > 0 then Route_From_Site (M, Cells (Best).Centre, 0.6)
             else Route_To (M, Cells (Best).Centre, 0.6))
         then
            Release (M, I);
            M.Cell := Best;
            M.Due := Natural'Min (N, Cells (Best).Count - Cells (Best).Outgoing);
            --  A second batch elsewhere may be older than the next cut in this tub.
            if K = Meat and then For_Use = For_Pot then
               declare
                  Batch : constant Natural := Cuts.Same_Age (Cells (Best).Fresh, Cells (Best).Outgoing);
               begin
                  if Batch > 0 then
                     M.Due := Natural'Min (M.Due, Batch);
                  end if;
               end;
            end if;
            Cells (Best).Outgoing := Cells (Best).Outgoing + M.Due;
            M.Use_For := For_Use;
            M.State := To_Take;
            Note_Take (I, Best, Camp_Use'Pos (For_Use) + 1);
            return True;
         end if;
         Remember_Failure (M, Cell_Base + Best);
         exit when Source > 0;
      end;
   end loop;
   return False;
end Go_Take;
