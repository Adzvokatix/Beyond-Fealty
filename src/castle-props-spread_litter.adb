separate (Castle.Props)
procedure Spread_Litter (Base : Frame; Bay : Positive; Wear : Natural; Dirty : Boolean) is
   use Castle.Colors;
   --  Seven overlapping swaths and seven fans of loose straw. The
   --  first two fans lie against the partitions. The last bone carries
   --  the soiled clumps on top, removed by a stroke of the shovel.
   type Fan is record
      X, Y, Angle : Float;
   end record;
   Fans : constant array (1 .. 7) of Fan :=
     [(-6.0, -18.3, -0.34), (7.9, 18.2, 0.22),
      (16.5, -10.9, 1.03), (-16.8, 5.7, 1.62),
      (12.3, 10.6, -0.74), (-11.4, -10.6, 0.55),
      (7.0, 0.4, -0.45)];
   Height : constant array (1 .. 7) of Float := [1.21, 0.98, 0.73, 0.50, 0.62, 0.91, 1.14];
   Pitch : constant := 5.60;
   First_Clod : constant := 26;
   --  The shovel clears two strips in the hoof track. Flanking
   --  stains last until renewal. The outer banks always stay dry.
   function Dark (J : Positive) return Boolean is
     (case J is
         when 3 | 4 => Dirty,
         when 5 => Wear >= 1,
         when 2 => Wear >= 3,
         when 6 => Wear >= 5,
         when others => False);
   Nights : constant Natural := Natural'Min (5, Wear);
   Used : constant Float := Float (Nights) / 5.0;
   function Depth (J : Positive) return Float is
     (1.0 - Used * (0.55 - 0.15 * Float (abs (J - 4))));

   function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Hf);
      --  Cross successive handfuls, with pale broken fibres running
      --  through the wetter bedding as on the stable heap.
      Thread : constant Integer := V + (if Box mod 2 = 0 then 1 else -1) * (U / (2 + Box mod 3));
      Strand : constant Float := Castle.Hash.Unit_2 (201, (U + V) / 7, 17 * Box + Thread);
   begin
      if Box >= First_Clod then
         if Strand > 0.74 and then F = Pos_Z then
            return Hex (Sand_Tan, 0.74 + 0.32 * H);
         end if;
         return Hex ((if Strand < 0.42 then Shadow_Earth else Ashen_Brown), 0.63 + 0.36 * H);
      elsif Box > 7 then
         return Hex ((if Box mod 3 = 1 then Sand_Tan else Thatch_Straw), 0.92 + 0.21 * H + 0.16 * Strand);
      elsif F = Neg_Z and then Box in 2 .. 6 then
         --  Paint the reversed swaths as one irregular wet patch.
         --  Only the centre is fresh muck. The hoof marks out to each
         --  side fade into the straw and stay after spot cleaning.
         declare
            X : constant Float := Float (U) + 0.5 - Float (Wf) * 0.5;
            Y : constant Float := Float (Box - 4) * Pitch + Float (V) - 3.0;
            Mark : constant Float := Float'Min
              ((X + 0.4 * Y) ** 2 + 2.1 * (Y + 1.3) ** 2,
               3.7 * ((abs X - 7.5) ** 2 + (abs (Y - 0.15 * X) - 7.8) ** 2));
         begin
            if Mark < 84.0 + 92.0 * H and then Strand < (if Box in 3 .. 4 then 0.88 else 0.69) then
               return Hex ((if Strand < 0.34 then Shadow_Earth else Ashen_Brown), 0.68 + 0.33 * Strand + 0.21 * H);
            end if;
         end;
      elsif F in Pos_X | Neg_X then
         return Hex (Sand_Tan, 0.70 + 0.28 * H);
      end if;
      return Hex ((if Strand < 0.42 then Sand_Tan else Thatch_Straw),
                  0.63 + 0.51 * Strand + 0.14 * H);
   end Paint;

   --  The same swaths fit the loose sheaf between the worker's
   --  hands and the full bed after the last pass.
   Flip : constant Float := (if Bay mod 2 = 0 then -1.0 else 1.0);
   function Heading (A : Float; X, Y, Z : Float) return Frame is
     (((Base.X * Cos (A) + Base.Y * Sin (A)) * Flip, (Base.Y * Cos (A) - Base.X * Sin (A)) * Flip, Base.Z,
       Place (Base, (Flip * X, Flip * Y, Z))));
   Parts : Frames := [others => Base];
