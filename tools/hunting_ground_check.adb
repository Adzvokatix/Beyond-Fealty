with Ada.Text_IO; use Ada.Text_IO;
with Castle.Blocks;
with Castle.Chunks; use Castle.Chunks;
with Castle.Climate;
with Castle.Deer;
with Castle.Deer_Habitat;
with Castle.Deer_Ranges;
with Castle.Dims;
with Castle.Herds;
with Castle.Hunting_Grounds; use Castle.Hunting_Grounds;
with Castle.Maps;
with Castle.Math; use Castle.Math;
with Castle.Nav;
with Castle.Text; use Castle.Text;
with Castle.Water;
with Castle.World_Blocks;
with Castle.Worldgen;

procedure Hunting_Ground_Check is
   package H renames Castle.Herds;
   package Land renames Castle.Deer_Habitat;
   package Ranges renames Castle.Deer_Ranges;
   package Nav renames Castle.Nav;
   package WB renames Castle.World_Blocks;
   use type Castle.Deer.Class;
   use type H.Bytes;
   use type Nav.Totals_Rec;
   use type Nav.Outcome;
   W : Castle.Maps.World;
   Work : Stack_Work_Access := new Stack_Work;
   Spare : constant := 3;  --  Castle.Colony.Spare_Last
   T : constant Long_Float := 19.0 * 24.0 + 7.0;
   Year : constant := 24.0 * Castle.Climate.Days_Per_Year;
   Dt : constant := 0.05;
   Nobody : constant H.People (1 .. 0) := [];
   Id : constant Land.Site_Id := Land.At_Point (1241.75, 1041.75);
   Lodge : constant Vec3 := (1222.0, 1050.0, 16.25);
   Home, Edge : Vec3;
   Area : Nav.Region;

   procedure Check (Ok : Boolean; Label : String) is
   begin
      if not Ok then
         raise Program_Error with Label;
      end if;
   end Check;

   function Stack (X : Float) return Integer is (Integer (Float'Floor (X / 8.0)));
   function Material_At (Bx, By, Bz : Integer) return Castle.Blocks.Material is
     (WB.Block_At (Bx, By, Bz).Mat);

   procedure Keep (P : Vec3; Around : Natural := 0) is
   begin
      for X in Stack (P.X) - Around .. Stack (P.X) + Around loop
         for Y in Stack (P.Y) - Around .. Stack (P.Y) + Around loop
            if WB.Ground_Version (X, Y) = 0 then
               declare
                  S : Chunk_Stack_Access := new Chunk_Stack;
                  Summary : Castle.Water.Summary_Access := new Castle.Water.Ground_Summary;
               begin
                  Generate (W, X, Y, Work.all);
                  Pack (Work.all, S.all);
                  Castle.Water.Summarize (Work.all, Summary.all);
                  WB.Keep (X, Y, S, 0, Summary);
               end;
            end if;
         end loop;
      end loop;
   end Keep;

   procedure Restore (B : H.Bytes) is
      Ok : Boolean;
   begin
      H.Load (B, Ok);
      Check (Ok and then B = H.Save, "herd save changed");
   end Restore;

   procedure Before_Contact is
      Empty : constant H.Bytes := H.Save;
      Totals : constant Nav.Totals_Rec := Nav.Totals;
      First : constant Vec3 := Ranges.At_Hour (Id, 1, T).Feet;
      Here, There : Report;
   begin
      Check (Nearby_Clearing (Id, Lodge) and then Nearby_Clearing (Id, Edge)
             and then not Nearby_Clearing (593, Lodge) and then not Nearby_Clearing (0, Lodge)
             and then not Nearby_Clearing (Land.Site_Id'Last + 1, Lodge), "saved clearing outside lodge reach");
      Check (Survey (Lodge, T, Area, Spare).Status = Not_Held, "unloaded lodge");
      Keep (Lodge);
      Keep (Home);
      Check (Survey (Lodge, T, Area, Spare).Status = No_Game, "partial clearing");
      Keep (Home, 1);
      Keep (Edge);
      Here := Survey (Lodge, T, Area, Spare);
      There := Survey (Edge, T, Area, Spare);
      Check (Here.Status = Scout and then Here.Families = 1 and then Here.Undisturbed = 1
             and then Here.In_Reach = 5 and then Here.Fawns = 1 and then Here.Available = 0
             and then Here.Target = 0 and then Here.Clearing = Id, "undisturbed clearing");
      Check (There.In_Reach = 1 and then There.Clearing = Id, "feet at 70 m, centre beyond");
      Check (Survey (Home, T, Nav.Within_M (Home.X, Home.Y, 5.0), Spare).Status = No_Game
             and then Survey (Home, T, Nav.Within_Stacks (Area.SX, Area.SY, 1), Spare).Status = No_Game,
             "surrounding camera stacks included a partial family");
      Check (Survey ((-0.1, 20.0, 0.0), T, Area, Spare).Status = Not_Held, "off map");
      WB.Drop (Stack (First.X), Stack (First.Y));
      Check (Survey (Lodge, T, Area, Spare).Status = No_Game, "dropped stack under member");
      Keep (First);
      for J in 1 .. 100 loop
         Check (Survey (Edge, T, Area, Spare) = There and then Survey (Lodge, T, Area, Spare) = Here,
                "survey order");
      end loop;
      Check (H.Herd_Count = 0 and then Empty = H.Save and then Totals = Nav.Totals, "survey woke game or planned");
      Put_Line ("PASS seed 1 clearing" & Id'Image & ", five deer, one on the eastern boundary, no contact or search");
   end Before_Contact;

   procedure Contact is
      Busy : Claims := No_Claims;
      First : constant H.Bytes := H.Save;
      Here : constant Report := Survey (Lodge, T, Area, Spare);
      Outer : constant Vec3 := Edge + (0.01, 0.0, 0.0);
   begin
      Check (Here.Status = Huntable and then Here.Families = 1 and then Here.In_Reach = 5
             and then Here.Available = 1 and then Here.Fawns = 1 and then Here.Clearing = 0
             and then Here.Undisturbed = 0 and then Here.Target = 2, "live nearest doe");
      Check (Assess (1, Edge, Area, Spare) = Huntable and then Assess (1, Outer, Area, Spare) = Outside_Range
             and then Survey (Outer, T, Area, Spare).Status = No_Game, "exact range at current feet");
      Check (Assess (1, Edge, Nav.Within_M (Edge.X, Edge.Y, 69.0), Spare) = Not_Held
             and then Assess (5, Lodge, Area, Spare) = Fawn
             and then Assess (H.Max_Deer + 1, Lodge, Area, Spare) = No_Game,
             "unheld, fawn or absent prey");
      Busy (2) := True;
      Check (Assess (1, Edge, Area, Spare, Busy) = Claimed and then Assess (2, Lodge, Area, Spare, Busy) = Claimed
             and then Survey (Lodge, T, Area, Spare, Busy).Status = Claimed, "two hunters pursuing one herd");
      Check (H.Save = First, "assessment changed the herd");
      H.Kill (2);
      Check (not H.Breeding_Doe (2) and then Assess (2, Lodge, Area, Spare) = No_Game
             and then Assess (3, Lodge, Area, Spare) = Last_Doe
             and then Assess (1, Lodge, Area, Spare, Busy) = Huntable, "last mature doe or stale claim");
      H.Kill (1);
      declare
         Lost : constant H.Bytes := H.Save;
         Three : constant Report := Survey (Home, T, Area, Spare);
      begin
         Check (Three.Status = Too_Few and then Three.In_Reach = Spare and then Three.Depleted = 1
                and then Three.Target = 0 and then Assess (4, Home, Area, Spare) = Too_Few, "spare last");
         for K in 3 .. 5 loop
            H.Kill (K);
         end loop;
         Check (Survey (Home, T, Area, Spare) = (Status => Too_Few, Families => 1, Depleted => 1, others => <>),
                "empty family came back");
         Restore (Lost);
         Check (Survey (Home, T, Area, Spare) = Three, "loss on reload");
      end;
      Restore (First);
      Put_Line ("PASS contact, claims across lodges, last doe, three survivors and no phantom deer on reload");
   end Contact;

   procedure Spring is
      First : constant H.Bytes := H.Save;
   begin
      --  This family's fawn becomes a doe in the first spring.
      H.Step (Dt, Year, Nobody);
      Check (H.Class_Of (5) = Castle.Deer.Doe and then not H.Breeding_Doe (5)
             and then H.In_Herd (1) > 5 and then Assess (6, Home, Area, Spare) = Fawn, "yearling and birth");
      H.Kill (2);
      Check (Assess (3, Home, Area, Spare) = Last_Doe and then Assess (5, Home, Area, Spare) = Huntable,
             "yearling counted as a mother");
      H.Kill (3);  --  simulate losing the remaining breeder outside this hunt
      Check (Assess (5, Home, Area, Spare) = Last_Doe and then Assess (1, Home, Area, Spare) = Huntable,
             "protect the last potential mother while sparing the fawn");
      H.Step (Dt, 1.5 * Year, Nobody);
      Check (H.Breeding_Doe (5) and then Assess (5, Home, Area, Spare) = Last_Doe, "maturing doe");
      Restore (First);
      Put_Line ("PASS yearling, spring birth, last potential mother and a buck still in reach");
   end Spring;

   procedure Flight is
      West : constant Vec3 := Home - (60.0, 0.0, 0.0);
   begin
      Keep (West);
      Keep (Home + (24.0, 0.0, 0.0), 2);
      Check (Survey (West, T, Area, Spare).Status = Huntable, "west lodge before flight");
      H.Scare (H.Where (1), Home - (10.0, 0.0, 0.0));
      for J in 1 .. 180 loop
         H.Step (Dt, T + Long_Float (J) * Dt / 60.0, Nobody);
         if J = 40 then
            Check (Survey (Home, T, Area, Spare).Status = In_Flight, "hunting a frightened herd");
         end if;
      end loop;
      Check (Survey (West, T, Area, Spare).In_Reach = 0 and then Assess (1, West, Area, Spare) = Outside_Range
             and then Survey (Home, T, Area, Spare).In_Reach = 5, "follow the feet, not the clearing");
      Put_Line ("PASS escape from the western lodge range");
   end Flight;

   procedure Scout_Walk is
      First : constant H.Bytes := H.Save;
      Remote : constant Land.Site_Id := 593;
      Centre : constant Vec3 := Ranges.Centre (Remote);
      --  A dry cell inside the square before its terrain is levelled.
      Start : constant Vec3 := (1218.25, 1054.25, 16.25);
      Site : constant Vec3 := (1064.25, 1159.25, 21.25);
      Region : constant Nav.Region := Nav.Within_Stacks (Stack (Lodge.X), Stack (Lodge.Y), 32);
      R : Report;
      Place, Again : Watch;
      Way, Test : Nav.Route;
      Now : Long_Float := T + 1.0;
      Budget : constant := 12_000;
      Before : Nav.Totals_Rec;

      function Closed (Cx, Cy : Integer) return Boolean is
        (Cx = Integer (Float'Floor (Place.Feet.X / Nav.Cell_M))
         and then Cy = Integer (Float'Floor (Place.Feet.Y / Nav.Cell_M)));

      function Fence (Cx, Cy : Integer) return Boolean is
        (abs (Cx - Integer (Float'Floor (Centre.X / Nav.Cell_M)))
         + abs (Cy - Integer (Float'Floor (Centre.Y / Nav.Cell_M))) = 1);

      procedure To_Lodge is
         Pull : constant := 1.5;   --  Castle.Colony.Path_Pull_X
         Weight : constant := Nav.Heuristic_Weight * Pull;
         function Off_Load (P : Vec3) return Boolean is
           (abs (P.X - Site.X) >= 1.0 or else abs (P.Y - Site.Y) >= 1.0);
         function Outside (P : Vec3) return Boolean is
           (abs (P.X - Site.X) >= 5.3 or else abs (P.Y - Site.Y) >= 5.3);
         function Outside_Turned (P : Vec3) return Boolean is
           (abs (P.X - Site.X) + abs (P.Y - Site.Y) >= 7.5);
         Lip : constant Vec3 := Site + (0.5, 0.0, 0.0);
         Pit : constant Vec3 := Site - (0.0, 0.0, 1.0);
         function At_Pit (P : Vec3) return Boolean is (P = Pit);
      begin
         Before := Nav.Totals;
         Arrive (Site, Start, Start, Area, Again, Test);
         Check (Again.Status = Not_Held and then Test.N = 0, "lodge outside the village's ground");
         Arrive (Site, Start, Start, Region, Again, Test, Clear => At_Pit'Access);
         Check (Again.Status = No_Arrival and then Test.N = 0
                and then Before.Plans = Nav.Totals.Plans, "planned to a blocked lodge");
         Arrive (Site, Start, Start, Region, Again, Test, Budget => 20);
         Check (Again.Status = No_Arrival and then Test.N = 0 and then Nav.Totals.Plan_Floors <= Before.Plan_Floors + 20,
                "shared arrival budget");
         Arrive (Site, Start, Start, Region, Place, Way);
         Check (Place = (Arrived, Site) and then Way.Result = Nav.Found and then Way.N > 1
                and then Way.Pts (1).P = Start and then Way.Pts (Way.N).P = Site, "arrival from the square");
         Arrive (Site, Site, Start, Region, Again, Test);
         Check (Again = Place and then Test.Result = Nav.Found and then Test.N = 1
                and then Test.Pts (1).P = Site, "already at the lodge");
         Arrive (Site, Site, Site + (0.0, 0.0, 10.0), Region, Again, Test);
         Check (Again.Status = No_Exit and then Test.N = 0, "a substitute floor at home");
         --  A tree over the old square centre. Never take its crown.
         Arrive (Lodge, Start, Start, Region, Again, Test);
         Check (Nav.Surface_Z (Lodge.X, Lodge.Y) > Lodge.Z + 1.0 and then Again.Status = Arrived
                and then abs (Again.Feet.Z - Lodge.Z) <= 0.5, "arrival under a tree");
         Nav.Set_Path_Pull (Pull);
         Before := Nav.Totals;
         Arrive (Site, Start, Start, Region, Place, Way, Weight => Weight);
         Check (Place = (Arrived, Site) and then Way.Result = Nav.Found and then Way.N > 1
                and then Way.Pts (1).P = Start and then Way.Pts (Way.N).P = Site
                and then Nav.Totals.Plans = Before.Plans + 2
                and then Nav.Totals.Plan_Floors <= Before.Plan_Floors + 24_000, "arrival with path pull");
         Put_Line ("PASS path pull, lodge walk " & Img (Nav.Length (Way), 2) & " m, both ways in"
                   & Long_Integer'Image (Nav.Totals.Plan_Floors - Before.Plan_Floors) & " floors");
         Arrive (Site, Start, Start, Region, Again, Test, Clear => Off_Load'Access, Weight => Weight);
         Check (Again.Status = Arrived and then Off_Load (Again.Feet) and then Test.Pts (Test.N).P = Again.Feet,
                "delivery over the centre");
         Arrive (Site, Lip, Start, Region, Place, Way, Clear => Off_Load'Access, Weight => Weight);
         Check (Place = Again and then Way.Pts (1).P = Lip, "another hunter, same stop");
         Arrive (Site, Start, Start, Region, Again, Test, Clear => Outside'Access, Weight => Weight);
         Check (Again.Status = Arrived and then Outside (Again.Feet), "full pile");
         Arrive (Site, Start, Start, Region, Again, Test, Clear => Outside_Turned'Access, Weight => Weight);
         Check (Again.Status = Arrived and then Outside_Turned (Again.Feet), "full diagonal pile");
         Observe (Remote, Site, Start, Now, Region, Spare, Again, Test, Weight => Weight);
         Check (Again.Status = Scout and then Test.Pts (1).P = Start, "cross-country lookout with path pull");
         Observe (Remote, Site, Site, Now, Region, Spare, Again, Test, Weight => Weight);
         Check (Again.Status = Scout and then Test.Pts (1).P = Site, "short lookout with path pull");
         Nav.Set_Path_Pull (1.0);
         --  Leave room only on a low floor. A metre down is a step
         --  into this cell, never a step back up to the square.
         Nav.Set_Drawn ([1 => (Box => (Site.X - 0.25, Site.Y - 0.25, Site.X + 0.25, Site.Y + 0.25),
                               Z => Integer (Pit.Z * 4.0), others => <>)]);
         Way := Nav.Plan (Lip, Pit, Within => Region, Budget => Budget, Refuse => True);
         Check (Way.Result = Nav.Found and then Way.Pts (1).P = Lip and then Way.Pts (Way.N).P = Pit,
                "no drop to test");
         Arrive (Pit, Lip, Start, Region, Again, Test, Clear => At_Pit'Access);
         Check (Again.Status = No_Exit and then Test.N = 0 and then Test.Result = Nav.None
                and then Again.Feet = (0.0, 0.0, 0.0), "walking down a one-way drop");
         Arrive (Site, Start, Start, Region, Again, Test);
         Check (Again.Status = Arrived and then Again.Feet /= Site and then Again.Feet /= Pit, "changed grade");
         Nav.Set_Drawn ([]);
         Check (H.Save = First, "arrival woke a family");
         Put_Line ("PASS delivered goods, full square and turned piles, one-way drop refused");
      end To_Lodge;

      procedure Walk is
         J : Positive := 2;
         Elapsed : Float := 0.0;
         P : Vec3;
      begin
         --  Follow the real route at its own pace. Even if a contact
         --  check has just passed, the hunter can wait one interval.
         while Elapsed < Nav.Total_Time (Test) + 60.0 / H.Contacts_Per_Hour loop
            Elapsed := Elapsed + Dt;
            Now := Now + Dt / 60.0;
            while J <= Test.N and then Elapsed >= Test.Pts (J).T loop
               J := J + 1;
            end loop;
            if J > Test.N then
               P := Test.Pts (Test.N).P;
            else
               declare
                  A : Nav.Route_Point renames Test.Pts (J - 1);
                  B : Nav.Route_Point renames Test.Pts (J);
               begin
                  P := A.P + (B.P - A.P) * ((Elapsed - A.T) / (B.T - A.T));
               end;
            end if;
            Check ((P.X - Centre.X) ** 2 + (P.Y - Centre.Y) ** 2 >= (H.Fear_M + 8.0) ** 2, "spooking shortcut");
            H.Step (Dt, Now, [1 => (P => P, Still => J > Test.N, others => <>)]);
            if (P.X - Centre.X) ** 2 + (P.Y - Centre.Y) ** 2 > H.Encounter_M ** 2 then
               Check (not H.In_Contact (Remote), "contact before approach");
            end if;
         end loop;
      end Walk;

      procedure Refuse (Clearing : Natural; From : Vec3; Why : Verdict; Limit : Positive := Budget) is
      begin
         Observe (Clearing, Site, From, Now, Region, Spare, Again, Test, Limit);
         Check (Again.Status = Why and then Test.N = 0 and then Test.Result = Nav.None,
                "expected " & Why'Image & ", got " & Again.Status'Image);
      end Refuse;
   begin
      H.Set_Ground (Region);
      --  A corridor of real stacks, including the clearing and the
      --  walk from the square in both directions.
      for I in 0 .. 30 loop
         Keep (Start + (Centre - Start) * (Float (I) / 30.0), 3);
      end loop;
      Way := Nav.Plan (Start, Site, Within => Region, Budget => Budget, Refuse => True);
      Test := Nav.Plan (Site, Start, Within => Region, Budget => Budget, Refuse => True);
      Check (Way.Result = Nav.Found and then Test.Result = Nav.Found and then Way.N > 1 and then Test.N > 1
             and then Way.Pts (1).P = Start and then Way.Pts (Way.N).P = Site
             and then Test.Pts (1).P = Site and then Test.Pts (Test.N).P = Start, "walk to and from the lodge");
      To_Lodge;
      R := Survey (Site, Now, Region, Spare);
      Check (R.Status = Scout and then R.Clearing = Remote and then R.Target = 0, "distant family");
      Before := Nav.Totals;
      Refuse (0, Site, No_Game);
      Refuse (Land.Max_Sites + 1, Site, No_Game);
      Refuse (Id, Site, No_Game);
      Refuse (Remote, Centre, No_Approach);
      Refuse (Remote, (-1.0, 0.0, 0.0), Not_Held);
      Refuse (Remote, (Site.X, Site.Y, -1.0), No_Approach);
      Nav.Set_Shut (Fence'Unrestricted_Access);
      Nav.Forget_Stack (Stack (Centre.X), Stack (Centre.Y));
      Refuse (Remote, Site, No_Approach);
      Nav.Set_Shut (null);
      Nav.Forget_Stack (Stack (Centre.X), Stack (Centre.Y));
      Check (Nav.Totals.Plans = Before.Plans, "planned a walk to an invalid lead");
      Refuse (Remote, Site, No_Approach, Limit => 1);
      Observe (Remote, Site, Start, Now, Region, Spare, Again, Test);
      Check (Again.Status = Scout and then Test.Result = Nav.Found and then Test.N > 1
             and then Test.Pts (1).P = Start and then Test.Pts (Test.N).P = Again.Feet, "walk from the square");
      Put_Line ("PASS from the square to a lookout in " & Img (Nav.Length (Test), 2) & " m");
      Before := Nav.Totals;
      Observe (Remote, Site, Site, Now, Region, Spare, Place, Way);
      Check (Place.Status = Scout and then Way.Result = Nav.Found and then Way.N > 1
             and then Way.Pts (1).P = Site and then Way.Pts (Way.N).P = Place.Feet
             and then Nav.Totals.Plans <= Before.Plans + 3
             and then Nav.Totals.Plan_Floors <= Before.Plan_Floors + Budget,
             "bounded observation walk");
      Check (Recheck (Remote, Site, Place.Feet, Now, Region, Spare) = Scout
             and then Recheck (Remote, Site, Place.Feet + (0.0, 0.0, 0.25), Now, Region, Spare) = No_Approach
             and then Recheck (Remote, Site, Centre, Now, Region, Spare) = No_Approach, "exact lookout");
      Observe (Remote, Site, Place.Feet, Now, Region, Spare, Again, Test);
      Check (Again = Place and then Test.Result = Nav.Found and then Test.N = 1
             and then Test.Pts (1).P = Place.Feet, "already at the lookout");
      Nav.Set_Shut (Closed'Unrestricted_Access);
      Nav.Forget_Stack (Stack (Place.Feet.X), Stack (Place.Feet.Y));
      Check (Recheck (Remote, Site, Place.Feet, Now, Region, Spare) = No_Approach, "obstructed lookout");
      Observe (Remote, Site, Site, Now, Region, Spare, Again, Test);
      Check (Again.Status = Scout and then Again.Feet /= Place.Feet, "separate alternative lookout");
      Nav.Set_Shut (null);
      Nav.Forget_Stack (Stack (Place.Feet.X), Stack (Place.Feet.Y));
      WB.Drop (Stack (Place.Feet.X), Stack (Place.Feet.Y));
      Check (Recheck (Remote, Site, Place.Feet, Now, Region, Spare) = Not_Held, "unloaded lookout");
      Keep (Place.Feet);
      Observe (Remote, Site, Site, Now, Region, Spare, Again, Test);
      Check (Again = Place and then Test.N = Way.N and then First = H.Save and then not H.In_Contact (Remote),
             "lookout changed or woke a family");
      Put_Line ("PASS lodge " & Img (Site.X, 2) & ", " & Img (Site.Y, 2) & " to lookout "
                & Img (Place.Feet.X, 2) & ", " & Img (Place.Feet.Y, 2) & ", " & Img (Place.Feet.Z, 2)
                & " in " & Img (Nav.Length (Test), 2) & " m");
      Walk;
      R := Survey (Site, Now, Region, Spare);
      Check (H.In_Contact (Remote) and then R.Status = Huntable and then R.Target /= 0
             and then H.Home_Of (H.Herd_Of (R.Target)) = Remote and then not H.Panicked (H.Herd_Of (R.Target))
             and then Assess (R.Target, Lodge, Region, Spare) = Outside_Range, "ordinary calm contact");
      Refuse (Remote, Site, No_Game);
      Check (Recheck (Remote, Site, Place.Feet, Now, Region, Spare) /= Scout, "lead survived contact");
      Restore (First);
      H.Set_Ground (Area);
      Put_Line ("PASS ordinary contact without panic, outside the square hunt");
   end Scout_Walk;

   procedure Full_Population (P : Vec3; Local : Nav.Region) is
      First : constant H.Bytes := H.Save;
      Now : Long_Float;
   begin
      --  Seven families can fill the animal slots while a family
      --  slot is still open. Let the real spring births do this.
      for N in 1 .. 20 loop
         Now := Long_Float (N) * Year;
         H.Step (Dt, Now, Nobody);
         exit when H.Deer_Slots = H.Max_Deer;
      end loop;
      Check (H.Deer_Slots = H.Max_Deer and then H.Herd_Count < H.Max_Herds
             and then Survey (P, Now, Local, Spare).Status = At_Limit, "full animal slots");
      for K in 1 .. Land.Initial_Size - 1 loop
         H.Kill (K);
      end loop;
      Check (Survey (P, Now, Local, Spare).Status = At_Limit, "partial room for a clearing");
      H.Kill (Land.Initial_Size);
      Check (Survey (P, Now, Local, Spare).Status = Scout, "dead slots can be reused");
      Restore (First);
      Put_Line ("PASS animal limit" & H.Max_Deer'Image & ", room for four refused, room for five accepted");
   end Full_Population;

   procedure Full_Contact is
      Busy : Claims := [1 => True, others => False];
      Count : Positive := 1;
      subtype Interior is Integer range 1 .. Castle.Dims.Chunks_XY - 2;
   begin
      H.Set_Ground (Nav.Everywhere);
      for I in Land.Site_Id loop
         if Ranges.Occupied (I) and then I /= Id then
            declare
               P : constant Vec3 := Ranges.Centre (I);
               Local : constant Nav.Region := Nav.Within_Stacks (Stack (P.X), Stack (P.Y), 2);
               Next : constant Long_Float := T + Long_Float (Count);
               R : Report;
            begin
               if Stack (P.X) in Interior and then Stack (P.Y) in Interior then
                  Keep (P, 1);
                  R := Survey (P, Next, Local, Spare, Busy);
                  if Count = H.Max_Herds then
                     declare
                        Lookout : Watch;
                        Trail : Nav.Route;
                     begin
                        Observe (I, P, P, Next, Local, Spare, Lookout, Trail);
                        Check (Lookout.Status = At_Limit and then Trail.N = 0, "scouting past the family limit");
                     end;
                     Check (R.Status = At_Limit and then R.Undisturbed = 1 and then R.In_Reach = 5
                            and then R.Target = 0 and then R.Clearing = 0 and then not H.In_Contact (I),
                            "ninth family offered despite full contact slots");
                     Put_Line ("PASS eight distinct claims and a ninth clearing visible only");
                     return;
                  end if;
                  Check (R.Status = Scout and then R.Clearing = I, "scout a separate family");
                  if Count = H.Max_Herds - 1 then
                     Full_Population (P, Local);
                  end if;
                  H.Step (Dt, Next, [1 => (P => P, Still => True, others => <>)]);
                  Count := Count + 1;
                  R := Survey (P, Next, Local, Spare, Busy);
                  Check (R.Status = Huntable and then R.Available = 1 and then R.Target /= 0
                         and then H.Herd_Count = Count and then H.Home_Of (H.Herd_Of (R.Target)) = I,
                         "unrelated family blocked by a distant claim");
                  Busy (R.Target) := True;
                  Check (Survey (P, Next, Local, Spare, Busy).Status = Claimed, "new family claim");
               end if;
            end;
         end if;
      end loop;
      raise Program_Error with "not enough families";
   end Full_Contact;
begin
   Castle.Worldgen.Create (1, W, Report => False);
   H.Open_World (W, Enabled => False);
   Check (Survey (Lodge, T, Nav.Everywhere, Spare).Status = Square_Only, "legacy square");
   H.Open_World (W);
   Nav.Set_Source (WB.Ground'Access, Material_At'Unrestricted_Access, WB.Ground_Version'Access);
   Home := Ranges.Centre (Id);
   Edge := Ranges.At_Hour (Id, 1, T).Feet + (H.Range_M, 0.0, 0.0);
   Area := Nav.Within_Stacks (Stack (Home.X), Stack (Home.Y), 12);
   H.Set_Ground (Area);
   Before_Contact;
   H.Found (Lodge, 1);
   H.Step (Dt, T, Nobody);
   Check (H.Herd_Count = 1 and then H.Home_Of (1) = Id and then H.Deer_Slots = 5, "first contact");
   Contact;
   Spring;
   Flight;
   Scout_Walk;
   Full_Contact;
   Free (Work);
end Hunting_Ground_Check;
