with Castle.Buildings;
with Castle.Piles.Put;

separate (Serf_Check)
procedure Check_Piles is
   package P renames Castle.Piles;
   package CF renames Castle.Figures;
   use type P.Goods;
   Origin : constant Vec3 := (1213.76, 1021.75, 16.25);
   Cases : Natural := 0;
   Counted, Within, Sound, Budget : Boolean := True;
   Eps : constant := 0.0005;
   type Extent is record
      X0, Y0, Bottom : Float := Float'Last;
      X1, Y1, Top : Float := Float'First;
   end record;

   procedure Inspect (Bed : P.Bed; Kind : P.Goods; Amount : Natural) is
      X : constant Vec3 := (Cos (Bed.Turn), Sin (Bed.Turn), 0.0);
      Y : constant Vec3 := (-X.Y, X.X, 0.0);
      Bundle : constant Positive := (if Kind = P.Sheaves then 6 else 1);
      Total : constant Natural := (Amount + Bundle - 1) / Bundle;
      Per_Item : constant Positive := (if Kind = P.Sheaves then 10 else 1);
      Seen : array (1 .. Total) of Extent;
      procedure Include (A : in out Extent; Pt : Vec3) is
         U : constant Float := Dot (Pt, X);
         V : constant Float := Dot (Pt, Y);
      begin
         A.X0 := Float'Min (A.X0, U);
         A.X1 := Float'Max (A.X1, U);
         A.Y0 := Float'Min (A.Y0, V);
         A.Y1 := Float'Max (A.Y1, V);
         A.Bottom := Float'Min (A.Bottom, Pt.Z);
         A.Top := Float'Max (A.Top, Pt.Z);
      end Include;
   begin
      CF.Begin_Frame;
      P.Put (Bed, Kind, Amount, Bundle);
      Cases := Cases + 1;
      if CF.Bone_Count /= Total or else CF.Box_Count /= Total * Per_Item then
         Counted := False;
         return;
      end if;
      Budget := Budget and then CF.Figure_Count <= (if Kind = P.Sheaves then 10 else 8);
      for K in 0 .. CF.Box_Count - 1 loop
         declare
            B : CF.GPU_Box renames CF.Boxes (K);
            J : constant Positive := Natural (B.Bone_Index) + 1;
            F : CF.GPU_Bone renames CF.Bones (J - 1);
            O : constant Vec3 := (Float (F.Ox), Float (F.Oy), Float (F.Oz));
            U : constant Vec3 := (Float (F.Xx), Float (F.Xy), Float (F.Xz));
            V : constant Vec3 := (Float (F.Yx), Float (F.Yy), Float (F.Yz));
            W : constant Vec3 := (Float (F.Zx), Float (F.Zy), Float (F.Zz));
            Lo : constant Vec3 := O - Bed.Centre + (U * Float (B.Lx) + V * Float (B.Ly) + W * Float (B.Lz)) * Px;
         begin
            Counted := Counted and then J = K / Per_Item + 1;
            --  In the lot's own axes these boxes are all square on,
            --  even a rolled sheaf and a crosswise log.
            Include (Seen (J), Lo);
            Include (Seen (J), Lo + (U * Float (B.Sx) + V * Float (B.Sy) + W * Float (B.Sz)) * Px);
         end;
      end loop;
      for J in Seen'Range loop
         declare
            A : Extent renames Seen (J);
            Was_Fine : constant Boolean := Within and Sound;
            Resting : Boolean := abs A.Bottom < Eps;
         begin
            Within := Within and then A.X0 >= -Bed.Length / 2.0 - Eps and then A.X1 <= Bed.Length / 2.0 + Eps
              and then A.Y0 >= -Bed.Width / 2.0 - Eps and then A.Y1 <= Bed.Width / 2.0 + Eps
              and then A.Top <= (if Bed.Sheltered then 2.0 else 1.21);
            for T in 1 .. J - 1 loop
               declare
                  B : Extent renames Seen (T);
               begin
                  if A.X1 > B.X0 + Eps and then B.X1 > A.X0 + Eps
                    and then A.Y1 > B.Y0 + Eps and then B.Y1 > A.Y0 + Eps
                  then
                     Sound := Sound and then A.Bottom >= B.Top - Eps;
                     Resting := Resting or else abs (A.Bottom - B.Top) < Eps;
                  end if;
               end;
            end loop;
            Sound := Sound and Resting;
            if Kind = P.Stones and then J = Total then
               Within := Within and then abs (P.Stone_Height (Amount) - A.Top) < Eps;
            end if;
            if Was_Fine and then not (Within and Sound) then
               Put_Line ("  first misplaced " & Kind'Image & J'Image & " in " & Bed'Image & ", bounds " & A'Image);
            end if;
            if Kind = P.Sheaves and then J = Total then
               declare
                  Full : constant Float := 0.25 * Float'Min (1.0, Bed.Width / (if Bed.Sheltered then 1.16 else 0.87));
                  Fraction : constant Float := Float ((Amount - 1) mod 6 + 1) / 6.0;
               begin
                  Counted := Counted and then abs (((A.Top - A.Bottom) / Full) ** 2 - Fraction) < Eps;
               end;
            end if;
         end;
      end loop;
   end Inspect;

   --  A pickup may straddle the last two ties. A smaller order can
   --  instead leave part of the tie directly below the worker's hands.
   procedure Check_Ties is
      Samples : Natural := 0;
      Worst, Gap : Float := 0.0;
   begin
      for Layout in 0 .. 3 loop
         declare
            B : constant P.Bed := (Origin, 0.7853982, (if Layout = 2 then 0.70 else 1.0),
                                   (if Layout = 3 then 0.65 else 1.0), Layout > 0);
            Scale : constant Float := P.Place (B, P.Sheaves, 1).Y.Z;
         begin
            for Total in 1 .. (if B.Sheltered then 120 else 40) loop
               for Amount in 1 .. Natural'Min (6, Total) loop
                  for Step in 0 .. 20 loop
                     declare
                        Phase : constant Float := 0.65 + 0.015 * Float (Step);
                        T : constant P.Ties := P.Untie (B, Total, Amount, 6, Phase);
                        L : constant Float := (T.Moving.Y.Z / Scale) ** 2;
                        Units : constant Float := 6.0 * (Float (T.Full) + T.Part + L);
                        N : constant Positive := (Total - 1) / 6 + 1;
                        Seat : constant Float := P.Upright (P.Place (B, P.Sheaves, N)).O.Z;
                        Extra : constant Float :=
                          (if T.Full + 1 = N then 0.25 * Scale * Sqrt (T.Part) else 0.0);
                     begin
                        Samples := Samples + 1;
                        Worst := Float'Max (Worst, abs (Units - Float (Total)));
                        Gap := Float'Max (Gap, abs (P.Upright (T.Moving).O.Z - Seat - Extra));
                        if Step = 0 then
                           Worst := Float'Max (Worst, abs (6.0 * L - Float (Amount)));
                        elsif Step = 20 then
                           Worst := Float'Max (Worst, abs (6.0 * L - Float ((Total - 1) mod 6 + 1)));
                        end if;
                     end;
                  end loop;
               end loop;
            end loop;
         end;
      end loop;
      Check (Worst < 0.0001 and then Gap < 0.0001, "straw in hand and in store in" & Samples'Image
             & " tie changes, worst count error " & Img (Worst, 5) & ", gap " & Img (Gap, 5));
   end Check_Ties;
   procedure Check_Sites is
      package CB renames Castle.Buildings;
      type Integer_List is array (Positive range <>) of Integer;
      Layouts, Splits : Natural := 0;
      Clear, Count : Boolean := True;
   begin
      for Turn in 0 .. 7 loop
         for Mirror in -1 .. 1 loop
            if Mirror /= 0 then
               declare
                  Yaw : constant Float := Float (Turn) * Ada.Numerics.Pi / 4.0;
                  Inward : constant Vec3 := (Cos (Yaw), Sin (Yaw), 0.0);
                  Across : constant Vec3 := (-Inward.Y * Float (Mirror), Inward.X * Float (Mirror), 0.0);
               begin
                  for W in CB.Min_Width_B .. CB.Max_Width_B loop
                     for Door of Integer_List'(4, W / 2, W - 4) loop
                        declare
                           L : constant Float := Float (Door) * 0.25;
                           R : constant Float := Float (W - Door) * 0.25;
                           Slots : array (P.Goods) of P.Bed;
                        begin
                           for Kind in P.Goods loop
                              Slots (Kind) := P.By_Door (Origin, Across, Inward, L, R, Kind);
                              declare
                                 Bed : P.Bed renames Slots (Kind);
                                 X : constant Float := Dot (Bed.Centre - Origin, Across);
                                 Y : constant Float := Dot (Bed.Centre - Origin, Inward);
                              begin
                                 Layouts := Layouts + 1;
                                 Clear := Clear and abs X - Bed.Width / 2.0 > 0.60
                                   and X - Bed.Width / 2.0 > 0.25 - L and X + Bed.Width / 2.0 < R - 0.25
                                   and Y - Bed.Length / 2.0 > 0.25 and Y + Bed.Length / 2.0 < 1.0
                                   and Cos (Bed.Turn - Yaw) > 0.9999;
                                 for Other in P.Goods loop
                                    if Other < Kind then
                                       Clear := Clear and abs Dot (Bed.Centre - Slots (Other).Centre, Across)
                                         > (Bed.Width + Slots (Other).Width) / 2.0;
                                    end if;
                                 end loop;
                                 Inspect (Bed, Kind, (case Kind is when P.Logs => 8, when P.Stones => 48,
                                                                    when P.Sheaves => 28));
                              end;
                           end loop;
                        end;
                     end loop;
                  end loop;
                  for Left in 0 .. 5 * 96 loop
                     declare
                        Bed : constant P.Bed := P.By_Door (Origin, Across, Inward, 1.0, 4.75, P.Logs);
                        N : constant Natural := (Left mod 96 + 15) / 16;
                        Slot : constant Frame := P.Place (Bed, P.Logs, Left / 96 + 1);
                     begin
                        CF.Begin_Frame;
                        P.Put (Bed, P.Logs, Left, 96, Board => 16);
                        Count := Count and CF.Box_Count = Left / 96 + N;
                        for K in 1 .. N loop
                           declare
                              B : CF.GPU_Bone renames CF.Bones (K - 1);
                              Z : constant Float := Slot.O.Z + (Float (K) - 0.5) / 30.0;
                           begin
                              Count := Count and abs (Float (B.Oz) - Z) < Eps;
                           end;
                        end loop;
                        Splits := Splits + 1;
                     end;
                  end loop;
               end;
            end if;
         end loop;
      end loop;
      Check (Clear, Layouts'Image & " site stacks clear of walls, doors and one another");
      Check (Count, Splits'Image & " timber balances, split boards stay in the open log's place");
   end Check_Sites;
begin
   for Way in 0 .. 7 loop
      for Layout in 0 .. 3 loop
         declare
            Bed : constant P.Bed := (Origin, Float (Way) * Ada.Numerics.Pi / 4.0,
                                     (if Layout = 2 then 0.70 else 1.0),
                                     (if Layout = 3 then 0.65 else 1.0), Layout > 0);
         begin
            for Kind in P.Goods loop
               for Amount in 0 .. (if Kind = P.Logs then 20 else 40) * (if Bed.Sheltered then 3 else 1) loop
                  Inspect (Bed, Kind, Amount);
               end loop;
            end loop;
         end;
      end loop;
   end loop;
   Check_Ties;
   Check_Sites;
   Check (Counted, "individual logs, stones and part ties in" & Cases'Image & " stockpile drawings");
   Check (Within, "every course fits its metre, including narrow bays and the low eave");
   Check (Sound, "all pieces supported, no intersecting loads on straight and diagonal lots");
   Check (Budget, "even the fullest bay uses at most ten figure slots");
   CF.Begin_Frame;
end Check_Piles;
