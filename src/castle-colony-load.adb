separate (Castle.Colony)
procedure Load (B : Bytes; Ok : out Boolean) is
   Pos : Natural := B'First;
   --  The scenario sets the policy for future orders before loading.
   Clear_New_Plots : constant Boolean := Clear_Carts_On;
   Clear_Logs      : constant Boolean := Clear_Timber_On;

   function Get (Count : Positive) return Unsigned_64 is
      V : Unsigned_64 := 0;
   begin
      if Pos + Count - 1 > B'Last then
         raise Bad_Save;
      end if;
      for K in 0 .. Count - 1 loop
         V := V or Shift_Left (Unsigned_64 (B (Pos + K)), 8 * K);
      end loop;
      Pos := Pos + Count;
      return V;
   end Get;
   function Get_F return Float is (Bits_F32 (Unsigned_32 (Get (4))));
   function Get_V return Vec3 is
      X : constant Float := Get_F;
      Y : constant Float := Get_F;
      Z : constant Float := Get_F;
   begin
      return (X, Y, Z);
   end Get_V;
   function Get_B return Boolean is (Get (1) /= 0);
   function Checked_Flag return Boolean is
      Flag : constant Unsigned_64 := Get (1);
   begin
      if Flag > 1 then
         raise Bad_Save;
      end if;
      return Flag = 1;
   end Checked_Flag;
   --  Check the bits before any floating-point arithmetic, including
   --  the unit-length test. Invalid saves can contain NaNs or infinities.
   function Component (Bound : Float) return Float is
      Bits : constant Unsigned_32 := Unsigned_32 (Get (4));
   begin
      if (Bits and 16#7FFF_FFFF#) > F32_Bits (Bound) then
         raise Bad_Save;
      end if;
      return Bits_F32 (Bits);
   end Component;
   function Get_Base return Vec3 is
      X : constant Float := Component (Float (Size_M));
      Y : constant Float := Component (Float (Size_M));
      Z : constant Float := Component (Float (Height_M));
   begin
      if X < 0.0 or else Y < 0.0 or else Z < 0.0 then
         raise Bad_Save;
      end if;
      return (X, Y, Z);
   end Get_Base;
   function Get_Cast return FB.Spot is
      pragma Unsuppress (All_Checks);
      P : FB.Spot;
   begin
      P.Feet := Get_Base;
      P.Head := P.Feet + (0.0, 0.0, FB.Head_M);
      P.Target := Get_Base;
      P.Depth_M := Component (Float (Height_M));
      P.Kind := Castle.Maps.Water_Kind'Val (Get (1));
      P.Downstream := Castle.Maps.Flow_Dir (Integer (Get (1)) - 1);
      return P;
   end Get_Cast;
   function Get_Shore return Fisheries.Shore.Site is
      pragma Unsuppress (All_Checks);
      Centre : constant Vec3 := Get_Base;
      Way : constant Fisheries.Shore.Front_Way := Natural (Get (1));
      Stand : constant FB.Spot := Get_Cast;
   begin
      return Fisheries.Shore.Restore (Centre, Way, Stand);
   end Get_Shore;
   procedure Get_Fishing is
      pragma Unsuppress (All_Checks);
      N : constant Natural := Natural (Get (1));
      Previous : Natural := 0;
      List : FG.Grounds;
   begin
      if N not in 1 .. List'Length then
         raise Bad_Save;
      end if;
      for I in 1 .. N loop
         declare
            Id : constant Natural := Natural (Get (1));
         begin
            if Id <= Previous or else Id not in List'Range then
               raise Bad_Save;
            end if;
            Previous := Id;
            declare
               G : FG.Ground renames List (Id);
            begin
               G.X := Component (Float (Size_M));
               G.Y := Component (Float (Size_M));
               G.Count := Natural (Get (1));
               if G.Count = 0 then
                  raise Bad_Save;
               end if;
               for Rod in 1 .. G.Count loop
                  G.Rods (Rod) := Get_Cast;
               end loop;
            end;
         end;
      end loop;
      if not FG.Valid (List) then
         raise Bad_Save;
      end if;
      Fishing_Land := List;
   end Get_Fishing;

   With_Lake, With_Posts, With_Smoke, With_Shores, With_Lodges : Boolean;
   With_Rods, With_Catch, With_Fishing, With_Early, With_Rack, With_Granary, With_Compost, With_Cleanout : Boolean;
   Found_Cleanout : Boolean := False;
   Found_Compost : Boolean := False;
   procedure Get_Heap (Z : Positive) is
      D : Muck_Store renames Zones (Z).Dung;
      Fresh : constant Natural := Natural (Get (1));
      Ripe : constant Natural := Natural (Get (1));
      Day : constant Unsigned_64 := Get (4);
      Dropped : constant Unsigned_64 := Get (4);
      Today : constant Unsigned_64 := Unsigned_64'Min (Unsigned_64 (Farm_Day) + 1, Unsigned_64 (Natural'Last));
   begin
      if Fresh + Ripe > Heap_Limit or else (Day > 0) /= (Fresh > 0)
        or else Day > Today or else Dropped > Today
      then
         raise Bad_Save;
      end if;
      if Fresh + Ripe > 0 or else Dropped > 0 then
         if not Stable_In_Service (Z) then
            raise Bad_Save;
         end if;
         Found_Compost := True;
         D.Fresh := Fresh;
         D.Ripe := Ripe;
         D.Day := Natural (Day);
         D.Dropped := Natural (Dropped);
         if Dropped > 0 then
            D.Loose := Get_Base;
         end if;
      end if;
      if With_Cleanout then
         for Bay in 1 .. Zones (Z).Bays loop
            declare
               When_Left : constant Unsigned_64 := Get (4);
            begin
               if When_Left > 0 then
                  if When_Left > Today or else Zones (Z).Wear (Bay) = 0 or else not Stable_In_Service (Z) then
                     raise Bad_Save;
                  end if;
                  D.Sweepings (Bay) := (Natural (When_Left), Get_Base);
                  Found_Cleanout := True;
               end if;
            end;
         end loop;
      end if;
   end Get_Heap;
   function Get_Heading return Vec3 is
      X : constant Float := Component (1.0001);
      Y : constant Float := Component (1.0001);
   begin
      if abs (X * X + Y * Y - 1.0) > 0.0001 then
         raise Bad_Save;
      end if;
      return (X, Y, 0.0);
   end Get_Heading;
   function Bay_Hand (M : Member) return Boolean is
     (not M.Is_Dead and then M.Role in Worker_Role and then M.Carried = 0
      and then M.Carried_Stew = 0 and then not M.Parcel.In_Hand
      and then M.Rung_Site = 0 and then M.Lift_Tick = 0 and then M.Ladder_Log = 0);
   procedure Get_Trip is
      Code : constant Natural := Natural (Get (1));
      T : Bay_Trip;
   begin
      if Code not in Bay_Phase'Pos (Left_On_Ground) .. Bay_Phase'Pos (Lowering_Bay) then
         raise Bad_Save;
      end if;
      T.Phase := Bay_Phase'Val (Code);
      T.Rack.Base := Get_Base;
      T.Rack.Forward := Get_Heading;
      T.Rack.Rungs := Worksite.Packed_Rungs;
      if T.Phase /= Left_On_Ground then
         T.Hand := Natural (Get (1));
         T.Lift := Natural (Get (1));
         T.Heading := Get_Heading;
         if T.Hand not in 1 .. N_Members or else T.Lift > Bay_Lift_Ticks
           or else (T.Lift > 0 and then T.Phase not in Lifting_Bay | Lowering_Bay)
         then
            raise Bad_Save;
         end if;
         declare
            M : Member renames Band (T.Hand);
         begin
            M.Prev := Get_Base;
            --  A reassignment can leave the worker idle without a
            --  site for one tick, even on the way out to the wall.
            if not Bay_Hand (M) or else M.Stage_Tick > 0 or else M.Grain > 0
              or else M.State not in Idle | To_Site
              or else (M.State = To_Site and then (M.Site = 0 or else T.Phase in Returning_Bay | Lowering_Bay))
            then
               raise Bad_Save;
            end if;
         end;
      end if;
      if T.Phase in Seeking_Bay .. Carrying_Bay then
         declare
            Rungs : constant Natural := Natural (Get (1));
         begin
            if Rungs not in 2 .. 12 then
               raise Bad_Save;
            end if;
            T.Wall.Rungs := Rungs;
         end;
         T.Wall.Base := Get_Base;
         T.Wall.Forward := Get_Heading;
      end if;
      Portable := T;
   end Get_Trip;
   procedure Get_Deck (M : in out Member) is
      Side : constant Natural := Natural (Get (1));
      Tick : constant Natural := Natural (Get (1));
      Previous : constant Natural := Natural (Get (1));
      Goal : constant Natural := Natural (Get (1));
   begin
      --  The extension stays on the same side through packing.
      --  Reassignment may turn the worker back between two steps.
      if Side not in 1 .. 2 or else Tick > Deck_Ticks or else Previous > Deck_Ticks or else Goal > Deck_Ticks
        or else abs (Tick - Previous) > 1 or else Goal mod Scaffold_Step_Ticks /= 0
        or else (M.Stage_Tick /= Stage_Length (M.Stage) and then (Tick > 0 or else Previous > 0 or else Goal > 0))
      then
         raise Bad_Save;
      end if;
      M.Wing := (if Side = 1 then -1 else 1);
      M.Side_Tick := Tick;
      M.Prev_Side := Previous;
      M.Side_Goal := Goal;
   end Get_Deck;
   Version : Natural;
   With_Deck, With_Trip, With_Setup, With_Scaffolds, With_Other_Feed, With_Grown : Boolean;
   First_Feed : Feed_Stock;
   Tools_Off : Unsigned_64 := 0;
   With_Apiary, Expanded, Heated, Longer, With_Counsel : Boolean;
   Last_Kind : Item_Kind;
   function Get_Kind return Item_Kind is
      Code : constant Natural := Natural (Get (1));
   begin
      --  An old narrow cart table does not limit the goods in a
      --  ground cell. Seed sacks can coexist with the older earth jobs.
      if Code > Item_Kind'Pos (if With_Catch then Fish elsif With_Apiary then Wax else Hay) then
         raise Bad_Save;
      end if;
      return Item_Kind'Val (Code);
   end Get_Kind;
   Contoured, Planted, Banked, Harvest, With_Hay, In_Work, Surveyed, Dated, Aside, Addressed, Clearance : Boolean;
   use type Agr.Crop_Kind;
   procedure Get_Cuts (Stock : in out Cuts.Stock; Count : Natural) is
      N : constant Natural := Natural (Get (2));
      Last : Natural := 0;
   begin
      if N > Count or else N > Stock.Capacity then
         raise Bad_Save;
      end if;
      for P in 1 .. N loop
         declare
            Cut : constant Natural := Natural (Get (4));
         begin
            if Cut = 0 or else Cut > Tick_N or else Cut < Last then
               raise Bad_Save;
            end if;
            Cuts.Add (Stock, 1, Cut);
            Last := Cut;
         end;
      end loop;
   end Get_Cuts;
   --  Version 88 used a single flag for table (0) or stool (1).
   function Get_Furniture return EQ.Furniture is
      Code : constant Natural := Natural (Get (1));
   begin
      if With_Smoke and then Code = EQ.Project'Pos (EQ.Make_Smoking_Rack) - EQ.Project'Pos (EQ.Make_Table) then
         return EQ.Make_Smoking_Rack;
      elsif Code > (if Version = 88 then 1 else 2) then
         raise Bad_Save;
      end if;
      return EQ.Project'Val (EQ.Project'Pos (EQ.Make_Table) + Code);
   end Get_Furniture;
   --  Earth retains its item number so old saves can be read unaltered.
   --  Discard only the obsolete cargo and its errands, after decoding the
   --  whole save. Terrain edits, tools and other loads stay where they are.
   procedure Retire_Earth is
      function Earth_Cell (M : Member) return Boolean is
        (M.Cell in 1 .. N_Cells and then Cells (M.Cell).Kind = Earth);
   begin
      Sod_Bits := 0;
      Reserves (Earth) := 0;
      for T of Trains loop
         if T.Leader in 1 .. N_Members and then T.Leg in 33 | 36 and then T.Phase in 1 .. 4 then
            declare
               M : Member renames Band (T.Leader);
            begin
               --  The team is still hitched. Reconsider the next load
               --  at this stop instead of disbanding the train.
               if M.Carry = Earth or else (T.Leg = 33 and then T.Phase <= 2 and then Earth_Cell (M)) then
                  T.Phase := 0;
                  M.Cell := 0;
                  M.Route.N := 0;
                  M.Work := 0.0;
               end if;
            end;
         end if;
      end loop;
      for M of Band (1 .. N_Members) loop
         if M.Carry = Earth or else M.Use_For = For_Floor
           or else (M.State in To_Take | Taking and then Earth_Cell (M))
         then
            if M.Carry = Earth then
               M.Carry := Nothing;
               M.Carried := 0;
            end if;
            M.Use_For := For_Store;
            if M.State in To_Take | Taking | To_Store | Storing then
               M.Cell := 0;
               M.Due := 0;
               M.Route.N := 0;
               M.Work := 0.0;
               M.State := Idle;
               M.Wait := 0.0;
            end if;
         end if;
      end loop;
      for C of Cells (1 .. N_Cells) loop
         if C.Kind = Earth then
            C.Kind := Nothing;
            C.Count := 0;
            C.Incoming := 0;
            C.Outgoing := 0;
         end if;
      end loop;
      for C of Carts (1 .. N_Carts) loop
         if C.Load (Earth) > 0 then
            C.Load (Earth) := 0;
            C.Loads := 0;
            for K in Item_Kind loop
               if C.Load (K) > 0 then
                  C.Loads := C.Loads + 1 + (C.Load (K) - 1) / Positive (Carry_Limit (K));
               end if;
            end loop;
         end if;
      end loop;
   end Retire_Earth;

   --  (blobs 66 to 68) The members saved as helping to unload a stockhand's cart: the two states after Leading,
   --  taken out on his word of 2026-12-04.  Each is read as idle, and what it holds goes to the staging by hand,
   --  as when it left off; the stockhand that stood holding the horse for them unloads on (blob 66, below).
   Helped : array (1 .. Max_Members) of Boolean := [others => False];
