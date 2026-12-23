separate (Castle.Colony)
procedure Begin_Huts is
begin
   --  Only the square has priority. Each order owns its ground already.
   --  Leave a full queue alone so a new order cannot evict a dwelling.
   for Z in 1 .. N_Zones loop
      exit when N_Houses + N_Lots >= Max_Houses;
      if Hut_Zone (Z) and then not Zones (Z).Built and then Fisheries.Hut_At (Z) = 0 then
         N_Houses := N_Houses + 1;
         Houses (N_Houses) :=
           (Zone => Z, Seed => Castle.Hash.Hash_2 (Band_Seed, 6_012, Z),
            F => Castle.Fisher_Huts.Design (Zones (Z).Shore).Frame, others => <>);
         Lvl_House (N_Houses) := (others => <>);
         Measure_House (N_Houses);
         Loose_Timber.Mark (Z);
         Zones_Ver := Zones_Ver + 1;
      end if;
   end loop;
end Begin_Huts;
