--  A pair of skeps on a raised, braced stand. All motion is relative
--  to this stand, including a lifted rim and each bee's return flight.
separate (Castle.Props)
procedure Put_Apiary (Base : Frame; Raising, Weaving : Float;
                      Skeps, Occupied, Selected : Natural; Tilt : Float; Flying : Boolean; Seconds : Float;
                      Missing : Natural := 0) is
   Timber : Castle.Figures.Placements (1 .. 25);
   Traffic : Castle.Figures.Placements (1 .. 14);
   N, Bees : Natural := 0;
   X : Vec3 renames Base.X;
   Y : Vec3 renames Base.Y;
   Z : Vec3 renames Base.Z;
   function Point (U, V, H : Float) return Vec3 is (Base.O + X * U + Y * V + Z * H);

   --  The grain of a board follows its long side (Along).
   procedure Board (Centre, Across, Along, Up : Vec3) is
   begin
      N := N + 1;
      Timber (N) := (Across * (1.0 / (4.0 * Px)), Along, Up * (1.0 / (2.0 * Px)), Centre);
   end Board;

   procedure Flight (Mouth : Vec3; Index : Positive) is
   begin
      for K in 1 .. 7 loop
         declare
            J : constant Float := Float (K);
            A : constant Float := Seconds * (1.5 + 0.19 * J) + 2.4 * J + Float (Index) * 1.3;
            Away : constant Float := 0.5 * (1.0 - Cos (A));
            --  Fan out in front of the entrance. Each loop begins and
            --  ends at its own skep, just above the landing ledge.
            Reach : constant Float := (0.29 + J * 0.118) * Away;
            Side : constant Float := 0.37 * Sin (A * 1.51 + J) * Away;
            Height : constant Float := (0.22 + 0.25 * Sin (A * 1.68)) * Away;
            Head : constant Vec3 := X * (if Sin (A) > 0.0 then 1.0 else -1.0);
            Flutter : constant Float := 0.74 + 0.26 * Sin (Seconds * 47.0 + J * 3.0);
         begin
            Bees := Bees + 1;
            Traffic (Bees) := (Head, Cross (Z, Head) * Flutter, Z, Mouth + X * Reach + Y * Side + Z * Height);
         end;
      end loop;
   end Flight;
begin
   --  Short setting-out pegs give way to the two trestles, then the
   --  rails, bracing and close-laid deck. No hive precedes its support.
   for Side in 0 .. 1 loop
      declare
         V : constant Float := (if Side = 0 then -0.71 else 0.71);
         Step : constant Float := Raising - Float (Side) * 0.22;
      begin
         for End_I in 0 .. 1 loop
            declare
               U : constant Float := (if End_I = 0 then -0.25 else 0.25);
               H : constant Float := (if Step >= 0.08 * Float (End_I + 1) then 0.70 else 0.14);
            begin
               Board (Point (U, V, H * 0.5), X * 0.096, Z * H, Y * (-0.096));
            end;
         end loop;
         if Step >= 0.21 then
            Board (Point (0.0, V, 0.75), Y * (-0.102), X * 0.71, Z * 0.10);
         end if;
      end;
   end loop;
   for End_I in 0 .. 1 loop
      declare
         U : constant Float := (if End_I = 0 then -0.25 else 0.25);
      begin
         if Raising >= 0.50 + Float (End_I) * 0.06 then
            Board (Point (U, 0.0, 0.657), X * 0.092, Y * 1.34, Z * 0.09);
         end if;
         if Raising >= 0.63 + Float (End_I) * 0.06 then
            for Sign in -1 .. 1 loop
               if Sign /= 0 then
                  declare
                     S : constant Float := Float (Sign);
                  begin
                     Board (Point (U, S * 0.554, 0.495), X * 0.068,
                            Y * 0.25 - Z * (S * 0.25), Z * 0.046 + Y * (S * 0.046));
                  end;
               end if;
            end loop;
         end if;
      end;
   end loop;
   for J in -2 .. 2 loop
      if Raising >= 0.74 + Float (J + 2) * 0.06 then
         Board (Point (0.154 * Float (J), 0.0, Apiary_Deck_M - 0.03), X * 0.152, Y * 1.84, Z * 0.06);
      end if;
   end loop;
   if Raising >= 1.0 then
      Put_In (Bee_Look (Water_Dish), (X, Y, Z, Point (0.166, 0.0, Apiary_Deck_M)));
      for K in 1 .. 2 loop
         declare
            V : constant Float := (if K = 1 then -Skep_Offset_M else Skep_Offset_M);
            O : constant Vec3 := Point (0.0, V, Apiary_Deck_M);
            Angle : constant Float := (if K = Selected then Tilt else 0.0);
            Front : constant Vec3 := X * Cos (Angle) + Z * Sin (Angle);
            Up : constant Vec3 := Z * Cos (Angle) - X * Sin (Angle);
            Seat : constant Vec3 := O + (Front - X) * Skep_Radius_M;
            Made : constant Float := (if K <= Skeps then 1.0 elsif K = Skeps + 1 then Weaving else 0.0);
         begin
            Board (Point (0.334, V, Apiary_Deck_M + 0.008), X * 0.15, Y * 0.15, Z * 0.016);
            if Made > 0.0 and then K /= Missing then
               Put_Skep ((Front, Y, Up, Seat), Made);
            end if;
            if Flying and then K <= Occupied and then K <= Skeps and then K /= Missing then
               Flight (Seat + Front * Skep_Radius_M + Up * 0.036, K);
            end if;
         end;
      end loop;
   end if;
   Castle.Figures.Add_Rigid (Bee_Look (Hive_Wood), Timber (1 .. N));
   if Bees > 0 then
      Castle.Figures.Add_Rigid (Bee_Look (Flying_Bee), Traffic (1 .. Bees));
   end if;
end Put_Apiary;
