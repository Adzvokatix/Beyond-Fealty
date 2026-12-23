--  Twelve bound straw lengths per course. The underside must stay
--  hollow when the keeper takes the skep under a swarm, mouth up.
separate (Castle.Props)
procedure Put_Skep (F : Frame; Fraction : Float := 1.0) is
   Sides : constant := 12;
   Arc : constant Float := 2.0 * Ada.Numerics.Pi / Float (Sides);
   Length : constant Float := 2.04 * Tan (Arc * 0.5);
   Rolls : Castle.Figures.Placements (1 .. Coils'Last * Sides + 1);
   N : Natural := 0;
   Top : constant Natural := Course (Fraction);
   --  The keeper turns the work under the hands. At completion
   --  the entrance faces the landing board again.
   Turn : constant Float := (if Fraction < 1.0 then -Float (Coils'Last) * Fraction * 2.0 * Ada.Numerics.Pi else 0.0);
begin
   for K in 1 .. Top loop
      declare
         R : constant Float := Coils (K);
         Last : constant Positive :=
           (if K < Top or else Fraction >= 1.0 then Sides
            else Positive'Max (1, Integer (Float'Ceiling ((Fraction * Float (Coils'Last) - Float (K - 1))
                                                          * Float (Sides)))));
      begin
         for J in 1 .. Last loop
            --  Leave a flight hole in the lowest course, facing +X.
            if K > 1 or else J /= Sides then
               declare
                  A : constant Float := Arc * Float (J) + Turn;
                  X : constant Vec3 := F.X * Cos (A) + F.Y * Sin (A);
                  Y : constant Vec3 := F.Y * Cos (A) - F.X * Sin (A);
                  --  Slight overlap, with alternating lifts so the
                  --  rounded ends meet without coincident top faces.
                  Rise : constant Float := Float (K - 1) * Coil_M;
                  Lift : constant Float := Float (J mod 2) * 0.001;
               begin
                  N := N + 1;
                  Rolls (N) :=
                    (X * (0.068 / (4.0 * Px)), Y * (R * Length / (8.0 * Px)),
                     F.Z * ((Coil_M + Lift) / (3.0 * Px)), F.O + X * R + F.Z * Rise);
               end;
            end if;
         end loop;
      end;
   end loop;
   if Fraction >= 1.0 then
      --  Tuck the end of the coil into the crown.
      N := N + 1;
      Rolls (N) := (F.X * 0.31, F.Y * 0.15, F.Z * 0.31, F.O + F.X * 0.031 + F.Z * (Skep_Height_M - 0.044));
   end if;
   if N > 0 then
      Castle.Figures.Add_Rigid (Bee_Look (Straw_Coil), Rolls (1 .. N));
   end if;
end Put_Skep;