begin
   if not Litter_Made then
      declare
         Pieces : Box_Specs (1 .. 28);
         Length : constant array (1 .. 7) of Float := [30.7, 37.5, 40.1, 37.6, 38.9, 36.2, 30.6];
         N : Natural := Length'Last;
         procedure Stem (J : Positive; X, Y, L, W, H : Float) is
         begin
            N := N + 1;
            Pieces (N) := (Lo => (X, Y, 0.0), Size => (L, W, H), On => Bone'Val (J + 6),
                           Round => 0.14, Taper => 0.08, others => <>);
         end Stem;
      begin
         for J in Length'Range loop
            Pieces (J) := (Lo => (-Length (J) * 0.5, -3.50, 0.0), Size => (Length (J), 7.00, Height (J)),
                           On => Bone'Val (J - 1), Round => 0.28, Taper => -0.04, others => <>);
         end loop;
         for J in Fans'Range loop
            declare
               L : constant Float := 5.8 + Float (J mod 3);
            begin
               Stem (J, -L * 0.5, -0.24, L, 0.48, 0.44);
               if J mod 2 = 0 then
                  Stem (J, 0.9, -1.8, 0.41, 3.3, 0.35);
               else
                  Stem (J, -2.9, 0.46, L * 0.63, 0.40, 0.38);
                  Stem (J, 0.4, -1.2, 0.39, 2.9, 0.31);
               end if;
            end;
         end loop;
         pragma Assert (N + 1 = First_Clod);
         Pieces (N + 1) := (Lo => (-3.8, -1.1, 0.0), Size => (5.1, 3.0, 1.30),
                            On => Bone'Last, Round => 0.40, Taper => -0.46, others => <>);
         Pieces (N + 2) := (Lo => (0.4, -1.8, 0.0), Size => (3.7, 2.3, 1.07),
                            On => Bone'Last, Round => 0.34, Taper => -0.58, others => <>);
         Pieces (N + 3) := (Lo => (-5.3, -1.6, 0.0), Size => (2.2, 1.9, 0.90),
                            On => Bone'Last, Round => 0.28, Taper => -0.48, others => <>);
         Litter_L := Many_Boxes (Pieces, Paint'Access, Fill => Hex (Sand_Tan), Casts => False);
         Litter_Made := True;
      end;
   end if;
   for J in Fans'Range loop
      declare
         Spread : constant Float := Castle.Hash.Unit_2 (173, J, Bay) - 0.5;
         F : Fan renames Fans (J);
         Swath : Frame renames Parts (Bone'Val (J - 1));
         Ends : Frame renames Parts (Bone'Val (J + 6));
         Layer : constant Positive := 4 + Integer (F.Y / Pitch);
         Settle : constant Float := Depth (Layer);
      begin
         Swath := Heading (Spread * 0.046, Spread * 1.6, Pitch * Float (J - 4), 0.0);
         Ends := Heading (F.Angle + Spread * 0.72, F.X, F.Y * (1.0 + 0.04 * Used), (Height (Layer) - 0.14) * Settle);
         if Nights > 0 or else Dirty then
            Swath.Z := Swath.Z * Depth (J);
            if Dark (J) then
               --  Turn over about the long axis, keeping the bottom
               --  on the boards and the frame right-handed.
               Swath.O := Swath.O + Swath.Z * (Height (J) * Px);
               Swath.Y := Swath.Y * (-1.0);
               Swath.Z := Swath.Z * (-1.0);
            end if;
            --  Fragments shorten and shift outward. Lower them with
            --  the swath under them, keeping some bright broken ends.
            Ends.X := Ends.X * (1.0 - Used * (0.45 + Spread * 0.4));
            Ends.Z := Ends.Z * Settle;
         end if;
      end;
   end loop;
   --  After mucking, the three clumps tuck below even the thinnest
   --  clean centre. No second model is needed for the loaded shovel.
   Parts (Bone'Last) := Heading (0.08, 0.0, 0.0, 0.0);
   Parts (Bone'Last).Z := Base.Z * (if Dirty then 1.0 else 0.06);
   Castle.Figures.Add (Litter_L, Parts);
end Spread_Litter;
