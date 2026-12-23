separate (Castle.Props)
procedure Put_Field
  (S : Castle.Arable.Strip; Day : Natural; Near : Boolean;
   Wanted, Kept : Mark_Counts;
   Floor : not null access function (At_P : Vec3) return Float)
is
   package A renames Castle.Arable;
   package CF renames Castle.Figures;
   use Castle.Colors;
   use type A.Crop_Kind;
   U : constant Vec3 := A.Along (S.Way);
   V : constant Vec3 := A.Across (S.Way);
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   type Batch is record
      N, Share : Natural := 0;
      Pos : CF.Placements (1 .. CF.Bones_Each);
   end record;
   Marks : array (Field_Look) of Batch;

   --  Keep marks at even intervals along the walk, including the last
   --  row. A missed floor still takes its turn in the sequence.
   function Keep (Kind : Field_Look) return Boolean is
      Part : Natural renames Marks (Kind).Share;
   begin
      Part := Part + Kept (Kind);
      if Part = 0 or else Part < Wanted (Kind) then
         return False;
      end if;
      Part := Part - Wanted (Kind);
      return True;
   end Keep;

   procedure Make (Kind : Field_Look) is
      function Tint (Box : Positive; Face_At : Face; X, Y, Wf, Hf : Natural; H : Float) return Unsigned_32 is
         pragma Unreferenced (Wf, Hf);
         Grain : constant Float := 0.91 + 0.28 * H + (if (X + 2 * Y) mod 7 = 0 then 0.11 else 0.0);
      begin
         case Kind is
            when Clod =>
               return Hex ((if Box = 1 then Mudstone else Ashen_Brown),
                           Grain * (if Face_At = Pos_Z then 1.10 else 0.91));
            when Turnip | Greens =>
               if Box = 1 then
                  return Hex ((if Kind = Turnip then Daub_Clay else Olive_Dark), 1.09 * Grain);
               elsif Box = 2 and then Kind = Turnip then
                  return Hex (Burgundy_Velvet, 1.29 * Grain);
               end if;
               return Hex ((case Box mod 3 is when 0 => Grass_Seed, when 1 => Aspen_Green, when others => Sprout_Green),
                           1.04 * Grain);
            when Ears | Ripening | Blades =>
               --  The head turns first. Keep a trace of green in the
               --  flag leaf until this section is actually ready to cut.
               case Box is
                  when 1 =>
                     return Hex ((if Kind = Ears then Thatch_Straw elsif Kind = Ripening then Grass_Seed
                                  else Forest_Gold_Green), 1.22 * Grain);
                  when 2 =>
                     return Hex ((if Kind = Ears then Gilded_Amber elsif Kind = Ripening then Aspen_Green
                                  else Sprout_Green), 1.13 * Grain);
                  when others =>
                     return Hex ((if Kind = Ears then Brightened_Gold elsif Kind = Ripening then Gilded_Amber
                                  else Aspen_Green), Grain * (if Y mod 2 = 0 then 1.26 else 1.02));
               end case;
         end case;
      end Tint;
   begin
      case Kind is
         when Clod =>
            Field_L (Kind) := Many_Boxes
              ([(Lo => (-1.22, -0.85, -0.75), Size => (2.44, 1.70, 1.21), Round => 0.32, others => <>),
                (Lo => (-0.86, -0.72, 0.18), Size => (1.24, 1.13, 0.54), Round => 0.22, others => <>)], Tint'Access);
         when Turnip | Greens =>
            Field_L (Kind) := Many_Boxes
              ([(Lo => (-1.6, -1.7, -0.8), Size => (3.2, 3.4, 2.4), Round => 0.7, others => <>),
                (Lo => (-1.45, -1.5, 1.5), Size => (2.9, 3.0, 0.7), others => <>),
                (Lo => (-0.6, -0.5, 2.1), Size => (1.3, 1.0, 3.9), others => <>),
                (Lo => (-3.6, -1.4, 2.8), Size => (3.2, 2.3, 1.2), others => <>),
                (Lo => (-5.0, -1.2, 3.8), Size => (2.7, 2.1, 1.1), others => <>),
                (Lo => ( 0.0,  0.0, 3.5), Size => (2.4, 1.6, 1.3), others => <>),
                (Lo => ( 1.5,  0.0, 4.6), Size => (2.2, 1.7, 1.9), others => <>),
                (Lo => (-0.4, -2.4, 2.5), Size => (2.0, 2.2, 1.1), others => <>),
                (Lo => ( 0.1, -3.0, 3.5), Size => (1.7, 1.4, 1.5), others => <>)], Tint'Access);
         when Ears | Ripening | Blades =>
            Field_L (Kind) := Many_Boxes
              ([(Lo => (-0.22, -0.22, -0.48), Size => (0.44, 0.44, 15.7), others => <>),
                (Lo => (-0.12, -0.30, 9.6), Size => (2.95, 0.60, 0.38), Round => 0.13, others => <>),
                (Lo => (-0.54, -0.50, 14.8), Size => (1.08, 1.0, 3.9), Round => 0.36, Taper => 0.29, others => <>)],
               Tint'Access, Fill => Hex ((if Kind = Blades then Grass_Seed else Thatch_Straw)));
      end case;
      Field_Made (Kind) := True;
   end Make;

   procedure Flush (Kind : Field_Look) is
      Q : Batch renames Marks (Kind);
   begin
      if Q.N > 0 then
         CF.Add_Rigid (Field_L (Kind), Q.Pos (1 .. Q.N));
         Q.N := 0;
      end if;
   end Flush;

   procedure Add (Kind : Field_Look; F : Frame) is
      Q : Batch renames Marks (Kind);
   begin
      if not Field_Made (Kind) then
         Make (Kind);
      end if;
      if Q.N = Copies (Kind) then
         Flush (Kind);
      end if;
      Q.N := Q.N + 1;
      Q.Pos (Q.N) := F;
   end Add;

   --  Include the neighbours touched by shared corners and the soil
   --  below a stalk at either end, even in a diagonal 36 m strip.
   X0 : constant Integer := Integer (S.Centre.X * 4.0);
   Y0 : constant Integer := Integer (S.Centre.Y * 4.0);
   Reach : constant Positive := Integer (Float'Ceiling (4.0 * A.Reach_M (S))) + 5;
   type Samples is array (-Reach .. Reach, -Reach .. Reach) of Integer;
   Levels, Corners : Samples := [others => [others => -1]];
   function Column (X, Y : Integer) return Integer is
      H : Integer renames Levels (X - X0, Y - Y0);
   begin
      if H < 0 then
         H := Integer (Floor (((Float (X) + 0.5) * 0.25, (Float (Y) + 0.5) * 0.25, S.Centre.Z)) * 4.0);
      end if;
      return H;
   end Column;

   function Soil (Q : Vec3) return Float is
      X : constant Integer := Integer (Float'Floor (Q.X * 4.0));
      Y : constant Integer := Integer (Float'Floor (Q.Y * 4.0));
      Z : constant Integer := Column (X, Y);
      function Height (I, J : Integer) return Integer is
         H : Integer renames Corners (I - X0, J - Y0);
      begin
         if H < 0 then
            declare
               Rise : constant Natural := Castle.Grading.Ridge (S, I, J);
            begin
               H := (if Rise = 0 then 0 else Castle.Grading.Level (I, J, Rise, Column'Access));
            end;
         end if;
         return (if H = 0 then 16 * Z else H);
      end Height;
   begin
      if Z = 0 or else not Castle.Mesher.Half_Blocks then
         return Float (Z) * 0.25;
      end if;
      return Castle.Grading.At_Point
        ([Height (X, Y), Height (X + 1, Y), Height (X + 1, Y + 1), Height (X, Y + 1)],
         Q.X * 4.0 - Float (X), Q.Y * 4.0 - Float (Y));
   end Soil;

   procedure Section (K : Natural) is
      P : constant Vec3 := A.Row_Centre (S, K);
      Bay : constant Positive := A.Section (S, K);
      Sown : constant Boolean := Bay <= S.Bed.Sown and then A.Reap_Order (S, K) >= S.Bed.Reaped;
      Start : constant Natural := (if Sown then S.Bed.When_Sown (Bay) else Day);
      Height : constant Float := (if Sown then A.Growth (S.Bed.Crop, Start, Day) else 0.0);
      Flip : constant Float := (if (K * 7 + K / 6) mod 5 <= 1 then -1.0 else 1.0);
   begin
      --  The bed itself is the terrain. Scatter a few small clods on
      --  the shoulders, never bridge a break with a rigid strip.
      if Near and then Kept (Clod) > 0 then
         for J in 1 .. 3 loop
            declare
               Mix : constant Integer := (K * 19 + J * 7 + K * J) mod 13;
               Q : constant Vec3 := P + U * (0.31 * Float (J - 2) + Float (Mix - 6) * 0.017)
                 + V * (Float (Mix - 6) * 0.042);
               Z : constant Float := (if Keep (Clod) then Soil (Q) else 0.0);
               Scale : constant Float := Flip * (0.60 + 0.041 * Float (Mix));
            begin
               if Z > 0.0 then
                  Add (Clod, (U * Scale, V * Scale, Up * 0.91, (Q.X, Q.Y, Z)));
               end if;
            end;
         end loop;
      end if;
      if Height > 0.0 then
         for J in 1 .. (if Near then 2 else 1) loop
            declare
               Q : constant Vec3 := P + U * (if J = 1 then -0.24 else 0.24)
                 + V * (Float ((K * 5 + J) mod 7 - 3) * 0.024);
               Aged : constant Float := Height * (1.0 - 0.04 * Float ((J + K) mod 5));
               Span : constant Float := (0.55 + 0.47 * Height) * (if J = 1 then Flip else -Flip);
               Kind : constant Field_Look := Plant (S.Bed.Crop, Height);
            begin
               if S.Bed.Crop = A.Roots then
                  declare
                     Z : constant Float := (if Keep (Kind) then Soil (Q) else 0.0);
                  begin
                     if Z > 0.0 then
                        Add (Kind, (U * Span, V * Span, Up * Aged, (Q.X, Q.Y, Z - 0.012)));
                     end if;
                  end;
               else
                  --  Seat every stem on the actual triangle beneath it.
                  --  A single level for the bunch leaves the downhill
                  --  ears floating along the shoulder of the drill.
                  for L in 1 .. (if Near then 6 else 4) loop
                     declare
                        Seed : constant Integer := (31 * K + 13 * J + L * 17) mod 23;
                        X : constant Float := Float ((L * 5 + K) mod 9 - 4) * 0.048;
                        Y : constant Float := Float ((L * 7 + J) mod 10 - 5) * 0.043;
                        Foot : constant Vec3 := Q + (U * X + V * Y) * Span;
                        Z : constant Float := (if Keep (Kind) then Soil (Foot) else 0.0);
                        Lean : constant Vec3 := U * (Float (Seed - 11) * 0.008) + V * (Y * 0.22);
                        Size : constant Float := Aged * (0.84 + Float (Seed) * 0.015);
                     begin
                        if Z > 0.0 then
                           --  Turn the leaf around its own stem. Tilt
                           --  its tip upward as the shoot grows taller.
                           Add (Kind, (A.Along (Seed mod 8) * Span + Up * (Size * 0.41),
                                       A.Across (Seed mod 8) * Span, (Up + Lean) * Size,
                                       (Foot.X, Foot.Y, Z - 0.007)));
                        end if;
                     end;
                  end loop;
               end if;
            end;
         end loop;
      end if;
   end Section;
begin
   for I in 1 .. S.Bed.Turned loop
      Section (I - 1);
   end loop;
   for K in Field_Look loop
      Flush (K);
   end loop;
end Put_Field;