begin
   Reset;
   Clear_Carts_On := Clear_New_Plots;
   Clear_Timber_On := Clear_Logs;
   Ok := False;
   Version := Natural (Get (2));
   if Version = Loose_Version then
      Drops_N := Natural (Get (1));
      if Drops_N not in 1 .. Max_Members then
         raise Bad_Save;
      end if;
      for K in 1 .. Drops_N loop
         Dropped_Fish (K).Place := Get_Base;
         Dropped_Fish (K).Count := Natural (Get (1));
         if Dropped_Fish (K).Count not in 1 .. Carry_Limit (Fish) or else Dropped_Fish (K).Place.Z <= 0.0 then
            raise Bad_Save;
         end if;
      end loop;
      Version := Natural (Get (2));
   end if;
   With_Lake := Version = Lake_Version;
   if With_Lake then
      Version := Natural (Get (2));
   end if;
   With_Posts := Version = Post_Version;
   if With_Posts then
      Version := Natural (Get (2));
   end if;
   With_Smoke := Version = Smoke_Version;
   if With_Smoke then
      Version := Natural (Get (2));
   end if;
   With_Shores := Version = Shore_Version;
   if (With_Lake or With_Posts) and then not (With_Shores and With_Smoke) then
      raise Bad_Save;
   end if;
   if With_Shores then
      Version := Natural (Get (2));
   end if;
   With_Lodges := Version = Lodge_Version;
   if With_Lodges then
      Lodges.Reach := Get_F;
      Version := Natural (Get (2));
   end if;
   With_Rods := Version = Rod_Version;
   if With_Rods then
      declare
         pragma Unsuppress (All_Checks);
      begin
         for R of Poles loop
            R.Doing := AG.Step'Val (Get (1));
            R.Hand := Natural (Get (1));
            R.Bank := Natural (Get (1));
            R.Place := Natural (Get (1));
            if With_Lake then
               R.Lake := Natural (Get (2));
            elsif R.Doing in AG.To_Lake .. AG.Hanging then
               raise Bad_Save;
            end if;
            R.Loose := Get_Base;
         end loop;
      end;
      if AG.All_In (Poles) then
         raise Bad_Save;
      end if;
      Version := Natural (Get (2));
   end if;
   With_Catch := Version = Catch_Version;
   if With_Catch then
      Demand (Fish) := Natural (Get (2));
      Reserves (Fish) := Natural (Get (2));
      In_Pot_N (Fish) := Natural (Get (4));
      Version := Natural (Get (2));
   end if;
   With_Fishing := Version = Fishing_Version;
   if With_Fishing then
      Get_Fishing;
      Version := Natural (Get (2));
   end if;
   With_Early := Version = Early_Version;
   if With_Early then
      Version := Natural (Get (2));
   end if;
   With_Rack := Version = Rack_Delivery_Version;
   if With_Rack then
      declare
         pragma Unsuppress (All_Checks);
      begin
         Rack_Move.Phase := RD.Stage'Val (Get (1));
         Rack_Move.Target.Base := Get_Base;
         Rack_Move.Target.X := Get_Heading;
         if RD.Pending (Rack_Move) then
            if Rack_Move.Phase in RD.Folding | RD.Moving then
               Rack_Move.Origin.Base := Get_Base;
               Rack_Move.Origin.X := Get_Heading;
            end if;
            Rack_Move.Next := Train_Goods.Rack_Load'Val (Get (1));
            Rack_Move.Hand := Natural (Get (2));
            Rack_Move.Relief := Natural (Get (2));
            Rack_Move.Loose := Get_Base;
            for N of Rack_Move.Items loop
               N := Natural (Get (2));
            end loop;
         end if;
      end;
      Version := Natural (Get (2));
   end if;
   With_Granary := Version = Granary_Version;
   if With_Granary then
      Version := Natural (Get (2));
   end if;
   With_Cleanout := Version = Cleanout_Version;
   With_Compost := With_Cleanout or else Version = Compost_Version;
   if With_Compost then
      Version := Natural (Get (2));
   end if;
   With_Deck := Version = Scaffold_Deck_Version;
   With_Trip := Version = Scaffold_Trip_Version;
   With_Setup := Version = Scaffold_Setup_Version;
   With_Scaffolds := With_Deck or else With_Setup or else Version = Scaffold_Version;
   if With_Trip or else With_Scaffolds then
      Version := Natural (Get (2));
   end if;
   With_Other_Feed := Version = Manger_Version;
   if With_Other_Feed then
      Version := Natural (Get (2));
   end if;
   With_Grown := Version = Growth_Version;
   if With_Grown then
      Version := Natural (Get (2));
   end if;
   if Version = Tool_Rules_Version then
      Tools_Off := Get (1);
      if Tools_Off not in 1 .. 7 then
         raise Bad_Save;
      end if;
      Version := Natural (Get (2));
   end if;
   With_Counsel := Version = Counsel_Version;
   if With_Counsel then
      Version := Natural (Get (2));
   end if;
   Longer := Version = Long_Version;
   if Longer then
      Version := Natural (Get (2));
   end if;
   Heated := Version = Ember_Version;
   if Heated then
      Version := Natural (Get (2));
   end if;
   Expanded := Version = Expanded_Version;
   if Expanded then
      Version := Natural (Get (2));
   end if;
   With_Apiary := Version = Apiary_Version;
   if With_Apiary then
      Version := Natural (Get (2));
   end if;
   Contoured := Version = Pasture_Version;
   if Contoured then
      Version := Natural (Get (2));
   end if;
   Planted := Version = Orchard_Version;
   if Planted then
      Version := Natural (Get (2));
   end if;
   Banked := Version = Pen_Bank_Version;
   if Banked then
      Version := Natural (Get (2));
   end if;
   Harvest := Version = Harvest_Version;
   if Harvest then
      Version := Natural (Get (2));
   end if;
   With_Hay := Version = Hay_Version;
   if With_Hay then
      First_Feed.Staged_Hay := Natural (Get (2));
      First_Feed.Trough_Hay := Natural (Get (2));
      Version := Natural (Get (2));
   end if;
   In_Work := Version = Sowing_Version;
   if In_Work then
      Version := Natural (Get (2));
      if Version /= Fields_Version then
         raise Bad_Save;
      end if;
   end if;
   Surveyed := Version = Fields_Version;
   if (Expanded or else Longer) and then not Surveyed then
      raise Bad_Save;
   end if;
   if Surveyed then
      Version := Natural (Get (2));
   end if;
   Dated := Version = Cuts_Version;
   if Dated then
      Version := Natural (Get (2));
   end if;
   Aside := Version = Verge_Version;
   if Aside then
      Version := Natural (Get (2));
   end if;
   Addressed := Version = Address_Version;
   if Addressed then
      Version := Natural (Get (2));
   end if;
   Clearance := Version = Timber_Version;
   if Clearance then
      Version := Natural (Get (2));
   end if;
   if Version not in 1 .. Save_Version or else Version in 18 .. 29 or else (With_Smoke and then Version < 90) then
      return;                       --  (18 to 25: housing before the stockpile's first pass: not read)
   end if;
   Last_Kind := (if With_Catch then Fish elsif With_Apiary then Wax elsif With_Hay then Hay
                 elsif Version >= 110 then Vegetable_Seed else Ladder);
   Tick_N := Natural (Get (4));
   Left_Over := Get_F;
   Now_Hours := Bits_F64 (Get (8));
   Stake_Set := Get_B;
   if (With_Lodges or else With_Rods or else With_Fishing or else With_Catch) and then not Stake_Set then
      raise Bad_Save;
   end if;
   Stake_At := Get_V;
   Band_Seed := Get (8);
   N_Paths := Natural (Get (2));
   for K in 1 .. N_Paths loop
      Path_List (K).A := Get_V;
      Path_List (K).B := Get_V;
   end loop;
   N_Cells := Natural (Get (2));
   for K in 1 .. N_Cells loop
      Cells (K).Centre := Get_V;
      Cells (K).Kind := Get_Kind;
      Cells (K).Count := Natural (Get (4));
      Cells (K).Incoming := 0;
      Cells (K).Outgoing := 0;
      Cells (K).Served := 0;
   end loop;
   for K in 1 .. Natural (Get (4)) loop
      declare
         X : constant Integer := Integer (Get (2));
         Y : constant Integer := Integer (Get (2));
      begin
         Indexed (X, Y) := True;
      end;
   end loop;
   N_Bushes := Natural (Get (4));
   for K in 1 .. N_Bushes loop
      declare
         Bu : Bush renames Bushes (K);
      begin
         Bu.Centre := Get_V;
         Bu.Radius := Get_F;
         Bu.N := Natural (Get (2));
         for J in 1 .. Bu.N loop
            Bu.Blocks (J).X := Integer_16 (Get (2));
            Bu.Blocks (J).Y := Integer_16 (Get (2));
            Bu.Blocks (J).Z := Integer_16 (Get (2));
         end loop;
         Bu.Ripe := Natural (Get (2));
         Bu.Regrow_At := Bits_F64 (Get (8));
         Bu.Reserved_By := 0;
         for J in 1 .. Bu.N loop
            Bush_Of.Include (Key_Of (Integer (Bu.Blocks (J).X), Integer (Bu.Blocks (J).Y),
                                     Integer (Bu.Blocks (J).Z)), K);
         end loop;
      end;
   end loop;
   N_Members := Natural (Get (1));
   if Tools_Off /= 0 and then (Version < 110 or else N_Members = 0) then
      raise Bad_Save;
   end if;
   for I in 1 .. N_Members loop
      declare
         M : Member renames Band (I);
      begin
         M := (others => <>);
         M.Seed := Get (8);
         M.Child := Get_B;
         M.Elder := Get_B;
         if Version >= 109 then
            M.Household := Natural (Get (1));
            declare
               Code : constant Natural := Natural (Get (1));
            begin
               if Code > Household_Role'Pos (if With_Grown then Grown_Child else Lord) then
                  raise Bad_Save;
               end if;
               M.Role := Household_Role'Val (Code);
               if M.Role = Grown_Child and then
                 (M.Elder or else I not in Arrivals + Spouses + 1 .. Arrivals + Spouses + Children
                  or else M.Household /= (I - Arrivals - Spouses - 1) mod Spouses + 1)
               then
                  raise Bad_Save;
               end if;
            end;
            if M.Household not in 1 .. N_Members or else M.Child /= (M.Role = Young_Child) then
               return;
            end if;
         end if;
         M.G := Castle.Bodies.Random_Genome (M.Seed, Child => M.Child, Elder => M.Elder);
         M.Name := Natural (Get (1));
         M.Job := Job_Kind'Val (Get (1));
         if M.Role not in Worker_Role and then M.Job /= Unassigned then
            return;
         end if;
         M.Pos := Get_V;
         M.Prev := M.Pos;
         declare
            V : constant Natural := Natural (Get (1));
         begin
            if Version in 66 .. 68 and then V in Task_State'Pos (Leading) + 1 .. Task_State'Pos (Leading) + 2 then
               M.State := Idle;                     --  (a builder helping to unload a cart: Helped, above)
               Helped (I) := True;
            else
               M.State := Task_State'Val (V);
               if (Version < 111 and then M.State in To_Drink | Drinking)
                 or else (Version < 115 and then M.State in Camp_Trip)
                 or else (Version < 116 and then M.State in Tent_Job)
                 or else (not Aside and then M.State in Verge_Trip)
                 or else (not In_Work and then M.State in Field_Trip)
                 or else (not With_Apiary and then M.State in To_Hive | At_Hive)
                 or else (not With_Lodges and then M.State in To_Lodge | To_Lookout)
                 or else (not With_Rods and then M.State = Angling_Trip)
                 or else (not Heated and then M.State in To_Hearth | At_Hearth)
                 or else (not Planted and then M.State in To_Orchard | Planting)
                 or else (not With_Hay and then M.State in Mowing | Lifting_Hay)
                 or else (not Harvest and then M.State in Pulling_Roots | Cutting_Grain)
               then
                  raise Bad_Save;
               end if;
            end if;
         end;
         M.Why := Why_Idle'Val (Get (1));
         if M.Why = In_Conversation and then (not With_Counsel or else M.Role /= Priest) then
            raise Bad_Save;
         end if;
         M.Bush := Natural (Get (4));
         M.Cell := Natural (Get (4));
         M.Goal := Get_V;
         M.Carry := Get_Kind;
         M.Carried := Natural (Get (2));
         M.Work := Get_F;
         M.Wait := Get_F;
         M.Speed := Get_F;
         M.Spot := Get_V;
         M.Thoughts := Natural (Get (4));
         M.Check_Tick := Natural (Get (4));
         for F of M.Fails loop
            F.Bush := Natural (Get (4));
            F.Until_Tick := Natural (Get (4));
         end loop;
         declare
            Outcome : Natural := Natural (Get (1));
         begin
            if Version >= 87 and then Outcome >= Replan_Bit then
               M.Replan := True;
               Outcome := Outcome - Replan_Bit;
            end if;
            M.Route.Result := Castle.Nav.Outcome'Val (Outcome);
         end;
         M.Route.N := Natural (Get (2));
         for K in 1 .. M.Route.N loop
            M.Route.Pts (K).P := Get_V;
            M.Route.Pts (K).T := Get_F;
            M.Route.Pts (K).D := Get_F;
         end loop;
         M.Route.N_Stamps := Natural (Get (1));
         for K in 1 .. M.Route.N_Stamps loop
            --  the ground the route was planned on is not known after a load:
            --  version 0 makes the next look check it step by step
            M.Route.Stamps (K) := (CX => Integer_16 (Get (2)), CY => Integer_16 (Get (2)), Version => 0);
         end loop;
         M.Route.Overflow := Get_B;
         M.Leg := Positive (Get (2));
         M.Along := Get_F;
         M.Pace := Get_F;
      end;
   end loop;
   Trees_Pending := Version < 2;   --  from before trees: the stacks looked through hold some
   if Version >= 2 then
      for I in 1 .. N_Members loop
         Band (I).Tree := Natural (Get (2));
         Band (I).Pile := Natural (Get (2));
      end loop;
      Apples_Safe := Get_B;
      Reserves (Wood) := Natural (Get (4));
      N_Felled := Natural (Get (4));
      N_Trees := Natural (Get (2));
      for K in 1 .. N_Trees loop
         declare
            T : Tree_Rec renames Trees (K);
         begin
            T := (others => <>);
            T.I := Integer (Get (2));
            T.J := Integer (Get (2));
            T.Info.Valid := True;
            T.Info.Kind := Tree_Kind'Val (Get (1));
            T.Info.Bx := Integer (Get (2));
            T.Info.By := Integer (Get (2));
            T.Info.Bz := Integer (Get (2));
            T.Info.Trunk_W := Integer (Get (1));
            T.Info.Trunk_H := Integer (Get (1));
            T.Down := Get_B;
            Tree_Of.Include (Key_Of (T.I, T.J, 0), K);
         end;
      end loop;
      N_Piles := Natural (Get (2));
      for K in 1 .. N_Piles loop
         Piles (K).Centre := Get_V;
         Piles (K).Turn := Get_F;
         Piles (K).Count := Natural (Get (1));
         Piles (K).Claimed := 0;
         Piles (K).Clear_First := Clearance and then Get_B;
         if Piles (K).Clear_First and then Piles (K).Count = 0 then
            raise Bad_Save;
         end if;
      end loop;
   end if;
   if Version >= 3 then
      for I in 1 .. N_Members loop
         Band (I).Fetch := Get_Kind;
         Band (I).Tgt.X := Integer_16 (Get (2));
         Band (I).Tgt.Y := Integer_16 (Get (2));
         Band (I).Tgt.Z := Integer_16 (Get (2));
      end loop;
      for K of V3_Kinds loop
         Reserves (K) := Natural (Get (2));
      end loop;
      Trees_Pending := Get_B;
      for X in Indexed'Range (1) loop
         for Y in Indexed'Range (2) loop
            if Indexed (X, Y) then
               Sources (X, Y) := Unsigned_8 (Get (1));
               if Version >= 79 then
                  Indexed_Far (X, Y) := (Sources (X, Y) and Far_Index_Bit) /= 0;
                  Sources (X, Y) := Sources (X, Y) and not Far_Index_Bit;
               end if;
            end if;
         end loop;
      end loop;
   else
      --  older saves never flagged sources: look again in every stack looked through
      for X in Indexed'Range (1) loop
         for Y in Indexed'Range (2) loop
            if Indexed (X, Y) then
               Sources (X, Y) := 7;
            end if;
         end loop;
      end loop;
   end if;
   if Version >= 4 then
      for K in 1 .. N_Piles loop
         Piles (K).Owner := Natural (Get (1));
      end loop;
      for K in V4_Kinds loop
         Demand (K) := Natural (Get (2));
      end loop;
   else
      --  before: piles were anyone's (a forester takes them over), stone
      --  was a reserve (now what is wanted), water was fetched (no more)
      Demand (Stone) := (if Version >= 3 then Reserves (Stone) elsif Stake_Set then Stone_Quota else 0);
      Reserves (Stone) := 0;
      Reserves (Water) := 0;
   end if;
   if Version >= 5 then
      declare
         Len : constant Natural := Natural (Get (4));
         H   : Castle.Herds.Bytes (0 .. Len - 1);
         Ok_H : Boolean;
      begin
         for K in H'Range loop
            H (K) := Unsigned_8 (Get (1));
         end loop;
         Castle.Herds.Load (H, Ok_H);
         if not Ok_H then
            raise Bad_Save;
         end if;
      end;
   elsif Stake_Set then
      Castle.Herds.Found (Stake_At, Castle.Hash.Derive (Band_Seed, 9));   --  from before the herds: placed once the ground is in
   end if;
   if Version >= 6 then
      for I in 1 .. N_Members loop
         Band (I).Prey := Natural (Get (2));
         if With_Lodges and then Band (I).State in To_Lodge | To_Lookout | Stalking | Aiming then
            Band (I).Hunt_Z := Natural (Get (2));
            Band (I).Lead := Natural (Get (2));
         end if;
         Band (I).Prize := Natural (Get (1));
         Band (I).Cell2 := Natural (Get (2));
      end loop;
      Reserves (Meat) := Natural (Get (2));
      Deer_Safe := Get_B;
      N_Kills := Natural (Get (4));
      N_Shots := Natural (Get (4));
      N_Carcasses := Natural (Get (1));
      if N_Carcasses > Max_Carcasses then
         raise Bad_Save;
      end if;
      for K in 1 .. N_Carcasses loop
         declare
            C : Carcass_Rec renames Carcasses (K);
         begin
            C.Used := Get_B;
            C.To_Village := With_Lodges and then C.Used and then Get_B;
            C.Centre := Get_V;
            C.Turn := Get_F;
            C.Class := Castle.Deer.Class'Val (Get (1));
            C.Lying := Get_B;
            C.Holder := Natural (Get (1));
            C.Owner := Natural (Get (1));
            C.Aside := Aside and then Get_B;
            if C.Aside and then not C.Used then
               raise Bad_Save;
            end if;
         end;
      end loop;
   end if;
   if Version >= 7 then
      Needs_On := Get_B;
      N_Eaten := Natural (Get (4));
      for I in 1 .. N_Members loop
         Band (I).Fed := Get_F;
         Band (I).Ration := Natural (Get (2));
      end loop;
   else                                  --  from before needs: everyone fed and awake
      Needs_On := True;
      N_Eaten := 0;
      for I in 1 .. N_Members loop
         Band (I).Fed := 1.0;
         Band (I).Ration := 0;
      end loop;
   end if;
   if Version >= 8 then
      for K in V8_Kinds loop
         Demand (K) := Natural (Get (2));
         Reserves (K) := Natural (Get (2));
      end loop;
      Camp_Set := Get_B;
      Camp_At := Get_V;
      Seats_Laid := Natural (Get (1));
      Fire_Logs := Natural (Get (2));
      Fuel_H := Get_F;
      Pot_Stew := Natural (Get (4));
      Pot_Raw := Natural (Get (4));
      Pot_Meat := Natural (Get (4));
      Cook_Chosen := Get_B;
      N_Cooked := Natural (Get (4));
      N_Burnt := Natural (Get (4));
      for K in To_V8_Kinds loop
         In_Pot_N (K) := Natural (Get (4));
         Raw_Eaten_N (K) := Natural (Get (4));
      end loop;
      N_Pulled_All := Natural (Get (4));
      N_Pulled := Natural (Get (2));
      for K in 1 .. N_Pulled loop
         Pulled (K).P.X := Integer_16 (Get (2));
         Pulled (K).P.Y := Integer_16 (Get (2));
         Pulled (K).P.Z := Integer_16 (Get (2));
         Pulled (K).At_H := Bits_F64 (Get (8));
      end loop;
      for K in 1 .. N_Trees loop
         Trees (K).Apples := Natural (Get (2));
         Trees (K).Apple_Year := Integer (Get (2)) - 1;
      end loop;
      for I in 1 .. N_Members loop
         declare
            M : Member renames Band (I);
         begin
            M.From_Pot := Get_B;
            M.Seat := Natural (Get (1));
            if M.Seat > Dining_Seat or else (M.Seat = Dining_Seat and then Version < 88) then
               raise Bad_Save;
            end if;
            M.Had_Stew := Get_B;
            M.Due := Natural (Get (2));
            M.Use_For := Camp_Use'Val (Get (1));
            if M.Use_For = For_Workshop and then Version < 91 then
               raise Bad_Save;
            end if;
            M.Fends := Get_B;
            M.Mood := Get_F;
            M.Empty_H := Get_F;
            M.Is_Dead := Get_B;
         end;
      end loop;
      N_Deaths := Natural (Get (1));
   else                                  --  from before the camp: none, and nobody has cooked
      for K in V8_Kinds loop
         Demand (K) := 0;
         Reserves (K) := Default_Reserve (K);
      end loop;
      --  the rest as Reset left it
   end if;
   if Version >= 9 then
      for K in V9_Kinds loop
         Demand (K) := Natural (Get (2));
         Reserves (K) := Natural (Get (2));
         In_Pot_N (K) := Natural (Get (4));
         Raw_Eaten_N (K) := Natural (Get (4));
      end loop;
      if With_Apiary then
         for K in Hive_Goods loop
            Demand (K) := Natural (Get (2));
            Reserves (K) := Natural (Get (2));
         end loop;
         In_Pot_N (Honey) := Natural (Get (4));
         Sweetened := Get_B;
         if Sweetened and then (In_Pot_N (Honey) = 0 or else Pot_Raw = 0) then
            raise Bad_Save;
         end if;
      end if;
      for I in 1 .. N_Members loop
         Band (I).Grain := Natural (Get (2));
      end loop;
   end if;
   if Version >= 10 then
      Store_Days := Natural (Get (1));
   end if;
   if Version >= 11 then
      N_Zones := Natural (Get (2));
      if N_Zones > Max_Zones then
         raise Bad_Save;
      end if;
      for Z in 1 .. N_Zones loop
         Zones (Z) := (others => <>);
         Zones (Z).Kind := Zone_Kind'Val (Get (1));
         Zones (Z).Lo := Get_V;
         Zones (Z).Hi := Get_V;
         Zones (Z).Cells := Natural (Get (2));
         if Zones (Z).Kind = Fisher_Zone then
            if not With_Shores then
               raise Bad_Save;
            end if;
            Zones (Z).Shore := Get_Shore;
         end if;
      end loop;
      for K in 1 .. N_Cells loop
         Cells (K).Zone := Natural (Get (2));
         --  (a stockpile's; or the camp's: the places in the corners of its square)
         if Cells (K).Zone not in 1 .. N_Zones or else Zones (Cells (K).Zone).Kind not in Stockpile_Zone | Camp_Zone then
            raise Bad_Save;
         end if;
      end loop;
      Camp_Zone_N := Natural (Get (2));
      if (Camp_Zone_N = 0) = Camp_Set
        or else (Camp_Set and then (Camp_Zone_N > N_Zones or else Zones (Camp_Zone_N).Kind /= Camp_Zone))
      then
         raise Bad_Save;
      end if;
      for I in 1 .. N_Members loop
         declare
            D : constant Integer := Integer (Get (1)) - 1;
         begin
            if D > N_Members then
               raise Bad_Save;
            end if;
            Band (I).Director := D;
         end;
      end loop;
   else
      --  from before zones: one for each group of cells that touch, and the
      --  camp's; from before directors: the player gave every job there is
      Zones_From_Cells;
      for I in 1 .. N_Members loop
         Band (I).Director := (if Band (I).Job = Unassigned then No_One else The_Player);
      end loop;
   end if;
   --  skills: each one's aptitudes and the levels it arrived with come from
   --  its seed; a version 12 blob then gives the levels as they had grown
   for I in 1 .. N_Members loop
      Give_Skills (Band (I));
   end loop;
   if Version >= 12 then
      Skills_On := Get_B;
      declare
         Stored : constant Natural := Natural (Get (1));
      begin
         for I in 1 .. N_Members loop
            for K in 0 .. Stored - 1 loop
               declare
                  L : constant Long_Float := Bits_F64 (Get (8));
               begin
                  if K <= Skill_Kind'Pos (Skill_Kind'Last) then
                     if not (L >= 0.0 and then L <= 1.0) then
                        raise Bad_Save;
                     end if;
                     Band (I).Skill (Skill_Kind'Val (K)) := L;
                  end if;
               end;
            end loop;
         end loop;
      end;
   else
      Skills_On := True;                  --  from before skills: on, as a colony founded now has them
   end if;
   Asking := [others => False];
   Food_Asking := False;
   if Version >= 13 then
      Chain_On := Get_B;
      Food_Asking := Get_B;
      declare
         Stored_N : constant Natural := Natural (Get (1));
      begin
         for K in 0 .. Stored_N - 1 loop
            declare
               A : constant Boolean := Get_B;
            begin
               if K <= Item_Kind'Pos (Last_Kind) then
                  Asking (Item_Kind'Val (K)) := A;
               end if;
            end;
         end loop;
      end;
      Stock_Stale := False;
   else
      --  from before the chain: on, as a colony founded now has it; a wood
      --  reserve of none, which was no limit, becomes the surplus a new
      --  colony asks for; and stock is taken at the first step
      Chain_On := True;
      if Reserves (Wood) = 0 then
         Reserves (Wood) := Default_Reserve (Wood);
      end if;
      Stock_Stale := True;
   end if;
   if Version >= 14 then
      declare
         function Get_I16 return Integer_16 is
            V : constant Unsigned_16 := Unsigned_16 (Get (2));
         begin
            return (if V >= 32_768 then Integer_16 (Integer (V) - 65_536) else Integer_16 (V));
         end Get_I16;
      begin
         N_Runs := 0;
         for Z in 1 .. N_Zones loop
            Zones (Z).Turn := Get_F;
            Zones (Z).First := N_Runs;
            Zones (Z).N := Natural (Get (4));
            if N_Runs + Zones (Z).N > Max_Zone_Runs then
               raise Bad_Save;
            end if;
            for K in N_Runs + 1 .. N_Runs + Zones (Z).N loop
               Runs (K).Y := Get_I16;
               Runs (K).X0 := Get_I16;
               Runs (K).X1 := Get_I16;
               Runs (K).Z := Get_I16;
               if Runs (K).X1 < Runs (K).X0 then
                  raise Bad_Save;
               end if;
            end loop;
            N_Runs := N_Runs + Zones (Z).N;
            Measure_Zone (Z);
         end loop;
         for K in 1 .. N_Cells loop
            Cells (K).Turn := Zones (Cells (K).Zone).Turn;
         end loop;
         Zones_Ver := Zones_Ver + 1;
      end;
      Labour_On := Get_B;
      Ember_H := Get_F;
      if not (Ember_H >= 0.0 and then Ember_H <= Die_Down_Hours) then
         raise Bad_Save;
      end if;
      for Z in 1 .. N_Zones loop
         Zones (Z).Built := Get_B;
         declare
            Stored_N : constant Natural := Natural (Get (1));
         begin
            Zones (Z).Got := [others => 0];
            for K in 0 .. Stored_N - 1 loop
               declare
                  N : constant Natural := Natural (Get (2));
               begin
                  if K <= Item_Kind'Pos (Last_Kind) then
                     Zones (Z).Got (Item_Kind'Val (K)) := N;
                  end if;
               end;
            end loop;
         end;
      end loop;
      for I in 1 .. N_Members loop
         Band (I).Patch := Natural (Get (2));
         if Band (I).Patch > Max_Patch then
            raise Bad_Save;
         end if;
      end loop;
   else
      --  from before zones had ground of their own: the square metre under
      --  each cell, and the camp's square; from before the camp took labour:
      --  it does now, as a colony founded now, and what is on its fire burns on
      --  (a camp of then stands, as it stood; nobody was building)
      Ground_From_Cells;
      Labour_On := True;
      Ember_H := 0.0;
      for Z in 1 .. N_Zones loop
         Zones (Z).Built := True;
         Zones (Z).Got := Build_Takes (Zones (Z).Kind);
      end loop;
      for I in 1 .. N_Members loop
         Band (I).Patch := 0;
      end loop;
   end if;
   Ground_Left_N := 0;                    --  (counted again at the next step, once the ground is in)
   if Version >= 15 then
      Far_Reach := Get_F;
      Stone_From := Get_F;
      if not (Far_Reach >= 0.0 and then Far_Reach <= Far_Reach_Max_M) or else not (Stone_From >= 0.0) then
         raise Bad_Save;
      end if;
      for I in 1 .. N_Members loop
         Band (I).Site_Seg := Natural (Get (2));
         Band (I).Site_M := Natural (Get (1));
         if Band (I).Site_Seg > N_Paths then
            raise Bad_Save;
         end if;
      end loop;
   else
      Far_Reach := 0.0;
      Stone_From := 0.0;
   end if;
   if Version >= 16 then
      Hands_Set := Natural (Get (1));
      if Hands_Set > Max_Members then
         raise Bad_Save;
      end if;
      Stretches_On := Get_B;
      for I in 1 .. N_Members loop
         Band (I).Site_Laid := Natural (Get (1));
      end loop;
      Level_On := Get_B;
      declare
         V : constant Natural := Natural (Get (2));
      begin
         Camp_Level := (if V >= 32_768 then V - 65_536 else V);
         if Camp_Level < -1 then
            raise Bad_Save;
         end if;
      end;
      Sod_Bits := Natural (Get (2));
      Cut_Left_N := Natural (Get (2));
      Fill_Left_N := Natural (Get (2));
      for K in V16_Kinds loop
         Demand (K) := Natural (Get (2));
         Reserves (K) := Natural (Get (2));
      end loop;
   else
      --  (a camp of before stands as it lies; one still being built has
      --  its floor levelled from now on: its level is chosen at the next step)
      Level_On := True;
      Camp_Level := -1;
      Sod_Bits := 0;
      Cut_Left_N := 0;
      Fill_Left_N := 0;
      for K in V16_Kinds loop
         Demand (K) := 0;
         Reserves (K) := Default_Reserve (K);
      end loop;
      Hands_Set := 0;                     --  (by the rule, and a stretch to a serf, as a colony founded now)
      Stretches_On := True;
      for I in 1 .. N_Members loop
         Band (I).Site_Laid := 0;
      end loop;
   end if;
   --  version 21: housing (a blob of before has no houses)
   if Version >= 22 then
      House_Serial := Natural (Get (2));
      N_Houses := Natural (Get (1));
      if N_Houses > Max_Houses then
         raise Bad_Save;
      end if;
      for H in 1 .. N_Houses loop
         declare
            Hs : House_Rec renames Houses (H);
            Camp_Hovel, With_Bay : Boolean;
            function Get_I16 return Integer is
               V : constant Natural := Natural (Get (2));
            begin
               return (if V >= 32_768 then V - 65_536 else V);
            end Get_I16;
         begin
            Hs := (others => <>);
            Hs.Zone := Natural (Get (2));
            Hs.Seed := Get (8);
            Camp_Hovel := Version >= 77 and then Get_B;
            if Camp_Hovel or else Version >= 109 then
               Hs.Bunkmate := Natural (Get (1));
               Hs.Second_Bed := Get_B;
               if Hs.Bunkmate > N_Members then
                  raise Bad_Save;
               end if;
            end if;
            if Version >= 109 then
               for Bed of Hs.Middle_Beds loop
                  Bed.Resident := Natural (Get (1));
                  Bed.Made := Get_B;
                  if Bed.Resident > 0 and then (Bed.Resident > N_Members or else not Offspring (Bed.Resident)) then
                     raise Bad_Save;
                  end if;
               end loop;
            end if;
            With_Bay := Version >= 79 and then Camp_Hovel and then Get_B;
            if Hut_Zone (Hs.Zone) then
               if not With_Shores or else Camp_Hovel or else Get (1) /= Hut_Record then
                  raise Bad_Save;
               end if;
               Hs.F := Castle.Fisher_Huts.Design (Zones (Hs.Zone).Shore).Frame;
               Hs.Raze := Get_B;
               Hs.Smoking_Rack := With_Smoke and then Checked_Flag;
               if With_Posts then
                  Hs.Lake_Paused := Checked_Flag;
                  Hs.Fisher := Natural (Get (1));
                  if Hs.Fisher > N_Members then
                     raise Bad_Save;
                  end if;
               end if;
               if With_Lake then
                  Hs.Hooked := Natural (Get (1));
                  Hs.Catch_Tick := Natural (Get (4));
               end if;
            else
               case Get (1) is
                  when 0 =>
                     Hs.F := Castle.Buildings.Design (Hs.Seed, Lumber_Camp => Camp_Hovel, With_Bay => With_Bay);
                  when 1 =>
                     if Version >= 44 then           --  (its walls; a storehouse of an older blob is 40 by 20)
                        declare
                           W : constant Natural := Natural (Get (1));
                           D : constant Natural := Natural (Get (1));
                        begin
                           if W not in 16 .. 64 or else D not in 12 .. 48 or else W mod 4 /= 0 or else D mod 4 /= 0 then
                              raise Bad_Save;
                           end if;
                           Hs.F := Castle.Buildings.Storehouse_Design (W, D);
                        end;
                     else
                        Hs.F := Castle.Buildings.Storehouse_Design;
                     end if;
                     Hs.F.Yard_U0 := Get_I16;
                     Hs.F.Yard_U1 := Get_I16;
                     Hs.F.Yard_V0 := Get_I16;
                     Hs.F.Yard_V1 := Get_I16;
                     Hs.F.Gate_U := Get_I16;
                     Hs.F.Covers := Natural (Get (1));
                     if Hs.F.Covers > Castle.Buildings.Max_Covers then
                        raise Bad_Save;
                     end if;
                     for K in 1 .. Hs.F.Covers loop
                        Hs.F.Cover_U (K) := Get_I16;
                     end loop;
                  when CB.Building_Kind'Pos (CB.Granary) =>
                     if not With_Granary or else Camp_Hovel then
                        raise Bad_Save;
                     end if;
                     Hs.F := CB.Granary_Design;
                  when others =>
                     raise Bad_Save;
               end case;
               Hs.F.Fx := Get_I16;
               Hs.F.Fy := Get_I16;
               case Get (1) is
                  when 0 => Hs.F.Vx := 1;  Hs.F.Vy := 0;  Hs.F.Ux := 0; Hs.F.Uy := 1;
                  when 1 => Hs.F.Vx := -1; Hs.F.Vy := 0;  Hs.F.Ux := 0; Hs.F.Uy := 1;
                  when 2 => Hs.F.Vx := 0;  Hs.F.Vy := 1;  Hs.F.Ux := 1; Hs.F.Uy := 0;
                  when 3 => Hs.F.Vx := 0;  Hs.F.Vy := -1; Hs.F.Ux := 1; Hs.F.Uy := 0;
                  when others => raise Bad_Save;
               end case;
               Hs.F.Pad := Get_I16;
               Hs.F.Door_Run := Natural (Get (1));
               Hs.F.Door_Row := Get_I16;
               for U in Hs.F.Front'Range loop
                  Hs.F.Front (U) := Natural (Get (1));
               end loop;
               Hs.F.Reach_L := Natural (Get (1));
               Hs.F.Reach_R := Natural (Get (1));
               if Hs.F.Reach_L > Castle.Buildings.Max_Reach_B or else Hs.F.Reach_R > Castle.Buildings.Max_Reach_B then
                  raise Bad_Save;
               end if;
               if Version >= 31 then                 --  (how it was begun; a house of blob 30: as they all were)
                  Hs.F.Truss := Get_B;
                  Hs.F.Sill := Get_B;
                  Hs.Raze := Get_B;
               end if;
               if Version >= 32 then                 --  (a house of blob 31: plank beside its windows, no ridge beam
                  Hs.F.Jambs := Get_B;               --  in a hovel, as they were begun)
                  Hs.F.Ridge := Get_B;
               end if;
               if Version >= 36 then                 --  (a house of an older blob: drawn as it stands)
                  declare
                     Flags : constant Natural := Natural (Get (1));
                     T : constant Natural := Flags mod 16;
                  begin
                     Hs.F.Gable_Courses := Flags >= 32;
                     if Flags >= 64 or else (Hs.F.Gable_Courses and then (Version < 80 or else Hs.F.Lumber_Camp)) then
                        raise Bad_Save;
                     end if;
                     Hs.F.Fitted := Flags mod 32 >= 16;
                     if Hs.F.Fitted and then (Version < 80 or else Hs.F.Bay = CB.No_Bay or else Flags mod 32 not in 28 | 30) then
                        raise Bad_Save;
                     end if;
                     --  (37: and 4 if its ground is made where it is drawn; one not turned has none such)
                     --  (40: and 8 if it is walked where it is drawn: only one whose ground is made there)
                     if T mod 4 > 2 or else T > 14 or else (T >= 4 and then (Version < 37 or else T mod 8 = 5))
                       or else (T >= 8 and then (Version < 40 or else T < 12 or else T mod 4 = 1))
                     then
                        raise Bad_Save;
                     end if;
                     Hs.F.Turn := T mod 4 - 1;
                     Hs.F.Turn_Ground := T mod 8 >= 4;
                     Hs.F.Walk := T >= 8;
                  end;
               end if;
               if (Version >= 39 and then Is_Store (Hs.F)) or else Is_Granary (Hs.F) then
                  --  (what a storehouse drawn turned is turned about, or a granary)
                  Hs.F.Piv_U := Get_F;
                  Hs.F.Piv_V := Get_F;
                  if Hs.F.Piv_U not in -1_000.0 .. 1_000.0 or else Hs.F.Piv_V not in -1_000.0 .. 1_000.0 then
                     raise Bad_Save;
                  end if;
               end if;
               if Version >= 41 and then Is_Store (Hs.F) then      --  (how its yard is made: one of an older blob,
                  declare                                          --  stepped, as it was begun)
                     P : constant Natural := Natural (Get (1));
                  begin
                     if P > 11 then
                        raise Bad_Save;
                     end if;
                     Hs.F.Smooth_Covers := P mod 2 = 1;
                     Hs.F.Fence_Pieces := P mod 4 >= 2;
                     Hs.F.Way_End := P / 4;         --  (its way in at an end of its front: 4, 8; a blob of before has neither)
                  end;
               end if;
            end if;
            Hs.Got (Stone) := Natural (Get (2));
            Hs.Lying (Stone) := Natural (Get (2));
            Hs.Stone_Left := Natural (Get (2));
            Hs.Owner := Natural (Get (1));
            Hs.Bed := Get_B;
            Hs.Pad_Done := Get_B;
            Hs.Built := Get_B;
            Hs.Placed := Natural (Get (2));
            Hs.Got (Wood) := Natural (Get (2));
            Hs.Got (Straw) := Natural (Get (2));
            Hs.Lying (Wood) := Natural (Get (2));
            Hs.Lying (Straw) := Natural (Get (2));
            if Hs.Zone not in 1 .. N_Zones or else Hs.Owner > N_Members
              or else (Camp_Hovel and then Is_Store (Hs.F))
              or else (Hs.Bunkmate /= 0 and then Hs.Bunkmate = Hs.Owner)
            then
               raise Bad_Save;
            end if;
            if Version >= 109 and then Has_Residents (H) then
               declare
                  Family : Natural := 0;
                  procedure Check_Resident (I : Natural) is
                  begin
                     if I > 0 then
                        if Home_Of (I) /= H or else (Family > 0 and then Household_Of (I) /= Family) then
                           raise Bad_Save;
                        end if;
                        Family := Household_Of (I);
                     end if;
                  end Check_Resident;
               begin
                  if Hs.F.Kind /= CB.Hovel or else not Hs.Built then
                     raise Bad_Save;
                  end if;
                  Check_Resident (Hs.Owner);
                  Check_Resident (Hs.Bunkmate);
                  for J in Hs.Middle_Beds'Range loop
                     declare
                        I : constant Natural := Hs.Middle_Beds (J).Resident;
                     begin
                        if I > 0 and then (I = Hs.Owner or else I = Hs.Bunkmate or else
                              (for some K in 1 .. J - 1 => I = Hs.Middle_Beds (K).Resident)) then
                           raise Bad_Save;
                        end if;
                        Check_Resident (I);
                     end;
                  end loop;
               end;
            end if;
            Measure_House (H);
            --  (a house of blob 45 on is looked at once its truss is known, at the end of the blob:
            --  measured here it has the truss of before, and one that stands with the fuller truss
            --  has more blocks laid than that blueprint holds.  Until 2026-11-23, late, this refused
            --  every save in which such a house stood or was at its last blocks: "no colony in
            --  that save".  No check and no script of the gate had saved one.)
            if Version < 45 and then Hs.Placed > Hs.Total then
               raise Bad_Save;
            end if;
         end;
      end loop;
      for I in 1 .. N_Members loop
         Band (I).Site := Natural (Get (1));
         Band (I).Site_Patch := Natural (Get (2));
         if Band (I).Site > N_Houses or else Band (I).Site_Patch > Max_Site_Patches then
            raise Bad_Save;
         end if;
      end loop;
      Pace_Now := Get_F;
      if Pace_Now not in 0.1 .. 10.0 then
         raise Bad_Save;
      end if;
      Beds_On := Get_B;
      Bed_Sheaves := Natural (Get (2));
      for I in 1 .. N_Members loop
         Band (I).Bed := Get_B;
         Band (I).Bed_At := Get_V;
         Band (I).Bed_Has := Natural (Get (1));
         Band (I).Placed := Get_B;
         Band (I).Bed_Dir := Get_F;
         Band (I).Bed_Lo := Integer (Get (2)) - 1;
         Band (I).Bed_Hi := Integer (Get (2)) - 1;
      end loop;
      N_Lots := Natural (Get (1));
      Lots_Are_Short := Get_B;
      if N_Houses + N_Lots > Max_Houses then
         raise Bad_Save;
      end if;
      for K in 1 .. N_Lots loop
         declare
            L : Lot_Rec renames Lots (K);
            function Get_I16 return Integer is
               V : constant Natural := Natural (Get (2));
            begin
               return (if V >= 32_768 then V - 65_536 else V);
            end Get_I16;
         begin
            L.Zone := Natural (Get (2));
            declare
               Camp_Hovel : constant Boolean := Version >= 77 and then Get_B;
               With_Bay : constant Boolean := Version >= 79 and then Camp_Hovel and then Get_B;
            begin
               L.F := Castle.Buildings.Design (House_Seed (House_Serial + K), Lumber_Camp => Camp_Hovel, With_Bay => With_Bay);
            end;
            L.F.Fx := Get_I16;
            L.F.Fy := Get_I16;
            case Get (1) is
               when 0 => L.F.Vx := 1;  L.F.Vy := 0;  L.F.Ux := 0; L.F.Uy := 1;
               when 1 => L.F.Vx := -1; L.F.Vy := 0;  L.F.Ux := 0; L.F.Uy := 1;
               when 2 => L.F.Vx := 0;  L.F.Vy := 1;  L.F.Ux := 1; L.F.Uy := 0;
               when 3 => L.F.Vx := 0;  L.F.Vy := -1; L.F.Ux := 1; L.F.Uy := 0;
               when others => raise Bad_Save;
            end case;
            L.F.Pad := Get_I16;
            L.F.Door_Run := Natural (Get (1));
            L.F.Door_Row := Get_I16;
            for U in L.F.Front'Range loop
               L.F.Front (U) := Natural (Get (1));
            end loop;
            if Version >= 37 then
               declare
                  Flags : constant Natural := Natural (Get (1));
                  T : constant Natural := Flags mod 16;
               begin
                  L.F.Fitted := Flags >= 16;
                  if L.F.Fitted and then (Version < 80 or else L.F.Bay = CB.No_Bay or else Flags not in 28 | 30) then
                     raise Bad_Save;
                  end if;
                  if T mod 4 > 2 or else T > 14 or else T mod 8 = 5
                    or else (T >= 8 and then (Version < 40 or else T < 12 or else T mod 4 = 1))
                  then
                     raise Bad_Save;
                  end if;
                  L.F.Turn := T mod 4 - 1;
                  L.F.Turn_Ground := T mod 8 >= 4;
                  L.F.Walk := T >= 8;
               end;
            end if;
            if L.Zone not in 1 .. N_Zones then
               raise Bad_Save;
            end if;
         end;
      end loop;
      Hold_On := Get_B;                 --  (23: whether the cook keeps a pot's fill)
      Curing_On := Get_B;               --  (curing, the lord's cart and its salt)
      Cart_Set := Get_B;
      Cart_Tried := Get_B;
      Cart_P := Get_V;
      Cart_X := Get_B;
      Cart_Salt_N := Natural (Get (2));
      N_Salted := Natural (Get (4));
      N_Unsalted := Natural (Get (4));
      N_Meat_Lost := Natural (Get (4));
      for K in V23_Kinds loop
         Demand (K) := Natural (Get (2));
         Reserves (K) := Natural (Get (2));
      end loop;
      if Version >= 110 then
         for K in Cart_Provision loop
            Cart_Stores (K) := Natural (Get (2));
            if Cart_Stores (K) > Opening_Stores (K) then
               raise Bad_Save;
            end if;
            Demand (K) := Natural (Get (2));
            Reserves (K) := Natural (Get (2));
         end loop;
         Raw_Eaten_N (Ration_Bread) := Natural (Get (4));
      end if;
      if Household_Start then
         Caravan_On := Version >= 112;
         Pitch_Work := Version >= 115;
         Drinking_On := (if Version >= 112 then Get_B else Version >= 111);
      end if;
      if Version >= 111 then
         if not Household_Start then
            raise Bad_Save;
         end if;
         if Version >= 113 then
            for P of Outer_Pitches loop
               P := Get_V;
               if P /= (0.0, 0.0, 0.0)
                 and then (P.Z <= 0.0 or else abs (P.Z - Camp_At.Z) > 1.51 or else Flat_Dist (P, Camp_At) not in 9.0 .. 19.0)
               then
                  raise Bad_Save;
               end if;
            end loop;
         end if;
         if Version >= 115 then
            Canvas_On := Get_B;
            declare
               Busy : array (1 .. N_Members) of Boolean := [others => False];
            begin
               for P of Tent_Kit loop
                  P.Here := Get_B;
                  P.Hand := Natural (Get (1));
                  if Get_B then
                     P.Loose := Get_V;
                     if P.Loose.Z <= 0.0 or else P.Here then
                        raise Bad_Save;
                     end if;
                  end if;
                  if P.Hand > 0 then
                     if P.Here or else P.Hand > N_Members or else Busy (P.Hand) or else not Can_Work (P.Hand)
                       or else Band (P.Hand).State not in Camp_Trip or else Band (P.Hand).Carried /= 0
                       or else (P.Loose.Z > 0.0 and then Band (P.Hand).State in To_Pitch | Unrolling)
                     then
                        raise Bad_Save;
                     end if;
                     Busy (P.Hand) := True;
                  end if;
               end loop;
               if Version >= 116 then
                  for K in Bindings'Range loop
                     declare
                        T : Tent_Binding renames Bindings (K);
                     begin
                        T.Hand := Natural (Get (1));
                        T.Folded := Get_F;
                        if Version >= 117 then
                           T.Transfer := Tent_Transfer'Val (Get (1));
                           if (T.Transfer /= Keep_Pitch and then not Canvas_On)
                             or else (T.Transfer = Strike_Pitch and then
                               (Outer_Pitches (K).Z = 0.0 or else not Tent_Kit (Train_Goods.Poles, K).Here))
                             or else (T.Transfer = Carry_Pitch and then
                               (Outer_Pitches (K).Z > 0.0 or else
                                (for all Kind in Train_Goods.Camp_Load => Tent_Kit (Kind, K).Here)))
                           then
                              raise Bad_Save;
                           end if;
                        end if;
                        if T.Folded not in 0.0 .. 1.0
                          or else ((T.Hand > 0 or else T.Folded > 0.0) and then
                             (not Canvas_On or else (for some Kind in Train_Goods.Camp_Load => not Tent_Kit (Kind, K).Here)))
                        then
                           raise Bad_Save;
                        end if;
                        if T.Hand > 0 then
                           if T.Hand > N_Members or else Busy (T.Hand) or else not Can_Work (T.Hand)
                             or else Band (T.Hand).State not in Tent_Job or else Band (T.Hand).Carried /= 0
                           then
                              raise Bad_Save;
                           end if;
                           Busy (T.Hand) := True;
                        end if;
                     end;
                  end loop;
               end if;
               if (for some I in Busy'Range => Busy (I) /= (Band (I).State in Camp_Trip | Tent_Job)) then
                  raise Bad_Save;
               end if;
            end;
         end if;
         Drawn_Pails := Natural (Get (4));
         for I in 1 .. N_Members loop
            Band (I).Drink_At := Natural (Get (4));
            Band (I).Drinks := Natural (Get (4));
         end loop;
      end if;
      Ladders_On := Get_B;              --  (ladders)
      N_Ladders := Natural (Get (2));
      N_Ladders_Lost := Natural (Get (2));
      for H in 1 .. N_Houses loop
         Houses (H).Ladder := Natural (Get (1));
         Houses (H).Ladder_P := Get_V;
         Houses (H).Ladder_Fells := Natural (Get (1));
         if Houses (H).Ladder > 4 then
            raise Bad_Save;
         end if;
      end loop;
      for I in 1 .. N_Members loop
         Band (I).Ladder_Of := Natural (Get (1));
         if Band (I).Ladder_Of > N_Houses then
            raise Bad_Save;
         end if;
      end loop;
      Holes_On := Get_B;                --  (24: a hole under a path filled as it is laid)
      Pull_On := Get_B;                 --  (25: the lord's cart pulled into a stockpile)
      Cart_Turn := Get_F;
      Cart_Towed := Get_B;
      Cart_By := Natural (Get (1));
      Cart_Bound := Get_B;
      Goal_P := Get_V;
      Goal_Turn := Get_F;
      Cart_From := Get_V;
      if Cart_By > N_Members or else (Cart_Towed and then Cart_By = 0 and then not With_Early) then
         raise Bad_Save;
      end if;
      Builders_Cap := Natural (Get (1));   --  (26: the stockpile's first pass)
      Least_M := Get_F;
      if not (Least_M >= 0.0 and then Least_M <= Max_Lot_M) then
         raise Bad_Save;
      end if;
      Overflow_On := Get_B;
      for K in 1 .. N_Cells loop
         Cells (K).Overflow := Get_B;
      end loop;
      Store_On := Get_B;
      declare
         V : constant Natural := Natural (Get (2));
      begin
         Stake_Day := (if V >= 32_768 then V - 65_536 else V);
      end;
      Store_Asked := Get_B;
      Store_House := Natural (Get (1));
      if Store_House > N_Houses
        or else (Store_House > 0 and then Houses (Store_House).F.Kind /= Castle.Buildings.Storehouse)
      then
         raise Bad_Save;
      end if;
      for K in 1 .. N_Cells loop
         Cells (K).Closed := Get_B;
      end loop;
      for K in 1 .. N_Cells loop            --  (28: the storehouse used)
         declare
            F : constant Natural := Natural (Get (1));
         begin
            if F > Fitting'Pos (Fitting'Last) then
               raise Bad_Save;
            end if;
            Cells (K).Fit := Fitting'Val (F);
         end;
         declare
            V : constant Natural := Natural (Get (1));       --  (2: a second barrel on the first, since 2026-11-21)
         begin
            if V > 2 then
               raise Bad_Save;
            end if;
            Cells (K).Made := V /= 0;
            Cells (K).Second := V = 2 and then Cells (K).Fit in Meat_Barrel | Water_Barrel;
            if Version >= 111 and then Cells (K).Fit = Water_Barrel then
               declare
                  N : constant Natural := Natural (Get (1));
               begin
                  if N >= Cups_Per_Pail or else (N > 0 and then not Can_Pour (Cells (K))) then
                     raise Bad_Save;
                  end if;
                  Cells (K).Served := N;
                  if N > 0 then
                     Cells (K).Outgoing := 1;
                  end if;
               end;
            end if;
         end;
      end loop;
      Keep_On := Get_B;
      Keeper_N := Natural (Get (1));
      Carp_On := Get_B;
      Carp_N := Natural (Get (1));
      Water_Is_On := Get_B;
      Store_Built_By := Natural (Get (1));
      if Keeper_N > N_Members or else Carp_N > N_Members or else Store_Built_By > N_Members then
         raise Bad_Save;
      end if;
      Last_N := Natural (Get (2));          --  (29: the playtest round of 2026-11-18)
      One_Pile_On := Get_B;
      Top_Cut_On := Get_B;
      Share_On := Get_B;
      for Z in 1 .. N_Zones loop            --  (30: the stockyard)
         Zones (Z).Yard := Get_B;
         if Zones (Z).Yard and then Zones (Z).Kind /= Stockpile_Zone then
            raise Bad_Save;
         end if;
      end loop;
      Yard_Level_On := Get_B;
      Move_On := Get_B;
      if Version >= 31 then                 --  (31: the next pass of his notes)
         Way_On := Get_B;
         Path_Level_On := Get_B;
         Truss_On := Get_B;
         Sill_On := Get_B;
      end if;
      for H in 1 .. N_Houses loop           --  (since 32 no hovel is both marked and owned: a mark of
         if Houses (H).Raze and then Has_Residents (H) then      --  blob 31 on one lived in is lifted)
            Houses (H).Raze := False;
         end if;
      end loop;
      if Version >= 32 then                 --  (32: his answers of 2026-11-19)
         for I in 1 .. N_Members loop
            Band (I).Build_First := Get_B;
         end loop;
      end if;
      if Version < 34 then                  --  (a colony saved before 2026-11-19's second round goes on by its
         One_Pile_On := False;              --  rules: the player's stockpile of any size, as often as zoned,
         Move_On := False;                  --  and stockpiles open beside the stockyard)
      end if;
      if Version >= 33 then                 --  (33: how far the foresters look for a tree)
         Wood_Reach := Get_F;
         Wood_Far_On := Get_B;
         if Version >= 34 then
            Wood_From := Get_F;
            if not (Wood_From >= 0.0) then
               raise Bad_Save;
            end if;
         end if;
         if Version >= 35 then
            Food_Reach := Get_F;
            Haul_Reach := Get_F;
            if not (Food_Reach >= 0.0 and then Food_Reach <= Fell_Reach_Max_M
                    and then Haul_Reach >= 0.0 and then Haul_Reach <= Fell_Reach_Max_M)
            then
               raise Bad_Save;
            end if;
         end if;
         if Version >= 36 then
            Turn_On := Get_B;
         end if;
         if Version >= 37 then
            Turn_Ground_On := Get_B;
            Keep_Off_On := Get_B;
         end if;
         if not (Wood_Reach >= 0.0 and then Wood_Reach <= Fell_Reach_Max_M) then
            raise Bad_Save;
         end if;
         for N in 1 .. Natural (Get (2)) loop
            declare
               K : constant Natural := Natural (Get (2));
            begin
               if K not in 1 .. N_Trees then
                  raise Bad_Save;
               end if;
               Trees (K).No_Way_Till := Natural (Get (4));
            end;
         end loop;
         if Version >= 38 then
            Ways_Told_On := Get_B;
            for N in 1 .. Natural (Get (2)) loop
               declare
                  Id : constant Natural := Natural (Get (4));
               begin
                  Told (Id mod Max_Told) := (Id => Id, Until_Tick => Natural (Get (4)));
               end;
            end loop;
         end if;
         if Version >= 39 then              --  (a stockyard zoned by an older blob stays as it was laid out;
            Yard_Turn_On := Get_B;          --  one zoned from now on beside a path at 45 degrees lies along it)
         end if;
         if Version >= 40 then              --  (a turned hovel of an older blob stays walked as it stands;
            Hovel_Walk_On := Get_B;         --  one placed from now on is walked where it is drawn)
         end if;
         if Version >= 41 then              --  (a storehouse of an older blob stays as it was begun; one
            Smooth_Covers_On := Get_B;      --  begun from now on has its coverings smoothed, and its fence
            Fence_Pieces_On := Get_B;       --  in pieces along a turned yard)
         end if;
         if Version >= 42 then              --  (no zone of an older blob has a frame; the player's
            Box_On := Get_B;                --  stockpile is put down whole from now on)
            for Z in 1 .. N_Zones loop
               if Get_B then
                  Zones (Z).Placed := True;
                  Zones (Z).Fx := Integer (Get (2));
                  Zones (Z).Fy := Integer (Get (2));
                  declare
                     W : constant Natural := Natural (Get (1));
                  begin
                     if W > Way_Index'Last then
                        raise Constraint_Error with "a zone's way out of range";
                     end if;
                     Zones (Z).Way := W;
                  end;
                  Zones (Z).Along_B := Natural (Get (2));
                  --  (blob 75: a stockpile that keeps a strip round it for its walls: the bit of 16,384)
                  if Version >= 76 and then Zones (Z).Kind in Stockpile_Zone | Stable_Zone
                    and then Zones (Z).Along_B >= 16#8000#
                  then
                     --  (its walls stepped in a strip of four rings, or more should the most be raised: Set_Deep_Strips)
                     Zones (Z).Rim := 4 + (Zones (Z).Along_B - 16#8000#) / 16#1000#;
                     Zones (Z).Stepped := True;
                     Zones (Z).Along_B := Zones (Z).Along_B mod 16#1000#;
                  elsif Version >= 75 and then Zones (Z).Kind = Stockpile_Zone and then Zones (Z).Along_B >= 16#4000# then
                     Zones (Z).Rim := 1;
                     Zones (Z).Along_B := Zones (Z).Along_B - 16#4000#;
                  elsif Version >= 76 and then Zones (Z).Kind in Stockpile_Zone | Stable_Zone
                    and then Zones (Z).Along_B >= 16#1000#
                  then
                     --  (blob 76: its walls stepped, in a strip of so many rings)
                     Zones (Z).Rim := Zones (Z).Along_B / 16#1000#;
                     Zones (Z).Stepped := True;
                     Zones (Z).Along_B := Zones (Z).Along_B mod 16#1000#;
                  end if;
               end if;
            end loop;
         end if;
         if Version >= 43 then              --  (a colony of an older blob has its stake and its camp apart)
            Camp_Square := Get_B;
         end if;
         if Version >= 46 then              --  (which stockpiles are ordered removed: none of an older blob)
            for Z in 1 .. N_Zones loop
               Zones (Z).Leaving := Get_B;
            end loop;
         end if;
         if Version >= 45 then              --  (a house of an older blob has the truss it was begun with)
            Full_On := Get_B;
            for H in 1 .. N_Houses loop
               Houses (H).F.Full := Get_B;
               --  (it was measured above, before this was read: one with the fuller truss has more
               --  blocks to its blueprint, and its counts were another house's until it was measured
               --  again; and only now can what is laid of it be held against its blueprint)
               if Houses (H).F.Full then
                  Measure_House (H);
               end if;
               if Houses (H).Placed > Houses (H).Total then
                  raise Bad_Save;
               end if;
            end loop;
         else
            Full_On := True;
         end if;
         if Version >= 47 then              --  (the arrival: a colony of an older blob had none)
            Arrival_On := Get_B;
            Band_Placed := Get_B;
            N_Carts := Natural (Get (1));
            if N_Carts not in 1 .. (if Version >= 112 then Max_Carts else 2) then
               raise Bad_Save;
            end if;
            for K in 2 .. N_Carts loop
               declare
                  C : Cart_Rec renames Carts (K);
               begin
                  C.Set := Get_B;
                  C.P := Get_V;
                  C.X := Get_B;
                  C.Salt := Natural (Get (2));
                  C.Turn := Get_F;
                  C.Towed := Get_B;
                  C.By := Natural (Get (1));
                  C.Bound := Get_B;
                  C.Goal_P := Get_V;
                  C.Goal_Turn := Get_F;
                  C.From := Get_V;
                  if C.By > N_Members or else (C.Towed and then C.By = 0 and then not With_Early) then
                     raise Bad_Save;
                  end if;
               end;
            end loop;
            N_Horses := Natural (Get (1));
            if N_Horses > (if Version >= 112 then Max_Horses else 2) then
               raise Bad_Save;
            end if;
            for K in 1 .. N_Horses loop
               Horses (K).Here := Get_B;
               Horses (K).P := Get_V;
               Horses (K).Turn := Get_F;
               Horses (K).Coat := Natural (Get (1));
               Horses (K).Cart := Natural (Get (1));
               Horses (K).Rider := (if Version >= 112 then Natural (Get (1)) else 0);
               Horses (K).Stepping_Aside := False;
               Horses (K).Rail := (if Version >= 114 then Natural (Get (1)) else 0);
               if Horses (K).Rail > 0 then
                  Horses (K).Corner := Natural (Get (1));
                  Horses (K).Stand := Get_V;
                  if Horses (K).Rail > N_Carts or else Horses (K).Corner not in 1 .. 4
                    or else not Horses (K).Here or else Horses (K).Cart /= 0 or else Horses (K).Rider /= 0
                    or else (for some J in 1 .. K - 1 => Horses (J).Rail = Horses (K).Rail
                             and then Horses (J).Corner = Horses (K).Corner)
                  then
                     raise Bad_Save;
                  end if;
               elsif Version >= 118 and then Get_B then
                  Horses (K).Stepping_Aside := True;
                  Horses (K).Stand := Get_V;
                  if not Horses (K).Here or else Horses (K).Cart /= 0 or else Horses (K).Rider /= 0
                    or else Horses (K).Stand.Z <= 0.0
                    or else Flat_Dist (Horses (K).P, Horses (K).Stand) > Float (Horse_Room_M) + 3.0
                  then
                     raise Bad_Save;
                  end if;
               end if;
               if Horses (K).Coat > 3 or else Horses (K).Cart > N_Carts
                 or else (Horses (K).Rider /= 0 and then
                            (K <= Max_Carts or else not Horses (K).Here or else Horses (K).Cart /= 0
                             or else Horses (K).Rider > N_Members
                             or else Band (Horses (K).Rider).State /= Arriving
                             or else Role_Of (Horses (K).Rider) /= (if K = Max_Horses then Lord else Priest)))
               then
                  raise Bad_Save;
               end if;
            end loop;
            for K in 1 .. (if Version >= 112 then Max_Carts else 2) loop
               declare
                  T : Train_Rec renames Trains (K);
               begin
                  T := (others => <>);
                  T.Leader := Natural (Get (1));
                  if T.Leader > N_Members then
                     raise Bad_Save;
                  end if;
                  if T.Leader > 0 then
                     T.Horse := Natural (Get (1));
                     T.Cart := Natural (Get (1));
                     T.Leg := Natural (Get (1));
                     T.Stand := Get_V;
                     T.Stand_X := Get_B;
                     T.Stand_Turn := Get_F;
                     T.Behind := Get_V;
                     T.Ahead := Get_V;
                     T.Out_P := Get_V;
                     T.Home := Get_V;
                     T.Hold := Get_F;
                     T.N := Natural (Get (1));
                     if T.Horse > N_Horses or else T.Cart > N_Carts or else T.N > Crumb_Most then
                        raise Bad_Save;
                     end if;
                     for J in 1 .. T.N loop
                        T.Crumbs (J) := Get_V;
                     end loop;
                  end if;
               end;
            end loop;
         else
            Arrival_On := False;
         end if;
         if Version >= 48 then              --  (the stable's straw for its horses: none before)
            First_Feed.Staged_N := Natural (Get (2));
            First_Feed.Trough_N := Natural (Get (2));
         else
            First_Feed.Staged_N := 0;
            First_Feed.Trough_N := 0;
         end if;
         if Version >= 49 then              --  (the stalls: a stable of before is the horse shelter)
            Stable_Stalls_On := Get_B;
            for Z in 1 .. N_Zones loop
               if Zones (Z).Kind = Stable_Zone then
                  Zones (Z).Stalls := Get_B;
                  if Contoured then
                     declare
                        Plan : constant Natural := Natural (Get (1));
                        Count : constant Natural := Plan mod 8;
                        More : constant Boolean := Plan mod 16 >= 8;
                        Detail : constant Natural := (if More then Natural (Get (1)) else 0);
                        Boarded : constant Boolean := Detail >= 128;
                        Used : constant Boolean := Detail mod 128 >= 64;
                        Beds : constant Natural := Detail mod 8;
                        Prior : constant Natural := Plan / 16 mod 8;
                        Fitting : constant Boolean := Plan >= 128;
                     begin
                        if (Count /= 0 and then (not Zones (Z).Stalls or else Count not in 2 .. CB.Max_Stalls))
                          or else (Prior > 0 and then (Prior not in 2 .. Count - 1 or else Zones (Z).Built))
                          or else (Fitting and then Prior = 0)
                          or else (More and then (Detail = 0 or else Count = 0))
                          or else (Beds > 0 and then (Zones (Z).Built or else Prior + Beds >= Count
                                                      or else (Prior > 0 and then not Fitting)))
                        then
                           return;
                        end if;
                        Zones (Z).Bays := Count;
                        Zones (Z).Growing_From := Prior;
                        Zones (Z).Fitting_Bays := Fitting;
                        Zones (Z).Boarded_Stalls := Boarded;
                        Zones (Z).Straw_Down := Beds;
                        Zones (Z).First_Share := Detail / 8 mod 8;
                        if Used then
                           if not Boarded or else Zones (Z).Leaving then
                              return;
                           end if;
                           for Bay in 1 .. Count loop
                              declare
                                 W : constant Natural := Natural (Get (1));
                              begin
                                 if W > 0 then
                                    if W >= 16 or else W mod 8 not in 1 .. Litter_Nights
                                      or else (not Zones (Z).Built and then Bay > Prior)
                                    then
                                       return;
                                    end if;
                                    Zones (Z).Wear (Bay) := W mod 8;
                                    Zones (Z).Dirty (Bay) := W >= 8;
                                    Zones (Z).Last_Night (Bay) := Natural (Get (4));
                                    if Zones (Z).Last_Night (Bay) not in 1 .. Stall_Beds.Night_Index then
                                       return;
                                    end if;
                                 end if;
                              end;
                           end loop;
                           if (for all W of Zones (Z).Wear => W = 0) then
                              return;
                           end if;
                        end if;
                        if With_Compost and then Boarded and then not Zones (Z).Leaving then
                           Get_Heap (Z);
                        end if;
                     end;
                  end if;
               end if;
            end loop;
         else
            --  (a stable of before is the horse shelter; one placed from now on, in a save of before, has
            --  its stalls as the game now says: the switch is left as it is)
            for Z in 1 .. N_Zones loop
               Zones (Z).Stalls := False;
            end loop;
         end if;
         if Version >= 50 then              --  (built flat: a stable of before is not)
            Stable_Flat_On := Get_B;
            for Z in 1 .. N_Zones loop
               if Zones (Z).Kind = Stable_Zone then
                  Zones (Z).Flat := Get_B;
               end if;
            end loop;
         else
            for Z in 1 .. N_Zones loop               --  (likewise: the switch left as it is)
               Zones (Z).Flat := False;
            end loop;
         end if;
         if Version >= 51 then              --  (the night in the stalls: none before)
            Stable_Night_On := Get_B;
            for K in 1 .. N_Horses loop
               Horses (K).Night := Natural (Get (1));
               Horses (K).Leg := Natural (Get (1));
               Horses (K).Goal := Get_V;
            end loop;
         else
            for K in 1 .. N_Horses loop              --  (likewise: the switch left as it is)
               Horses (K).Night := 0;
               Horses (K).Leg := 0;
            end loop;
         end if;
         if Version >= 52 then              --  (blob 52) nobody shut in by its building: a stable of before as it was
            Stable_Way_Out_On := Get_B;
            for Z in 1 .. N_Zones loop
               if Zones (Z).Kind = Stable_Zone then
                  Zones (Z).Way_Out := Get_B;
               end if;
            end loop;
         else
            for Z in 1 .. N_Zones loop               --  (likewise: the switch left as it is)
               Zones (Z).Way_Out := False;
            end loop;
         end if;
         if Version >= 53 then              --  (blob 53) the whole box: a stable of before has its ground as it was
            Stable_Whole_On := Get_B;
            for Z in 1 .. N_Zones loop
               if Zones (Z).Kind = Stable_Zone then
                  Zones (Z).Whole := Get_B;
               end if;
            end loop;
         else
            for Z in 1 .. N_Zones loop               --  (likewise: the switch left as it is)
               Zones (Z).Whole := False;
            end loop;
         end if;
         if Version >= 54 then              --  (blob 54) its yard beaten: a stable of before has its turf as it was
            Stable_Beaten_On := Get_B;
            for Z in 1 .. N_Zones loop
               if Zones (Z).Kind = Stable_Zone then
                  Zones (Z).Beaten := Get_B;
               end if;
            end loop;
         else
            for Z in 1 .. N_Zones loop               --  (likewise: the switch left as it is)
               Zones (Z).Beaten := False;
            end loop;
         end if;
         for K in Carts'Range loop          --  (blob 55) (a bed aslant: none before)
            Carts (K).Slant := 0;
         end loop;
         for K in Trains'Range loop
            Trains (K).Stand_Slant := 0;
         end loop;
         if Version >= 55 then              --  (blob 55)
            for K in 1 .. N_Carts loop
               declare
                  S : constant Natural := Natural (Get (1));
               begin
                  if S > 2 then
                     raise Bad_Save;
                  end if;
                  Carts (K).Slant := S - 1;
               end;
            end loop;
            for K in Trains'Range loop
               if Trains (K).Leader > 0 then
                  declare
                     S : constant Natural := Natural (Get (1));
                  begin
                     if S > 2 then
                        raise Bad_Save;
                     end if;
                     Trains (K).Stand_Slant := S - 1;
                  end;
               end if;
            end loop;
         end if;
         if Version >= 56 then              --  (blob 56) a zone's ground made at its path's height
            Zone_Level_On := Get_B;         --  (blob 56)
            for Z in 1 .. N_Zones loop
               if Zones (Z).Kind = Stable_Zone then
                  Zones (Z).Pad := Natural (Get (2));   --  (blob 56)
               end if;
            end loop;
         else
            for Z in 1 .. N_Zones loop               --  (a stable of before: its level read as before; the switch left)
               Zones (Z).Pad := 0;
            end loop;
         end if;
         Zone_Pad_Z := 0;                   --  (a stable's level and building, worked out before this was read)
         Shelter_Cache_Z := 0;
         if Version >= 57 then              --  (blob 57) (a stable beside a path at 45 degrees; in a save of
            Stable_Turn_On := Get_B;        --  before the switch is left as the game now says it)
         end if;
         for K in Carts'Range loop
            Carts (K).Load := [others => 0];
            Carts (K).Loads := 0;
         end loop;
         for K in Trains'Range loop
            Trains (K).Haul := 0;
            Trains (K).Pile := 0;
            Trains (K).Phase := 0;
         end loop;
         Hand_N := [others => 0];
         if Version >= 58 then              --  (blob 58) (the stockhands; in a save of before the switch is left
            Hands_On := Get_B;              --  as the game now says it, and they are chosen at its first second)
            for K in Hand_N'Range loop
               Hand_N (K) := Natural (Get (1));
               if Hand_N (K) > N_Members then
                  raise Bad_Save;
               end if;
            end loop;
         end if;
         if Version >= 59 then              --  (blob 59) (a stockhand's cart; in a save of before the switch is
            Haul_Carts_On := Get_B;         --  left as the game now says it, the carts hold nothing)
            for K in 1 .. N_Carts loop
               Carts (K).Loads := Natural (Get (1));
               for Kd in Nothing .. Last_Kind loop
                  Carts (K).Load (Kd) := Natural (Get (2));
               end loop;
            end loop;
            for K in Trains'Range loop
               if Trains (K).Leader > 0 then
                  Trains (K).Haul := Natural (Get (1));
                  Trains (K).Pile := Natural (Get (2));
                  Trains (K).Phase := Natural (Get (1));
                  if Trains (K).Haul > (if Version >= 62 then 4 else 2) or else Trains (K).Pile > N_Zones
                    or else Trains (K).Phase > 40
                  then
                     raise Bad_Save;
                  end if;
               end if;
            end loop;
         end if;
         if Version >= 60 then              --  (blob 60) (the faults of a stockhand's cart mended; in a save of before,
            Clear_Pen_On := Get_B;          --  each is left as the game now says it)
            Cart_Ways_On := Get_B;
            Eight_Ways_On := Get_B;
            Rounds_On := Get_B;
         end if;
         if Version >= 61 then              --  (blob 61) (a cart's bed and its horse clear; in a save of before, as the
            Bed_Clear_On := Get_B;          --  game now says it)
         elsif Version = 60 and then Pos = B'Last then
            Bed_Clear_On := Get_B;          --  (60 as db23140 wrote it, its fifth switch the bed's: its build stood in
         end if;                            --  bin/ before 61, as 5f6e002's did, which wrote four)
         for K in Trains'Range loop
            Trains (K).Site := 0;
         end loop;
         if Version >= 62 then              --  (blob 62) (turned about at the end of the path, and taking goods out;
            End_Turns_On := Get_B;          --  in a save of before, as the game now says it, and no train delivers)
            Deliveries_On := Get_B;
            for K in Trains'Range loop
               if Trains (K).Leader > 0 then
                  Trains (K).Site := Natural (Get (2));
                  if Trains (K).Site > N_Houses then
                     raise Bad_Save;
                  end if;
               end if;
            end loop;
         end if;
         for K in Trains'Range loop
            Trains (K).Side := 0;
         end loop;
         if Version >= 63 then              --  (blob 63) (turned about by hand; in a save of before, as the game now
            Hand_Turns_On := Get_B;         --  says it, and no train is turning so)
            for K in Trains'Range loop
               if Trains (K).Leader > 0 then
                  declare
                     V : constant Natural := Natural (Get (1));
                  begin
                     if V > 6 then
                        raise Bad_Save;
                     end if;
                     Trains (K).Side := V - 3;
                  end;
               end if;
            end loop;
         end if;
         if Version >= 64 then              --  (blob 64) (slower to get hungry; in a save of before, as the game now
            Slower_Hunger_On := Get_B;      --  says it)
         end if;
         if Version >= 65 then              --  (blob 65) (stew more filling; in a save of before, as the game now
            Fuller_Stew_On := Get_B;        --  says it)
         end if;
         if Version in 66 .. 68 then        --  (blobs 66 to 68) (the builders' help unloading, taken out in 69: its
            declare                         --  switch's byte, read and dropped; and the train each builder at it
               Was : constant Boolean := Get_B with Unreferenced;     --  unloaded, a byte each, dropped likewise)
            begin
               for I in 1 .. N_Members loop
                  if Helped (I) then
                     if Natural (Get (1)) not in Trains'Range then
                        raise Bad_Save;
                     end if;
                     if Band (I).Carried > 0 then
                        Band (I).Use_For := For_Staging;
                     end if;
                     Band (I).Route.N := 0;
                     Band (I).Wait := 0.3;
                  end if;
               end loop;
               for K in Trains'Range loop   --  (the stockhand holding its horse while they unloaded: unloads on)
                  if Trains (K).Leader in 1 .. N_Members and then Trains (K).Leg = 36 and then Trains (K).Phase = 6
                  then
                     Trains (K).Phase := 0;
                     Band (Trains (K).Leader).Route.N := 0;
                  end if;
               end loop;
            end;
         end if;
         if Version >= 67 then              --  (blob 67) (the carpenter left out of the builders; in a save of
            Carp_Aside_On := Get_B;         --  before, as the game now says it)
         end if;
         if Version >= 68 then              --  (blob 68) (eating ahead of hunger; in a save of before, as the
            Eat_Ahead_On := Get_B;          --  game now says it)
         end if;
         --  (blob 70) (paths side by side, and a cart keeping to a road: a horse backed in and a cart's way go by
         --  them long after a zone is put down, so a save carries them.  Reset leaves the two as the program has
         --  them, as it does every switch that is not saved: an option given a census stands across its resets;
         --  and so does a save of before)
         if Version >= 70 then
            Beside_On := Get_B;
            Cart_Roads_On := Get_B;
         end if;
         --  (blob 71) (a stockpile designated for a purpose: in a save of before none is, and the switch is as
         --  the program has it)
         if Version >= 71 then
            Purpose_On := Get_B;
            for Z in 1 .. N_Zones loop
               declare
                  V : constant Natural := Natural (Get (1));
               begin
                  if V > Pile_Purpose'Pos (if With_Lodges then Hunting_Lodge else Orchard) then
                     raise Bad_Save;
                  end if;
                  Zones (Z).Purpose := Pile_Purpose'Val (V);
               end;
            end loop;
         end if;
         --  (blob 72) (a lumber yard's campfire: in a save of before none has a place: one is given at the next
         --  colony second, the rule as the program has it)
         if Version >= 72 then
            Yard_Fire_On := Get_B;
            for Z in 1 .. N_Zones loop
               if Get_B then
                  declare
                     F : Yard_Fire_Rec renames Zones (Z).Fire;
                  begin
                     F.Set := True;
                     F.Spot := Get_V;
                     F.Stones := Natural (Get (1));
                     F.Logs := Natural (Get (1));
                     F.Built := Get_B;
                     F.Fuel_H := Get_F;
                     F.Ember_H := Get_F;
                     F.Burnt := Natural (Get (4));
                     if not (F.Fuel_H >= 0.0 and then F.Fuel_H <= 1.0E4 and then F.Ember_H >= 0.0
                             and then F.Ember_H <= Die_Down_Hours)
                     then
                        raise Bad_Save;
                     end if;
                  end;
               end if;
            end loop;
         end if;
         --  (blob 73) (a stockpile made one level, and its banks walled in stone: a place made level, a felled
         --  tree's ground made level again, a place kept closed and the walls still to lay go by them every second
         --  after a stockpile is put down, so a save carries them; in a save of before, as the program has them)
         if Version >= 73 then
            Flat_On := Get_B;
            Pile_Walls_On := Get_B;
         end if;
         --  (blob 74) (and its ground the band's to make level: what a put-down plans, what a bout makes and what
         --  a place waits closed for go by it; in a save of before, as the program has it)
         if Version >= 74 then
            Pile_Labour_On := Get_B;
         end if;
         if Version >= 78 then
            for Z in 1 .. N_Zones loop
               Zones (Z).Fire.Stew := Natural (Get (2));
               Zones (Z).Fire.Delivered := Natural (Get (4));
               if Zones (Z).Fire.Stew > Camp_Crock or else Zones (Z).Fire.Stew > Zones (Z).Fire.Delivered then
                  raise Bad_Save;
               end if;
            end loop;
            for C in 1 .. N_Carts loop
               Carts (C).Stew := Natural (Get (2));
               if Carts (C).Stew > Camp_Crock then
                  raise Bad_Save;
               end if;
            end loop;
            for I in 1 .. N_Members loop
               Band (I).Meal_Zone := Natural (Get (2));
               Band (I).Carried_Stew := Natural (Get (2));
               if Band (I).Carried_Stew > Camp_Crock or else Band (I).Meal_Zone > N_Zones or else
                 (Band (I).Meal_Zone /= 0 and then (Band (I).State /= To_Eat or else not Band (I).From_Pot))
               then
                  raise Bad_Save;
               end if;
            end loop;
         end if;
         --  (a square founded with its walls outside its floor: said over the blocks of its zone's
         --  frame, with the rings kept outside its four sides: Save)
         Square_Outside := False;
         Square_Strip := [others => 0];
         if Camp_Square and then Camp_Zone_N > 0 and then Zones (Camp_Zone_N).Placed
           and then Zones (Camp_Zone_N).Along_B >= 128
         then
            declare
               Packed : constant Natural := Zones (Camp_Zone_N).Along_B / 256;
            begin
               Square_Outside := True;
               Square_Strip := [Packed mod 4, (Packed / 4) mod 4, (Packed / 16) mod 4, (Packed / 64) mod 4];
               Zones (Camp_Zone_N).Along_B := Zones (Camp_Zone_N).Along_B mod 128;
            end;
         end if;
      end if;                               --  (a colony of blob 30: its houses stay as they were begun; the
                                            --  next it begins, and what its people do, are as a colony's
                                            --  founded now)
   else
      --  (a blob of before housing: nobody is building a house; beds are
      --  made from now on, as a colony founded now makes them)
      N_Lots := 0;
      Lots_Are_Short := False;
      Pace_Now := 1.0;                  --  (and it works and walks as it did)
      Hold_On := False;                 --  (and its cook keeps nothing back, as none did)
      Curing_On := False;               --  (no cart, and its meat in joints)
      Arrival_On := False;              --  (and it did not walk in)
      Ladders_On := False;              --  (and its roofs thatched from the ground)
      Holes_On := False;                --  (and its paths laid down into holes)
      Pull_On := False;                 --  (and the cart, had it one, left where it stood)
      Builders_Cap := 0;                --  (and no limit on its builders,
      Least_M := 0.0;                   --  and a stockpile of any size,
      Overflow_On := False;             --  with no overflow places,
      Store_On := False;                --  and no storehouse,
      Keep_On := False;                 --  no stockman,
      Keeper_N := 0;
      Hand_N := [others => 0];          --  (nor stockhands)
      Carp_On := False;                 --  no carpenter,
      Carp_N := 0;
      Water_Is_On := False;             --  no water brought in,
      Last_N := 0;                      --  none of the stores' places kept,
      Top_Cut_On := False;              --  long grass cut where it was found,
      Share_On := False;                --  and a bush one gatherer's)
      Store_Built_By := 0;
      Cart_Towed := False;
      Cart_Bound := False;
      Cart_By := 0;
      Cart_Tried := True;
      Beds_On := True;
      Bed_Sheaves := 0;
      for I in 1 .. N_Members loop
         Band (I).Bed := False;
         Band (I).Bed_Has := 0;
         Band (I).Placed := False;
      end loop;
      for I in 1 .. N_Members loop
         Band (I).Site := 0;
         Band (I).Site_Patch := 0;
      end loop;
   end if;
   if Version in 35 .. 78 then
      --  Earlier saves have the search radius but no per-stack flag.
      --  A distant stockpile may already have indexed bushes over its
      --  footprint. Do not rediscover them, including across a stack edge.
      for X in Indexed'Range (1) loop
         for Y in Indexed'Range (2) loop
            Indexed_Far (X, Y) := Indexed (X, Y) and then Beyond_Forage (X, Y);
         end loop;
      end loop;
      for K in 1 .. N_Bushes loop
         for J in 1 .. Bushes (K).N loop
            declare
               P : Block_Pos renames Bushes (K).Blocks (J);
               X : constant Integer := Floor_Div (Integer (P.X), Chunk_B);
               Y : constant Integer := Floor_Div (Integer (P.Y), Chunk_B);
            begin
               if X in Indexed'Range (1) and then Y in Indexed'Range (2) then
                  Indexed_Far (X, Y) := False;
               end if;
            end;
         end loop;
      end loop;
   end if;
   Count_Housing;
   BP_Of := 0;
   --  what of the paths is still to lay is read from the ground at the next
   --  step (till then every stretch is taken to be all to lay, so that the
   --  colony's ground reaches it)
   Count_Staged;                      --  (which stockyards have places on their staging: not saved)
   for K in 1 .. N_Paths loop
      Path_List (K).Known := False;
      Path_List (K).Todo := (if Labour_On then All_Metres (Path_List (K)) else 0);
   end loop;
   Count_Paths;
   Walls_Stale := True;                   --  (nothing of a square's walls is kept: counted at the next step,
   Wall_Left_N := 0;                      --  and a stockpile's trees when next asked)
   Box_Trees_At := Natural'Last;
   Paths_Stale := True;
   --  what each had reserved, and the way it was going
   for I in 1 .. N_Members loop
      declare
         M : Member renames Band (I);
      begin
         if M.State in To_Bush | Picking and then M.Bush in 1 .. N_Bushes then
            Bushes (M.Bush).Reserved_By := I;
         end if;
         if M.State in To_Store | Storing and then M.Cell in 1 .. N_Cells then
            Cells (M.Cell).Incoming := Cells (M.Cell).Incoming + M.Carried;
         elsif M.State in To_Store | Storing
           and then (not Clearance or else M.Cell /= 0 or else M.Pile not in 1 .. N_Piles
                     or else M.Carry /= Wood or else M.Carried /= 1)
         then
            raise Bad_Save;
         end if;
         if M.State in To_Drink | Drinking
           and then (not Drinking_Water or else M.Cell not in 1 .. N_Cells or else Cells (M.Cell).Fit /= Water_Barrel)
         then
            raise Bad_Save;
         end if;
         if M.State = To_Eat and then M.Meal_Zone /= 0 then
            declare
               F : Yard_Fire_Rec renames Zones (M.Meal_Zone).Fire;
            begin
               F.Reserved := F.Reserved + M.Ration;
               if F.Reserved > F.Stew then
                  raise Bad_Save;
               end if;
            end;
         elsif M.State = To_Eat and then M.From_Pot then
            Pot_Out := Pot_Out + M.Ration;
         elsif M.State = To_Eat and then M.Cell in 1 .. N_Cells then
            Cells (M.Cell).Outgoing := Cells (M.Cell).Outgoing
              + Items_For (M.Ration, Positive'Max (1, Raw_Food (Cells (M.Cell).Kind)));
         end if;
         if M.State in To_Take | Taking and then M.Cell in 1 .. N_Cells then
            Cells (M.Cell).Outgoing := Cells (M.Cell).Outgoing + M.Due;
         end if;
         --  (a tree is whoever's errand it is, felling it or picking its apples: it is taken and
         --  let go together with M.Tree, in every state.  Until 2026-11-21 only a feller's was made
         --  again, and an apple tree being picked was nobody's after a load: another went for it)
         if M.Tree in 1 .. N_Trees then
            Trees (M.Tree).Reserved_By := I;
         end if;
         if M.State in To_Pile | Lifting and then M.Pile in 1 .. N_Piles then
            Piles (M.Pile).Claimed := Piles (M.Pile).Claimed + 1;
         end if;
         if not Aside and then M.State in To_Carcass | Lifting_Carcass then
            --  No early reservations existed before the verge trip.
            M.Cell2 := 0;
         elsif Aside and then M.State in To_Carcass | Lifting_Carcass and then M.Cell2 /= 0
           and then (M.Prize not in 1 .. N_Carcasses or else not Carcasses (M.Prize).Aside
                     or else not Carcasses (M.Prize).Lying or else Carcasses (M.Prize).Owner /= I
                     or else M.Cell not in 1 .. N_Cells or else M.Cell2 not in 1 .. N_Cells or else M.Cell = M.Cell2)
         then
            raise Bad_Save;
         end if;
         if (M.State in To_Butcher | Butchering or else (Aside and then M.State in To_Carcass | Lifting_Carcass))
           and then M.Prize in 1 .. N_Carcasses
           and then M.Cell in 1 .. N_Cells and then M.Cell2 in 1 .. N_Cells
         then
            Cells (M.Cell).Incoming := Cells (M.Cell).Incoming + Meat_Of (Carcasses (M.Prize).Class);
            Cells (M.Cell2).Incoming := Cells (M.Cell2).Incoming + 1;
         end if;
      end;
   end loop;
   if (Version < 82 and then (for some I in 1 .. N_Members => Band (I).State >= Servicing))
     or else (Version < 87 and then (for some I in 1 .. N_Members => Band (I).State in Table_Trip))
     or else (Version < 89 and then (for some I in 1 .. N_Members => Band (I).State in Bedside))
     or else (Version < 83 and then (for some I in 1 .. N_Members => Band (I).State in To_Bench | At_Bench))
   then
      raise Bad_Save;
   end if;
   Issue_Shovels := Version >= 93 and then (Tools_Off and 2) = 0;
   Issue_Sickles := Version >= 94 and then (Tools_Off and 4) = 0;
   Keep_Orders := Version >= 95;
   Climb_On := Version >= 96;
   Handle_On := Version >= 97;
   Hold_Logs := Version >= 98;
   Return_Idle := Version >= 99;
   Return_Bare := Version >= 100;
   Step_To_Frame := Version >= 101;
   Lift_Ends := Version >= 102;
   Reserve_Frontage := Version >= 103;
   Keep_Turns_Clear := Version >= 104;
   Park_For_Meals := Version >= 105;
   Walk_Round_Team := Version >= 106;
   Route_Freight := Version >= 107;
   if Version >= 92 then
      Task_Tools := (Tools_Off and 1) = 0;
   end if;
   if Version >= 81 then
      for I in 1 .. N_Members loop
         if Version >= 92 then
            Band (I).Duty := Duty_Kind'Val (Get (1));
            Band (I).After_Rack := Rack_Plan'Val (Get (1));
            if Version >= 96 then
               declare
                  H : constant Natural := Natural (Get (1));
                  T : constant Natural := Natural (Get (1));
               begin
                  if (H = 0) /= (T = 0) or else H > N_Houses
                    or else (H > 0 and then
                              (Houses (H).Ladder = 0 or else Band (I).Is_Dead or else T > Climb_Length (H)
                               or else (for some J in 1 .. I - 1 => Band (J).Rung_Site = H or else Handling_At (J) = H)))
                  then
                     raise Bad_Save;
                  end if;
                  Band (I).Rung_Site := H;
                  Band (I).Climb_Tick := T;
                  Band (I).Prev_Climb := T;
                  if Version >= 97 then
                     declare
                        M : Member renames Band (I);
                        K : constant Natural := M.Ladder_Of;
                     begin
                        M.Lift_Tick := Natural (Get (1));
                        if Version >= 98 then
                           M.Ladder_Log := Natural (Get (4));
                           if M.Ladder_Log > 0 then
                              if M.Ladder_Log > N_Cells or else M.Is_Dead or else M.Carried > 0
                                or else M.Duty /= Join_Timber or else M.State not in Idle | To_Kit | Exchanging | Servicing
                                or else H > 0 or else M.Lift_Tick > 0
                              then
                                 raise Bad_Save;
                              end if;
                              declare
                                 C : Cell renames Cells (M.Ladder_Log);
                              begin
                                 if C.Kind /= Wood or else C.Count < C.Outgoing + Ladder_Wood then
                                    raise Bad_Save;
                                 end if;
                                 C.Outgoing := C.Outgoing + Ladder_Wood;
                              end;
                           end if;
                        end if;
                        if M.Lift_Tick > 0 and then
                          (M.Lift_Tick > Ladder_Lift_Ticks or else H > 0 or else M.Is_Dead or else M.Carried > 0
                           or else K = 0 or else Houses (K).Ladder = 0
                           or else (for some J in 1 .. I - 1 => Band (J).Rung_Site = K or else Handling_At (J) = K))
                        then
                           raise Bad_Save;
                        end if;
                     end;
                  end if;
               end;
            end if;
            if (Version < 93 and then Band (I).Duty = Level_Ground)
              or else (Version < 94 and then Band (I).Duty = Cut_Straw)
            then
               raise Bad_Save;
            end if;
         end if;
         for T in EQ.Tool'First .. Last_Tool (Version) loop
            Band (I).Gear (T) := Boolean'Val (Get (1));
         end loop;
         if Version >= 89 then
            for T in EQ.Tool'First .. Last_Tool (Version) loop
               Band (I).Shelved (T) := Boolean'Val (Get (1));
            end loop;
         end if;
      end loop;
      if Version >= 82 then
         declare
            Rate : constant Natural := Natural (Get (2));
         begin
            if Rate > Wear_Rate'Last then
               raise Bad_Save;
            end if;
            Wear := Rate;
         end;
         Services := Natural (Get (4));
         Deliveries_By_Hand := Natural (Get (4));
         for I in 1 .. N_Members loop
            for T in EQ.Tool'First .. Last_Tool (Version) loop
               Band (I).Uses (T) := Natural (Get (2));
            end loop;
            declare
               P : Tool_Load renames Band (I).Parcel;
            begin
               P.Recipient := Natural (Get (1));
               P.In_Hand := Boolean'Val (Get (1));
               if P.In_Hand or else P.Recipient /= 0 then
                  declare
                     Kind : constant Natural := Natural (Get (1));
                  begin
                     if Kind > EQ.Tool'Pos (Last_Tool (Version)) then
                        raise Bad_Save;
                     end if;
                     P.Which := EQ.Tool'Val (Kind);
                  end;
                  P.Uses := Natural (Get (2));
               end if;
            end;
         end loop;
         if Version >= 83 then
            Bench_Stands := Get_B;
            Staged_Wood := Natural (Get (1));
            if Staged_Wood > Castle.Recipes.Timber (EQ.Workbench) then
               raise Bad_Save;
            end if;
            if Version >= 84 then
               Shop := Natural (Get (1));
               Staged_At := Natural (Get (1));
               for Z in 1 .. N_Zones loop
                  Zones (Z).Craft := Get_B;
                  if Zones (Z).Craft and then Zones (Z).Kind /= Habitation_Zone then
                     raise Bad_Save;
                  end if;
               end loop;
               for H in 1 .. N_Houses loop
                  Houses (H).Bench := Get_B;
                  if Version >= 85 then
                     declare
                        S : constant Natural := Natural (Get (1));
                     begin
                        if S > EQ.Shed_Stage'Pos (EQ.Covered) or else (S > 0 and then not Houses (H).Bench) then
                           raise Bad_Save;
                        end if;
                        Houses (H).Shed := EQ.Shed_Stage'Val (S);
                        if Version >= 86 then
                           declare
                              R : constant Natural := Natural (Get (1));
                              N : constant Natural := Natural (Get (1));
                           begin
                              if R > EQ.Room_Stage'Pos (EQ.Enclosed) or else (R > 0 and then Shed_Of (H) /= EQ.Covered)
                                or else N > EQ.Rack_Count'Last or else (N > 0 and then R /= EQ.Room_Stage'Pos (EQ.Enclosed))
                              then
                                 raise Bad_Save;
                              end if;
                              Houses (H).Room := EQ.Room_Stage'Val (R);
                              Houses (H).Blanks := N;
                              Houses (H).Survey_Store := Version = 107 and then Room_Of (H) = EQ.Enclosed;
                              if Version >= 108 then
                                 declare
                                    Side : constant Natural := Natural (Get (1));
                                    Step : constant Natural := Natural (Get (1));
                                    Logs : constant Natural := Natural (Get (1));
                                 begin
                                    if Side > WR.Eave'Pos (WR.Rear_Wall) or else Step > WR.Store_Stage'Pos (WR.Covered)
                                      or else Logs > EQ.Rack_Count'Last
                                      or else (Logs > 0 and then Step /= WR.Store_Stage'Pos (WR.Covered))
                                      or else (if Side = 0 then Step /= 0
                                               else Room_Of (H) /= EQ.Enclosed or else
                                                 (WR.Eave'Val (Side) = WR.Rear_Wall) /= Houses (H).F.Ridge_Along_U)
                                    then
                                       raise Bad_Save;
                                    end if;
                                    Houses (H).Lean_To := (WR.Eave'Val (Side), WR.Store_Stage'Val (Step), Logs);
                                 end;
                              end if;
                           end;
                        end if;
                     end;
                  end if;
                  if (Houses (H).Bench or else H = Staged_At)
                    and then (Houses (H).F.Kind /= CB.Hovel or else Houses (H).F.Lumber_Camp)
                  then
                     raise Bad_Save;
                  end if;
               end loop;
               Staged_Outside := Version >= 85 and then Get_B;
               if (Shop > 0 and then not Can_Host (Shop)) or else Staged_At > N_Houses
                 or else (Staged_Wood = 0 and then Staged_At /= 0)
                 or else (Staged_Outside and then (Staged_At = 0 or else Shed_Of (Staged_At) /= EQ.Covered
                                                  or else Staged_Wood not in 1 .. Castle.Recipes.Timber (EQ.Make_Bucket)))
               then
                  raise Bad_Save;
               end if;
            end if;
            for P in EQ.Product loop
               declare
                  T : constant EQ.Tool := EQ.Output (P);
               begin
                  Made_Kit (T) := Natural (Get (1));
                  if Made_Kit (T) > 0 and then
                    ((Version = 83 and then not Bench_Stands) or else Kit_Supply (T) > N_Members)
                  then
                     raise Bad_Save;
                  end if;
               end;
            end loop;
            for I in 1 .. N_Members loop
               if Band (I).Use_For = For_Workshop then
                  declare
                     M : Member renames Band (I);
                     P : constant Natural := Natural (Get (1));
                  begin
                     if P > EQ.Project'Pos (EQ.Project'Last)
                       or else (P = EQ.Project'Pos (EQ.Make_Smoking_Rack) and then not With_Smoke)
                     then
                        raise Bad_Save;
                     end if;
                     M.Project := EQ.Project'Val (P);
                     M.Supply_To := Natural (Get (1));
                     if M.Is_Dead or else M.Parcel.In_Hand or else M.Supply_To not in 1 .. N_Houses
                       or else M.Project not in EQ.Product | EQ.Furniture | EQ.Stock_Rack | EQ.Stock_Store
                       or else (M.Project = EQ.Stock_Store and then Store_Of (M.Supply_To).Stage /= WR.Covered)
                       or else (for some J in 1 .. I - 1 => Band (J).Use_For = For_Workshop)
                       or else (case M.State is
                                   when To_Take | Taking =>
                                     M.Carried /= 0 or else M.Due /= 1 or else M.Cell not in 1 .. N_Cells
                                       or else Cells (M.Cell).Kind /= Wood,
                                   when To_Bench | At_Bench => M.Carried /= 1 or else M.Carry /= Wood or else M.Due /= 0,
                                   when others => True)
                     then
                        raise Bad_Save;
                     end if;
                  end;
               elsif Band (I).State in To_Bench | At_Bench then
                  declare
                     M : Member renames Band (I);
                     P : constant Natural := Natural (Get (1));
                  begin
                     if P > EQ.Project'Pos (EQ.Project'Last) or else M.Is_Dead or else M.Parcel.In_Hand
                       or else not M.Gear (EQ.Builders_Roll)
                       or else (Version < 85 and then P > EQ.Project'Pos (EQ.Carve_Roll))
                       or else (Version < 86 and then P > EQ.Project'Pos (EQ.Thatch_Shed))
                       or else (Version < 87 and then P > EQ.Project'Pos (EQ.Take_Blank))
                       or else (Version < 88 and then P > EQ.Project'Pos (EQ.Make_Table))
                       or else (Version < 89 and then P > EQ.Project'Pos (EQ.Make_Stool))
                       or else (if P = EQ.Project'Pos (EQ.Make_Smoking_Rack) then not With_Smoke
                                else Version < 108 and then P > EQ.Project'Pos (EQ.Make_Shelves))
                       or else (M.Carried > 0 and then (M.Carry /= Joinery_Input (EQ.Project'Val (P))
                                                       or else M.Use_For /= For_Fitting))
                     then
                        raise Bad_Save;
                     end if;
                     M.Project := EQ.Project'Val (P);
                  end;
               end if;
            end loop;
         end if;
         if Version >= 87 then
            for H in 1 .. N_Houses loop
               Houses (H).Furnished := Get_B;
               Houses (H).Boards := Natural (Get (1));
               if Version >= 88 then
                  Houses (H).Stool := Get_B;
                  Houses (H).Cut_For := Get_Furniture;
               end if;
               if Version >= 89 then
                  for Fitted of Houses (H).Shelves loop
                     Fitted := Boolean'Val (Get (1));
                  end loop;
               end if;
               if (Has_Table (H) and then Houses (H).F.Kind /= CB.Hovel)
                 or else (Has_Stool (H) and then not Has_Table (H))
                 or else (Has_Shelf (H, True) and then not Household_Start and then not Houses (H).F.Lumber_Camp)
                 or else ((Has_Shelf (H) or else Has_Shelf (H, True)) and then not Has_Stool (H))
                 or else (Houses (H).Cut_For /= EQ.Make_Table and then Table_Wood (H) = 0)
                 or else Table_Wood (H) > Castle.Recipes.Timber (Houses (H).Cut_For)
                 or else (Table_Wood (H) > 0 and then Shed_Of (H) /= EQ.Covered)
               then
                  raise Bad_Save;
               end if;
            end loop;
            if Version >= 90 then
               Keep_Furniture := Boolean'Val (Get (1));
               for Kind in EQ.Furniture loop
                  if Kind in EQ.Household_Piece or else With_Smoke then
                     Finished (Kind) := Natural (Get (1));
                     if Finished (Kind) > 0 and then not Finished_Rack (Finished (Kind), Kind).Ready then
                        raise Bad_Save;
                     end if;
                  end if;
               end loop;
            end if;
            Bundle.Ready := Get_B;
            if Bundle.Ready then
               if Version >= 88 then
                  Bundle.Kind := Get_Furniture;
                  Bundle.Second := Bundle.Kind = EQ.Make_Shelves and then Get_B;
               end if;
               Bundle.Source := Natural (Get (1));
               Bundle.Home := Natural (Get (1));
               if Version >= 90 then
                  Bundle.From_Store := Natural (Get (1));
                  Bundle.To_Store := Natural (Get (1));
                  --  Reservation and physical stock must identify one piece.
                  if Finished (Bundle.Kind) /= Bundle.From_Store then
                     raise Bad_Save;
                  end if;
               end if;
               if Bundle.Second and then Bundle.Home = 0 then
                  raise Bad_Save;
               end if;
               if Bundle.From_Store > 0 or else Bundle.To_Store > 0 then
                  if Bundle.Source > 0 or else Bundle.Home > 0 or else Table_Hand = 0
                    or else (Bundle.To_Store > 0 and then
                             (Bundle.From_Store > 0 or else not Finished_Rack (Bundle.To_Store, Bundle.Kind).Ready))
                  then
                     raise Bad_Save;
                  end if;
               elsif Bundle.Source > 0 then
                  if Bundle.Source > N_Houses or else Shed_Of (Bundle.Source) /= EQ.Covered or else Table_Wood (Bundle.Source) > 0
                    or else Bundle.Home > 0 or else (Staged_Outside and then Staged_At = Bundle.Source)
                  then
                     raise Bad_Save;
                  end if;
               elsif Bundle.Home > 0 then
                  if Bundle.Home > N_Houses or else Houses (Bundle.Home).F.Kind /= CB.Hovel
                    or else Hut_Zone (Houses (Bundle.Home).Zone) /= (Bundle.Kind = EQ.Make_Smoking_Rack)
                    or else Houses (Bundle.Home).Smoking_Rack
                    or else Has_Table (Bundle.Home) /= (Bundle.Kind in EQ.Make_Stool | EQ.Make_Shelves)
                    or else Has_Stool (Bundle.Home) /= (Bundle.Kind = EQ.Make_Shelves)
                    or else (Bundle.Second and then not Household_Start and then not Houses (Bundle.Home).F.Lumber_Camp)
                    or else Has_Shelf (Bundle.Home, Bundle.Second) or else Table_Hand = 0
                  then
                     raise Bad_Save;
                  end if;
               else
                  Bundle.Ground := Get_V;
                  if Addressed then
                     declare
                        H : constant Natural := Natural (Get (1));
                        Second : constant Boolean := Get_B;
                     begin
                        if H > N_Houses or else (H > 0 and then Houses (H).F.Kind /= CB.Hovel)
                          or else (H > 0 and then Hut_Zone (Houses (H).Zone) /= (Bundle.Kind = EQ.Make_Smoking_Rack))
                          or else (Second and then (H = 0 or else Bundle.Kind /= EQ.Make_Shelves))
                        then
                           raise Bad_Save;
                        end if;
                        Bundle.Intended := (Home => H, Second => Second, For_Stock => H = 0);
                     end;
                  end if;
                  if Bundle.Ground.X not in 0.0 .. Float (Size_M) or else Bundle.Ground.Y not in 0.0 .. Float (Size_M)
                    or else Bundle.Ground.Z not in 0.0 .. Float (Height_M)
                  then
                     raise Bad_Save;
                  end if;
               end if;
            end if;
            --  Older workshops had their second bed under the bench.
            --  Align its sleeper with the new shelf before validating gear.
            for H in 1 .. N_Houses loop
               if Family_Workshop (H) then
                  Refit_Beds (H, Compact => True);
               end if;
            end loop;
            for I in 1 .. N_Members loop
               if Band (I).State in Bedside or else Band (I).Shelved /= EQ.Empty then
                  declare
                     M : Member renames Band (I);
                  begin
                     if M.Is_Dead or else M.State not in Bedside | Sleeping or else not At_Shelf (I)
                       or else M.Carried > 0 or else M.Parcel.In_Hand
                       or else (M.Shelved and not M.Gear) /= EQ.Empty
                       or else (M.State = Sleeping and then M.Shelved /= M.Gear)
                       or else (M.State = Hanging_Kit and then M.Shelved = M.Gear)
                       or else (M.State = Reclaiming_Kit and then M.Shelved = EQ.Empty)
                       or else (M.State in Bedside and then M.Work not in 0.0 .. Rise_Time (M) + Take_S)
                     then
                        raise Bad_Save;
                     end if;
                  end;
               end if;
               if Band (I).Seat = Dining_Seat then
                  declare
                     H : constant Natural := Home_Of (I);
                  begin
                     if H = 0 or else not Has_Stool (H) or else Diner (H) /= I
                       or else Band (I).Ration = 0 or else Home_Meal (I) = Away
                     then
                        raise Bad_Save;
                     end if;
                  end;
               end if;
               if Band (I).State in Table_Trip
                 and then (not Bundle.Ready or else I /= Table_Hand or else Band (I).Is_Dead
                           or else Band (I).Carried > 0 or else Band (I).Parcel.In_Hand
                           or else (Band (I).State in To_Dwelling | Erecting_Table) /= (Bundle.Home > 0 or else Bundle.To_Store > 0))
               then
                  raise Bad_Save;
               end if;
            end loop;
         end if;
         for T in EQ.Tool'First .. Last_Tool (Version) loop
            for S in 1 .. Kit_On_Rack (T) loop
               --  This refuses more wear than the tool can have.
               Castle.Tool_Wear.Restore (Rack_Uses, T, S, Natural (Get (2)));
            end loop;
         end loop;
      end if;
      if With_Rack and then not RD.Valid (Rack_Move, Kit_On_Rack) then
         raise Bad_Save;
      end if;
      --  Count a porter's own tool, its load and any claim separately.
      --  Only check recipients after the whole roster has been read.
      declare
         Left : EQ.Counts := Rack_Stock;
      begin
         for I in 1 .. N_Members loop
            declare
               M : Member renames Band (I);
               P : Tool_Load renames M.Parcel;
               J : constant Natural := P.Recipient;
            begin
               if (M.Is_Dead and then (M.Gear /= EQ.Empty or else P.In_Hand))
                 or else (M.State in To_Kit .. Passing_Kit and then (M.Is_Dead or else M.Carried > 0))
                 or else (M.State in To_Kit | Exchanging | Servicing | Awaiting_Kit
                          and then J = 0 and then not P.In_Hand and then not Needs_Kit (M))
                 or else (M.State = Servicing and then Giving_Back (M))
                 or else (M.State = Awaiting_Kit and then (P.In_Hand or else not Needs_Kit (M)))
                 or else (M.State in To_Worker | Passing_Kit and then (J = 0 or else not P.In_Hand))
                 or else (P.Uses > EQ.Service_After (P.Which) or else (not P.In_Hand and then P.Uses /= 0))
                 or else (J /= 0 and then
                            (J > N_Members or else J = I or else Band (J).State /= Awaiting_Kit
                             or else not Needs_Kit (Band (J)) or else Next_Tool (Band (J)) /= P.Which
                             or else Courier (J) /= I
                             or else (if P.In_Hand then M.State not in To_Worker | Passing_Kit
                                      else M.State not in To_Kit | Servicing | Exchanging)))
               then
                  raise Bad_Save;
               end if;
               for T in EQ.Tool loop
                  if M.Uses (T) > EQ.Service_After (T) or else (not M.Gear (T) and then M.Uses (T) /= 0) then
                     raise Bad_Save;
                  end if;
                  if Claimed_Kit (I) (T) then
                     if Left (T) = 0 then
                        raise Bad_Save;
                     end if;
                     Left (T) := Left (T) - 1;
                  end if;
               end loop;
            end;
         end loop;
      end;
   else
      if With_Rack or else (for some I in 1 .. N_Members => Band (I).State in To_Kit | Exchanging) then
         raise Bad_Save;
      end if;
      Equip_Party;
   end if;
   --  Older saves only recorded total meat. Leave it undated.
   for C of Cells (1 .. N_Cells) loop
      Cuts.Clear (C.Fresh);
      if Dated and then C.Kind = Meat then
         Get_Cuts (C.Fresh, C.Count);
      end if;
   end loop;
   for M of Band (1 .. N_Members) loop
      Cuts.Clear (M.Fresh);
      if Dated and then M.Carry = Meat then
         Get_Cuts (M.Fresh, M.Carried);
      end if;
   end loop;
   for T of Carts (1 .. N_Carts) loop
      Cuts.Clear (T.Fresh);
      if Dated and then T.Load (Meat) > 0 then
         Get_Cuts (T.Fresh, T.Load (Meat));
      end if;
   end loop;
   if Surveyed then
      for Z of Zones (1 .. N_Zones) loop
         if Z.Purpose = Farmstead then
            Z.Fields.Year := Natural (Get (4));
            Z.Fields.Retry := Natural (Get (4));
            if Z.Fields.Year > Farm_Day / Castle.Climate.Days_Per_Year + 1
              or else Z.Fields.Retry > Tick_N / Tick_Hz + 360
            then
               raise Bad_Save;
            end if;
            Z.Fields.First := Agr.Course'Val (Get (1));
            if Longer then
               declare
                  Flag : constant Natural := Natural (Get (1));
               begin
                  if Flag > 1 then
                     raise Bad_Save;
                  end if;
                  Z.Fields.Longer := Flag = 1;
               end;
            end if;
            if Expanded then
               declare
                  Groups : constant Natural := Natural (Get (1));
               begin
                  if Groups not in Agr.Group_Count then
                     raise Bad_Save;
                  end if;
                  Z.Fields.Groups := Groups;
               end;
            end if;
            for S of Z.Fields.Strips (1 .. Agr.Limit (Z.Fields)) loop
               if Get_B then
                  S.Centre := Get_V;
                  declare
                     Way : constant Natural := Natural (Get (1));
                     Bays : constant Natural := Natural (Get (1));
                  begin
                     if Way not in Agr.Bearing or else Bays not in Agr.Bay_Count
                       or else (not Longer and then Bays > Agr.Short_Bays)
                     then
                        raise Bad_Save;
                     end if;
                     S.Way := Way;
                     S.Bays := Bays;
                  end;
                  if S.Bays <= Agr.Short_Bays then
                     declare
                        Wet : constant Boolean := Get_B;
                     begin
                        S.Water := [others => Wet];
                     end;
                  else
                     for K in 1 .. S.Bays loop
                        declare
                           Flag : constant Natural := Natural (Get (1));
                        begin
                           if Flag > 1 then
                              raise Bad_Save;
                           end if;
                           S.Water (K) := Flag = 1;
                        end;
                     end loop;
                  end if;
                  if In_Work then
                     S.Bed.Turned := Natural (Get (1));
                     S.Bed.Crop := Agr.Crop_Kind'Val (Get (1));
                     S.Bed.Sown := Natural (Get (1));
                     if S.Bed.Turned > Agr.Area (S) or else S.Bed.Sown > S.Bays
                       or else (S.Bed.Crop = Agr.Bare) /= (S.Bed.Sown = 0)
                       or else (S.Bed.Sown > 0 and then S.Bed.Turned /= Agr.Area (S))
                     then
                        raise Bad_Save;
                     end if;
                     for K in 1 .. S.Bed.Sown loop
                        S.Bed.When_Sown (K) := Natural (Get (4));
                        if S.Bed.When_Sown (K) > Farm_Day
                          or else (K > 1 and then S.Bed.When_Sown (K) < S.Bed.When_Sown (K - 1))
                        then
                           raise Bad_Save;
                        end if;
                     end loop;
                  end if;
                  if With_Hay then
                     S.Cut.Summer := Natural (Get (4));
                     S.Cut.Mown := Natural (Get (1));
                     S.Cut.Green := Natural (Get (1));
                     S.Cut.Dry_At := Natural (Get (4));
                     S.Cut.Cleared := Get_B;
                     if S.Cut.Summer > Agr.Summer_No (Farm_Day)
                       or else (S.Cut.Summer = 0) /= (S.Cut.Mown = 0)
                       or else S.Cut.Mown > Agr.Area (S) or else S.Cut.Green > S.Cut.Mown
                       or else (S.Cut.Mown < Agr.Area (S) and then (S.Cut.Dry_At > 0 or else S.Cut.Cleared))
                       or else (S.Cut.Mown = Agr.Area (S) and then S.Cut.Green = 0 and then not S.Cut.Cleared)
                       or else (S.Cut.Mown = Agr.Area (S) and then S.Cut.Green > 0 and then S.Cut.Dry_At = 0)
                       or else (S.Cut.Cleared and then S.Cut.Dry_At > Tick_N / Tick_Hz)
                       or else S.Cut.Dry_At > Tick_N / Tick_Hz + Agr.Drying_S
                     then
                        raise Bad_Save;
                     end if;
                  end if;
                  if Harvest then
                     S.Bed.Reaped := Natural (Get (1));
                     S.Last_Harvest := Natural (Get (4));
                     if S.Last_Harvest > Farm_Day
                       or else (S.Last_Harvest > 0 and then S.Bed.Turned > 0)
                       or else (S.Bed.Reaped > 0 and then
                         (S.Bed.Reaped >= S.Bed.Sown * Agr.Area_Per_Bay or else
                            Agr.Ripe_Day (S.Bed.Crop, S.Bed.When_Sown
                              ((S.Bed.Reaped - 1) / Agr.Area_Per_Bay + 1)) > Farm_Day))
                     then
                        raise Bad_Save;
                     end if;
                  end if;
                  if With_Compost then
                     --  Fallow ground can be dressed before it is turned.
                     for K in 1 .. S.Bays loop
                        S.Dressed (K) := Checked_Flag;
                        if S.Dressed (K) and then K <= S.Bed.Reaped / Agr.Area_Per_Bay then
                           raise Bad_Save;
                        end if;
                        Found_Compost := Found_Compost or else S.Dressed (K);
                     end loop;
                  end if;
                  if Z.Leaving or else S.Centre.X not in 0.0 .. Float (Size_M)
                    or else S.Centre.Y not in 0.0 .. Float (Size_M)
                    or else S.Centre.Z not in 0.25 .. Float (Height_M)
                    or else Flat_Dist (S.Centre, (Z.Lo + Z.Hi) * 0.5) > 48.0
                  then
                     raise Bad_Save;
                  end if;
               end if;
            end loop;
         end if;
      end loop;
   end if;
   if Longer and then (for all Z of Zones (1 .. N_Zones) => not Agr.Long_Layout (Z.Fields)) then
      raise Bad_Save;
   end if;
   if Expanded and then (for all Z of Zones (1 .. N_Zones) => Z.Fields.Groups = 1) then
      raise Bad_Save;
   end if;
   if In_Work then
      for I in 1 .. N_Members loop
         declare
            M : Member renames Band (I);
            Farm : constant Natural := Natural (Get (2));
         begin
            if Farm > N_Zones then
               raise Bad_Save;
            end if;
            M.Farm_Z := Farm;
            if Farm > 0 then
               declare
                  Land : constant Natural := Natural (Get (1));
                  Pass : constant Natural := Natural (Get (1));
               begin
                  if Land not in 1 .. Agr.Limit (Zones (Farm).Fields) or else Pass >= Agr.Metres_Across then
                     raise Bad_Save;
                  end if;
                  M.Land := Land;
                  M.Pass := Pass;
               end;
               if With_Compost then
                  declare
                     Source : constant Natural := Natural (Get (2));
                     Full : constant Boolean := Checked_Flag;
                  begin
                     if Source > 0 then
                        if not Stable_In_Service (Source) or else not Zones (Source).Boarded_Stalls
                          or else (Full and then Zones (Source).Dung.Dropped > 0)
                          or else (for some J in 1 .. I - 1 => Band (J).Muck_From = Source)
                        then
                           raise Bad_Save;
                        end if;
                        M.Muck_From := Source;
                        M.Muck_Full := Full;
                        Found_Compost := True;
                     elsif Full then
                        raise Bad_Save;
                     end if;
                  end;
               end if;
            end if;
            if not Tillage.Valid (I) then
               raise Bad_Save;
            end if;
         end;
      end loop;
   end if;
   if With_Compost and then not With_Cleanout and then not Found_Compost then
      raise Bad_Save;
   end if;
   if Harvest then
      for M of Band (1 .. N_Members) loop
         M.Produce.Farm := Natural (Get (2));
         M.Produce.Pips := Natural (Get (1));
         M.Produce.Sheaves := Natural (Get (1));
         if M.Produce.Farm > N_Zones
           or else (M.Produce.Farm > 0 and then (M.Is_Dead or else M.Farm_Z > 0))
           or else (M.Produce.Farm = 0 and then M.Produce.Pips + M.Produce.Sheaves /= 0)
           or else (M.Produce.Pips = 2 and then M.Produce.Sheaves /= 0)
           or else (M.Produce.Sheaves in 1 .. 2)
           or else (M.Produce.Pips = 1 and then M.Produce.Sheaves = 0)
         then
            raise Bad_Save;
         end if;
      end loop;
   end if;
   if Banked then
      for Z in 1 .. N_Zones loop
         if Zones (Z).Kind = Stable_Zone then
            for K in 0 .. Max_Pen_Ring / 8 - 1 loop
               declare
                  Bits : constant Unsigned_64 := Get (1);
               begin
                  for J in 0 .. 7 loop
                     Zones (Z).Banks (8 * K + J + 1) := (Bits and 2 ** J) /= 0;
                  end loop;
               end;
            end loop;
            if not Pen_Edge.Valid (Z) then
               raise Bad_Save;
            end if;
         end if;
      end loop;
      if (for all Z in 1 .. N_Zones => Zones (Z).Banks = No_Bank) then
         raise Bad_Save;
      end if;
   end if;
   if Planted then
      for K in 1 .. N_Trees loop
         Trees (K).Planted := Natural (Get (2));
      end loop;
      for I in 1 .. N_Members loop
         Band (I).Row_Z := Natural (Get (2));
      end loop;
      if not Apple_Rows.Valid then
         raise Bad_Save;
      end if;
   end if;
   if With_Apiary then
      for Z in 1 .. N_Zones loop
         declare
            H : Bee_Yard renames Zones (Z).Hives;
         begin
            H.Ordered := Get_B;
            if H.Ordered then
               H.Set := Get_B;
               H.Built := Get_B;
               H.Bench := Get_V;
               H.Yaw := Get_F;
               H.Skeps := Natural (Get (1));
               H.Occupied := Natural (Get (1));
               H.Cut := Natural (Get (1));
               H.Harvest := Natural (Get (2));
            end if;
         end;
      end loop;
      loop
         declare
            K : constant Natural := Natural (Get (2));
         begin
            exit when K = 0;
            if K > N_Trees or else Trees (K).Swarmed /= 0 then
               raise Bad_Save;
            end if;
            Trees (K).Swarmed := Positive (Get (2));
         end;
      end loop;
      for M of Band (1 .. N_Members) loop
         M.Bee_Z := Natural (Get (2));
         if M.Bee_Z /= 0 then
            M.Bee_Task := Bee_Job'Val (Get (1));
            M.Bee_Tree := Natural (Get (2));
         end if;
      end loop;
      if not Apiaries.Valid then
         raise Bad_Save;
      end if;
   end if;
   if Heated then
      for H in 1 .. N_Houses loop
         Houses (H).Warm_Until := Natural (Get (4));
      end loop;
      for M of Band (1 .. N_Members) loop
         declare
            H : constant Natural := Natural (Get (2));
         begin
            if H > N_Houses then
               raise Bad_Save;
            end if;
            M.Hearth_H := H;
         end;
      end loop;
      if not Home_Fires.Valid or else not Home_Fires.Present then
         raise Bad_Save;
      end if;
   end if;
   if With_Grown /= (for some M of Band (1 .. N_Members) => M.Role = Grown_Child)
     or else (With_Grown and then (Stake_Day < 0 or else Farm_Day < Stake_Day + Childhood_Days))
   then
      raise Bad_Save;
   end if;
   Growing.Restore;
   if With_Counsel then
      declare
         Stage : constant Unsigned_64 := Get (1);
         Day : constant Unsigned_64 := Get (4);
         Witness : constant Natural := Natural (Get (1));
         Need : constant Unsigned_64 := Get (1);
         Tries : constant Natural := Natural (Get (1));
      begin
         if Stage > Counsel_Stage'Pos (Counsel_Stage'Last) or else Day > Unsigned_64 (Farm_Day)
           or else Need > Household_Need'Pos (Household_Need'Last) or else Tries > Max_Visit_Tries
         then
            raise Bad_Save;
         end if;
         Word := (Counsel_Stage'Val (Stage), Witness, Household_Need'Val (Need), Natural (Day));
         Visit_Tries := Tries;
      end;
      if not Visits.Valid then
         raise Bad_Save;
      end if;
   end if;
   if Stable > 0 then
      Zones (Stable).Fodder := First_Feed;
   end if;
   if With_Other_Feed then
      declare
         Second : constant Natural := Natural (Get (2));
         F : Feed_Stock;
         In_Transit : Boolean := False;
      begin
         if Second = 0 or else Stable = 0
           or else (if Leaving_Stable > 0 then Second /= Leaving_Stable or else Spare_Stable > 0
                    else Second /= Spare_Stable or else Zones (Second).Bays = 0)
           or else (not Zones (Second).Built and then Zones (Second).Growing_From = 0)
         then
            raise Bad_Save;
         end if;
         F.Staged_N := Natural (Get (2));
         F.Trough_N := Natural (Get (2));
         F.Staged_Hay := Natural (Get (2));
         F.Trough_Hay := Natural (Get (2));
         if F.Staged_N > Manger_Holds or else F.Trough_N > Manger_Holds
           or else F.Staged_Hay > F.Staged_N or else F.Trough_Hay > F.Trough_N
         then
            raise Bad_Save;
         end if;
         Zones (Second).Fodder := F;
         for M of Band (1 .. N_Members) loop
            case Get (1) is
               when 0 => null;
               when 1 =>
                  if Zones (Second).Leaving or else M.Is_Dead or else not On_Feed_Trip (M)
                    or else (M.State /= To_Patch and then
                              (M.Patch /= 1 or else M.State not in To_Take | Taking | Idle))
                    or else (M.State in To_Take | Taking and then
                              (M.Cell not in 1 .. N_Cells or else Cells (M.Cell).Kind not in Straw | Hay or else M.Due = 0))
                    or else (M.State not in To_Take | Taking and then M.Patch /= 2 and then
                              (M.Carry not in Straw | Hay or else M.Carried = 0))
                    or else (M.Patch = 2 and then M.Carried > 0)
                  then
                     raise Bad_Save;
                  end if;
                  M.Other_Feed := True;
                  In_Transit := True;
               when others => raise Bad_Save;
            end case;
         end loop;
         if not In_Transit and then F.Staged_N + F.Trough_N = 0 then
            raise Bad_Save;
         end if;
      end;
   end if;
   if With_Trip then
      Get_Trip;
   elsif With_Scaffolds then
      declare
         Count : constant Natural := Natural (Get (1));
         Last : Natural := 0;
         Offset : constant Natural := (if With_Deck or else With_Setup then 0 else Scaffold_Setup_Ticks);
         Found_Setup : Boolean := False;
      begin
         if Count not in 1 .. N_Members or else (With_Deck and then Count /= 1) then
            raise Bad_Save;
         end if;
         for J in 1 .. Count loop
            declare
               I : constant Natural := Natural (Get (1));
               Rungs : constant Natural := Natural (Get (1));
               Tick : constant Natural := Natural (Get (1));
               Forward : constant Vec3 := Get_Heading;
            begin
               if I not in Last + 1 .. N_Members or else Rungs not in 2 .. 12 then
                  raise Bad_Save;
               end if;
               Last := I;
               declare
                  M : Member renames Band (I);
                  Stage : constant Worksite.Scaffold := (Base => M.Pos, Forward => Forward, Rungs => Rungs);
               begin
                  --  Reassignment can leave a worker descending without
                  --  a site. No other load or ladder can be in use.
                  --  Check the saved clock before translating a rung tick.
                  if Tick not in 1 .. Stage_Length (Stage) - Offset
                    or else not Bay_Hand (M) or else M.State not in Idle | Raising
                  then
                     raise Bad_Save;
                  end if;
                  M.Stage := Stage;
                  M.Stage_Tick := Tick + Offset;
                  M.Prev_Stage := M.Stage_Tick;
                  Found_Setup := Found_Setup or else M.Stage_Tick <= Scaffold_Setup_Ticks;
                  if With_Deck then
                     Get_Deck (M);
                  end if;
               end;
            end;
         end loop;
         if not With_Deck and then With_Setup /= Found_Setup then
            raise Bad_Save;
         end if;
      end;
   end if;
   if With_Early then
      Loan.Cart := Natural (Get (1));
      declare
         Wait : constant Natural := Natural (Get (2));
      begin
         if Wait > Retry_Ticks or else (Loan.Cart = 0 and then Wait = 0)
           or else Wait > Natural'Last - Tick_N or else not Full_Caravan
         then
            raise Bad_Save;
         end if;
         Retry_Early := Tick_N + Wait;
      end;
      if Loan.Cart /= 0 then
         Loan.Slot := Natural (Get (1));
         if Loan.Cart > N_Carts or else Loan.Cart > N_Horses or else Loan.Slot > Trains'Last then
            raise Bad_Save;
         end if;
         Loan.Berth := Get_Base;
         Loan.Turn := Component (2.0 * Ada.Numerics.Pi);
         if Loan.Slot = 0 then
            Loan.Post := Get_Base;
            Loan.Head := Get_Base;
            Loan.N := Natural (Get (1));
            if Loan.N not in 1 .. Crumb_Most then
               raise Bad_Save;
            end if;
            for J in 1 .. Loan.N loop
               Loan.Crumbs (J) := Get_Base;
            end loop;
         else
            Loan.Post := Trains (Loan.Slot).Home;
            for Cl of Loan.Logs loop
               Cl := Natural (Get (2));
            end loop;
         end if;
         Early_Hauls.Restore;
      end if;
      for K in 1 .. N_Carts loop
         if Carts (K).Towed and then Carts (K).By = 0 and then (Loan.Cart /= K or else Loan.Slot /= 0) then
            raise Bad_Save;
         end if;
      end loop;
   end if;
   if First_Feed.Staged_Hay > First_Feed.Staged_N or else First_Feed.Trough_Hay > First_Feed.Trough_N
     or else Pos /= B'Last + 1
   then
      raise Bad_Save;
   end if;
   if Contoured then
      --  Horses keep their places in the second yard when the first
      --  grows. Both yards must still be in use to keep that split.
      declare
         First : constant Natural := Stable;
         Second : constant Natural := Spare_Stable;
      begin
         for Z in 1 .. N_Zones loop
            declare
               Zn : Zone_Rec renames Zones (Z);
            begin
               if Zn.First_Share > 0 then
                  if Z /= First or else Second = 0 or else not Zones (Second).Built
                    or else Zones (Second).Bays = 0 or else Zn.Bays + Zones (Second).Bays > Max_Horses
                    or else Zn.First_Share not in 2 .. Zn.Bays - 1
                    or else (not Zn.Built and then Zn.Growing_From /= Zn.First_Share)
                    or else (for some K in 1 .. N_Zones => K not in First | Second and then Is_Stable_Zone (K))
                  then
                     raise Bad_Save;
                  end if;
               elsif Z = First and then Second /= 0 and then Zn.Growing_From > 0 then
                  --  A completed pair can also be an older, unsplit layout.
                  --  During a first-yard extension the split is mandatory.
                  raise Bad_Save;
               end if;
            end;
         end loop;
      end;
   end if;
   --  Only after reading the full truss can we tell whether a
   --  gable is part built. Keep its original paid prefix even when
   --  switching rules. Outside that interval both orders agree.
   for H in 1 .. N_Houses loop
      declare
         Hs : House_Rec renames Houses (H);
      begin
         if not Hut_Zone (Hs.Zone) and then not Part_Gable (Hs) then
            if Hs.F.Gable_Courses then
               raise Bad_Save;
            end if;
            if Course_Gables (Hs.F) then
               Hs.F.Gable_Courses := True;
               BP_Of := 0;
               if Hs.Gable_First > 0 and then Hs.Placed in Hs.Gable_First - Lay_Blocks .. Hs.Gable_First - 1 then
                  Blueprint_Of (H);
                  Next_Piece (Hs);
               end if;
            end if;
         end if;
      end;
   end loop;
   --  (a lot laid out by a blob before 37: the turn its house is to have, as when it was laid out; its
   --  ground the square one it was laid out with)
   if Version < 37 then
      for K in 1 .. N_Lots loop
         Lots (K).F.Turn := Turn_For (Lots (K).F);
      end loop;
   end if;
   --  (a lot's house was designed anew from its seed above: with the timbers a lot laid out now
   --  is given, which are of the settings read since)
   for K in 1 .. N_Lots loop
      Give_Timbers (Lots (K).F);
   end loop;
   Kept_Key := -1;                        --  (the walking map told anew what is kept off,
   Drawn_Key := -1;                       --  and what is walked where it is drawn)
   Begun_Known := False;
   Walls_Left_Sec := -1;
   Sides_Stale;                    --  (a zone's sides, Make_Zone_Sides: listed again for this colony's zones)
   Rims_Stale;                     --  (and a zone's strip, column by column: Make_Rim)
   Pile_Left_Sec := -1;            --  (a stockpile's walls counted again: Set_Pile_Walls)
   Pile_Laid_N := 0;
   Pile_Dug_N := 0;
   Pile_Went_N := 0;
   Pile_None_N := 0;
   Pile_Ground_Sec := -1;          --  (and its ground still to make level: Set_Pile_Labour)
   Rim_Floor_Ver := Natural'Last;  --  (and the floors of those that keep a strip for their walls: Set_Pile_Rim)
   Pile_Ground_N := 0;
   Ground_Bouts_N := 0;
   Ground_Cols_N := 0;
   Ground_Blocks_N := 0;
   Ground_Went_N := 0;
   Ground_None_N := 0;
   Ground_Made_N := 0;
   Ground_Once_N := 0;
   Verge_Memos := [others => <>];
   Verge_Laid_N := 0;
   Bed_Free_Tick := -1;
   Bed_Freed_N := 0;
   if With_Lake /= Lake_Work.In_Use or else With_Posts /= Lake_Posts.In_Use
     or else With_Smoke /= Has_Smoking_Racks
     or else With_Shores /= Fisheries.Present or else not Fisheries.Valid
   then
      raise Bad_Save;
   end if;
   Castle.Nav.Set_Drawn ([]);
   Tell_Walking_Map;
   --  Only terrain edits are in the world save. Replay the exact paid
   --  prefix, including roof dressing, after validating the entire blob.
   if Frame_Src /= null then
      for H in 1 .. N_Houses loop
         if Houses (H).F.Fitted then
            Blueprint_Of (H);
            for J in 1 .. Houses (H).Placed loop
               if BP (J).S /= CB.Floor then
                  Write_Frame (BP (J));
               end if;
            end loop;
         end if;
      end loop;
   end if;
   if Version = 115 and then Pitch_By_Hand and then Camp_Built then
      --  Empty rows in this version were drawn already tied up.
      declare
         Rows : constant Tent_List := Camp_Tents;
      begin
         for K in Rows'Range loop
            if Rows (K).Bedded > 0 and then Rows (K).Occupied = 0
              and then (for all Kind in Train_Goods.Camp_Load => Tent_Kit (Kind, K).Here)
            then
               Bindings (K).Folded := 1.0;
            end if;
         end loop;
      end;
   end if;
   if Aside then
      for I in 1 .. N_Members loop
         declare
            M : Member renames Band (I);
         begin
            if M.State in Verge_Trip then
               if M.Is_Dead or else M.Parcel.In_Hand or else M.Goal /= M.Spot then
                  raise Bad_Save;
               elsif M.Carry = Carcass then
                  if M.Carried /= 1 or else M.Prize not in 1 .. N_Carcasses
                    or else not Carcasses (M.Prize).Used or else not Carcasses (M.Prize).Aside
                    or else Carcasses (M.Prize).Lying or else Carcasses (M.Prize).Holder /= I
                  then
                     raise Bad_Save;
                  end if;
               elsif M.Carried /= 0 or else not Loose_Furniture or else Table_Hand /= I then
                  raise Bad_Save;
               end if;
            end if;
         end;
      end loop;
   end if;
   if Addressed and then not Loose_Furniture then
      raise Bad_Save;
   end if;
   for I in 1 .. N_Members loop
      if Stall_Care (Band (I)) and then not Stall_Beds.Valid (I) then
         raise Bad_Save;
      end if;
      Found_Cleanout := Found_Cleanout or else Cleanout (Band (I));
   end loop;
   if Found_Cleanout /= With_Cleanout then
      raise Bad_Save;
   end if;
   if With_Rack and then
     (not Full_Caravan or else not Band_Placed or else N_Carts < 2
      or else Rack_Move.Hand > N_Members
      or else (Rack_Move.Relief > 0 and then
                 (Rack_Move.Relief > N_Members or else Rack_Move.Hand = 0 or else Rack_Move.Phase /= RD.Unloading
                  or else not RD.More (Rack_Move) or else Band (Rack_Move.Relief).State /= To_Rack_Load
                  or else Band (Rack_Move.Hand).State not in Carry_Rack_Load .. Join_Rack))
      or else (Rack_Move.Phase = RD.Unloading and then Carts (2).Loads > 0))
   then
      raise Bad_Save;
   end if;
   for I in 1 .. N_Members loop
      declare
         M : Member renames Band (I);
      begin
         if (M.State in Rack_Trip) /= (Rack_Move.Hand = I or else Rack_Move.Relief = I)
           or else (M.State in Rack_Trip and then
                      (not Can_Work (I) or else M.Is_Dead or else M.Carried /= 0
                       or else M.Parcel.In_Hand or else M.Gear /= EQ.Empty
                       or else (M.State in Carry_Rack_Load .. Join_Rack and then Rack_Move.Loose.Z > 0.0)
                       or else (if Rack_Move.Phase = RD.Folding then M.State not in To_Rack_Load | Join_Rack
                                else M.State = Join_Rack and then Rack_Move.Next /= Train_Goods.Lower_Sill)))
         then
            raise Bad_Save;
         end if;
      end;
   end loop;
   if With_Lodges /= Lodges.Present or else not Lodges.Valid then
      raise Bad_Save;
   end if;
   if Drops_N > 0 then
      declare
         Losses : Natural := 0;
      begin
         for M of Band (1 .. N_Members) loop
            if M.Is_Dead then
               Losses := Losses + 1;
            end if;
         end loop;
         if not With_Catch or else Drops_N > Losses then
            raise Bad_Save;
         end if;
      end;
   end if;
   if not Anglers.Valid then
      raise Bad_Save;
   end if;
   if Granaries.Present /= With_Granary or else not Granaries.Valid then
      raise Bad_Save;
   end if;
   Loose_Timber.Check;
   if not Earth_Loads_On then
      Retire_Earth;
   end if;
   Ok := True;
exception
   when Bad_Save | Constraint_Error =>
      Reset;
      Ok := False;
end Load;
