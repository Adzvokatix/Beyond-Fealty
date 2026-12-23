--  World families before a stake, the handover to a real hunt and
--  survival of a flight, a loss and a reload on generated ground.
with Ada.Text_IO; use Ada.Text_IO;
with Ada.Command_Line;
with Interfaces;
with Castle.Animals;
with Castle.Blocks;
with Castle.Buildings;
with Castle.Chunks; use Castle.Chunks;
with Castle.Deer;
with Castle.Deer_Habitat;
with Castle.Deer_Ranges;
with Castle.Deer_Sight;
with Castle.Herds;
with Castle.Maps;
with Castle.Math; use Castle.Math;
with Castle.Nav;
with Castle.Pick;
with Castle.Water;
with Castle.World_Blocks;
with Castle.Worldgen;

procedure Wildlife_Check is
   package H renames Castle.Herds;
   package Land renames Castle.Deer_Habitat;
   package Ranges renames Castle.Deer_Ranges;
   package View renames Castle.Deer_Sight;
   use type H.Bytes;
   use type Castle.Deer.Class;
   use type Interfaces.Unsigned_64;
   use type Castle.Pick.Thing_Kind;
   use type View.Sighting;

   Failed : Natural := 0;
   procedure Check (Pass : Boolean; Name : String) is
   begin
      Put_Line ((if Pass then "  ok    " else "  FAIL  ") & Name);
      if not Pass then
         Failed := Failed + 1;
      end if;
   end Check;

   W : Castle.Maps.World;
   T : constant Long_Float := 19.0 * 24.0 + 7.0;
   Dt : constant := 0.05;
   Nobody : constant H.People (1 .. 0) := [];
   Id : constant Land.Site_Id := Land.At_Point (1_241.75, 1_041.75);
   P : Vec3;
   Opening : View.Sighting;
   Seen_At : Positive := 1;

   function Material_At (Bx, By, Bz : Integer) return Castle.Blocks.Material is
     (Castle.World_Blocks.Block_At (Bx, By, Bz).Mat);

   --  Only keep the neighbourhood of this real clearing. The hunter is
   --  west of the herd and the meadow extends beyond the former boundary.
   procedure Terrain (Keep : Boolean) is
      X : constant Integer := Integer (Float'Floor (P.X / 8.0));
      Y : constant Integer := Integer (Float'Floor (P.Y / 8.0));
      Work : Stack_Work_Access;
   begin
      if Keep then
         Work := new Stack_Work;
      end if;
      for CX in X - 3 .. X + 5 loop
         for CY in Y - 4 .. Y + 4 loop
            if Keep then
               declare
                  S : Chunk_Stack_Access := new Chunk_Stack;
                  Summary : Castle.Water.Summary_Access := new Castle.Water.Ground_Summary;
               begin
                  Generate (W, CX, CY, Work.all);
                  Pack (Work.all, S.all);
                  Castle.Water.Summarize (Work.all, Summary.all);
                  Castle.World_Blocks.Keep (CX, CY, S, 0, Summary);
               end;
            else
               Castle.World_Blocks.Drop (CX, CY);
            end if;
         end loop;
      end loop;
      if Keep then
         Free (Work);
      end if;
      Castle.Nav.Set_Source (Castle.World_Blocks.Ground'Access, Material_At'Unrestricted_Access,
                             Castle.World_Blocks.Ground_Version'Access);
   end Terrain;

   function At_Home (Centre : Vec3; Clock : Long_Float) return View.Sighting is
   begin
      View.Survey (Centre.X, Centre.Y, 10.0, Clock);
      for K in H.Max_Deer + 1 .. View.Last loop
         if View.Present (K) then
            Seen_At := K;
            return View.Read (K);
         end if;
      end loop;
      return (others => <>);
   end At_Home;

   procedure Tour is
      Unseen : constant H.Bytes := H.Save;
      Seen : array (Land.Site_Id) of View.Sighting;
      Match : Boolean := True;
      Families, Moving : Natural := 0;
   begin
      for I in Land.Site_Id loop
         if Ranges.Occupied (I) then
            Families := Families + 1;
            Seen (I) := At_Home (Ranges.Centre (I), T);
            Match := Match and then Seen (I).Present
              and then Seen (I).Seed = Ranges.At_Hour (I, 1, T).Seed;
            for J in 1 .. 10 loop
               if At_Home (Ranges.Centre (I), T + Long_Float (J) * 0.05).Feet /= Seen (I).Feet then
                  Moving := Moving + 1;
                  exit;
               end if;
            end loop;
         end if;
      end loop;
      View.Clear;
      for I in reverse Land.Site_Id loop
         if Ranges.Occupied (I) then
            Match := Match and then Seen (I) = At_Home (Ranges.Centre (I), T);
         end if;
      end loop;
      Check (Families = Ranges.Count and then Families > 50 and then Match and then Unseen = H.Save,
             "visit" & Families'Image & " families before settlement, in either order, without changing a save");
      Check (Moving > Families / 2, "grazing on a short dry walk in" & Moving'Image & " clearings");
   end Tour;

   function Herd return Natural is
   begin
      for I in 1 .. H.Herd_Count loop
         if H.Home_Of (I) = Id then
            return I;
         end if;
      end loop;
      return 0;
   end Herd;

   function Member return Natural is
   begin
      for K in 1 .. H.Deer_Slots loop
         if H.Alive (K) and then H.Seed_Of (K) = Opening.Seed then
            return K;
         end if;
      end loop;
      return 0;
   end Member;

   procedure Continue (First, Last : Natural) is
   begin
      for K in First .. Last loop
         H.Step (Dt, T + Long_Float (K) * Dt / 60.0, Nobody);
      end loop;
   end Continue;

   procedure Test_Save (B : H.Bytes; Valid : Boolean; What : String) is
      Ok : Boolean;
   begin
      H.Load (B, Ok);
      Check (Ok = Valid and then (not Valid or else H.Save = B), What);
   end Test_Save;

   --  Put a 5.5 m hut across a flight observed on the seed 1 meadow.
   --  Its turned frame has the same central pivot as the lake hut.
   procedure Walls is
      First : constant H.Bytes := H.Save;
      Arrow : constant Vec3 := P - (10.0, 0.0, 0.0);
      F : constant Castle.Buildings.House :=
        (W => 22, D => 22, Ux => 1, Uy => 0, Vx => 0, Vy => 1,
         Fitted => True, Turn => 1, Piv_U => 10.5, Piv_V => 10.5, others => <>);
      List : H.Frames (1 .. Castle.Nav.Max_Drawn);
      C : Vec3 renames List (List'Last).Centre;
      Asked : Natural := 0;

      function Inside (Q : Vec3; Margin : Float := H.Wall_Clearance_M) return Boolean is
        (Castle.Buildings.Under_Drawn (F, F.Piv_U + 4.0 * (Q.X - C.X),
                                       F.Piv_V + 4.0 * (Q.Y - C.Y), Margin * 4.0));
      function Drawn_On (K : Positive; X, Y, Margin : Float) return Boolean is
      begin
         if K /= List'Last then
            raise Program_Error with "queried an open or distant lot";
         end if;
         Asked := Asked + 1;
         return Inside ((X, Y, 0.0), Margin);
      end Drawn_On;
      procedure Tell is
      begin
         H.Set_Frames (List, Drawn_On'Unrestricted_Access);
      end Tell;
      function Clear return Boolean is
        (not Inside (H.Node (Herd)) and then
         (for all K in 1 .. H.Deer_Slots => not H.Alive (K) or else not Inside (H.Where (K))));
   begin
      H.Reset;
      List (List'Last) := (Opening.Feet, 5.5);
      Tell;
      declare
         Unseen : constant H.Bytes := H.Save;
         Hidden : constant Boolean := not At_Home (P, T).Present;
      begin
         View.Survey (P.X + 110.0, P.Y, 20.0, T);
         Check (Hidden and then not At_Home (P, T).Present and then Unseen = H.Save,
                "a frame over one grazing place defers the view without losing a family");
         List (List'Last).Bound := 0.0;
         Tell;
         Check (At_Home (P, T) = Opening and then Unseen = H.Save,
                "clearing reopened, same family and stance");
      end;
      Test_Save (First, True, "restore first contact");
      Asked := 0;
      H.Scare (H.Where (Member), Arrow);
      Continue (1, 60);
      C := H.Where (Member);
      declare
         Before : constant H.Bytes := H.Save;
      begin
         --  The occupied bucket has a distant alias. The local floor is
         --  still unbuilt. Neither may change a step or trigger a query.
         Test_Save (First, True, "meadow before the posts go up");
         List (1) := (C - (256.0, 0.0, 0.0), 5.5);
         Tell;
         H.Scare (H.Where (Member), Arrow);
         Continue (1, 60);
         Check (H.Save = Before and then Asked = 0 and then Inside (H.Where (Member), 0.0),
                "flight across open ground unchanged beside an unbuilt lot and a distant frame");
         List (List'Last).Bound := 5.5;
         Tell;
         Check (Clear and then H.Can_Walk_Off (H.Where (Member)) and then Member /= 0,
                "posts raised around the deer leave the same visitor on dry walkable ground");
         declare
            Recovered : constant H.Bytes := H.Save;
         begin
            Test_Save (Before, True, "old save with a deer inside a finished hut");
            H.Set_Ground (Castle.Nav.Within_M (C.X, C.Y, 0.25));
            Tell;
            Check (H.Save = Before, "delay recovery while the exterior is outside held ground");
            H.Set_Ground (Castle.Nav.Everywhere);
            Tell;
            Check (Clear and then Recovered = H.Save, "same exit on reload with no clock advance");
         end;
      end;
      Test_Save (First, True, "new approach from the meadow");
      Tell;
      Check (First = H.Save and then Clear, "no correction needed on approach");
      H.Scare (H.Where (Member), Arrow);
      declare
         Near_Wall : Boolean := False;
         Outside : Boolean := True;
      begin
         for I in 1 .. 160 loop
            Continue (I, I);
            Near_Wall := Near_Wall or else Inside (H.Where (Member), H.Wall_Clearance_M + 0.5);
            Outside := Outside and then Clear;
         end loop;
         Check (Near_Wall and then Outside, "approach the diagonal wall and keep out on every step");
      end;
      Test_Save (First, True, "restore open meadow for the hunt");
   end Walls;

   procedure Hunt is
      Arrow : constant Vec3 := P - (10.0, 0.0, 0.0);
      Loaded : Natural;
   begin
      H.Scare (H.Where (Member), Arrow);
      Continue (1, 40);
      declare
         Half : constant H.Bytes := H.Save;
         Bad : H.Bytes := Half;
      begin
         Check (H.Panicked (Herd), "mid-flight capture");
         Continue (41, 180);
         declare
            Ended : constant H.Bytes := H.Save;
         begin
            Check (H.Node (Herd).X - (P.X - 60.0) > H.Range_M, "escape beyond the former 70 m limit");
            Bad (Bad'Last - 1 .. Bad'Last) := [0, 0];
            Test_Save (Bad, False, "reject an invalid clearing");
            Test_Save (Half (0 .. Half'Last - 1), False, "reject a partial clearing record");
            Test_Save (Half, True, "read the flight in progress");
            Continue (41, 180);
            Check (Ended = H.Save, "resume the flight to identical bytes");
         end;
      end;
      H.Kill (Member);
      declare
         Lost : constant H.Bytes := H.Save;
      begin
         View.Clear;
         Terrain (False);
         H.Reset;
         Terrain (True);
         Test_Save (Lost, True, "reload after terrain was released and regenerated");
         View.Survey (P.X, P.Y, 10.0, T);
         Loaded := 0;
         for K in 1 .. View.Last loop
            if View.Present (K) then
               if K > H.Max_Deer or else H.Herd_Of (K) = Herd then
                  Loaded := Loaded + 1;
               end if;
            end if;
         end loop;
         Check (Loaded = Land.Initial_Size - 1 and then Member = 0 and then H.In_Contact (Id),
                "four survivors, no duplicate family and the lost member stays gone");
         H.Step (Dt, T + 4.0 * 24.0, Nobody);
         Check (H.In_Herd (Herd) = Land.Initial_Size - 1, "no replacement from the old three-day timer");
      end;
   end Hunt;
begin
   Castle.Worldgen.Create (1, W, Report => False);
   H.Open_World (W);
   Tour;
   if not Ranges.Occupied (Id) then
      raise Program_Error with "missing seed 1 meadow";
   end if;
   P := Ranges.Centre (Id);
   Opening := At_Home (P, T);
   declare
      Hit : constant Castle.Pick.Thing :=
        Castle.Pick.Look (Opening.Feet + (0.0, 0.0, 4.0), (0.0, 0.0, -1.0), (others => <>));
   begin
      Check (Hit.Kind = Castle.Pick.A_Deer and then Hit.Index = Seen_At, "point at a deer before the square");
   end;
   Terrain (True);
   for I in 1 .. Castle.Animals.Max_Animals * 2 loop
      declare
         A : constant Natural := Castle.Animals.Spawn (Opening.Kind, Opening.Feet, 0.0, Opening.Seed, False);
      begin
         if A = 0 then
            raise Program_Error with "retired animal slots were exhausted";
         end if;
         Castle.Animals.Remove (A);
      end;
   end loop;
   Check (Castle.Animals.Count = 1, "revisiting many clearings reuses one animal slot");

   H.Set_Ground (Castle.Nav.Everywhere);
   H.Found (P + (300.0, 100.0, 0.0), 9);
   H.Step (Dt, T, Nobody);
   Check (At_Home (P, T) = Opening and then not H.In_Contact (Id), "a distant square leaves this family undisturbed");
   H.Reset;
   H.Found (P - (60.0, 0.0, 0.0), 9);
   H.Step (Dt, T, Nobody);
   Check (Member /= 0 and then H.Where (Member) = Opening.Feet and then H.Class_Of (Member) = Opening.Kind,
          "keep the same animal, class and footing on first contact");
   if Member /= 0 then
      Walls;
      Hunt;
   end if;
   if Failed > 0 then
      Ada.Command_Line.Set_Exit_Status (1);
   end if;
end Wildlife_Check;
