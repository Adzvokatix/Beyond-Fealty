separate (Castle.Herds)
procedure Meet (Near : People; Opening : Boolean) is
   --  Parked groups remain implicit until the hunt opens or someone
   --  approaches. A camera crossing the same sector never calls Meet.
   type Party is array (Habitat.Member_Id) of Ranges.Animal;
   Considered : array (Habitat.Site_Id) of Boolean := [others => False];

   procedure Bring_In (Id : Habitat.Site_Id) is
      P : Vec3 := Ranges.Centre (Id);
      Group : Party;
      Free : Natural := Max_Deer - N_Deer;
   begin
      if Taken (Id) or else Considered (Id) or else N_Herds = Max_Herds or else not Known (P) then
         return;
      end if;
      Considered (Id) := True;
      for K in 1 .. N_Deer loop
         if not Deer (K).Alive then
            Free := Free + 1;
         end if;
      end loop;
      if Free < Habitat.Initial_Size then
         return;
      end if;

      --  Ground may have changed since world creation. Never accept a
      --  roof or treetop in place of the meadow, or split a group across
      --  the edge of loaded ground. Recheck at the next encounter.
      P.Z := Floor_Near (P.X, P.Y, P.Z, Deer_Wade_B);
      if P.Z < 0.0 or else not Can_Walk_Off (P) then
         return;
      end if;
      for I in Group'Range loop
         Group (I) := Ranges.At_Hour (Id, I, Now);
         declare
            Q : Vec3 renames Group (I).Feet;
         begin
            if not Known (Q) then
               return;
            end if;
            Q.Z := Floor_Near (Q.X, Q.Y, Q.Z, Deer_Wade_B);
            if Q.Z < 0.0 then
               return;
            end if;
         end;
      end loop;

      N_Herds := N_Herds + 1;
      Taken (Id) := True;
      declare
         H : Herd_Rec renames Herds (N_Herds);
      begin
         H := (Home => Id, Used => True, Node => P, Seed => Ranges.Family (Id),
               Bred_Year => Year_Of (Now), others => <>);
         H.Timer := 30.0 + 60.0 * Rnd (H);
      end;
      for A of Group loop
         Add_Deer (N_Herds, A.Feet, A.Male, A.Born, A.Seed,
                   Browsing => True, Direction => A.Facing, Activity => A.Act);
      end loop;
   end Bring_In;
begin
   if Opening then
      --  This is the extent of the work a hunter may take on. An
      --  animal's home, food and escape routes all belong to the land.
      Ranges.Nearby (Stake_At.X, Stake_At.Y, Range_M + 8.0, Bring_In'Access);
   end if;
   for Person of Near loop
      exit when N_Herds = Max_Herds;
      Ranges.Nearby (Person.P.X, Person.P.Y, Encounter_M, Bring_In'Access);
   end loop;
end Meet;
