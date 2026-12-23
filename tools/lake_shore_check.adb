with Ada.Real_Time; use Ada.Real_Time;
with Ada.Text_IO; use Ada.Text_IO;
with Castle.Blocks;
with Castle.Chunks;
with Castle.Dims; use Castle.Dims;
with Castle.Edits;
with Castle.Fishing_Banks;
with Castle.Fishing_Banks.Lake_Shores; use Castle.Fishing_Banks.Lake_Shores;
with Castle.Jobs;
with Castle.Maps; use Castle.Maps;
with Castle.Math; use Castle.Math;
with Castle.Nav;
with Castle.Text; use Castle.Text;
with Castle.Water;
with Castle.World_Blocks;
with Castle.Worldgen;

procedure Lake_Shore_Check is
   package WB renames Castle.World_Blocks;
   package Nav renames Castle.Nav;
   package Edits renames Castle.Edits;
   package Chunks renames Castle.Chunks;
   package Water renames Castle.Water;
   package Blocks renames Castle.Blocks;

   package Banks renames Castle.Fishing_Banks;
   use type Banks.Finding;
   use type Nav.Outcome;

   W : World;
   Work : constant Chunks.Stack_Work_Access := new Chunks.Stack_Work;
   Held : constant Nav.Region := Nav.Within_Stacks (223, 102, 8);
   Start : constant Vec3 := (1786.25, 820.25, 21.5);    --  before levelling the square
   South, Turned : Site;
   There, Back : Nav.Route;
   Result : Verdict;

   procedure Check (Ok : Boolean; Reason : String) is
   begin
      if not Ok then
         raise Program_Error with Reason;
      end if;
   end Check;

   function Mat (X, Y, Z : Integer) return Blocks.Material is (WB.Block_At (X, Y, Z).Mat);

   procedure Keep (SX, SY : Integer) is
      Packed : Chunks.Chunk_Stack_Access := new Chunks.Chunk_Stack;
      Sum : Water.Summary_Access := new Water.Ground_Summary;
      Gen : Natural;
      Rim : Edits.Rim_Access;
   begin
      Chunks.Generate (W, SX, SY, Work.all);
      Edits.Apply (SX, SY, Work, Gen, Rim);
      Edits.Free (Rim);
      Water.Summarize (Work.all, Sum.all);
      Chunks.Pack (Work.all, Packed.all);
      WB.Keep (SX, SY, Packed, Gen, Sum);
   end Keep;

   procedure Load (X, Y : Integer; R : Positive := 1) is
   begin
      for SX in X / 8 - R .. X / 8 + R loop
         for SY in Y / 8 - R .. Y / 8 + R loop
            if WB.Ground_Version (SX, SY) = 0 then
               Keep (SX, SY);
            end if;
         end loop;
      end loop;
   end Load;

   function Show (P : Vec3) return String is
     ("(" & Img (P.X, 2) & "," & Img (P.Y, 2) & "," & Img (P.Z, 3) & ")");

   procedure Edit (X, Y, Z : Integer; M : Blocks.Material) is
   begin
      Edits.Set (X, Y, Z, (M, 0));
      WB.Note_Edit (X, Y);
      WB.Reground (X, Y, Z, Z);
   end Edit;

   procedure Restore (X, Y : Integer) is
   begin
      Edits.Clear;
      Keep (X / Chunk_B, Y / Chunk_B);
   end Restore;

   procedure Expect (Got, Wanted : Verdict; Why : String) is
   begin
      Check (Got = Wanted, Why & " expected " & Wanted'Image & ", got " & Got'Image);
   end Expect;

   procedure Refused (Wanted : Verdict; Why : String) is
   begin
      Expect (Result, Wanted, Why);
      Check (There.Result = Nav.None and then There.N = 0 and then Back.Result = Nav.None and then Back.N = 0,
             "partial route offered on " & Why);
   end Refused;

   procedure Walks (S : Site; A, B : Vec3; Name : String) is
      Limit : constant := Hut_M * 0.5 + 0.25;
      Walls : constant Nav.Footprint := (S.Centre, S.U, Limit, Limit);

      procedure Verify (R : Nav.Route; P, Q : Vec3) is
      begin
         Check (R.Result = Nav.Found and then R.N > 0 and then R.Pts (1).P = P and then R.Pts (R.N).P = Q,
                "wrong floor or endpoint");
         for I in 2 .. R.N loop
            Check (Nav.Clear_Of (R.Pts (I - 1).P, R.Pts (I).P, Walls), "through the proposed walls");
         end loop;
      end Verify;
   begin
      Expect (Result, Suitable, Name);
      Verify (There, A, B);
      Verify (Back, B, A);
      Put_Line (Name & " " & Show (A) & " -> " & Show (B) & " " & Img (There.Pts (There.N).D, 2)
                & " m out, " & Img (Back.Pts (Back.N).D, 2) & " m back");
   end Walks;

   procedure Visit (S : Site) is
      P : Banks.Spot renames S.Stand;
   begin
      Expect (S.Result, Suitable, "site");
      Check (Restore (S.Centre, S.Way, P) = S, "restore exact lake lot");
      Check (Restore (S.Centre + (0.01, 0.0, 0.0), S.Way, P).Result = Moved
             and then Restore (S.Centre + (0.0, 0.0, 0.01), S.Way, P).Result = Moved,
             "unsnapped lot or floor");
      Check (Restore (S.Centre, (S.Way + 4) mod 8, P).Result = Moved
             and then Restore (S.Centre, S.Way, (P with delta Kind => River)).Result = Moved
             and then Restore (S.Centre, S.Way, (P with delta Target => P.Feet)).Result = Moved,
             "turned away from water, wrong water or empty cast");
      Check (P.Kind = Lake and then P.Depth_M >= Banks.Min_Depth_M and then P.Feet.Z >= P.Target.Z
             and then Dot (P.Target - P.Feet, S.V) < 0.0, "not fishing out over the lake");
      Check (Banks.Confirm (W, P, Held) = Banks.Wrong_Water
             and then not Banks.Possible (P.Feet.X, P.Feet.Y, P), "stream permission over a lake");
      Check (S = Survey (W, S.Centre.X, S.Centre.Y, S.Way, Held), "second survey");
      Put_Line ("Lot " & Show (S.Centre) & " way" & S.Way'Image & " float " & Show (P.Target)
                & " depth " & Img (P.Depth_M, 3) & " m");
      Approach (W, S, Held, There, Back, Result);
      Walks (S, S.Landing, P.Feet, "Shore");
      Village_Access (W, S, Start, Held, There, Back, Result);
      Walks (S, Start, S.Landing, "Village");
   end Visit;

   procedure Ground is
      C : Water.Column;
      Known : Boolean;
   begin
      --  The square's 15 m floor and surrounding 1 m path, real ground.
      for X in 1786 * 4 - 34 .. 1786 * 4 + 33 loop
         for Y in 820 * 4 - 34 .. 820 * 4 + 33 loop
            WB.Ground (X, Y, C, Known);
            Check (Known and then C.N > 0 and then C.S (1).Water = 0
                   and then abs (C.S (1).Floor - 85) <= 6
                   and then Mat (X, Y, C.S (1).Floor - 1) in Blocks.Dirt .. Blocks.Clay, "square");
         end loop;
      end loop;
      Check (Nav.Surface_Z (Start.X, Start.Y) = Start.Z, "village floor");
      Check (South.Centre = (1802.0, 798.0, 21.0) and then South.U = (1.0, 0.0, 0.0)
             and then South.V = (0.0, 1.0, 0.0), "lot moved or turned");
      Check (Turned.U.X > 0.0 and then Turned.U.Y < 0.0 and then abs Dot (Turned.U, Turned.V) < 0.0001,
             "diagonal frame");
      Expect (Confirm (W, South, Nav.Within_M (1802.0, 798.0, 0.1)), Unheld, "held outside worker region");
      WB.Drop (225, 98);
      Expect (Confirm (W, South, Held), Unheld, "target stack dropped");
      Keep (225, 98);
      Expect (Confirm (W, South, Held), Suitable, "target stack reloaded");
      Put_Line ("PASS square, frames and held limits");
   end Ground;

   procedure Changes is
      X : constant := 1802 * 4;
      Y : constant := 798 * 4;
      Z : constant := 21 * 4;
      Other : Site := South;
      C : Water.Column;
      Known : Boolean;
   begin
      Other.Landing.Z := Other.Landing.Z + 0.25;
      Expect (Confirm (W, Other, Held), Moved, "moved landing");
      Other := South;
      Other.Stand.Target.Z := Other.Stand.Target.Z + 0.25;
      Expect (Confirm (W, Other, Held), Moved, "changed water level");

      declare
         A : constant Integer := Integer (South.Stand.Feet.X * 4.0);
         B : constant Integer := Integer (South.Stand.Feet.Y * 4.0);
      begin
         Edit (A, B, Z, Blocks.Plank);
         Expect (Confirm (W, South, Held), No_Cast, "blocked exact stance");
         Keep (A / Chunk_B, B / Chunk_B);
         Expect (Confirm (W, South, Held), No_Cast, "blocked stance after rebuilding edited stack");
         Restore (A, B);
         Check (Survey (W, 1802.0, 798.0, 0, Held) = South, "same survey after repair");
      end;

      Edit (X, Y, Z, Blocks.Plank);
      Expect (Confirm (W, South, Held), Obstruction, "wall on the vacant lot");
      Approach (W, South, Held, There, Back, Result, Built => True);
      Walks (South, South.Landing, South.Stand.Feet, "Standing hut");
      Approach (W, South, Held, There, Back, Result);
      Refused (Obstruction, "second building");
      Restore (X, Y);

      Edit (X, Y, Z + 18, Blocks.Leaves);
      Expect (Confirm (W, South, Held), Obstruction, "branch through the roof");
      Restore (X, Y);
      Edit (X, Y, Z - 1, Blocks.Footpath);
      Expect (Confirm (W, South, Held), Obstruction, "path through the lot");
      Restore (X, Y);

      --  This corner is beyond the axis-aligned footprint.
      Edit (1815 * 4 + 2, 800 * 4, Z, Blocks.Boulder);
      Expect (Confirm (W, Turned, Held), Obstruction, "angled back corner");
      Restore (1815 * 4 + 2, 800 * 4);

      for K in Z .. Z + Grade_B loop
         Edit (X + 12, Y + 12, K, Blocks.Gravel);
      end loop;
      Expect (Confirm (W, South, Held), Steep_Site, "raised corner");
      Restore (X + 12, Y + 12);

      --  Leave the map's lake and the float intact but break its
      --  connection to open water a half metre further south.
      for J in 0 .. 1 loop
         declare
            A : constant Integer := Integer (South.Stand.Target.X * 4.0);
            B : constant Integer := Integer (South.Stand.Target.Y * 4.0) - 2 * J;
         begin
            WB.Ground (A, B, C, Known);
            Check (Known and then C.Flowing and then C.S (1).Water > 0, "source");
            for K in C.S (1).Floor .. C.S (1).Floor + C.S (1).Water - 1 loop
               Edit (A, B, K, Blocks.Air);
            end loop;
            Expect (Confirm (W, South, Held), Thin_Water, "drained column");
            Restore (A, B);
         end;
      end loop;
      Expect (Confirm (W, South, Held), Suitable, "restored site");
      Put_Line ("PASS exact spot, occupied hut, roof, road, turned corner, grade, drained and isolated water");
   end Changes;

   procedure Routes is
      X : constant := 1786 * 4;
      Y : constant := 820 * 4;
      Z : constant Integer := Integer (Start.Z * 4.0);
      Wall_Y : constant := 792 * 4;
      Inlet : constant Site := Survey (W, 1803.0, 798.0, 0, Held);
   begin
      --  The bank is usable but a quarter of a walking cell along
      --  the route carries lake water beside the higher ground.
      Expect (Inlet.Result, Suitable, "inlet");
      Approach (W, Inlet, Held, There, Back, Result);
      Refused (No_Approach, "shallow inlet");
      Village_Access (W, South, South.Landing, Held, There, Back, Result);
      Walks (South, South.Landing, South.Landing, "Already there");
      Village_Access (W, South, Start + (0.0, 0.0, 5.0), Held, There, Back, Result);
      Refused (No_Approach, "snapped worker floor");
      Village_Access (W, South, Start, Held, There, Back, Result, Budget => 1);
      Refused (No_Approach, "small budget");

      for I in X .. X + 1 loop
         for J in Y .. Y + 1 loop
            for K in Z .. Z + Nav.Drop_B - 1 loop
               Edit (I, J, K, Blocks.Gravel);
            end loop;
         end loop;
      end loop;
      Village_Access (W, South, Start + (0.0, 0.0, 1.0), Held, There, Back, Result);
      Refused (No_Return, "one-way ledge");
      Restore (X, Y);

      for I in 1794 * 4 .. 1810 * 4 - 1 loop
         for K in 83 .. 90 loop
            Edit (I, Wall_Y, K, Blocks.Fieldstone);
         end loop;
      end loop;
      Expect (Confirm (W, South, Held), Suitable, "wall beyond the lot");
      Approach (W, South, Held, There, Back, Result);
      Refused (No_Approach, "wall across the walk");
      Edits.Clear;
      for I in 1794 / 8 .. 1810 / 8 loop
         Keep (I, Wall_Y / Chunk_B);
      end loop;

      Check (Water.Simulated_Count = 0, "survey woke water");
      Water.Pour (1802 * 4, 798 * 4, Water.Unit);
      Expect (Confirm (W, South, Held), Wet_Site, "live flood on plot");
      Water.Reset;
      Water.Pour (1801 * 4 + 3, Wall_Y, Water.Unit);
      Expect (Confirm (W, South, Held), Suitable, "flood beyond frontage");
      Approach (W, South, Held, There, Back, Result);
      Refused (No_Approach, "live water on walk");
      Water.Reset;
      Approach (W, South, Held, There, Back, Result);
      Expect (Result, Suitable, "recovered walk");
      Put_Line ("PASS floor, budget, one-way return, obstructed bank, live water over site and walk");
   end Routes;

   procedure Timings is
      Runs : constant := 100;
      T : Time := Clock;
      function Us return String is (Img (Float (To_Duration (Clock - T)) * 1.0E6 / Float (Runs), 1));
   begin
      for K in 1 .. Runs loop
         Check (Survey (W, 1802.0, 798.0, 0, Held) = South, "unstable");
      end loop;
      Put ("Mean microseconds per survey " & Us);
      T := Clock;
      for K in 1 .. Runs loop
         Approach (W, South, Held, There, Back, Result);
         Expect (Result, Suitable, "repeat route");
      end loop;
      Put_Line (", exact confirmation and both local routes " & Us);
   end Timings;

