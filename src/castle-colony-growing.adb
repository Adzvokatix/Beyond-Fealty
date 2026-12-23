separate (Castle.Colony)
package body Growing is
   --  The seven young arrivals share one date. The settlement already
   --  keeps it for the second morning's storehouse order. A household
   --  without that order still needs a first morning.
   Last_Day : Integer := -1;

   procedure Dress_For_Age (M : in out Member; Days : Natural) is
      use Castle.Bodies;
      Age : Float;
   begin
      if M.Child then
         declare
            First : constant Float := Random_Genome (M.Seed, Child => True).Age;
            Years : constant Float := (Working_Age - First)
              * Float (Natural'Min (Days, Childhood_Days - 1)) / Float (Childhood_Days);
         begin
            --  A change of stature at each birthday. Keep the starting
            --  height until then, even if a birthday falls during sleep.
            Age := Float'Max (First, Float'Floor (First + Years));
         end;
      else
         Age := Working_Age + Float ((Days - Childhood_Days) / Castle.Climate.Days_Per_Year);
      end if;
      if M.G.Age /= Age then
         M.G := Random_Genome (M.Seed, At_Age => Age);
      end if;
   end Dress_For_Age;

   procedure Restore is
   begin
      Last_Day := -1;
      if Household_Start and then Stake_Day >= 0 then
         Last_Day := Farm_Day;
         for J in 1 .. N_Members loop
            if Offspring (J) then
               Dress_For_Age (Band (J), Natural'Max (Last_Day - Stake_Day, 0));
            end if;
         end loop;
      end if;
   end Restore;

   procedure Morning is
   begin
      if Stake_Day < 0 then
         Stake_Day := Farm_Day;
         Restore;
      elsif Last_Day /= Farm_Day then
         Restore;
      end if;
   end Morning;

   procedure Join_Work (I : Positive) is
      M : Member renames Band (I);
      Food : constant Float := M.Fed * Belly_Points (M);
   begin
      --  At a free decision, after finishing any meal, drink or bed
      --  delivery. The house, pallet, name and practiced skills stay.
      M.Role := Grown_Child;
      M.Child := False;
      M.Empty_H := 0.0;
      M.Fed := Food / Belly_Points (M);
      Dress_For_Age (M, Farm_Day - Stake_Day);
      --  Familiarity with a parent's livelihood can lift a beginner's
      --  level. Two parents in a single trade give the stronger example.
      if Skills_On then
         for P of Band (1 .. N_Members) loop
            if P.Household = M.Household and then P.Role in Core_Serf | Working_Spouse
              and then not P.Is_Dead and then Has_Skill (P.Job)
            then
               declare
                  S : constant Skill_Kind := Job_Skill (P.Job);
               begin
                  M.Skill (S) := Long_Float'Max (M.Skill (S), P.Skill (S) / 3.0);
               end;
            end if;
         end loop;
      end if;
      --  A field hand can start with empty hands. Acquiring a skilled
      --  trade later uses the same equipment queue as any other worker.
      Set_Job (I, Gatherer, By => No_One);
      Stock_Stale := True;
   end Join_Work;
end Growing;
