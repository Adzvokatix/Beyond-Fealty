with Ada.Command_Line;
with Ada.Real_Time; use Ada.Real_Time;
with Ada.Text_IO; use Ada.Text_IO;
with Castle.Blocks; use Castle.Blocks;
with Castle.Chunks;
with Castle.Deer_Habitat; use Castle.Deer_Habitat;
with Castle.Dims; use Castle.Dims;
with Castle.Fields; use Castle.Fields;
with Castle.Flora;
with Castle.Geology;
with Castle.Hash; use Castle.Hash;
with Castle.Jobs;
with Castle.Maps; use Castle.Maps;
with Castle.Math; use Castle.Math;
with Castle.Text; use Castle.Text;
with Castle.Worldgen;

procedure Habitat_Check is
   use type U64;
   W : World;
   Sites, Again : Range_Map;
   Seed : constant U64 := (if Ada.Command_Line.Argument_Count = 0 then 1
                           else U64'Value (Ada.Command_Line.Argument (1)));
   Count, Valleys, Near_70, Near_80, Near_90, Empty, Moving : Natural := 0;
   Sampled, Boundary, Grazing_Count : Natural := 0;
   Work : Castle.Chunks.Stack_Work_Access;
   Start : Time;
   Digest : U64 := 0;

   procedure Check (Ok : Boolean; Reason : String) is
   begin
      if not Ok then
         raise Program_Error with Reason;
      end if;
   end Check;
   function Dist (A, B : Vec3) return Float is
     ((A.X - B.X) ** 2 + (A.Y - B.Y) ** 2);

   function Nearby (P : Vec3; Range_M : Float) return Natural is
      N : Natural := 0;
   begin
      for S of Sites loop
         if S.Present and then Dist (P, S.Centre) <= Range_M ** 2 then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Nearby;

   procedure Footing (P : Vec3) is
      X : constant Integer := Integer (P.X * 4.0);
      Y : constant Integer := Integer (P.Y * 4.0);
      K : constant Cell_Range := Idx (X / 4, Y / 4);
   begin
      Check (X in 1 .. Size_B - 1 and then Y in 1 .. Size_B - 1 and then
             X mod 2 = 1 and then Y mod 2 = 1, "bad cell");
      Check (W.Height (K) - W.Water_Table (K) >= 0.5, "flooded meadow");
      for I in X - 1 .. X loop
         for J in Y - 1 .. Y loop
            declare
               C : constant Castle.Geology.Column := Castle.Geology.Prepare_Column (W, I, J);
            begin
               Check (P.Z = Float (C.Solid) * 0.25 and then C.Kind = Dry and then C.Water_Top <= C.Solid
                      and then C.Slope <= 0.32 and then Castle.Geology.Top_Material (W, C, I, J) = Grass,
                      "ungrounded deer");
            end;
         end loop;
      end loop;
   end Footing;

   --  Independently generate a 14.5 m patch of the real voxel world
   --  for every family and flood from the common centre.
   --  Neither the survey nor this test opens any streamed stacks.
   procedure Check_Patch (S : Site) is
      R : constant := 14;
      subtype Cell is Natural range 0 .. 2 * R;
      type Location is record
         I, J : Cell;
      end record;
      X0 : constant Natural := Integer (S.Centre.X * 4.0) - 1 - R * 2;
      Y0 : constant Natural := Integer (S.Centre.Y * 4.0) - 1 - R * 2;
      Floor : array (Cell, Cell) of Integer := [others => [others => 0]];
      Level : array (Cell, Cell) of Boolean := [others => [others => False]];
      Found : array (Cell, Cell) of Boolean := [others => [others => False]];
      Queue : array (1 .. (2 * R + 1) ** 2) of Location;
      Head, Tail : Natural := 0;

      function Ground (X, Y : Natural; Flat : out Boolean) return Natural is
         Lo : Natural := Height_B;
         Hi : Natural := 0;
      begin
         Flat := False;
         for I in X .. X + 1 loop
            for J in Y .. Y + 1 loop
               declare
                  Z : constant Integer := Castle.Geology.Prepare_Column (W, I, J).Solid;
                  A : constant Integer := I mod Chunk_B;
                  B : constant Integer := J mod Chunk_B;
               begin
                  if Z + 8 >= Height_B or else Work.G (A, B, Z - 1).Mat /= Grass or else
                    (for some H in Z .. Z + 8 =>
                       Work.G (A, B, H).Mat not in Air | Tall_Grass | Wild_Grain | Wild_Vegetables)
                  then
                     return 0;
                  end if;
                  Lo := Integer'Min (Lo, Z);
                  Hi := Integer'Max (Hi, Z);
               end;
            end loop;
         end loop;
         Flat := Hi = Lo;
         return (if Hi - Lo <= 1 then Hi else 0);
      end Ground;

      procedure Reach (I, J, From : Integer) is
      begin
         if I in Cell and then J in Cell and then not Found (I, J)
           and then Floor (I, J) > 0 and then abs (Floor (I, J) - From) <= 1
         then
            Tail := Tail + 1;
            Queue (Tail) := (I, J);
            Found (I, J) := True;
         end if;
      end Reach;

      function Column (V : Float; Base : Natural) return Cell is
        ((Integer (V * 4.0) - Base - 1) / 2);

      function Can_Leave (P : Vec3) return Boolean is
         I : constant Cell := Column (P.X, X0);
         J : constant Cell := Column (P.Y, Y0);
      begin
         return (for some K in 1 .. Tail =>
                   (I - Queue (K).I) ** 2 + (J - Queue (K).J) ** 2 >= 12 ** 2);
      end Can_Leave;
   begin
      Sampled := Sampled + 1;
      for Cx in X0 / Chunk_B .. (X0 + 4 * R + 1) / Chunk_B loop
         for Cy in Y0 / Chunk_B .. (Y0 + 4 * R + 1) / Chunk_B loop
            Castle.Chunks.Generate (W, Cx, Cy, Work.all);
            for I in Cell loop
               for J in Cell loop
                  if (X0 + 2 * I) / Chunk_B = Cx and then (Y0 + 2 * J) / Chunk_B = Cy then
                     Floor (I, J) := Ground (X0 + 2 * I, Y0 + 2 * J, Level (I, J));
                  end if;
               end loop;
            end loop;
         end loop;
      end loop;
      Check (Level (R, R) and then Floor (R, R) = Integer (S.Centre.Z * 4.0), "blocked centre");
      Reach (R, R, Floor (R, R));
      while Head < Tail loop
         Head := Head + 1;
         declare
            P : constant Location := Queue (Head);
            Z : constant Natural := Floor (P.I, P.J);
         begin
            Reach (P.I + 1, P.J, Z);
            Reach (P.I - 1, P.J, Z);
            Reach (P.I, P.J + 1, Z);
            Reach (P.I, P.J - 1, Z);
         end;
      end loop;
      Check (Can_Leave (S.Centre), "isolated centre");
      for M in Member_Id loop
         declare
            P : constant Vec3 := S.Feet (M);
            Q : constant Vec3 := S.Graze (M);
         begin
            Check (Can_Leave (P) and then Can_Leave (Q), "no six metre exit");
            for I in Column (Float'Min (P.X, Q.X), X0) .. Column (Float'Max (P.X, Q.X), X0) loop
               for J in Column (Float'Min (P.Y, Q.Y), Y0) .. Column (Float'Max (P.Y, Q.Y), Y0) loop
                  Check (Found (I, J) and then Level (I, J) and then Floor (I, J) = Integer (P.Z * 4.0),
                         "blocked or isolated deer");
               end loop;
            end loop;
         end;
      end loop;
   end Check_Patch;

   procedure Record_Point (P : Vec3) is
   begin
      Digest := Hash_3 (Digest, Integer (4.0 * P.X), Integer (4.0 * P.Y), Integer (4.0 * P.Z));
   end Record_Point;
begin
   Check (At_Point (-5.0, -1.0) = 1 and then At_Point (64.0, 0.0) = 2
          and then At_Point (0.0, 64.0) = Sites_Across + 1
          and then At_Point (Float'Last, Float'Last) = Max_Sites
          and then At_Point (Float'First, Float (Size_M)) = Max_Sites - Sites_Across + 1,
          "sector clamping or stride");
   Castle.Jobs.Worker_Count := 3;
   Castle.Worldgen.Create (Seed, W, Report => False);
   Start := Clock;
   Survey (W, Sites);
   Put_Line ("Seed" & Seed'Image & " survey " & Img (Float (To_Duration (Clock - Start)) * 1_000.0, 1) & " ms");
   Work := new Castle.Chunks.Stack_Work;
   for Id in Sites'Range loop
      declare
         S : Site renames Sites (Id);
      begin
         if S.Present then
            Count := Count + 1;
            Footing (S.Centre);
            for Other in Id + 1 .. Max_Sites loop
               if Sites (Other).Present then
                  Check (S.Seed /= Sites (Other).Seed and then
                         Dist (S.Centre, Sites (Other).Centre) >= Separation_M ** 2,
                         "overlapping families");
               end if;
            end loop;
            Digest := Mix (Digest xor S.Seed);
            Record_Point (S.Centre);
            for M in Member_Id loop
               Footing (S.Feet (M));
               Footing (S.Graze (M));
               Check (Dist (S.Centre, S.Feet (M)) in 3.0 ** 2 .. 7.0 ** 2
                      and then S.Feet (M).Z = S.Graze (M).Z and then
                      (S.Feet (M) = S.Graze (M) or else Dist (S.Feet (M), S.Graze (M)) in 1.0 .. 4.0),
                      "invalid grazing distance or height");
               for A in 0 .. 4 loop
                  declare
                     Q : constant Vec3 := S.Feet (M) + (S.Graze (M) - S.Feet (M)) * (Float (A) * 0.25);
                  begin
                     Check ((for some P of S.Feet => Dist (P, Q) >= 6.0 ** 2), "short walk off");
                  end;
               end loop;
               for N in M + 1 .. Initial_Size loop
                  Check (Dist (S.Feet (M), S.Feet (N)) >= 2.5 ** 2, "crowded family");
                  for A in 0 .. 4 loop
                     for B in 0 .. 4 loop
                        Check (Dist (S.Feet (M) + (S.Graze (M) - S.Feet (M)) * (Float (A) * 0.25),
                                     S.Feet (N) + (S.Graze (N) - S.Feet (N)) * (Float (B) * 0.25))
                               >= 1.75 ** 2, "crossing grazers");
                     end loop;
                  end loop;
               end loop;
               Record_Point (S.Feet (M));
               Record_Point (S.Graze (M));
               Moving := Moving + Boolean'Pos (S.Feet (M) /= S.Graze (M));
            end loop;
            if Dist ((1222.0, 1050.0, 0.0), S.Centre) <= 90.0 ** 2 then
               Put_Line ("  Site" & Id'Image & " near (1222,1050) at " & Img (S.Centre.X, 2) & ", "
                         & Img (S.Centre.Y, 2) & ", " & Img (S.Centre.Z, 2));
            end if;
            Check (At_Point (S.Centre.X, S.Centre.Y) = Id, "wrong sector");
            if S.Centre.X < 64.0 or else S.Centre.Y < 64.0
              or else S.Centre.X > Float (Size_M - 64) or else S.Centre.Y > Float (Size_M - 64)
            then
               Boundary := Boundary + 1;
            end if;
            Check_Patch (S);
            if (for some M in Member_Id => S.Graze (M) /= S.Feet (M)) then
               Grazing_Count := Grazing_Count + 1;
            end if;
         else
            Check (S = Site'(others => <>), "stale empty site");
         end if;
      end;
   end loop;
   for I in 3 .. 60 loop
      for J in 3 .. 60 loop
         declare
            X : constant Float := Float (32 * I + 16);
            Y : constant Float := Float (32 * J + 16);
            K : constant Cell_Range := Idx (Integer (X), Integer (Y));
            P : constant Vec3 := (X, Y, 0.0);
         begin
            if W.Kind (K) = Dry and then W.Height (K) < 30.0 and then W.Slope (K) <= 0.15
              and then W.Moisture (K) > 0.1 and then W.Dist_Water (K) > 8.0
              and then W.Height (K) - W.Water_Table (K) >= 0.5
              and then Castle.Flora.Forest_Density (W, X, Y) < 0.5
            then
               Valleys := Valleys + 1;
               Near_70 := Near_70 + Nearby (P, 70.0);
               Near_80 := Near_80 + Nearby (P, 80.0);
               Near_90 := Near_90 + Nearby (P, 90.0);
               Empty := Empty + Boolean'Pos (Nearby (P, 90.0) = 0);
            end if;
         end;
      end loop;
   end loop;
   Put_Line ("Families" & Count'Image & ", grazing" & Moving'Image & ", hash" & Digest'Image
             & ", valley samples" & Valleys'Image & ", empty" & Empty'Image);
   Check (Valleys > 0, "no suitable valley samples");
   Put_Line ("Mean within 70/80/90 m " & Img (Float (Near_70) / Float (Valleys), 2) & " / "
             & Img (Float (Near_80) / Float (Valleys), 2) & " / " & Img (Float (Near_90) / Float (Valleys), 2));
   Castle.Chunks.Free (Work);
   Survey (W, Again);
   for Id in reverse Sites'Range loop
      Check (Sites (Id) = Again (Id), "survey changed");
   end loop;
   Check (Count in 60 .. 400 and then Boundary > 0 and then Sampled = Count, "population distribution");
   Check (Moving > Count * 3 and then Grazing_Count > Count * 9 / 10, "insufficient grazing space");
   Check (Near_70 * 10 > 7 * Valleys and then Near_90 * 10 < 28 * Valleys and then Empty * 4 < Valleys,
          "sparse or crowded valleys");
   if Seed = 1 then
      Check (Nearby ((1222.0, 1050.0, 0.0), 90.0) > 0, "no local deer");
   end if;
   Put_Line ("PASS generated ground and exits at" & Sampled'Image & " sites including" & Boundary'Image & " near edges");
end Habitat_Check;
