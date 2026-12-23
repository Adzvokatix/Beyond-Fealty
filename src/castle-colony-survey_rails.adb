separate (Castle.Colony)
procedure Survey_Rails (View : out Rail_Claims; Portion : Natural := 0; Except : Natural := 0) is
   V : constant Fresh_View := Fresh_Meat;
   procedure Allow_For (Lb : Positive; Promised : Natural := No_Rail) is
      Extra : constant Natural := Fresh_Of (Lb, View.Salt_Left) + Portion;
   begin
      if Extra > 0 and then View.Capacity > 0 then
         declare
            Z : constant Natural := (if Promised /= No_Rail then Promised else Room (View.Rails, Extra));
         begin
            if Z = No_Rail or else View.Rails (Z) < Extra then
               View.Rails := [others => 0];
            else
               View.Rails (Z) := View.Rails (Z) - Extra;
            end if;
         end;
      end if;
      View.Hung := View.Hung + Extra;
      View.Salt_Left := View.Salt_Left - Natural'Min (View.Salt_Left, Salt_For (Lb));
   end Allow_For;
begin
   View := (others => <>);
   View.Hung := V.Stored + V.Carried + V.Aboard;
   Measure_Rails (View.Rails, View.Capacity);
   View.Salt_Left := Free_Stock (Salt);
   if View.Capacity > 0 then
      for C of Cells (1 .. N_Cells) loop
         if C.Kind = Meat and then C.Zone <= N_Zones then
            View.Rails (C.Zone) := Integer'Max (0, View.Rails (C.Zone) - Cuts.Pounds (C.Fresh));
         end if;
      end loop;
   end if;
   for K in 1 .. N_Carcasses loop
      if Carcasses (K).Used then
         declare
            Z : Natural := No_Rail;
         begin
            for Hand of Band (1 .. N_Members) loop
               if Hand.Prize = K and then Hand.Cell in 1 .. N_Cells and then Hand.Cell2 /= 0 then
                  Z := Cells (Hand.Cell).Zone;
                  exit;
               end if;
            end loop;
            Allow_For (Deer_Lb (Carcasses (K).Class), Z);
         end;
      end if;
   end loop;
   for H of Band (1 .. N_Members) loop
      if H.State in Stalking | Aiming and then H.Prey /= Except
        and then H.Prey in View.Claimed'Range and then not View.Claimed (H.Prey)
        and then Castle.Herds.Alive (H.Prey)
      then
         View.Claimed (H.Prey) := True;
         Allow_For (Deer_Lb (Castle.Herds.Class_Of (H.Prey)));
      end if;
   end loop;
end Survey_Rails;
