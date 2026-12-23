with Ada.Text_IO; use Ada.Text_IO;
with Castle.Blocks;
with Castle.Chunks;
with Castle.Edits;
with Castle.Fishing_Grounds; use Castle.Fishing_Grounds;
with Castle.Fishing_Banks; use Castle.Fishing_Banks;
with Castle.Jobs;
with Castle.Maps; use Castle.Maps;
with Castle.Math; use Castle.Math;
with Castle.Nav;
with Castle.Water;
with Castle.World_Blocks;
with Castle.Worldgen;

procedure Fishing_Ground_Check is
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
   Pair : Bank;
   List : Grounds;
   D : Decision;
   Id : Natural;
   X : constant := 1231.125;
   Y : constant := 1004.125;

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

   procedure Decline (A, B : Float; Expected : Outcome; Budget : Positive := 12_000) is
      Before : constant Grounds := List;
   begin
      Mark (List, W, A, B, Start, Held, Id, D, Budget);
      Check (Id = 0 and then List = Before and then D.Result = Expected, "failed mark " & Feedback (D));
      Put_Line ("PASS " & Feedback (D));
   end Decline;

   procedure Access_To_One is
      Stop : Vec3;
      function Closed (Cx, Cy : Integer) return Boolean is
        (Cx = Integer (Float'Floor (Stop.X * 2.0)) and then Cy = Integer (Float'Floor (Stop.Y * 2.0)));
   begin
      --  A closed walking cell leaves the physical bank unchanged.
      --  The nearest substitute reached by a plan cannot take its place.
      for Blocked in Rod_Id loop
         Stop := Pair.Rods (Blocked).Feet;
         Nav.Set_Shut (Closed'Unrestricted_Access);
         Nav.Forget;
         Mark (List, W, X, Y, Start, Held, Id, D);
         Check (D.Result = Granted and then Id = 1 and then List (1).Count = 1
                and then List (1).Rods (1) = Pair.Rods (3 - Blocked) and then Valid (List),
                "single accessible rod " & Feedback (D));
         Check (Check_Access (List, 1, 2, W, Start, Held).Result = Unmarked, "invented second rod");
         Nav.Set_Shut (null);
         Nav.Forget;
         Decline (X, Y, Overlap);
         Withdraw (List, 1);
      end loop;
      Put_Line ("PASS either rod alone and no partial reservations");
   end Access_To_One;

   procedure One_Way is
      Ledge : constant Vec3 := (1228.25, 1019.25, 17.25);
      Path : Nav.Route;
      Status : Finding;
   begin
      --  Level a patch around one raised walking cell. A 75 cm
      --  step can be descended but is too high to climb back up.
      for I in 1227 * 4 .. 1230 * 4 - 1 loop
         for J in 1018 * 4 .. 1021 * 4 - 1 loop
            declare
               Top : constant Integer :=
                 (if I in 1228 * 4 .. 1228 * 4 + 1 and then J in 1019 * 4 .. 1019 * 4 + 1 then 69 else 66);
            begin
               for K in 64 .. 77 loop
                  Edit (I, J, K, (if K < Top then Blocks.Dirt else Blocks.Air));
               end loop;
            end;
         end loop;
      end loop;
      for P of Pair.Rods loop
         Approach (W, Ledge, P, Held, Path, Status);
         Check (Status = Ready and then Path.Result = Nav.Found, "one-way walk out " & Status'Image);
      end loop;
      Mark (List, W, X, Y, Ledge, Held, Id, D);
      Check (D.Result = No_Return and then Id = 0 and then List = Grounds'(others => <>),
             "one-way permission " & Feedback (D));
      Put_Line ("PASS " & Feedback (D));
      Mark (List, W, X, Y, Start, Held, Id, D);
      Check (D.Result = Granted and then Check_Access (List, 1, 1, W, Ledge, Held).Result = No_Return,
             "missed return on access check");
      Withdraw (List, 1);
      Edits.Clear;
      Keep (153, 127);
   end One_Way;

   procedure Round_Trip is
      type Row is record
         Slot : Ground_Id;
         Value : Ground;
      end record;
      Rows : array (1 .. 2) of Row;
      Saved : Grounds;
      P : Spot;
   begin
      Mark (List, W, X, Y, Start, Held, Id, D);
      Check (Id = 1 and then D.Result = Granted and then List (1) = (X, Y, 2, Pair.Rods), "original anchor");
      Decline (1232.0, 1004.0, Overlap);
      Mark (List, W, 1236.0, 1002.0, Start, Held, Id, D);
      Check (Id = 2 and then D.Result = Granted, "upstream " & Feedback (D));
      Mark (List, W, 1220.0, 999.0, Start, Held, Id, D);
      Check (Id = 3 and then D.Result = Granted, "downstream " & Feedback (D));
      Withdraw (List, 2);
      Saved := List;
      Rows := [(3, List (3)), (1, List (1))];
      Check (Valid (Saved) and then Check_Access (List, 2, 1, W, Start, Held).Result = Unmarked,
             "withdrawal left a permission");

      --  Damage one stance. An alternative cast nearby must not
      --  move that permission, now or after restoring the records.
      P := Pair.Rods (1);
      Edit (Integer (P.Feet.X * 4.0), Integer (P.Feet.Y * 4.0),
            Integer (P.Feet.Z * 4.0) - 1, Blocks.Air);
      Check (Survey (W, X, Y, Held).Result = Ready, "no alternate casting spot");
      D := Check_Access (List, 1, 1, W, Start, Held);
      Check (D = (Refused, Too_Steep) and then List = Saved, "changed damaged mark");
      Check (Check_Access (List, 1, 2, W, Start, Held).Result = Granted, "lost other rod");

      Nav.Forget;
      for I in 151 .. 154 loop
         for J in 124 .. 132 loop
            WB.Drop (I, J);
         end loop;
      end loop;
      List := (others => <>);
      for R of Rows loop
         List (R.Slot) := R.Value;
      end loop;
      Check (List = Saved and then Valid (List), "restored IDs changed");
      D := Check_Access (List, 1, 1, W, Start, Held);
      Check (D = (Refused, Unknown), "permission without held terrain");
      Load (1231, 1003);
      Load (1228, 1030);
      Load (1222, 1050);
      D := Check_Access (List, 1, 1, W, Start, Held);
      Check (D = (Refused, Too_Steep) and then List = Saved, "moved restored mark");
      Edits.Clear;
      Keep (153, 125);
      Check (Check_Access (List, 1, 1, W, Start, Held).Result = Granted, "bank not restored");
      Mark (List, W, 1236.0, 1002.0, Start, Held, Id, D);
      Check (Id = 2 and then D.Result = Granted and then List (3) = Saved (3) and then Valid (List),
             "unstable slots");
      Put_Line ("PASS stable IDs 1 and 3 through reverse load, exact cut and repair, reuse of slot 2");
   end Round_Trip;

   procedure Integrity is
      Broken : Grounds := List;
   begin
      Broken (1).X := Float'Last;
      Check (not Valid (Broken), "bad anchor");
      Broken := List;
      Broken (1).Y := Y + 10.0;
      Check (not Valid (Broken), "remote anchor");
      Broken := List;
      Broken (1).Rods (1).Depth_M := 0.0;
      Check (not Valid (Broken), "dry cast");
      Broken := List;
      Broken (1).Rods (1).Target.Y := Broken (1).Rods (1).Target.Y + 0.1;
      Check (not Valid (Broken), "bad cast");
      Broken := List;
      Broken (1).Rods (1).Kind := Lake;
      Check (not Valid (Broken), "lake permission");
      Broken := List;
      Broken (1).Rods (1).Head.Z := 0.0;
      Check (not Valid (Broken), "bad height");
      Broken := List;
      Broken (1).Rods (2) := Broken (1).Rods (1);
      Check (not Valid (Broken), "crossed rods in one ground");
      Broken := List;
      Broken (4) := Broken (1);
      Check (not Valid (Broken), "crossed rods across grounds");
      declare
         Opposite : Spot := Pair.Rods (1);
      begin
         Opposite.Target.Y := Opposite.Feet.Y + 2.0;
         Check (not Apart (Opposite, Pair.Rods (2))
                and then Apart (Opposite, Pair.Rods (2), Same_Bank => False),
                "independent banks required to face the same way");
      end;
      Broken := List;
      Broken (1).Count := 1;
      Check (not Valid (Broken), "stale second rod");
      --  Fill the table with structurally valid, separated records.
      for I in Ground_Id loop
         declare
            Shift : constant Float := Float (I * 10);
         begin
            Broken (I) := List (1);
            Broken (I).X := X + Shift;
            for P of Broken (I).Rods loop
               P.Feet.X := P.Feet.X + Shift;
               P.Head.X := P.Head.X + Shift;
               P.Target.X := P.Target.X + Shift;
            end loop;
         end;
      end loop;
      Check (Valid (Broken), "full table");
      List := Broken;
      Decline (X, Y, Full);
   end Integrity;
begin
   Castle.Jobs.Worker_Count := 3;
   Castle.Worldgen.Create (1, W, Report => False);
   Water.Set_Ground (WB.Ground'Access);
   Nav.Set_Source (WB.Ground'Access, Mat'Unrestricted_Access, WB.Ground_Version'Access, WB.Changes_Since'Access);
   Check (Valid (List), "initial table");
   Decline (X, Y, Refused);
   Load (1222, 1050);
   Load (1228, 1030);
   Load (1231, 1003);
   Pair := Survey (W, X, Y, Held);
   Check (Pair.Count = 2, "missing test pair");
   Decline (Start.X, Start.Y, Refused);
   Decline (X, Y, Refused, Budget => 1);
   Access_To_One;
   One_Way;
   Round_Trip;
   Integrity;
   Chunks.Free (Work);
   Put_Line ("PASS fishing grounds");
end Fishing_Ground_Check;
