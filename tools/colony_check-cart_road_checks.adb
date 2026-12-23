with Castle.Dims;
with Castle.Road_Bounds;
separate (Colony_Check)
procedure Cart_Road_Checks is
   package RB renames Castle.Road_Bounds;
   use type RB.Mark;
   use type Castle.Nav.Point_Array;

   Marks : RB.Grid (64 .. 96, 80 .. 150);
   Edge : constant := 31.0;  --  just beyond column 123
   East : constant Vec3 := (1.0, 0.0, 0.0);
   Either : constant Vec3 := (0.0, 0.0, 0.0);
   Laid : Natural;

   function Same_Column (K : Integer) return Boolean is
      Boundary : constant Float := Float (K) * 0.25;
      Half : constant Float := Castle.Dims.Center_M (K);
      function At_Index (M : Float; Expected : Integer) return Boolean is
        (RB.Column (M) = Expected and then B (M) = Expected);
   begin
      return At_Index (Float'Pred (Boundary), K - 1)
        and then At_Index (Boundary, K) and then At_Index (Float'Succ (Boundary), K)
        and then At_Index (Float'Pred (Half), K)
        and then At_Index (Half, K) and then At_Index (Float'Succ (Half), K);
   end Same_Column;

   --  On this otherwise empty meadow there is nothing extra to avoid
   --  at camp. The ordinary search tests the full road predicate.
   procedure Compare (From, To : Vec3; Name : String; Follow : Boolean := False) is
      Full, Camp : Castle.Nav.Route;
      A, C : Boolean;
   begin
      Cart_Way (From, East, To, Either, Full, A);
      Cart_Way (From, East, To, Either, Camp, C, Camp_Team => 1);
      Check (A and then C and then Full.N > 2 and then Full.N = Camp.N
             and then Full.Pts (1 .. Full.N) = Camp.Pts (1 .. Camp.N)
             and then (not Follow or else (for some J in 1 .. Camp.N => Camp.Pts (J).P.Y > 19.0)),
             "the camp cart takes the same route and times at " & Name);
   end Compare;

   --  The fifth half-metre step ends at a column centre. Neither
   --  neighbouring sample touches this block under the outer wheel.
   --  Move the obstacle across the track, then remove it completely.
   procedure Wheel_Checks (Team : Natural) is
      Start : constant Vec3 := (16.125, 44.125, Ground_M);
      --  End exactly at the arrival tolerance after fourteen steps.
      --  A turn tried before the last straight step must fall short.
      Goal : constant Vec3 := (Start.X + 14.0 * Way_Step_M + Way_Near_M, Start.Y, Ground_M);
      X : constant Integer := B (Start.X + 5.0 * Way_Step_M);
      procedure Probe (Straight : Boolean; Name : String) is
         R : Castle.Nav.Route;
         Ok : Boolean;
      begin
         Cart_Way (Start, East, Goal, East, R, Ok, Camp_Team => Team);
         Check (Ok and then R.N > 2
                and then (for all J in 1 .. R.N => R.Pts (J).P.Y = Start.Y) = Straight,
                "cart" & Team'Image & " " & Name);
      end Probe;
      procedure Obstruct (Offset : Float; Name : String) is
         Y : constant Integer := B (Start.Y + Offset);
      begin
         for Z in Ground_Row .. Ground_Row + 3 loop
            Test_World.Set (X, Y, Z, Dirt);
         end loop;
         Probe (False, "keeps its " & Name & " wheel clear of the bank");
         for Z in Ground_Row .. Ground_Row + 3 loop
            Test_World.Set (X, Y, Z, Air);
         end loop;
      end Obstruct;
   begin
      Probe (True, "takes the open track");
      Obstruct (Cart_Room_M, "left");
      Obstruct (-Cart_Room_M, "right");
      Probe (True, "takes the open track again");
   end Wheel_Checks;
begin
   Put_Line ("looking for a road on the way out of camp:");
   Check ((for all K in -Castle.Dims.Size_B .. Castle.Dims.Size_B => Same_Column (K)),
          "column edges, half-block ties and both adjacent floats, including negative coordinates");
   --  Only the last corner of the first strip neighbours the search.
   --  The last two overlap each other's wider band. Either can still
   --  supply the one column between strips.
   RB.Prepare (Marks, [(73, 79, 57, 64), (99, 123, 70, 73), (108, 119, 75, 78)], Road_Reach_M);
   Check (Marks (64, 80) = RB.Unchecked and then Marks (65, 80) = RB.Unchecked
          and then Marks (74, 111) = RB.Unchecked and then Marks (75, 111) = RB.Unchecked
          and then Marks (73, 124) = RB.Unchecked,
          "keep the ends, neighbouring joins and a strip just outside the corner");
   Check (Marks (72, B (Edge + Road_Reach_M - 0.001)) = RB.Off_Strip
          and then Marks (72, B (Edge + Road_Reach_M + 0.001)) = RB.Off_Strip
          and then Marks (72, B (Edge + Road_Reach_M + 0.5)) = RB.Distant,
          "probe both sides of the three metre limit and rule out distant ground");

   Reset;
   Set_Needs (False);
   Set_Labour (False);
   Set_Curing (False);
   Set_Cart_Roads (True);
   Set_Cart_Tracks (True);
   Meadow;
   Place_Stake ((8.0, 8.0, Ground_M), 6, 42);
   Lay_Road ((16.0, 20.0, Ground_M), (42.0, 20.0, Ground_M), (17.0, 21.0, Ground_M), Laid);
   Check (Laid > 0 and then Path_Count = 2, "both lanes of the straight road");
   Compare ((16.0, 16.001, Ground_M), (43.0, 16.001, Ground_M), "the inner reach", Follow => True);
   Compare ((16.0, 15.999, Ground_M), (43.0, 15.999, Ground_M), "the outer reach", Follow => True);
   Lay_Road ((42.0, 20.0, Ground_M), (54.0, 32.0, Ground_M), (41.0, 21.0, Ground_M), Laid);
   Check (Laid > 0 and then Path_Count = 4, "a two-lane diagonal beyond the end of the straight");
   Compare ((33.0, 20.0, Ground_M), (55.0, 32.0, Ground_M), "a diagonal join");
   Compare ((30.0, 38.0, Ground_M), (52.0, 38.0, Ground_M), "the edge of the search");
   Wheel_Checks (0);
   Wheel_Checks (1);
end Cart_Road_Checks;