begin
   Castle.Jobs.Worker_Count := 3;
   Castle.Worldgen.Create (1, W, Report => False);
   Water.Set_Ground (WB.Ground'Access);
   Nav.Set_Source (WB.Ground'Access, Mat'Unrestricted_Access, WB.Ground_Version'Access, WB.Changes_Since'Access);
   Expect (Survey (W, -0.1, 798.0, 0, Held).Result, Beyond_Map, "outside");
   Expect (Survey (W, 1.0, 2.0, 3, Held).Result, Beyond_Map, "turned lot outside");
   Expect (Survey (W, 1802.0, 798.0, 0, Held).Result, Unheld, "unloaded centre");
   for SX in 221 .. 227 loop
      for SY in 97 .. 104 loop
         Keep (SX, SY);
      end loop;
   end loop;
   South := Survey (W, 1802.0, 798.0, 0, Held);
   Turned := Survey (W, 1811.0, 800.0, 7, Held);
   Visit (South);
   Visit (Turned);
   Ground;
   Changes;
   Routes;
   Load (1440, 1140, 2);
   Expect (Survey (W, 1440.0, 1140.0, 6, Nav.Within_Stacks (180, 142, 3)).Result, Steep_Site, "mountain lake");
   Load (1231, 1009, 2);
   Expect (Survey (W, 1231.0, 1009.5, 0, Nav.Within_Stacks (153, 126, 3)).Result, Running_Water, "stream only");
   Load (972, 993, 2);
   Expect (Survey (W, 963.5, 994.5, 2, Nav.Within_Stacks (121, 124, 3)).Result, Running_Water, "river only");
   Expect (Survey (W, 1786.0, 820.0, 0, Held).Result, No_Lake, "inland square");
   Put_Line ("PASS steep natural shore, stream and river only, inland");
   Timings;
end Lake_Shore_Check;
