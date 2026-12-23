--  Routes without a window: made-up worlds where the right answer is known
--  (a wall with a door, a pit, a ledge that can be dropped down but not
--  climbed, a river with a bridge and a ford, a footpath worth a detour, a
--  tunnel under a hill, too little headroom, a closed room, an edit across
--  a route), then seed 1's own ground for timing.
--  ./bin/debug/path_check [--real N]   (exits 1 on any failure)
--  ./bin/debug/path_check --bends-only (streets, setbacks, blocked landings)

with Ada.Text_IO;      use Ada.Text_IO;
with Ada.Command_Line;
with Ada.Real_Time;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Castle.Blocks;    use Castle.Blocks;
with Castle.Math;      use Castle.Math;
with Castle.Water;
with Castle.Nav;       use Castle.Nav;
with Castle.Text;      use Castle.Text;
with Castle.Hash;
with Castle.Maps;      use Castle.Maps;
with Castle.Chunks;    use Castle.Chunks;
with Castle.Worldgen;
with Castle.Edits;
with Castle.World_Blocks;
with Test_World;  use Test_World;

procedure Path_Check is

   Hold_Doors : Boolean := True;       --  (--no-door-cells: a doorway's cells are not held open, as before 2026-11-20)

   pragma Warnings (Off, "formal parameter * is not referenced");   --  spot tests take all three

   Fails : Natural := 0;

   procedure Check (Ok : Boolean; What : String) is
   begin
      Put_Line ((if Ok then "  ok    " else "  FAIL  ") & What);
      if not Ok then
         Fails := Fails + 1;
      end if;
   end Check;

   ------------------------------------------------------------ a made-up world

   function B (M : Float) return Integer is (Integer (Float'Floor (M * 4.0)));

   function P (X, Y : Float; Z : Float := Ground_M) return Vec3 is ((X, Y, Z));

   ------------------------------------------------------------ looking at routes

   function Straight (A, B : Vec3) return Float is
     (Sqrt ((B.X - A.X) ** 2 + (B.Y - A.Y) ** 2));

   --  Every 5 cm along the route, ask Test whether that spot (and its height
   --  there) is acceptable; True if every spot is.
   generic
      with function Test (X, Y, Z : Float) return Boolean;
   function Every_Spot (R : Route) return Boolean;
   function Every_Spot (R : Route) return Boolean is
   begin
      for K in 1 .. R.N - 1 loop
         declare
            A : constant Vec3 := R.Pts (K).P;
            C : constant Vec3 := R.Pts (K + 1).P;
            L : constant Float := Straight (A, C);
            N : constant Positive := Positive'Max (1, Integer (L / 0.05));
         begin
            for I in 0 .. N loop
               declare
                  T : constant Float := Float (I) / Float (N);
               begin
                  --  the height changes at the far point: the spot takes A's
                  --  height up to it
                  if not Test (A.X + (C.X - A.X) * T, A.Y + (C.Y - A.Y) * T, (if I = N then C.Z else A.Z)) then
                     return False;
                  end if;
               end;
            end loop;
         end;
      end loop;
      return True;
   end Every_Spot;

   generic
      with function Test (X, Y, Z : Float) return Boolean;
   function Some_Spot (R : Route) return Boolean;
   function Some_Spot (R : Route) return Boolean is
      function Not_Test (X, Y, Z : Float) return Boolean is (not Test (X, Y, Z));
      function All_Not is new Every_Spot (Not_Test);
   begin
      return not All_Not (R);
   end Some_Spot;

   function Describe (R : Route) return String is
     (Outcome'Image (R.Result) & ", " & Img (Length (R), 1) & " m in " & Img (Total_Time (R), 1) & " s,"
      & R.N'Image & " points; looked at" & Last_Stats.Looked_At'Image & " floors in "
      & Img (Last_Stats.Seconds * 1000.0, 2) & " ms");

   function Plan_Show (A, B : Vec3; Label : String) return Route is
      R : constant Route := Plan (A, B);
   begin
      Put_Line ("    " & Label & ": " & Describe (R));
      return R;
   end Plan_Show;

   procedure Check_Bends is separate;

begin
   for A in 1 .. Ada.Command_Line.Argument_Count loop
      if Ada.Command_Line.Argument (A) = "--no-door-cells" then
         Hold_Doors := False;
      end if;
   end loop;
   Test_World.Attach;
   Check_Bends;
   if Ada.Command_Line.Argument_Count = 1 and then Ada.Command_Line.Argument (1) = "--bends-only" then
      if Fails > 0 then
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
      end if;
      return;
   end if;

   ------------------------------------------------------------ 1. open ground
   Put_Line ("open ground:");
   Meadow;
   declare
      A : constant Vec3 := P (5.2, 5.3);
      Z : constant Vec3 := P (55.1, 45.4);
      R : constant Route := Plan_Show (A, Z, "corner to corner");
      D : constant Float := Straight (A, Z);
   begin
      Check (R.Result = Found and then abs (Length (R) - D) < 0.01 * D,
             "the route is the straight line: " & Img (Length (R), 2) & " m (" & Img (D, 2) & ")");
      Check (abs (Total_Time (R) - D / Walk_Speed) < 0.02 * D / Walk_Speed,
             "and takes as long as walking it on grass: " & Img (Total_Time (R), 1) & " s ("
             & Img (D / Walk_Speed, 1) & ")");
      Check (R.N = 2, "pulled straight into one line (" & R.N'Image & " points)");
      Check (Still_Good (R, 1), "every step of it can be walked");
      declare
         R2 : constant Route := Plan (A, Z);
         Same : Boolean := R2.N = R.N;
      begin
         for K in 1 .. Integer'Min (R.N, R2.N) loop
            Same := Same and then R.Pts (K).P = R2.Pts (K).P;
         end loop;
         Check (Same, "the same question gets the same route");
      end;
      Check (Changed (R) = False, "and nothing has changed under it");
   end;

   --  A handler walking back from a pot must keep clear of the team
   --  even after both passes of straightening, on either road bearing.
   for Diagonal in Boolean loop
      declare
         D : constant Float := Sqrt (0.5);
         F : constant Vec3 := (if Diagonal then (D, D, 0.0) else (1.0, 0.0, 0.0));
         N : constant Vec3 := (-F.Y, F.X, 0.0);
         Team : constant Footprint := (P (20.16, 19.93), F, 2.4, 0.9);
         A : constant Vec3 := Team.Middle + F * 3.5;
         Z : constant Vec3 := Team.Middle - F * 12.0;
         Side : constant Vec3 := Team.Middle - F * 1.53 + N * 1.02;
         function Outside (X, Y, Z : Float) return Boolean is
            V : constant Vec3 := P (X, Y, Z) - Team.Middle;
         begin
            return abs Dot (V, F) > 2.4 or else abs Dot (V, N) > 0.9;
         end Outside;
         function Clear is new Every_Spot (Outside);
         Outward : constant Route := Plan (A, Z, Avoid => Team);
         Back : constant Route := Plan (Z, Side, Avoid => Team);
         Pile : constant Footprint := (Team.Middle - F * 6.0 + N * 0.85, F, 0.62, 0.62);
         function Off_Pile (X, Y, Z : Float) return Boolean is
            V : constant Vec3 := P (X, Y, Z) - Pile.Middle;
         begin
            return abs Dot (V, F) > 0.62 or else abs Dot (V, N) > 0.62;
         end Off_Pile;
         function Misses is new Every_Spot (Off_Pile);
         Both : constant Route := Plan (Z, Side, Avoid => Team, Also_Avoid => Pile);
         Inside : constant Route := Plan (Z, Pile.Middle, Avoid => Team, Also_Avoid => Pile);
         Seats : constant Footprint := (Team.Middle - F * 8.5, F, 1.25, 1.90);
         Loaded : constant Route := Plan (A, Z, Avoid => Team, Also_Avoid => Pile, Third_Avoid => Seats);
         Return_Trip : constant Route := Plan (Z, A, Avoid => Team, Also_Avoid => Pile, Third_Avoid => Seats);
         function Around_All (R : Route) return Boolean is
           (R.Result = Found and then Clear (R) and then Misses (R)
            and then (for all J in 2 .. R.N => Clear_Of (R.Pts (J - 1).P, R.Pts (J).P, Seats)));
         Plain : constant Route := Plan (A, Z);
      begin
         Check (Around_All (Loaded) and then Around_All (Return_Trip),
                "keep a carried frame clear of seats and both other obstacles, diagonal " & Diagonal'Image);
         Check (Both.Result = Found and then Clear (Both) and then Misses (Both)
                and then not Misses (Back) and then Inside.Result /= Found,
                "the loaded return clears both timber and team, and rejects a stand inside the pile");
         Check (Outward.Result = Found and then Clear (Outward) and then Length (Outward) > Straight (A, Z),
                "a temporary obstacle keeps the worker off the horse and cart");
         Check (Back.Result = Found and then Clear (Back) and then Straight (Back.Pts (Back.N).P, Side) < 0.01,
                "a loaded worker reaches the exact side of the cart");
         Check (Plain.Result = Found and then not Clear (Plain) and then Plain.N = 2,
                "a later trip may use the same ground");
         declare
            --  A slice of a larger herd. Only the last horse stands
            --  across the direct line, between the handler and cart.
            Herd : constant Footprints (2 .. 5) :=
              [for J in 2 .. 5 => (Team.Middle - F * 6.0 + N * (1.2 * Float (J - 5)), F, 1.1, 0.65)];
            Around : constant Route := Plan (Z, A, Avoid => Team, Obstacles => Herd);
            Hits : constant Natural := Totals.Remembered;
         begin
            Check (Around.Result = Found and then Clear (Around)
                   and then (for all J in 2 .. Around.N =>
                               (for all H of Herd => Clear_Of (Around.Pts (J - 1).P, Around.Pts (J).P, H)))
                   and then Plan (Z, Team.Middle, Avoid => Team, Obstacles => Herd).Result /= Found
                   and then Plan (Z, Herd (Herd'Last).Middle, Obstacles => Herd).Result /= Found,
                   "the handler skirts all four horses and the cart, diagonal " & Diagonal'Image);
            --  Only spent plans are remembered. Neither feed the
            --  ordinary memo from a detour nor borrow it for one.
            Check (Plan (Z, A, Budget => 15, Obstacles => Herd).Result = Partial
                   and then Plan (Z, A, Budget => 15).Result = Partial and then Totals.Remembered = Hits
                   and then Plan (Z, A, Budget => 15).Result = Partial and then Totals.Remembered = Hits + 1
                   and then Plan (Z, A, Budget => 15, Obstacles => Herd).Result = Partial
                   and then Totals.Remembered = Hits + 1,
                   "only the unoccupied plan is remembered and reused");
         end;
      end;
   end loop;

   ------------------------------------------------------------ 2. a wall with a door
   Put_Line ("a wall with a door:");
   Meadow;
   Fill (30.0, 0.0, 30.25, 64.0, Ground_Row, Ground_Row + 11, Plank);     --  3 m high, one block thick
   Fill (30.0, 40.0, 30.25, 41.0, Ground_Row, Ground_Row + 7, Air);       --  door 1 m wide, 2 m high
   declare
      A : constant Vec3 := P (10.0, 10.0);
      Z : constant Vec3 := P (50.0, 10.0);
      R : constant Route := Plan_Show (A, Z, "through the wall");
      Via : constant Float := Straight (A, P (30.1, 40.5)) + Straight (P (30.1, 40.5), Z);
      function In_Door (X, Y, Zm : Float) return Boolean is
        (X in 29.9 .. 30.35 and then Y in 40.0 .. 41.0);
      function Through_Door is new Some_Spot (In_Door);
      function Off_Wall (X, Y, Zm : Float) return Boolean is
        (X not in 29.8 .. 30.45 or else Y in 40.0 .. 41.0);
      function Never_Through_Wall is new Every_Spot (Off_Wall);
   begin
      Check (R.Result = Found and then Through_Door (R), "goes through the door");
      Check (Never_Through_Wall (R), "and nowhere else through the wall (keeping a hand's width off it)");
      Check (Length (R) < 1.04 * Via, "the short way round: " & Img (Length (R), 1) & " m (via the door's middle "
             & Img (Via, 1) & ")");
      Check (Still_Good (R, 1), "every step of it can be walked");
   end;
   Fill (30.0, 40.0, 30.25, 41.0, Ground_Row, Ground_Row + 7, Plank);     --  shut it
   Fill (30.0, 40.0, 30.25, 40.25, Ground_Row, Ground_Row + 7, Air);      --  a slit a block wide
   declare
      R : constant Route := Plan_Show (P (10.0, 10.0), P (50.0, 10.0), "past a 25 cm slit");
   begin
      Check (R.Result = Partial, "a 25 cm slit is no way through: the route stops short at the wall");
      Check (R.N > 0 and then R.Pts (R.N).P.X < 30.0, "on this side of it (x " & Img (R.Pts (R.N).P.X, 2) & ")");
   end;
   Fill (30.0, 40.0, 30.25, 40.5, Ground_Row, Ground_Row + 7, Air);       --  half a metre, on the cell grid
   declare
      R : constant Route := Plan_Show (P (10.0, 10.0), P (50.0, 10.0), "through a 50 cm gap");
   begin
      Check (R.Result = Found, "a 50 cm gap lets a body through, sideways");
   end;

   ------------------------------------------------------------ 3. a pit
   Put_Line ("a pit (2 m deep) in the way:");
   Meadow;
   Fill (28.0, 18.0, 32.0, 22.0, Ground_Row - 8, Ground_Row - 1, Air);
   declare
      A : constant Vec3 := P (10.0, 20.0);
      Z : constant Vec3 := P (50.0, 20.0);
      R : constant Route := Plan_Show (A, Z, "across");
      function Outside (X, Y, Zm : Float) return Boolean is (X not in 28.0 .. 32.0 or else Y not in 18.0 .. 22.0);
      function Around is new Every_Spot (Outside);
   begin
      Check (R.Result = Found and then Around (R), "walks round the pit, not through it or over it");
      Check (Length (R) < Straight (A, Z) + 1.5, "and not far round: " & Img (Length (R), 1) & " m ("
             & Img (Straight (A, Z), 1) & " straight)");
   end;

   ------------------------------------------------------------ 4. ledges
   Put_Line ("a ledge 1 m high, a ramp at one end:");
   Meadow;
   Fill (0.0, 30.0, 64.0, 64.0, Ground_Row, Ground_Row + 3, Dirt);         --  the shelf: feet at 5 m
   for Y in B (26.0) .. B (30.0) - 1 loop                                  --  a ramp at x 50-52, 1 m in 4
      for X in B (50.0) .. B (52.0) - 1 loop
         for Z in Ground_Row .. Ground_Row + (Y - B (26.0)) / 4 loop
            Test_World.Set (X, Y, Z, Dirt);
         end loop;
      end loop;
   end loop;
   Changed_World;
   declare
      Up_Top : constant Vec3 := P (20.0, 40.0, 5.0);
      Down   : constant Vec3 := P (20.0, 20.0);
      R1 : constant Route := Plan_Show (Up_Top, Down, "down from the shelf");
      R2 : constant Route := Plan_Show (Down, Up_Top, "up onto it");
      function On_Ramp (X, Y, Zm : Float) return Boolean is (X in 49.5 .. 52.5 and then Y in 26.0 .. 30.0);
      function Uses_Ramp is new Some_Spot (On_Ramp);
   begin
      Check (R1.Result = Found and then Length (R1) < Straight (Up_Top, Down) + 0.5,
             "a 1 m drop is stepped down where it is: " & Img (Length (R1), 1) & " m");
      Check (R2.Result = Found and then Uses_Ramp (R2),
             "but not climbed: the way up goes by the ramp, " & Img (Length (R2), 1) & " m");
   end;
   Fill (0.0, 30.0, 64.0, 64.0, Ground_Row + 2, Ground_Row + 3, Air);      --  the shelf 0.5 m high
   declare
      R : constant Route := Plan_Show (P (20.0, 20.0), P (20.0, 40.0, 4.5), "up a 0.5 m step");
   begin
      Check (R.Result = Found and then Length (R) < 20.5, "a 0.5 m step is climbed where it is");
   end;
   Fill (0.0, 30.0, 64.0, 64.0, Ground_Row + 2, Ground_Row + 2, Dirt);     --  0.75 m
   declare
      R : constant Route := Plan_Show (P (20.0, 20.0), P (20.0, 40.0, 4.75), "up a 0.75 m step");
      function On_Ramp (X, Y, Zm : Float) return Boolean is (X in 49.5 .. 52.5 and then Y in 26.0 .. 30.0);
      function Uses_Ramp is new Some_Spot (On_Ramp);
   begin
      Check (R.Result = Found and then Uses_Ramp (R), "a 0.75 m step is not: by the ramp again");
   end;

   ------------------------------------------------------------ 5. stairs
   Put_Line ("a stair, a block up every block (45 degrees):");
   Meadow;
   for X in B (30.0) .. W_B - 1 loop
      for Y in 0 .. W_B - 1 loop
         for Z in Ground_Row .. Integer'Min (Ground_Row + 7, Ground_Row + (X - B (30.0))) loop
            Test_World.Set (X, Y, Z, Dirt);
         end loop;
      end loop;
   end loop;
   Changed_World;
   declare
      A : constant Vec3 := P (20.0, 20.0);
      Z : constant Vec3 := P (40.0, 20.0, 6.0);
      R : constant Route := Plan_Show (A, Z, "up the stair");
      Flat_T : constant Float := 20.0 / Walk_Speed;
   begin
      Check (R.Result = Found and then abs (Length (R) - 20.0) < 0.3, "goes straight up it");
      Check (Total_Time (R) > Flat_T + 2.0 * Climb_S * 0.9,
             "the 2 m climb costs time: " & Img (Total_Time (R), 1) & " s against " & Img (Flat_T, 1) & " on the flat");
      Check (R.Pts (R.N).P.Z = 6.0, "and ends up there (" & Img (R.Pts (R.N).P.Z, 2) & " m)");
   end;

   ------------------------------------------------------------ 6. a river
   Put_Line ("a river 6 m wide and 1.75 m deep, a bridge and a ford:");
   Meadow;
   Fill (0.0, 30.0, 64.0, 36.0, Ground_Row - 8, Ground_Row - 1, Air);
   Fill (0.0, 30.0, 64.0, 36.0, Ground_Row - 8, Ground_Row - 2, Castle.Blocks.Water);
   Fill (20.0, 29.5, 21.5, 36.5, Ground_Row - 1, Ground_Row - 1, Plank);   --  the deck, level with the banks
   declare
      A : constant Vec3 := P (30.0, 10.0);
      Z : constant Vec3 := P (30.0, 50.0);
      R : constant Route := Plan_Show (A, Z, "across the river");
      function Dry_Over (X, Y, Zm : Float) return Boolean is
        (Y not in 30.0 .. 36.0 or else (X in 20.0 .. 21.5 and then Zm = Ground_M));
      function Bridge_Only is new Every_Spot (Dry_Over);
      N  : Natural;
      Fl : Floor_List;
   begin
      Check (R.Result = Found and then Bridge_Only (R), "crosses on the bridge, on its deck (4 m), nowhere else");
      Floors_At (41, 66, N, Fl);   --  a cell of the bridge over the middle of the river
      Check (N = 2 and then Fl (1).Z = Ground_Row and then Fl (1).Speed > 1.1
             and then Fl (2).Z = Ground_Row - 8 and then Fl (2).Speed = 0.0 and then Fl (2).Water = 7,
             "a bridge cell has two floors: the deck (planks, quick) and the riverbed under 1.75 m of water ("
             & N'Image & " floors)");
   end;
   --  a ford: the bed raised to a hand's depth of water at x 50-52
   Fill (50.0, 30.0, 52.0, 36.0, Ground_Row - 8, Ground_Row - 3, Gravel);
   Fill (50.0, 30.0, 52.0, 36.0, Ground_Row - 2, Ground_Row - 2, Castle.Blocks.Water);
   declare
      A : constant Vec3 := P (51.0, 10.0);
      Z : constant Vec3 := P (51.0, 50.0);
      R : constant Route := Plan_Show (A, Z, "across, near the ford");
      function At_Ford (X, Y, Zm : Float) return Boolean is
        (X in 50.0 .. 52.0 and then Y in 31.0 .. 35.0 and then Zm = Ground_M - 0.5);
      function Wades is new Some_Spot (At_Ford);
      Dry_T : constant Float := 40.0 / Walk_Speed;
   begin
      Check (R.Result = Found and then Wades (R), "wades the ford rather than walk 30 m round by the bridge");
      Check (Total_Time (R) > Dry_T + 2.0,
             "slower than dry ground: " & Img (Total_Time (R), 1) & " s for " & Img (Length (R), 1) & " m");
   end;

   ------------------------------------------------------------ 7. a footpath
   Put_Line ("a footpath round two sides of a square of sand:");
   Meadow (Top => Sand);
   Fill (4.0, 4.0, 60.0, 5.0, Ground_Row - 1, Ground_Row - 1, Footpath);
   Fill (59.0, 4.0, 60.0, 60.0, Ground_Row - 1, Ground_Row - 1, Footpath);
   declare
      A : constant Vec3 := P (4.5, 4.5);
      Z : constant Vec3 := P (59.5, 59.5);
      R : constant Route := Plan_Show (A, Z, "corner to corner over sand");
      function On_Path (X, Y, Zm : Float) return Boolean is
        (Y in 4.0 .. 5.0 or else X in 59.0 .. 60.0
         or else (X >= 57.5 and then Y <= 6.5));     --  a corner may be cut where that is quicker
      function Keeps_To_Path is new Every_Spot (On_Path);
   begin
      Check (R.Result = Found and then Keeps_To_Path (R),
             "keeps to the path (cutting its corner), 110 m, sooner than 78 m of sand: " & Img (Total_Time (R), 1) & " s against "
             & Img (77.8 / (Walk_Speed * 0.75), 1));
   end;
   for X in 0 .. W_B - 1 loop                   --  now grass instead of sand
      for Y in 0 .. W_B - 1 loop
         if Test_World.Get (X, Y, Ground_Row - 1) = Sand then
            Test_World.Set (X, Y, Ground_Row - 1, Grass);
         end if;
      end loop;
   end loop;
   Changed_World;
   declare
      A : constant Vec3 := P (4.5, 4.5);
      Z : constant Vec3 := P (59.5, 59.5);
      R : constant Route := Plan_Show (A, Z, "the same over grass");
   begin
      Check (R.Result = Found and then Length (R) < 80.0,
             "over grass the straight way is quicker, and taken: " & Img (Length (R), 1) & " m");
   end;

   ------------------------------------------------------------ 8. a tunnel
   Put_Line ("a hill 4 m high across the map, a tunnel through it:");
   Meadow;
   Fill (0.0, 25.0, 64.0, 35.0, Ground_Row, Ground_Row + 15, Granite);
   Fill (30.0, 25.0, 31.0, 35.0, Ground_Row, Ground_Row + 7, Air);          --  1 m wide, 2 m high
   declare
      A : constant Vec3 := P (30.5, 10.0);
      Z : constant Vec3 := P (30.5, 50.0);
      R : constant Route := Plan_Show (A, Z, "through the hill");
      function Low (X, Y, Zm : Float) return Boolean is (Y not in 25.0 .. 35.0 or else Zm = Ground_M);
      function In_Tunnel is new Every_Spot (Low);
      N  : Natural;
      Fl : Floor_List;
   begin
      Check (R.Result = Found and then In_Tunnel (R), "goes through the tunnel, at its floor");
      Floors_At (61, 60, N, Fl);
      Check (N = 2 and then Fl (1).Z = Ground_Row + 16 and then Fl (2).Z = Ground_Row,
             "a tunnel cell has two floors: the hilltop at 8 m and the tunnel at 4 m");
   end;
   Fill (30.0, 25.0, 31.0, 35.0, Ground_Row + 6, Ground_Row + 7, Granite);  --  1.5 m high
   declare
      R : constant Route := Plan_Show (P (30.5, 10.0), P (30.5, 50.0), "a 1.5 m tunnel");
   begin
      Check (R.Result /= Found, "too low to walk through");
   end;
   Fill (30.0, 25.0, 31.0, 35.0, Ground_Row + 6, Ground_Row + 6, Air);      --  1.75 m
   declare
      R : constant Route := Plan_Show (P (30.5, 10.0), P (30.5, 50.0), "a 1.75 m tunnel");
   begin
      Check (R.Result = Found, "1.75 m is room enough");
   end;

   ------------------------------------------------------------ 9. a closed room
   Put_Line ("a room with no door:");
   Meadow;
   Fill (40.0, 40.0, 46.0, 40.25, Ground_Row, Ground_Row + 11, Plank);
   Fill (40.0, 45.75, 46.0, 46.0, Ground_Row, Ground_Row + 11, Plank);
   Fill (40.0, 40.0, 40.25, 46.0, Ground_Row, Ground_Row + 11, Plank);
   Fill (45.75, 40.0, 46.0, 46.0, Ground_Row, Ground_Row + 11, Plank);
   declare
      R : constant Route := Plan_Show (P (10.0, 10.0), P (43.0, 43.0), "into it");
   begin
      Check (R.Result = Partial and then Straight (R.Pts (R.N).P, P (43.0, 43.0)) < 3.5,
             "can't be got into: the route ends at the wall, nearest the goal");
      Check (Last_Stats.Seconds < 1.0, "and finding that out takes " & Img (Last_Stats.Seconds * 1000.0, 1)
             & " ms over the whole 64 m map");
      Check (Last_Stats.Out_Of_Reach and then Last_Stats.Looked_At < 4_000,
             "the pieces of ground show it out of reach at once, so the search goes straight to the wall ("
             & Last_Stats.Looked_At'Image & " floors looked at)");
   end;

   Put_Line ("a room with a door, shut and opened:");
   Meadow;
   Fill (40.0, 40.0, 46.0, 40.25, Ground_Row, Ground_Row + 11, Plank);
   Fill (40.0, 45.75, 46.0, 46.0, Ground_Row, Ground_Row + 11, Plank);
   Fill (40.0, 40.0, 40.25, 46.0, Ground_Row, Ground_Row + 11, Plank);
   Fill (45.75, 40.0, 46.0, 46.0, Ground_Row, Ground_Row + 11, Plank);
   Fill (42.5, 40.0, 43.5, 40.25, Ground_Row, Ground_Row + 7, Air);          --  a door 1 m wide
   declare
      R : constant Route := Plan_Show (P (10.0, 10.0), P (43.0, 43.0), "open");
   begin
      Check (R.Result = Found and then not Last_Stats.Out_Of_Reach, "through the door");
   end;
   Fill (42.5, 40.0, 43.5, 40.25, Ground_Row, Ground_Row + 11, Plank);       --  shut it
   declare
      R : constant Route := Plan_Show (P (10.0, 10.0), P (43.0, 43.0), "shut");
   begin
      Check (R.Result = Partial and then Last_Stats.Out_Of_Reach and then Straight (R.Pts (R.N).P, P (43.0, 43.0)) < 3.5,
             "shut, the pieces show the room out of reach: the route ends at the wall");
   end;
   Fill (42.5, 40.0, 43.5, 40.25, Ground_Row, Ground_Row + 7, Air);          --  open again
   declare
      R : constant Route := Plan_Show (P (10.0, 10.0), P (43.0, 43.0), "opened again");
   begin
      Check (R.Result = Found, "opened again, it is found: the pieces follow the edits");
   end;
   declare
      R : constant Route := Plan_Show (P (43.0, 43.0), P (10.0, 10.0), "and out again");
   begin
      Check (R.Result = Found, "and the way out too");
   end;

   ------------------------------------------------------------ 10. an edit
   Put_Line ("a wall built across a route:");
   Meadow;
   declare
      A : constant Vec3 := P (10.0, 10.0);
      Z : constant Vec3 := P (50.0, 10.0);
      R : constant Route := Plan_Show (A, Z, "before");
   begin
      Fill (30.0, 0.0, 30.25, 64.0, Ground_Row, Ground_Row + 11, Plank);
      Fill (30.0, 40.0, 30.25, 41.0, Ground_Row, Ground_Row + 7, Air);
      Check (Changed (R), "the route knows its ground changed");
      Check (not Still_Good (R, 1), "and that it can't be walked any more");
      declare
         R2 : constant Route := Plan_Show (A, Z, "after");
      begin
         Check (R2.Result = Found and then Length (R2) > 70.0, "planned again, it goes by the door");
      end;
   end;
   Meadow;
   declare
      R : constant Route := Plan_Show (P (10.0, 10.0), P (50.0, 10.0), "before a wall off to the side");
   begin
      Fill (10.0, 40.0, 20.0, 40.25, Ground_Row, Ground_Row + 11, Plank);
      Check (Changed (R) and then Still_Good (R, 1), "an edit off the route: changed ground, the route still good");
   end;

   ------------------------------------------------------------ 10b. a building walked where it is drawn
   Put_Line ("a building walked where it is drawn:");
   Meadow;
   --  its blocks: 10 m by 5 m square to the grid, walls a block thick and 3 m high, no way in
   Fill (28.0, 30.0, 38.0, 35.0, Ground_Row, Ground_Row + 11, Plank);
   Fill (28.25, 30.25, 37.75, 34.75, Ground_Row, Ground_Row + 11, Air);
   declare
      Cx : constant Float := 33.0;
      Cy : constant Float := 32.5;
      Cs : constant Float := 0.707_106_78;
      function At_UV (U, V : Float) return Vec3 is ((Cx + U * Cs - V * Cs, Cy + U * Cs + V * Cs, 0.0));
      function Piece (U0, U1, V0, V1 : Float) return Kept_Corners is
        ([At_UV (U0, V0), At_UV (U1, V0), At_UV (U1, V1), At_UV (U0, V1)]);
      --  as drawn: turned an eighth about its middle, a doorway 2 m wide in each end (Left, Right: open)
      function House (Left, Right : Boolean) return Drawn_House is
         D : Drawn_House;
         procedure Add (U0, U1, V0, V1 : Float) is
         begin
            D.Walls := D.Walls + 1;
            D.Wall (D.Walls) := Piece (U0, U1, V0, V1);
         end Add;
      begin
         D.Box := (28.0, 30.0, 38.0, 35.0);
         D.Z := Ground_Row;
         Add (-5.0, 5.0, -2.5, -2.25);
         Add (-5.0, 5.0, 2.25, 2.5);
         if Left then
            Add (-5.0, -4.75, -2.5, -1.0);
            Add (-5.0, -4.75, 1.0, 2.5);
         else
            Add (-5.0, -4.75, -2.5, 2.5);
         end if;
         if Right then
            Add (4.75, 5.0, -2.5, -1.0);
            Add (4.75, 5.0, 1.0, 2.5);
         else
            Add (4.75, 5.0, -2.5, 2.5);
         end if;
         return D;
      end House;
      A   : constant Vec3 := P (10.0, 10.0);
      Mid : constant Vec3 := P (Cx, Cy);
      --  (a spot's place along and across the house as drawn)
      function U_Of (X, Y : Float) return Float is ((X - Cx) * Cs + (Y - Cy) * Cs);
      function V_Of (X, Y : Float) return Float is (-(X - Cx) * Cs + (Y - Cy) * Cs);
      function Off_Walls (X, Y, Zm : Float) return Boolean is
        (abs U_Of (X, Y) > 5.05 or else abs V_Of (X, Y) > 2.55             --  outside it
         or else (abs U_Of (X, Y) < 4.7 and then abs V_Of (X, Y) < 2.2)     --  inside it
         or else abs V_Of (X, Y) < 1.0);                                    --  in a doorway
      function Never_Through is new Every_Spot (Off_Walls);
      function By_Left (X, Y, Zm : Float) return Boolean is (U_Of (X, Y) in -5.2 .. -4.6 and then abs V_Of (X, Y) < 1.0);
      function By_Right (X, Y, Zm : Float) return Boolean is (U_Of (X, Y) in 4.6 .. 5.2 and then abs V_Of (X, Y) < 1.0);
      function Through_Left is new Some_Spot (By_Left);
      function Through_Right is new Some_Spot (By_Right);
      function Level (X, Y, Zm : Float) return Boolean is (Zm = Ground_M);
      function All_Level is new Every_Spot (Level);
   begin
      declare
         R : constant Route := Plan_Show (A, Mid, "as its blocks stand");
      begin
         Check (R.Result = Partial, "as its blocks stand there is no way in");
         Check (Surface_Z (28.1, 34.9) /= Ground_M, "and where its wall stands nobody is at the ground's level");
      end;
      Set_Drawn ([1 => House (Left => True, Right => True)]);
      declare
         R : constant Route := Plan_Show (A, Mid, "walked as drawn");
         Fl : Floor_List;
         N  : Natural;
      begin
         Check (R.Result = Found and then Never_Through (R) and then (Through_Left (R) or else Through_Right (R)),
                "walked as drawn: in at a doorway as drawn, and nowhere through a wall as drawn");
         Check (All_Level (R) and then Still_Good (R, 1), "at the floor's level all the way, every step of it walked");
         Check (Surface_Z (28.1, 34.9) = Ground_M and then Surface_Z (33.0, 30.1) = Ground_M,
                "where its blocks stand is walked at the floor's level");
         Floors_At (Integer (Float'Floor (33.0 / Cell_M)), Integer (Float'Floor (30.1 / Cell_M)), N, Fl);
         Check (N = 1, "with one floor there (nobody is put on its roof)");
         Check (Surface_Z (At_UV (0.0, 2.4).X, At_UV (0.0, 2.4).Y) < 0.0 and then Surface_Z (At_UV (-4.9, 2.0).X, At_UV (-4.9, 2.0).Y) < 0.0,
                "and nobody stands in a wall as drawn");
      end;
      Set_Drawn ([1 => House (Left => True, Right => False)]);
      declare
         R : constant Route := Plan_Show (At_UV (9.0, 0.0) + (0.0, 0.0, Ground_M), Mid, "one doorway shut");
      begin
         Check (R.Result = Found and then Through_Left (R) and then not Through_Right (R) and then Never_Through (R),
                "one doorway shut: round by the other");
      end;
      Set_Drawn ([1 => House (Left => False, Right => True)]);
      declare
         R : constant Route := Plan_Show (At_UV (-9.0, 0.0) + (0.0, 0.0, Ground_M), Mid, "the other shut");
      begin
         Check (R.Result = Found and then Through_Right (R) and then not Through_Left (R) and then Never_Through (R),
                "the other shut: round by the first");
      end;
      Set_Drawn ([1 => House (Left => False, Right => False)]);
      declare
         R : constant Route := Plan_Show (A, Mid, "both shut");
         Leak : Natural := 0;
      begin
         Check (R.Result = Partial and then Last_Stats.Out_Of_Reach, "both shut: no way in (a wall at 45 degrees does not leak)");
         --  from every side
         for K in 0 .. 35 loop
            declare
               Ang : constant Float := Float (K) * Ada.Numerics.Pi / 18.0;
               Q   : constant Route := Plan (P (Cx + 12.0 * Cos (Ang), Cy + 12.0 * Sin (Ang)), Mid);
            begin
               if Q.Result = Found then
                  Leak := Leak + 1;
               end if;
            end;
         end loop;
         Check (Leak = 0, "from thirty-six sides (" & Leak'Image & " got in)");
         --  and out: from inside, to outside
         Check (Plan (Mid, A).Result = Partial, "nor out");
      end;
      Set_Drawn ([1 => House (Left => True, Right => True)]);
      declare
         --  somebody standing where a wall as drawn has just shut the ground
         W : constant Vec3 := At_UV (0.0, 2.4) + (0.0, 0.0, Ground_M);
         R : constant Route := Plan_Show (W, A, "from under a wall as drawn");
      begin
         Check (R.Result = Found, "whoever stands where a wall is drawn when it shuts walks off it");
      end;
      Set_Drawn ([]);
      declare
         R : constant Route := Plan_Show (A, Mid, "the list taken away");
      begin
         Check (R.Result = Partial and then Surface_Z (28.1, 34.9) /= Ground_M, "the list taken away: as its blocks stand again");
      end;
   end;

   ------------------------------------------------------------ 10c. a doorway a metre wide at 45 degrees
   --  A hovel's doorway is a metre wide, two cells: at 45 degrees a cell spans 0.71 m along the wall,
   --  and where the doorway falls on the cells decides whether one clears both jambs.  A hovel's walls
   --  as drawn slow the feet, they do not shut (Castle.Nav.Wall_Pace): wherever
   --  the doorway falls the way in goes through it and not through a wall; walled up, there is a way in
   --  all the same, through the wall (nobody is shut in or out); and walls that shut (a storehouse's),
   --  walled up, let nobody in.
   Put_Line ("a doorway a metre wide in a wall drawn at 45 degrees:");
   declare
      Cs : constant Float := 0.707_106_78;
      Ways, No_Ways, Leaks, Tried, Through_Jamb, Through_Wall, Walled_Ways : Natural := 0;
   begin
      for Way in 0 .. 1 loop                       --  (turned to the left, to the right)
         for Ox in 0 .. 4 loop
            for Oy in 0 .. 4 loop
               declare
                  --  the doorway's middle (what it is turned about): moved a tenth of a metre a step
                  Dx : constant Float := 32.0 + 0.1 * Float (Ox);
                  Dy : constant Float := 30.0 + 0.1 * Float (Oy);
                  Sg : constant Float := (if Way = 0 then 1.0 else -1.0);
                  --  a place of it as drawn: U along its front from the doorway's middle, V into it
                  function At_UV (U, V : Float) return Vec3 is
                    ((Dx + U * Cs - Sg * V * Cs, Dy + Sg * U * Cs + V * Cs, 0.0));
                  function Piece (U0, U1, V0, V1 : Float) return Kept_Corners is
                    ([At_UV (U0, V0), At_UV (U1, V0), At_UV (U1, V1), At_UV (U0, V1)]);
                  function House (Door : Boolean; Held : Boolean; Slow : Boolean) return Drawn_House is
                     D : Drawn_House;
                     procedure Add (U0, U1, V0, V1 : Float) is
                     begin
                        D.Walls := D.Walls + 1;
                        D.Wall (D.Walls) := Piece (U0, U1, V0, V1);
                     end Add;
                  begin
                     --  (6 m by 5 m, its blocks standing square to the grid from its doorway back; its walls
                     --  a block thick, its doorway held as a hovel's is: from a metre out to 0.6 m in)
                     D.Box := (Dx - 3.25, Dy - 0.375, Dx + 3.25, Dy + 5.125);
                     D.Z := Ground_Row;
                     D.Speed := 1.0;
                     D.Whole := True;
                     D.Slow := Slow;
                     if Door then
                        Add (-3.0, -0.5, -0.125, 0.125);
                        Add (0.5, 3.0, -0.125, 0.125);
                     else
                        Add (-3.0, 3.0, -0.125, 0.125);
                     end if;
                     Add (-3.0, 3.0, 4.625, 4.875);
                     Add (-3.0, -2.75, -0.125, 4.875);
                     Add (2.75, 3.0, -0.125, 4.875);
                     if Door and then Held then
                        D.Doors := 1;
                        D.Door (1) := Piece (-0.375, 0.375, -1.0, 0.625);
                     end if;
                     return D;
                  end House;
                  Inside  : constant Vec3 := At_UV (0.0, 2.5) + (0.0, 0.0, Ground_M);
                  Outside : constant Vec3 := At_UV (0.0, -6.0) + (0.0, 0.0, Ground_M);
                  function U_Of (X, Y : Float) return Float is ((X - Dx) * Cs + Sg * (Y - Dy) * Cs);
                  function V_Of (X, Y : Float) return Float is (-Sg * (X - Dx) * Cs + (Y - Dy) * Cs);
                  --  (in the front wall as drawn, out of the doorway: a point of a way there has gone through
                  --  a jamb; anywhere in a wall, through a wall)
                  function In_Jamb (X, Y, Zm : Float) return Boolean is
                    (abs V_Of (X, Y) < 0.125 and then abs U_Of (X, Y) in 0.5 .. 3.0);
                  function In_Wall (X, Y, Zm : Float) return Boolean is
                    (In_Jamb (X, Y, Zm)
                     or else (abs (V_Of (X, Y) - 4.75) < 0.125 and then abs U_Of (X, Y) <= 3.0)
                     or else (abs (abs U_Of (X, Y) - 2.875) < 0.125 and then V_Of (X, Y) in -0.125 .. 4.875));
                  function Jamb is new Some_Spot (In_Jamb);
                  function Wall is new Some_Spot (In_Wall);
               begin
                  Tried := Tried + 1;
                  Meadow;
                  Set_Drawn ([1 => House (Door => True, Held => Hold_Doors, Slow => True)]);
                  declare
                     R : constant Route := Plan (Outside, Inside);
                  begin
                     if R.Result = Found then
                        Ways := Ways + 1;
                        if Jamb (R) then
                           Through_Jamb := Through_Jamb + 1;
                        end if;
                        if Wall (R) then
                           Through_Wall := Through_Wall + 1;
                        end if;
                     else
                        No_Ways := No_Ways + 1;
                     end if;
                  end;
                  Set_Drawn ([1 => House (Door => False, Held => False, Slow => True)]);
                  declare
                     R : constant Route := Plan (Outside, Inside);
                  begin
                     if R.Result = Found then
                        Walled_Ways := Walled_Ways + 1;
                     end if;
                  end;
                  --  The same house may have a solid interior fitting
                  --  while its outer walls still allow an escape.
                  declare
                     D : Drawn_House := House (Door => True, Held => Hold_Doors, Slow => True);
                     Fl : Floor_List;
                     N : Natural;
                  begin
                     D.Walls := D.Walls + 1;
                     D.Solid_From := D.Walls;
                     D.Wall (D.Walls) := Piece (-0.6, 0.6, 2.4, 2.6);
                     Set_Drawn ([1 => D]);
                     Floors_At (Integer (Float'Floor (Inside.X * 2.0)), Integer (Float'Floor (Inside.Y * 2.0)), N, Fl);
                     if N /= 0 then
                        Leaks := Leaks + 1;
                     end if;
                  end;
                  Set_Drawn ([1 => House (Door => False, Held => False, Slow => False)]);
                  if Plan (Outside, Inside).Result = Found then
                     Leaks := Leaks + 1;
                  end if;
               end;
            end loop;
         end loop;
      end loop;
      --  two buildings: where one's blocks stand lies across the other's wall as drawn.  The wall is a
      --  wall all the same (walls are asked of every building before any box).
      declare
         function At_UV (U, V : Float) return Vec3 is ((32.0 + U * Cs - V * Cs, 30.0 + U * Cs + V * Cs, 0.0));
         function Piece (U0, U1, V0, V1 : Float) return Kept_Corners is
           ([At_UV (U0, V0), At_UV (U1, V0), At_UV (U1, V1), At_UV (U0, V1)]);
         Shut_House, Other : Drawn_House;
         Inside  : constant Vec3 := At_UV (0.0, 2.5) + (0.0, 0.0, Ground_M);
         Outside : constant Vec3 := At_UV (0.0, -6.0) + (0.0, 0.0, Ground_M);
         Mid_Wall : constant Vec3 := At_UV (0.0, 0.0);
      begin
         Meadow;
         Shut_House.Box := (32.0 - 3.25, 30.0 - 0.375, 32.0 + 3.25, 30.0 + 5.125);
         Shut_House.Z := Ground_Row;
         Shut_House.Walls := 4;
         Shut_House.Wall (1) := Piece (-3.0, 3.0, -0.125, 0.125);
         Shut_House.Wall (2) := Piece (-3.0, 3.0, 4.625, 4.875);
         Shut_House.Wall (3) := Piece (-3.0, -2.75, -0.125, 4.875);
         Shut_House.Wall (4) := Piece (2.75, 3.0, -0.125, 4.875);
         --  (another's blocks, standing across the middle of that front wall)
         Other.Box := (Mid_Wall.X - 1.5, Mid_Wall.Y - 1.5, Mid_Wall.X + 1.5, Mid_Wall.Y + 1.5);
         Other.Z := Ground_Row;
         Set_Drawn ([Other, Shut_House]);
         Check (Plan (Outside, Inside).Result /= Found and then Surface_Z (Mid_Wall.X, Mid_Wall.Y) < 0.0,
                "where one building's blocks stand across another's wall as drawn, the wall is a wall: no way in");
      end;
      Set_Drawn ([]);
      Put_Line ("    " & Tried'Image & " places of the doorway on the cells, either way turned:" & Ways'Image
                & " with a way in," & No_Ways'Image & " with none;" & Through_Wall'Image & " of them through a wall,"
                & Through_Jamb'Image & " through a jamb");
      Check (No_Ways = 0 and then Ways = Tried and then Through_Wall = 0 and then Through_Jamb = 0,
             "wherever a doorway a metre wide falls on the cells the way in goes through it, none through a wall ("
             & Ways'Image & " of" & Tried'Image & ";" & Through_Wall'Image & ")");
      Check (Walled_Ways = Tried,
             "walled up, a way in is found all the same, through the wall: nobody is shut"
             & " in or out (" & Walled_Ways'Image & ")");
      Check (Leaks = 0, "and with walls that shut (a storehouse's), walled up, there is none (" & Leaks'Image & ")");
   end;

   ------------------------------------------------------------ ground nobody stands on
   Put_Line ("a ledge three rows of block columns wide on a wall that runs aslant, and its cells shut:");
   declare
      --  The land steps up to the north-east across the lines Bx + By = const, from x + y = 56 m: the top two
      --  metres over the meadow, and between x = 20 m and x = 44 m a ledge a metre up, the block columns of
      --  three such rows, closed at its two ends by the top.  A ramp along the south edge goes up to the top.
      --  A cell is half a metre square to the grid: with the ledge's rows one way on the cells, a cell of the
      --  ledge has the top's cells on one side, a metre up, and on the other a cell with one block column of
      --  the ledge among three of the meadow, which has no floor.  It is dropped onto and not left.
      Stake  : constant Vec3 := P (10.0, 10.0);
      L0     : Integer := 0;                              --  the ledge's first row
      function Ledge (Bx, By : Integer) return Boolean is
        (Bx + By in L0 .. L0 + 2 and then Bx in B (20.0) .. B (44.0) - 1);
      function Shut_It (Cx, Cy : Integer) return Boolean is
         N : Natural := 0;
      begin
         for K in 0 .. 3 loop
            if Ledge (2 * Cx + K mod 2, 2 * Cy + K / 2) then
               N := N + 1;
            end if;
         end loop;
         return N >= 3;
      end Shut_It;
      procedure Make (First : Integer) is
      begin
         L0 := First;
         Meadow;
         for Bx in 0 .. W_B - 1 loop
            for By in 0 .. W_B - 1 loop
               if Bx + By >= L0 then
                  for Z in Ground_Row .. Ground_Row + (if Ledge (Bx, By) then 3 else 7) loop
                     Test_World.Set (Bx, By, Z, Dirt);
                  end loop;
               end if;
            end loop;
         end loop;
         for Bx in B (44.0) .. B (56.0) - 1 loop          --  the ramp: a block up every metre, then level
            for By in B (2.0) .. B (4.0) - 1 loop
               for Z in Ground_Row .. Ground_Row + Integer'Min (7, (Bx - B (44.0)) / 4) loop
                  Test_World.Set (Bx, By, Z, Dirt);
               end loop;
            end loop;
         end loop;
         Changed_World;
      end Make;
      --  (the cells with a block column of the ledge: those got to from the stake, those of them not got
      --  back from, and those with a floor at the ledge's height)
      procedure Scan (Spots, Pits, Floors : out Natural) is
      begin
         Spots := 0;
         Pits := 0;
         Floors := 0;
         for Cx in B (18.0) / 2 .. B (46.0) / 2 loop
            for Cy in B (10.0) / 2 .. B (38.0) / 2 loop
               if (for some K in 0 .. 3 => Ledge (2 * Cx + K mod 2, 2 * Cy + K / 2)) then
                  declare
                     X : constant Float := (Float (Cx) + 0.5) * 0.5;
                     Y : constant Float := (Float (Cy) + 0.5) * 0.5;
                     Z : constant Float := Surface_Z (X, Y);
                  begin
                     if Z = Ground_M + 1.0 then
                        Floors := Floors + 1;
                     end if;
                     if Z >= 0.0 and then Plan (Stake, (X, Y, Z)).Result = Found then
                        Spots := Spots + 1;
                        if Plan ((X, Y, Z), Stake).Result /= Found then
                           Pits := Pits + 1;
                        end if;
                     end if;
                  end;
               end if;
            end loop;
         end loop;
      end Scan;
      type Counts is array (0 .. 1) of Natural;
      Spots, Pits, Floors, Shut_Spots, Shut_Pits, Shut_Floors, Back_Spots, Back_Pits, Back_Floors : Counts := [others => 0];
      Sent_Ok : Boolean := True;
   begin
      for Way in 0 .. 1 loop
         Set_Shut (null);
         Make (B (28.0) + B (28.0) + Way);
         Scan (Spots (Way), Pits (Way), Floors (Way));
         Set_Shut (Shut_It'Unrestricted_Access);
         Forget;
         Scan (Shut_Spots (Way), Shut_Pits (Way), Shut_Floors (Way));
         --  (one sent to a place on the ledge: to the nearest floor, off it)
         declare
            Bx : constant Integer := B (30.0);
            By : constant Integer := L0 + 1 - Bx;
            R  : constant Route :=
              Plan (Stake, ((Float (Bx) + 0.5) * 0.25, (Float (By) + 0.5) * 0.25, Ground_M + 1.0));
         begin
            Sent_Ok := Sent_Ok and then R.Result = Found and then R.N >= 1
              and then R.Pts (R.N).P.Z /= Ground_M + 1.0;
         end;
         Set_Shut (null);
         Forget;
         Scan (Back_Spots (Way), Back_Pits (Way), Back_Floors (Way));
      end loop;
      Put_Line ("    the ledge's rows on the cells one way and the other: cells with a floor at its height"
                & Floors (0)'Image & " and" & Floors (1)'Image & "; got to from the meadow" & Spots (0)'Image & " and"
                & Spots (1)'Image & "; of those not got back from" & Pits (0)'Image & " and" & Pits (1)'Image);
      Check (Pits (0) + Pits (1) > 0 and then (Pits (0) = 0 or else Pits (1) = 0),
             "walked as its blocks lie, one way on the cells its ledge is dropped onto from the top and not left ("
             & Natural'Image (Pits (0) + Pits (1)) & " cells), the other way it has no cell to stand on or is walked off");
      Check (Shut_Pits (0) = 0 and then Shut_Pits (1) = 0 and then Shut_Floors (0) = 0 and then Shut_Floors (1) = 0,
             "its cells shut (three of a cell's four block columns the ledge's): no floor at its height either way,"
             & " none got to and not back (" & Shut_Pits (0)'Image & " and" & Shut_Pits (1)'Image & "; got to"
             & Shut_Spots (0)'Image & " and" & Shut_Spots (1)'Image & ")");
      Check (Sent_Ok, "one sent to a place on it is sent to the nearest floor, off it");
      Check (Back_Floors = Floors and then Back_Spots = Spots and then Back_Pits = Pits,
             "the reader taken away and the map read again: its floors as its blocks lie (" & Back_Floors (0)'Image
             & " and" & Back_Floors (1)'Image & "), got to and not back from as before");
   end;

   ------------------------------------------------------------ 11. seed 1
   declare
      use Ada.Real_Time;
      N_Routes : Natural := 40;
   begin
      for A in 1 .. Ada.Command_Line.Argument_Count - 1 loop
         if Ada.Command_Line.Argument (A) = "--real" then
            N_Routes := Natural'Value (Ada.Command_Line.Argument (A + 1));
         end if;
      end loop;
      if N_Routes > 0 then
         Put_Line ("seed 1, 128 m square round the default view:");
         declare
            W    : World;
            Work : constant Stack_Work_Access := new Stack_Work;
            T0   : Time := Clock;
            CX0  : constant := 140;
            CY0  : constant := 128;
            Side : constant := 16;
         begin
            Castle.Worldgen.Create (Castle.Hash.U64 (1), W, Report => False);
            Put_Line ("    world made in " & Img (Float (To_Duration (Clock - T0)), 1) & " s");
            T0 := Clock;
            for CX in CX0 .. CX0 + Side - 1 loop
               for CY in CY0 .. CY0 + Side - 1 loop
                  declare
                     S   : Chunk_Stack_Access := new Chunk_Stack;
                     Sum : Castle.Water.Summary_Access := new Castle.Water.Ground_Summary;
                     Gen : Natural;
                     Rim : Castle.Edits.Rim_Access;
                  begin
                     Generate (W, CX, CY, Work.all);
                     declare
                        Old_Skin : constant Skin_Grid := Work.Skin;
                     begin
                        Castle.Edits.Apply (CX, CY, Work, Gen, Rim);
                        Deepen (W, CX, CY, Work.all, Old_Skin);
                     end;
                     Castle.Edits.Free (Rim);
                     Pack (Work.all, S.all);
                     Castle.Water.Summarize (Work.all, Sum.all);
                     Castle.World_Blocks.Keep (CX, CY, S, Gen, Sum);
                  end;
               end loop;
            end loop;
            Put_Line ("    " & Integer'Image (Side * Side) & " stacks built in "
                      & Img (Float (To_Duration (Clock - T0)), 1) & " s");
         end;
         declare
            function Real_Block (Bx, By, Bz : Integer) return Material is
              (Castle.World_Blocks.Block_At (Bx, By, Bz).Mat);
            Lo_X : constant Float := 140.0 * 8.0 + 4.0;
            Lo_Y : constant Float := 128.0 * 8.0 + 4.0;
            Span : constant Float := 120.0;
            Seed : Castle.Hash.U64 := 7;
            Found_N, Partial_N, None_N : Natural := 0;
            Total_Ms, Max_Ms, Detour_Sum : Float := 0.0;
            Time_W, Time_Best, Worst_Ratio : Float := 0.0;
            Same_Answer : Boolean := True;
            Cut_Again_N, Cut_Proven_N : Natural := 0;
            Cut_Again_Ms : Float := 0.0;
            type Pair is record
               A, Z : Vec3;
            end record;
            Cut_Off : array (1 .. 64) of Pair;
            Cut_N : Natural := 0;
            Looked_Sum : Natural := 0;
            Built_First : Natural := 0;
            function Rnd return Float is
            begin
               Seed := Castle.Hash.Derive (Seed, 1);
               return Castle.Hash.Unit (Seed);
            end Rnd;
         begin
            Set_Source (Castle.World_Blocks.Ground'Access, Real_Block'Unrestricted_Access,
                        Castle.World_Blocks.Ground_Version'Access);
            for K in 1 .. N_Routes loop
               declare
                  A : Vec3 := (Lo_X + Span * Rnd, Lo_Y + Span * Rnd, 0.0);
                  Z : Vec3 := (Lo_X + Span * Rnd, Lo_Y + Span * Rnd, 0.0);
               begin
                  A.Z := Surface_Z (A.X, A.Y);
                  Z.Z := Surface_Z (Z.X, Z.Y);
                  if A.Z >= 0.0 and then Z.Z >= 0.0 then
                     declare
                        R  : constant Route := Plan (A, Z);
                        Ms : constant Float := Last_Stats.Seconds * 1000.0;
                     begin
                        if K = 1 then
                           Built_First := Last_Stats.Stacks;
                        end if;
                        case R.Result is
                           when Found =>
                              Found_N := Found_N + 1;
                              Detour_Sum := Detour_Sum + Length (R) / Float'Max (1.0, Straight (A, Z));
                              if not Still_Good (R, 1) then
                                 Check (False, "route" & K'Image & " can be walked step by step");
                              end if;
                           when Partial => Partial_N := Partial_N + 1;
                           when None => None_N := None_N + 1;
                        end case;
                        Total_Ms := Total_Ms + Ms;
                        Max_Ms := Float'Max (Max_Ms, Ms);
                        Looked_Sum := Looked_Sum + Last_Stats.Looked_At;
                        if R.Result = Partial and then Cut_N < Cut_Off'Last then
                           Cut_N := Cut_N + 1;
                           Cut_Off (Cut_N) := (A, Z);
                        end if;
                        --  against a search of everything for the quickest route
                        Use_Labels (False);
                        declare
                           Q : constant Route := Plan (A, Z, Weight => 1.0);
                        begin
                           Same_Answer := Same_Answer and then Q.Result = R.Result;
                           if R.Result = Found and then Q.Result = Found and then Total_Time (Q) > 0.0 then
                              Time_W := Time_W + Total_Time (R);
                              Time_Best := Time_Best + Total_Time (Q);
                              Worst_Ratio := Float'Max (Worst_Ratio, Total_Time (R) / Total_Time (Q));
                           end if;
                        end;
                        Use_Labels (True);
                     end;
                  end if;
               end;
            end loop;
            declare
               Planned : constant Natural := Found_N + Partial_N + None_N;
            begin
               Put_Line ("    " & Planned'Image & " routes between random points up to 170 m apart:"
                         & Found_N'Image & " found," & Partial_N'Image & " cut off (water, cliffs),"
                         & None_N'Image & " none");
               Put_Line ("    the first built the floors of" & Built_First'Image & " stacks on the way");
               Put_Line ("    time:" & " mean " & Img (Total_Ms / Float (Integer'Max (1, Planned)), 2)
                         & " ms, longest " & Img (Max_Ms, 2) & " ms; mean floors looked at"
                         & Integer'Image (Looked_Sum / Integer'Max (1, Planned)));
               for K in 1 .. Cut_N loop
                  declare
                     R : constant Route := Plan (Cut_Off (K).A, Cut_Off (K).Z);
                  begin
                     Cut_Again_N := Cut_Again_N + 1;
                     Cut_Again_Ms := Cut_Again_Ms + Last_Stats.Seconds * 1000.0;
                     if Last_Stats.Out_Of_Reach and then R.Result = Partial then
                        Cut_Proven_N := Cut_Proven_N + 1;
                     end if;
                  end;
               end loop;
               Check (Same_Answer, "the pieces of ground never call a goal out of reach that a full search finds");
               Check (Time_Best = 0.0 or else (Worst_Ratio <= Heuristic_Weight + 0.02 and then Time_W / Time_Best < 1.01),
                      "the routes are " & Img ((Time_W / Float'Max (1.0, Time_Best) - 1.0) * 100.0, 2)
                      & " % slower than the quickest on the whole (the worst " & Img ((Worst_Ratio - 1.0) * 100.0, 1)
                      & " %, at most " & Img ((Heuristic_Weight - 1.0) * 100.0, 0) & ")");
               Check (Cut_Proven_N = Cut_Again_N,
                      "a goal cut off, asked for again, is shown out of reach at once:" & Cut_Proven_N'Image & " of"
                      & Cut_Again_N'Image & ", " & Img (Cut_Again_Ms / Float (Integer'Max (1, Cut_Again_N)), 2)
                      & " ms each (the first time " & Img (Max_Ms, 2) & " ms at worst)");
               Check (Found_N > Planned / 2, "most routes are found");
               Check (Found_N = 0 or else Detour_Sum / Float (Found_N) < 1.5,
                      "and go not far out of the way: " & Img (Detour_Sum / Float (Integer'Max (1, Found_N)), 3)
                      & " times the straight distance on average");
            end;
         end;
      end if;
   end;

   ------------------------------------------------------------ a way that cannot be, remembered
   Put_Line ("a herd's way over a river by a ford further off than its budget, asked again and again:");
   Test_World.Attach;                    --  (the made-up world again: the part before this may have been the real one's)
   Meadow;
   Fill (0.0, 30.0, 64.0, 36.0, Ground_Row - 8, Ground_Row - 1, Air);
   Fill (0.0, 30.0, 64.0, 36.0, Ground_Row - 8, Ground_Row - 2, Castle.Blocks.Water);
   Fill (50.0, 30.0, 52.0, 36.0, Ground_Row - 8, Ground_Row - 3, Gravel);            --  a ford, a hand deep
   Fill (50.0, 30.0, 52.0, 36.0, Ground_Row - 2, Ground_Row - 2, Castle.Blocks.Water);
   declare
      A  : constant Vec3 := P (30.0, 10.0);
      Z  : constant Vec3 := P (30.0, 50.0);
      T0 : constant Totals_Rec := Totals;
      --  (going no deeper than a hand of water: the ford is its way too, and the pieces of
      --  ground for that going say so; kept dry there is no way, which they say at once, and
      --  nothing is searched to a budget: the next part)
      R1 : constant Route := Plan (A, Z, Budget => 2_000, Wade => 1);
      T1 : constant Totals_Rec := Totals;
      R2 : constant Route := Plan (A, Z, Budget => 2_000, Wade => 1);
      T2 : constant Totals_Rec := Totals;
      function Same (L, R : Route) return Boolean is
        (L.Result = R.Result and then L.N = R.N and then L.N_Stamps = R.N_Stamps
         and then (for all K in 1 .. L.N => L.Pts (K).P = R.Pts (K).P));
   begin
      Check (Plan (A, Z).Result = Found, "a serf's way is there, by the ford");
      Check (R1.Result = Partial and then T1.Spent_Plans = T0.Spent_Plans + 1 and then T1.Remembered = T0.Remembered
             and then not Last_Stats.Out_Of_Reach,
             "no deeper than a hand, with a budget too small to come to the ford: searched for to it, and ends short");
      Check (T2.Remembered = T1.Remembered + 1 and then T2.Spent_Plans = T1.Spent_Plans and then Same (R1, R2),
             "asked again of the same ground: answered from memory, the same way point for point");
      Check (Plan (A, Z, Budget => 2_000).Result = Partial and then Totals.Remembered = T2.Remembered,
             "asked as a serf goes: not from that memory");
      Check (Plan (A, Z, Budget => 2_000, Wade => 1, Refuse => True).Result = Partial and then Totals.Remembered = T2.Remembered
             and then Plan (A, Z, Budget => 2_000, Wade => 1, Within => Within_M (32.0, 32.0, 60.0)).Result = Partial
             and then Totals.Remembered = T2.Remembered,
             "nor asked to be refused, nor kept to a region");
      Fill (28.0, 12.0, 28.25, 12.25, Ground_Row, Ground_Row + 3, Plank);            --  a post put up near its start
      declare
         T3 : constant Totals_Rec := Totals;
         R3 : constant Route := Plan (A, Z, Budget => 2_000, Wade => 1);
         T4 : constant Totals_Rec := Totals;
      begin
         Check (R3.Result = Partial and then T4.Spent_Plans = T3.Spent_Plans + 1 and then T4.Remembered = T3.Remembered,
                "the ground it read having moved: searched for again");
      end;
      Set_Spent_Memos (False);
      declare
         T5 : constant Totals_Rec := Totals;
         R5 : constant Route := Plan (A, Z, Budget => 2_000, Wade => 1);
         R6 : constant Route := Plan (A, Z, Budget => 2_000, Wade => 1);
         T6 : constant Totals_Rec := Totals;
      begin
         Check (T6.Spent_Plans = T5.Spent_Plans + 2 and then T6.Remembered = T5.Remembered and then Same (R5, R6),
                "with the memory switched off: searched for each time, and the same way");
      end;
      Set_Spent_Memos (True);
   end;

   ------------------------------------------------------------ dry going: water blocks it
   --  (John, 2026-11-13, of the herds: "let them know that water blocks them")
   Put_Line ("dry going: its own pieces of ground, and a way that water blocks:");
   Test_World.Attach;
   Meadow;
   Fill (0.0, 30.0, 64.0, 36.0, Ground_Row - 8, Ground_Row - 1, Air);                --  the river again, bank to bank,
   Fill (0.0, 30.0, 64.0, 36.0, Ground_Row - 8, Ground_Row - 2, Castle.Blocks.Water);
   Fill (50.0, 30.0, 52.0, 36.0, Ground_Row - 8, Ground_Row - 3, Gravel);            --  and its ford, a hand deep
   Fill (50.0, 30.0, 52.0, 36.0, Ground_Row - 2, Ground_Row - 2, Castle.Blocks.Water);
   declare
      A : constant Vec3 := P (30.0, 10.0);
      Z : constant Vec3 := P (30.0, 50.0);
      function Same (L, R : Route) return Boolean is
        (L.Result = R.Result and then L.N = R.N and then (for all K in 1 .. L.N => L.Pts (K).P = R.Pts (K).P));
      function Its_Bank (X, Y, Zz : Float) return Boolean is (Y < 30.01);
      function On_Its_Bank is new Every_Spot (Its_Bank);
      function West_Of_48 (X, Y, Zz : Float) return Boolean is (X < 48.01);
      function Keeps_West is new Every_Spot (West_Of_48);
      function East_Of_24 (X, Y, Zz : Float) return Boolean is (X > 23.99);
      function Keeps_East is new Every_Spot (East_Of_24);
      T0 : constant Totals_Rec := Totals;
      Hand : constant Route := Plan (A, Z, Wade => 1);
      T1 : constant Totals_Rec := Totals;
      Dry : constant Route := Plan (A, Z, Wade => 0);
      Dry_S : constant Stats := Last_Stats;
      T2 : constant Totals_Rec := Totals;
      No : constant Route := Plan (A, Z, Wade => 0, Refuse => True);
      No_S : constant Stats := Last_Stats;
      T3 : constant Totals_Rec := Totals;
   begin
      Check (Plan (A, Z).Result = Found and then not Last_Stats.Out_Of_Reach, "a serf's way is there, by the ford");
      Check (Hand.Result = Found and then Length (Hand) > 50.0 and then T1.Spent_Plans = T0.Spent_Plans
             and then T1.Dry_Labellings > T0.Dry_Labellings,
             "going no deeper than a hand of water it is there too: " & Img (Length (Hand), 1) & " m, by the ford");
      Check (Dry.Result = Partial and then Dry_S.Out_Of_Reach and then Dry_S.Looked_At < 2_000
             and then not Dry_S.Cut_Short and then T2.Spent_Plans = T1.Spent_Plans and then T2.Unreached = T1.Unreached + 1
             and then On_Its_Bank (Dry) and then Dry.Pts (Dry.N).P.Y > 29.0,
             "kept dry, its pieces of ground say out of reach at once: it makes for the bank and looks at"
             & Dry_S.Looked_At'Image & " floors, where its budget is 300,000");
      Check (No.Result = None and then No.N = 0 and then No_S.Out_Of_Reach and then No_S.Looked_At = 0
             and then T3.Refused = T2.Refused + 1 and then T3.Spent_Plans = T2.Spent_Plans,
             "and asked to be refused, it is not made for at all: no route, no floor looked at");
      Check (Same (Plan (A, Z, Wade => 1, Refuse => True), Hand) and then Totals.Refused = T3.Refused,
             "a way that is there is not refused: the same way point for point");
      Use_Labels (False);
      Check (Plan (A, Z, Wade => 0).Result = Partial and then not Last_Stats.Cut_Short and then not Last_Stats.Out_Of_Reach
             and then Last_Stats.Looked_At > 10 * Dry_S.Looked_At,
             "searched for with the pieces off, over all it can go on: not there (" & Last_Stats.Looked_At'Image
             & " floors looked at)");
      Use_Labels (True);
      --  the proof that colony_run --prove-dry runs on the real world
      Prove_Dry := True;
      declare
         T4 : constant Totals_Rec := Totals;
      begin
         Check (Plan (A, Z, Wade => 0, Refuse => True).Result = None and then Plan (A, Z, Wade => 0).Result = Partial
                and then Totals.Proved = T4.Proved + 2 and then Totals.Unproved = T4.Unproved
                and then Totals.Refused = T4.Refused + 1 and then Totals.Plans = T4.Plans + 2,
                "with the proving on, each answer of out of reach is searched for whole and borne out");
      end;
      --  the ground changes: a causeway laid across, and taken away
      Fill (10.0, 30.0, 12.0, 36.0, Ground_Row - 8, Ground_Row - 1, Dirt);
      declare
         Over : constant Route := Plan (A, Z, Wade => 0, Refuse => True);
      begin
         Check (Over.Result = Found and then not Last_Stats.Out_Of_Reach and then Length (Over) > 50.0,
                "a causeway laid across: the dry pieces are worked out again, and the way is found over it ("
                & Img (Length (Over), 1) & " m)");
      end;
      Fill (10.0, 30.0, 12.0, 36.0, Ground_Row - 8, Ground_Row - 1, Air);
      Fill (10.0, 30.0, 12.0, 36.0, Ground_Row - 8, Ground_Row - 2, Castle.Blocks.Water);
      Check (Plan (A, Z, Wade => 0, Refuse => True).Result = None and then Last_Stats.Out_Of_Reach,
             "taken away again: out of reach again");
      Prove_Dry := False;
      --  a plan kept to a region
      declare
         Near : constant Vec3 := P (30.0, 20.0);
         Far  : constant Vec3 := P (30.0, 44.0);
         T5 : constant Totals_Rec := Totals;
         R_In : constant Route := Plan (Near, Far, Wade => 1, Within => Within_M (30.0, 30.0, 30.0), Refuse => True);
         T6 : constant Totals_Rec := Totals;
         R_Out : constant Route := Plan (Near, Far, Wade => 1, Within => Within_M (30.0, 30.0, 14.0), Refuse => True);
         S_Out : constant Stats := Last_Stats;
         T7 : constant Totals_Rec := Totals;
         Serf_Out : constant Route := Plan (Near, Far, Within => Within_M (30.0, 30.0, 14.0), Refuse => True);
         T8 : constant Totals_Rec := Totals;
         Edge : constant Route := Plan (Near, P (60.0, 20.0), Within => Within_M (30.0, 20.0, 10.0));
      begin
         Check (R_In.Result = Found and then T6.Refused = T5.Refused,
                "kept to the ground within 30 m of the river's middle, which holds the ford: found");
         Check (R_Out.Result = None and then S_Out.Out_Of_Reach and then S_Out.Looked_At = 0
                and then T7.Refused = T6.Refused + 1,
                "kept to the ground within 14 m, which does not: out of reach there, whatever lies beyond");
         Check (Serf_Out.Result = None and then T8.Refused = T7.Refused + 1 and then Plan (Near, Far).Result = Found,
                "and so for a serf kept to it, who is there by the ford when kept to nothing");
         Check (Edge.Result = Partial and then Keeps_West (Edge) and then Edge.Pts (Edge.N).P.X > 44.0
                and then Plan (Near, P (60.0, 20.0)).Result = Found,
                "a plan kept to a region never leaves it: to a place outside, it ends at the region's edge ("
                & Img (Edge.Pts (Edge.N).P.X, 1) & " m east)");
         --  (the ford lies across stacks (6, 3) and (6, 4): three off, and three and one)
         Check (Plan (Near, Far, Wade => 1, Within => Within_Stacks (3, 3, 4), Refuse => True).Result = Found
                and then Plan (Near, Far, Wade => 1, Within => Within_Stacks (3, 3, 3), Refuse => True).Result = None
                and then Last_Stats.Out_Of_Reach and then Last_Stats.Looked_At = 0,
                "a region counted in stacks does the same: kept to the stacks within four of the middle's, the ford is"
                & " found; within three, which hold half of it, it is out of reach");
         --  a nearer crossing, outside the region: the way found keeps to the region all the same
         Fill (20.0, 30.0, 22.0, 36.0, Ground_Row - 8, Ground_Row - 1, Dirt);
         declare
            Short : constant Route := Plan (Near, Far, Wade => 1);
            Kept  : constant Route := Plan (Near, Far, Wade => 1, Within => Within_M (40.0, 30.0, 14.0), Refuse => True);
         begin
            Check (Short.Result = Found and then Length (Short) < 40.0 and then Kept.Result = Found
                   and then Length (Kept) > 45.0 and then Keeps_East (Kept),
                   "with a nearer crossing outside its region, a plan goes by the ford inside it (" & Img (Length (Kept), 1)
                   & " m; " & Img (Length (Short), 1) & " m kept to nothing)");
         end;
      end;
   end;

   New_Line;
   if Fails = 0 then
      Put_Line ("all checks passed");
   else
      Put_Line (Fails'Image & " checks FAILED");
      Ada.Command_Line.Set_Exit_Status (1);
   end if;
end Path_Check;
