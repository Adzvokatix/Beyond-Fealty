with Ada.Text_IO; use Ada.Text_IO;
with Ada.Real_Time; use Ada.Real_Time;
with Castle.Blocks;
with Castle.Chunks;
with Castle.Fields; use Castle.Fields;
with Castle.Dims; use Castle.Dims;
with Castle.Edits;
with Castle.Fishing_Banks; use Castle.Fishing_Banks;
with Castle.Jobs;
with Castle.Maps; use Castle.Maps;
with Castle.Math; use Castle.Math;
with Castle.Nav;
with Castle.Text; use Castle.Text;
with Castle.Water;
with Castle.World_Blocks;
with Castle.Worldgen;

procedure Fishing_Bank_Check is
   package WB renames Castle.World_Blocks;
   package Nav renames Castle.Nav;
   package Edits renames Castle.Edits;
   package Chunks renames Castle.Chunks;
   package Water renames Castle.Water;
   package Blocks renames Castle.Blocks;

   use type Nav.Outcome;
   W : World;
   Work : Chunks.Stack_Work_Access := new Chunks.Stack_Work;
   Held : constant Nav.Region := Nav.Within_Stacks (154, 128, 9);

   Start : constant Vec3 := (1221.75, 1050.25, 16.25);
   Pair, Angle : Bank;
   Way : Nav.Route;
   Result : Finding;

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

   procedure Edit (X, Y, Z : Integer; M : Blocks.Material) is
   begin
      Edits.Set (X, Y, Z, (M, 0));
      WB.Note_Edit (X, Y);
      WB.Reground (X, Y, Z, Z);
   end Edit;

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

   procedure Visit (Name : String; B : Bank; Region : Nav.Region := Held; Local : Boolean := False) is
      From : Vec3 := Start;
   begin
      Check (B.Result = Ready and then B.Count > 0, Name & " " & Feedback (B.Result));
      Put_Line (Name & B.Count'Image);
      for H in 1 .. B.Count loop
         declare
            P : Spot renames B.Rods (H);
            D : constant Vec3 := P.Target - P.Feet;
            K : constant Cell_Range := Idx (Integer (Float'Floor (P.Target.X)), Integer (Float'Floor (P.Target.Y)));
         begin
            Check (W.Kind (K) in Stream | River and then W.Kind (K) = P.Kind
                   and then W.Down (K) = P.Downstream, "wrong water");
            Check (P.Depth_M >= Min_Depth_M and then P.Head = P.Feet + (0.0, 0.0, Head_M)
                   and then D.Z in -Max_Drop_M .. 0.0 and then D.X ** 2 + D.Y ** 2 in 2.25 .. 4.5,
                   "rod reach");
            if Local then
               From := P.Feet - Normalize ((D.X, D.Y, 0.0)) * Step_Back_M;
               From.Z := Nav.Surface_Z (From.X, From.Y);
            end if;
            Approach (W, From, P, Region, Way, Result);
            Check (Result = Ready and then Way.Result = Nav.Found and then Way.N > 0
                   and then Way.Pts (Way.N).P = P.Feet, "can't reach " & Show (P.Feet) & " " & Result'Image);
            Put_Line ("  " & P.Kind'Image & " " & Show (P.Feet) & " -> " & Show (P.Target)
                      & " depth " & Img (P.Depth_M, 3) & " m downstream" & P.Downstream'Image
                      & " walk " & Img (Nav.Length (Way), 2) & " m");
         end;
      end loop;
      if B.Count = 2 then
         for I in -1 .. 8 loop
            for J in -1 .. 8 loop
               declare
                  A : constant Vec3 := B.Rods (1).Feet + (B.Rods (1).Target - B.Rods (1).Feet) * (Float (I) / 8.0);
                  C : constant Vec3 := B.Rods (2).Feet + (B.Rods (2).Target - B.Rods (2).Feet) * (Float (J) / 8.0);
               begin
                  Check ((A.X - C.X) ** 2 + (A.Y - C.Y) ** 2 >= Separation_M ** 2, "crossed rods");
               end;
            end loop;
         end loop;
      end if;
   end Visit;

   procedure Change_Bank is
      P : constant Spot := Pair.Rods (1);
      X : constant Integer := Integer (P.Feet.X * 4.0);
      Y : constant Integer := Integer (P.Feet.Y * 4.0);
      Z : constant Integer := Integer (P.Feet.Z * 4.0);
      Tx : constant Integer := Integer (P.Target.X * 4.0);
      Ty : constant Integer := Integer (P.Target.Y * 4.0);
      C : Water.Column;
      Known : Boolean;
      Other : Spot := P;

      procedure Expect (Reason : Finding; Why : String) is
         Got : constant Finding := Confirm (W, P, Held);
      begin
         Check (Got = Reason, Why & " expected " & Reason'Image & " got " & Got'Image);
      end Expect;

      procedure Restore is
      begin
         Edits.Clear;
         Keep (X / Chunk_B, Y / Chunk_B);
         Expect (Ready, "original bank");
      end Restore;
   begin
      Check (X = Tx and then Y > Ty and then Y / Chunk_B = Ty / Chunk_B, "expected south cast");
      Other.Target.X := Other.Target.X + 0.25;
      Check (Confirm (W, Other, Held) = Changed, "accepted changed cast");
      Approach (W, Start, P, Held, Way, Result, Budget => 1);
      Check (Result = No_Path and then Way.N = 0, "partial route");
      Approach (W, (Start.X, Start.Y, Start.Z + 8.0), P, Held, Way, Result);
      Check (Result = No_Path and then Way.N = 0, "snapped start height");

      Edit (X, Y, Z - 1, Blocks.Air);
      Expect (Too_Steep, "bank cut");
      Keep (X / Chunk_B, Y / Chunk_B);
      Expect (Too_Steep, "bank cut after stack rebuilt");
      Restore;

      for I in X - 1 .. X loop
         for J in Y - 1 .. Y loop
            for K in Z .. Z + 3 loop
               Edit (I, J, K, Blocks.Gravel);
            end loop;
         end loop;
      end loop;
      Expect (Too_High, "high bank");
      Restore;
      Edit (X, Y + 2, Z, Blocks.Plank);
      Expect (No_Room, "step back onto building");
      Restore;
      Edit (X, Y - 4, Z + 5, Blocks.Log);
      Expect (No_Room, "trunk across the rod");
      Restore;
      Edit (Tx, Ty, Z + 9, Blocks.Leaves);
      Expect (No_Room, "low branch over float");
      Restore;
      WB.Ground (Tx, Ty, C, Known);
      Check (Known and then C.N > 0 and then C.S (1).Water > 0, "stream bed");
      for K in C.S (1).Floor .. C.S (1).Floor + C.S (1).Water - 1 loop
         Edit (Tx, Ty, K, Blocks.Air);
      end loop;
      Expect (Too_Shallow, "drained source");
      Restore;

      --  A shorter cast is possible when the far side drains.
      --  A branch above that dry column still catches the tip.
      declare
         S : constant Spot := Survey (W, 1231.0, 1003.0, Held).Rods (1);
         A : constant Integer := Integer (S.Target.X * 4.0);
         B : constant Integer := Integer (S.Target.Y * 4.0);
         Short : Bank;
      begin
         WB.Ground (A, B, C, Known);
         Check (Known and then C.N > 0 and then C.S (1).Water > 0, "far edge");
         for K in C.S (1).Floor .. C.S (1).Floor + C.S (1).Water - 1 loop
            Edit (A, B, K, Blocks.Air);
         end loop;
         Short := Survey (W, 1231.0, 1003.0, Held);
         Visit ("Short", Short);
         Check (Short.Rods (1).Feet = S.Feet and then Short.Rods (1).Target.Y = S.Feet.Y - 1.5,
                "short cast");
         Edit (A, B, Integer (S.Feet.Z * 4.0) + 4, Blocks.Leaves);
         Check (Confirm (W, Short.Rods (1), Held) = No_Room, "blocked beyond the float");
         Restore;
      end;
      --  A live surface can differ from both the blocks and the metre map.
      Water.Pour (Tx, Ty, Water.Unit / 2);
      Expect (Changed, "water moved");
      Water.Pour (X, Y, Water.Unit);
      Expect (No_Room, "wet feet");
      Water.Reset;
      Expect (Ready, "dry bank again");
      Put_Line ("PASS exact stance, step, sweep, height, depth, live water and bank cut");
   end Change_Bank;

   procedure Raise_Bank is
      B : Bank;
   begin
      --  Raise the entire reachable north lip, without changing the
      --  metre map or the source in the channel. No lower substitute.
      for I in 1228 * 4 .. 1235 * 4 - 1 loop
         for J in 1002 * 4 .. 1004 * 4 + 1 loop
            for K in 66 .. 71 loop
               Edit (I, J, K, Blocks.Gravel);
            end loop;
         end loop;
      end loop;
      B := Survey (W, 1231.0, 1005.0, Held);
      Check (B.Count = 0 and then B.Result = Too_High, "raised bank " & B.Result'Image);
      Put_Line ("PASS " & Feedback (B.Result));
      Edits.Clear;
      Nav.Forget;
      for SX in reverse 153 .. 154 loop
         WB.Drop (SX, 125);
         Keep (SX, 125);
      end loop;
      Check (Survey (W, 1231.0, 1004.0, Held) = Pair, "pair changed on restart");
   end Raise_Bank;

   procedure Isolate is
      P : constant Spot := Angle.Rods (1);
      SX : constant Integer := Integer (P.Feet.X * 4.0) / Chunk_B;
      SY : constant Integer := Integer (P.Feet.Y * 4.0) / Chunk_B;
      Only_Feet : constant Nav.Region := Nav.Within_M (P.Feet.X, P.Feet.Y, 0.05);
   begin
      Check (P.Feet.X < P.Target.X and then P.Feet.Y > P.Target.Y, "expected diagonal cast");
      Check (Confirm (W, P, Only_Feet) = Unknown, "cast outside allowed region");
      WB.Drop (SX, SY - 1);
      Check (Confirm (W, P, Held) = Unknown, "cast into an unloaded stack");
      Keep (SX, SY - 1);
      Check (Confirm (W, P, Held) = Ready, "cast after reloading");
      Edit (Integer (P.Feet.X * 4.0) + 2, Integer (P.Feet.Y * 4.0),
            Integer (P.Feet.Z * 4.0) + 6, Blocks.Leaves);
      Check (Confirm (W, P, Held) = No_Room, "cut a diagonal corner");
      Edits.Clear;
      Keep (SX, SY);
      Check (Survey (W, 1220.0, 999.0, Held) = Angle, "repeated angled probe");

      --  Wall off the entire held corridor to the square. A good
      --  cast can be cut off from the worker without touching it.
      for I in 152 * Chunk_B .. 155 * Chunk_B - 1 loop
         for K in 64 .. 79 loop
            Edit (I, 1036 * 4, K, Blocks.Fieldstone);
         end loop;
      end loop;
      Check (Survey (W, 1231.0, 1004.0, Held) = Pair, "distant edit changed the bank");
      Approach (W, Start, Pair.Rods (1), Held, Way, Result);
      Check (Result = No_Path and then Way.N = 0, "crossed a sealed wall");
      Edits.Clear;
      for I in 152 .. 154 loop
         Keep (I, 129);
      end loop;
      Approach (W, Start, Pair.Rods (1), Held, Way, Result);
      Check (Result = Ready, "inaccessible after reopening");
      Put_Line ("PASS region, unloaded target, diagonal clearance and blocked route");
   end Isolate;

   procedure Timings is
      Runs : constant := 500;
      Began : Time := Clock;
      function Elapsed return String is
        (Img (Float (To_Duration (Clock - Began)) * (1_000_000.0 / Float (Runs)), 2));
   begin
      for I in 1 .. Runs loop
         Check (Survey (W, 1231.0, 1004.0, Held) = Pair, "unstable pair");
      end loop;
      Put ("Average us per probe " & Elapsed & " pair");
      Began := Clock;
      for I in 1 .. Runs loop
         Check (Confirm (W, Pair.Rods (1), Held) = Ready, "unstable confirmation");
      end loop;
      Put (", " & Elapsed & " exact");
      Began := Clock;
      for I in 1 .. Runs loop
         Check (Survey (W, Start.X, Start.Y, Held).Result = No_Water, "dry square");
      end loop;
      Put_Line (", " & Elapsed & " inland");
   end Timings;

   Lake_Area : constant Nav.Region := Nav.Within_Stacks (178, 138, 3);
   River_Area : constant Nav.Region := Nav.Within_Stacks (121, 124, 3);
   River_Bank : Bank;
begin
   Castle.Jobs.Worker_Count := 3;
   Castle.Worldgen.Create (1, W, Report => False);
   Water.Set_Ground (WB.Ground'Access);
   Nav.Set_Source (WB.Ground'Access, Mat'Unrestricted_Access, WB.Ground_Version'Access, WB.Changes_Since'Access);
   Check (Survey (W, -0.1, 0.0, Held).Result = Off_Map and then
          Survey (W, Float (Size_M), 0.0, Held).Result = Off_Map and then
          Survey (W, 1231.0, 1004.0, Held).Result = Unknown, "edge or unloaded bank");
   Load (1222, 1050);
   Load (1228, 1030);
   Load (1231, 1003);
   Pair := Survey (W, 1231.0, 1004.0, Held);
   Check (Pair.Count = 2, "no pair on the straight");
   Visit ("Straight", Pair);
   Angle := Survey (W, 1220.0, 999.0, Held);
   Visit ("Downstream bend", Angle);
   Visit ("Upstream", Survey (W, 1236.0, 1002.0, Held));
   Visit ("From the water", Survey (W, 1231.0, 1001.0, Held));
   Check (Water.Simulated_Count = 0, "probe woke resting water");
   Change_Bank;
   Raise_Bank;
   Isolate;
   Load (972, 993);
   River_Bank := Survey (W, 972.0, 993.0, River_Area);
   Check (River_Bank.Rods (1).Kind = River, "no river");
   Visit ("River", River_Bank, River_Area, Local => True);
   Load (1424, 1106);
   Check (W.Kind (Idx (1424, 1106)) = Shore and then W.Kind (Idx (1419, 1109)) = Lake
          and then Survey (W, 1424.0, 1106.0, Lake_Area).Result = Wrong_Water
          and then Survey (W, 1419.0, 1109.0, Lake_Area).Result = Wrong_Water, "lake or lake shore");
   Put_Line ("PASS " & Feedback (Wrong_Water));
   Timings;
   Chunks.Free (Work);
end Fishing_Bank_Check;
