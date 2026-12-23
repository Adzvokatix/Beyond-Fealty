with Interfaces;    use Interfaces;
with Castle.Hash;
with Castle.Math;   use Castle.Math;

package body Castle.Horses is

   use Castle.Deer;

   --  Its proportions, in body pixels: forelegs 12 + 9 and hind legs 12 + 9
   --  to the fetlock, 2 of hoof below it; 20 from its hips to its shoulders.
   Fore_Upper_P : constant := 12.0;
   Fore_Lower_P : constant := 9.0;
   Hind_Upper_P : constant := 12.0;
   Hind_Lower_P : constant := 9.0;
   Hoof_P       : constant := 2.0;
   Spine_P      : constant := 20.0;
   Half_W_P     : constant := 3.5;
   Neck_P       : constant := 17.0;
   Stand_Reach  : constant := 0.96;   --  standing, a leg is not quite straight (as a deer's)

   function Dims return Castle.Deer.Dims is
     ((Hip_H      => (Hind_Upper_P + Hind_Lower_P) * Px * Stand_Reach + Hoof_P * Px,
       Shoulder_H => (Fore_Upper_P + Fore_Lower_P) * Px * Stand_Reach + Hoof_P * Px,
       Spine      => Spine_P * Px,
       Half_W     => Half_W_P * Px,
       Fore_Upper => Fore_Upper_P * Px, Fore_Lower => Fore_Lower_P * Px,
       Hind_Upper => Hind_Upper_P * Px, Hind_Lower => Hind_Lower_P * Px,
       Hoof       => Hoof_P * Px,
       Neck_Root  => (0.0, 5.0 * Px, 1.5 * Px),
       Neck_Len   => Neck_P * Px,
       Size       => 1.8));

   type Role is (Rump, Chest_Box, Tail, Neck_Box, Head_Box, Muzzle, Ear, Upper_Leg, Lower_Leg, Hoof, Collar, Band);

   function RGBA (R, G, B : Float) return Unsigned_32 is
      function C (V : Float) return Unsigned_32 is
        (Unsigned_32 (Integer'Max (0, Integer'Min (255, Integer (V * 255.0)))));
   begin
      return C (R) or Shift_Left (C (G), 8) or Shift_Left (C (B), 16) or Shift_Left (Unsigned_32'(255), 24);
   end RGBA;

   procedure Build_As_It_Was (C : Coat; Winter : Boolean; R : out Rig; Skin : out Skin_Pixels) is
      Count : Natural := 0;
      Roles : array (1 .. Max_Boxes) of Role := [others => Rump];

      procedure Add (On : Bone; Lo, Size : Vec3; What : Role; Centred : Boolean := True;
                     Taper : Float := 0.0; Round : Float := Auto_Round) is
         L : Vec3 := Lo;
      begin
         if Centred then
            L.X := -Size.X / 2.0;
         end if;
         Count := Count + 1;
         R.Boxes (Count) := (On => On, Lo => L, Size => Size,
                             W => Natural'Max (1, Natural (Size.X)), D => Natural'Max (1, Natural (Size.Y)),
                             H => Natural'Max (1, Natural (Size.Z)),
                             U => 0, V => 0, Cutout => False, Glow => False, Round => Round, Taper => Taper,
                             Round_Ends => 0.0);
         Roles (Count) := What;
      end Add;

      procedure Leg_Boxes (L : Leg) is
         Fore : constant Boolean := Is_Fore (L);
         Up   : constant Float := (if Fore then Fore_Upper_P else Hind_Upper_P);
         Lo   : constant Float := (if Fore then Fore_Lower_P else Hind_Lower_P);
         Up_D : constant Float := (if Fore then 6.0 else 7.0);    --  the gaskin is deeper than the forearm
      begin
         Add (Bone_Of (L, 1), (0.0, -Up_D / 2.0, -Up), (4.0, Up_D, Up), Upper_Leg, Taper => 0.45);
         Add (Bone_Of (L, 2), (0.0, -1.5, -Lo), (3.0, 3.0, Lo), Lower_Leg);
         Add (Bone_Of (L, 3), (0.0, -1.5, -Hoof_P), (3.0, 4.0, Hoof_P), Hoof);
      end Leg_Boxes;

      Fits : Boolean;
   begin
      R := (others => <>);
      Skin := [others => [others => 0]];

      --  the body: hindquarters on the hips, forequarters on the withers, two pixels into each other
      --  (the hindquarters a touch narrower, so that no faces lie in one plane)
      Add (Pelvis, (0.0, -6.0, -7.0), (11.0, 17.0, 12.0), Rump, Round => Barrel_Round);
      R.Boxes (Count).Lo.X := R.Boxes (Count).Lo.X + 0.1;
      R.Boxes (Count).Size.X := R.Boxes (Count).Size.X - 0.2;
      Add (Chest, (0.0, -11.0, -7.0), (11.0, 16.0, 13.0), Chest_Box, Round => Barrel_Round);
      --  the tail, from the top of the rump down to the hocks, fuller at its end
      Add (Pelvis, (0.0, -7.5, -9.0), (3.0, 2.0, 13.0), Tail, Taper => -0.4);
      --  the neck rises along the head bone's Z from the front of the withers; the head and the muzzle
      --  lie across its top, along Y
      Add (Head, (0.0, -5.5, -2.0), (7.0, 10.0, Neck_P + 1.0), Neck_Box, Taper => -0.4);
      Add (Head, (0.0, -2.5, Neck_P - 3.0), (5.0, 8.0, 6.5), Head_Box);
      Add (Head, (0.0, 5.5, Neck_P - 2.5), (4.0, 5.0, 5.0), Muzzle);
      Add (Head, (-2.5, -1.5, Neck_P + 3.0), (1.0, 1.0, 3.0), Ear, Centred => False, Taper => -0.5);
      Add (Head, (1.5, -1.5, Neck_P + 3.0), (1.0, 1.0, 3.0), Ear, Centred => False, Taper => -0.5);
      for L in Leg loop
         Leg_Boxes (L);
      end loop;
      --  the harness: the collar round the foot of the neck, the band round the barrel
      Add (Head, (0.0, -5.6, 0.5), (7.4, 10.2, 2.6), Collar, Round => 1.0);
      Add (Chest, (0.0, Band_Y - 1.0, -7.4), (11.8, 2.0, 13.8), Band, Round => 1.0);

      Pack_Nets (R, Count, Fits);
      if not Fits then
         raise Program_Error with "horse skin overflow: " & C'Image;
      end if;
      R.Count := Count;
      R.Height := Dims.Shoulder_H + (Neck_P + 3.0) * Px;
      R.Hip := Dims.Hip_H;

      declare
         type Colour is array (1 .. 3) of Float;
         function Tint (A : Colour; K : Float) return Colour is ([A (1) * K, A (2) * K, A (3) * K]);
         Body_C : constant Colour :=
           (case C is
               when Bay      => [0.44, 0.26, 0.14],
               when Dun      => [0.70, 0.58, 0.40],
               when Chestnut => [0.60, 0.32, 0.15],
               when Grey     => [0.68, 0.68, 0.66]);
         Mane : constant Colour :=
           (case C is
               when Bay      => [0.10, 0.08, 0.07],
               when Dun      => [0.16, 0.13, 0.10],
               when Chestnut => [0.68, 0.40, 0.20],
               when Grey     => [0.84, 0.84, 0.82]);
         --  a bay's legs are black below the knee; the others' a shade darker than the body
         Legs : constant Colour := (if C = Bay then Mane elsif C = Grey then Tint (Body_C, 0.8) else Tint (Body_C, 0.75));
         Coat_C : constant Colour := (if Winter then Tint (Body_C, 0.85) else Body_C);
         Hoof_C : constant Colour := [0.20, 0.17, 0.14];
         Nose_C : constant Colour := (if C = Grey then [0.30, 0.28, 0.28] else [0.14, 0.11, 0.10]);
         Leather : constant Colour := [0.24, 0.15, 0.09];
         Pad     : constant Colour := [0.62, 0.52, 0.36];   --  the collar's stuffing of straw under the leather
      begin
         for Bi in 1 .. Count loop
            for F in Face loop
               declare
                  U0, V0, Wf, Hf : Natural;
                  Ro : constant Role := Roles (Bi);
               begin
                  Face_Rect (R.Boxes (Bi), F, U0, V0, Wf, Hf);
                  for V in 0 .. Hf - 1 loop
                     for U in 0 .. Wf - 1 loop
                        declare
                           H  : constant Float := Castle.Hash.Unit_2 (Unsigned_64 (211 + Coat'Pos (C)), U0 + U, V0 + V);
                           Gr : constant Float := 1.0 + 0.10 * (H - 0.5);
                           Down : constant Float := (if Hf > 1 then Float (V) / Float (Hf - 1) else 0.0);
                           --  how many texels from the box's back (its low Y) this one lies: along a side
                           --  face its column, counted the other way on the left side; along the top its
                           --  row, and underneath the other way (Even_Sides; as it was, the column's and
                           --  the row's own number on every face)
                           Uy : constant Natural := (if Even_Sides and then F = Neg_X then Wf - 1 - U else U);
                           Vy : constant Natural := (if Even_Sides and then F = Neg_Z then Hf - 1 - V else V);
                           Cl : Colour := Coat_C;
                        begin
                           case Ro is
                              when Rump | Chest_Box =>
                                 if F = Pos_Z then
                                    Cl := Tint (Coat_C, 0.9);                     --  darker along the back
                                    if C = Dun and then U in Wf / 2 - 1 .. Wf / 2 then
                                       Cl := Mane;                                --  a dun's stripe down its back
                                    end if;
                                 elsif F = Neg_Z then
                                    Cl := Tint (Coat_C, 0.85);                    --  the belly, in shadow anyway
                                 end if;
                                 if C = Grey and then H < 0.22 and then F /= Neg_Z then
                                    Cl := Tint (Coat_C, 0.82);                    --  a grey's dapples
                                 end if;
                              when Tail =>
                                 Cl := Mane;
                              when Neck_Box =>
                                 --  the mane down its crest: the back of the neck and the side faces' back
                                 --  two columns (as it was, their front two: a side face's columns run
                                 --  toward the viewer's right, so the back is at its left on +X and at its
                                 --  right on -X)
                                 if F = Neg_Y
                                   or else (if Even_Sides then F in Pos_X | Neg_X and then Uy <= 1
                                            else (F = Pos_X and then U >= Wf - 2) or else (F = Neg_X and then U <= 1))
                                   or else (F = Pos_Z)
                                 then
                                    Cl := Mane;
                                 end if;
                              when Head_Box =>
                                 if F in Pos_X | Neg_X and then V = Hf / 2 - 1 and then Uy = Wf / 2 then
                                    Cl := [0.06, 0.05, 0.05];                     --  an eye
                                 elsif F in Pos_X | Neg_X and then (if Even_Sides then Uy = 1 else U = Wf - 2) then
                                    Cl := Leather;                                --  the halter's strap, by the poll
                                 elsif F = Pos_Z and then V <= 1 then
                                    Cl := Mane;                                   --  the forelock
                                 elsif C = Bay or else C = Chestnut then
                                    if F = Pos_Z and then U = Wf / 2 and then V in 2 .. 3 then
                                       Cl := [0.85, 0.82, 0.76];                  --  a star
                                    end if;
                                 end if;
                              when Muzzle =>
                                 if F = Pos_Y and then V >= Hf / 2 then
                                    Cl := Nose_C;                                 --  the nostrils and the lips
                                 elsif F /= Pos_Y and then F /= Neg_Y and then (if F in Pos_Z | Neg_Z then Vy = 1 else Uy = 1)
                                 then
                                    Cl := Leather;                                --  the halter's noseband (at Halter_Y)
                                 else
                                    Cl := Tint (Coat_C, 0.92);
                                 end if;
                              when Ear =>
                                 Cl := (if V = 0 then Mane else Coat_C);
                              when Upper_Leg =>
                                 Cl := Tint (Coat_C, 1.0 - 0.12 * Down);
                              when Lower_Leg =>
                                 Cl := Legs;
                              when Hoof =>
                                 Cl := Hoof_C;
                              when Collar =>
                                 Cl := (if F in Pos_Y | Neg_Y and then V in 1 .. Hf - 2 then Pad else Leather);
                              when Band =>
                                 Cl := Leather;
                           end case;
                           Skin (V0 + V, U0 + U) := RGBA (Cl (1) * Gr, Cl (2) * Gr, Cl (3) * Gr);
                        end;
                     end loop;
                  end loop;
               end;
            end loop;
         end loop;
      end;
   end Build_As_It_Was;

   ------------------------------------------------------------------ the sharper horse

   --  (John, 2026-11-27: "we added horses, we need to sharpen up the horse models a little bit".)
   --  The same bones, measures and harness points (Dims, Band_Y .. Halter_Z) and the same colours a
   --  coat; boxes drawn rounded, as every model is.  Its body is three boxes (a barrel between its
   --  quarters, narrower and shallower: a belly line that rises to the flank); a slimmer neck with a
   --  blade through it for its mane, proud of the crest alone; its head a wedge of three boxes (the
   --  cranium and jowl, the face, the muzzle) painted a voxel fine, with leaves for ears; upper legs
   --  that lie within the body's sides and narrow to the knee, cannons that narrow to the fetlock,
   --  hooves that widen to the ground; a tail clear of the rump.  Its skin is painted by where a
   --  texel lies on its box (so alike on both sides whatever Even_Sides says): the mane's fall from
   --  the crest, a forelock, an eye of two texels with a light, nostrils and a mouth, the halter (a
   --  noseband round its nose at Halter_Y, a strap along the cheek, a strap over the poll), a
   --  coronet round each hoof, and a marking a coat (a bay's star and one white sock, a chestnut's
   --  blaze and two socks, a dun's stripe and leg bars, a grey's dapples two pixels each).  First
   --  values, his to judge.
   type Sharp_Role is (S_Rump, S_Barrel, S_Chest, S_Tail, S_Neck, S_Mane, S_Cranium, S_Face, S_Muzzle, S_Ear,
                       S_Upper, S_Cannon, S_Hoof, S_Collar, S_Band);

   procedure Build_Sharp (C : Coat; Winter : Boolean; R : out Rig; Skin : out Skin_Pixels) is
      Count : Natural := 0;
      Roles : array (1 .. Max_Boxes) of Sharp_Role := [others => S_Rump];
      Legs_Of : array (1 .. Max_Boxes) of Leg := [others => Fore_L];

      --  Fine: its texels a body pixel (2: a voxel each, as the people's heads are painted)
      procedure Add (On : Bone; Lo, Size : Vec3; What : Sharp_Role; Centred : Boolean := True;
                     Taper : Float := 0.0; Round : Float := Auto_Round; Fine : Float := 1.0) is
         L : Vec3 := Lo;
      begin
         if Centred then
            L.X := -Size.X / 2.0;
         end if;
         Count := Count + 1;
         R.Boxes (Count) := (On => On, Lo => L, Size => Size,
                             W => Natural'Max (1, Natural (Size.X * Fine)), D => Natural'Max (1, Natural (Size.Y * Fine)),
                             H => Natural'Max (1, Natural (Size.Z * Fine)),
                             U => 0, V => 0, Cutout => False, Glow => False, Round => Round, Taper => Taper,
                             Round_Ends => 0.0);
         Roles (Count) := What;
      end Add;

      procedure Leg_Boxes (L : Leg) is
         Fore : constant Boolean := Is_Fore (L);
         --  the upper leg lies a little inside its joint, its outer face within the body's side
         In_X : constant Float := (if Is_Left (L) then 1.0 else -1.0) * (if Fore then Sharp_Fore_In else Sharp_Hind_In);
      begin
         if Fore then
            Add (Bone_Of (L, 1), (-1.9 + In_X, -3.1, -Fore_Upper_P), (3.8, 6.2, Fore_Upper_P + 0.5), S_Upper,
                 Centred => False, Taper => 0.36, Round => 1.7);
            Legs_Of (Count) := L;
            Add (Bone_Of (L, 2), (0.0, -1.6, -Fore_Lower_P), (2.8, 3.2, Fore_Lower_P + 0.5), S_Cannon, Taper => 0.15,
                 Round => 1.2);
         else
            Add (Bone_Of (L, 1), (-2.0 + In_X, -4.0, -Hind_Upper_P), (4.0, 7.6, Hind_Upper_P + 0.5), S_Upper,
                 Centred => False, Taper => 0.42, Round => 1.8);
            Legs_Of (Count) := L;
            Add (Bone_Of (L, 2), (0.0, -1.9, -Hind_Lower_P), (2.8, 3.5, Hind_Lower_P + 0.5), S_Cannon, Taper => 0.16,
                 Round => 1.2);
         end if;
         Legs_Of (Count) := L;
         Add (Bone_Of (L, 3), (0.0, -1.5, -Hoof_P), (3.4, 4.1, Hoof_P + 1.0), S_Hoof, Taper => -0.26, Round => 0.8);
         R.Boxes (Count).H := 6;                                     --  (its coronet a voxel fine)
         Legs_Of (Count) := L;
      end Leg_Boxes;

      Fits : Boolean;
   begin
      R := (others => <>);
      Skin := [others => [others => 0]];

      --  the body: hindquarters on the hips, the barrel reaching forward from them into the forequarters on
      --  the withers (narrower and shallower than both, its ends deep inside them)
      Add (Pelvis, (0.0, -6.0, -6.0), (10.8, 14.0, 11.0), S_Rump, Round => Sharp_Rump_Round);
      Add (Pelvis, (0.0, 3.5, -7.0), (10.2, 14.0, 11.4), S_Barrel, Round => Sharp_Barrel_Round);
      Add (Chest, (0.0, -9.0, -8.0), (11.0, 14.0, 14.0), S_Chest, Round => Sharp_Chest_Round);
      --  the tail, clear of the rump from its top to the hocks, fuller at its end
      Add (Pelvis, (0.0, -7.5, -10.5), (3.2, 2.8, 14.5), S_Tail, Taper => -0.4, Round => 1.3);
      --  the neck, and its mane a blade through it, proud of its crest alone
      --  (the neck's foot where it was: grazing, it swings up behind the withers.  The blade begins above
      --  the collar and narrows as the neck does there, 0.7 of a pixel behind its crest all the way up, and
      --  ends a tenth over its top so that no two faces lie in one plane)
      Add (Head, (0.0, -5.5, -2.0), (5.6, 10.5, Neck_P + 2.0), S_Neck, Taper => -0.42, Round => Sharp_Neck_Round);
      Add (Head, (0.0, -5.68, 2.5), (1.6, 9.46, Neck_P - 2.4), S_Mane, Taper => -0.356, Round => 0.7);
      R.Boxes (Count).D := 2;
      R.Boxes (Count).H := 10;
      --  the head: its cranium and jowl, its face, its muzzle, each shallower and narrower than the last;
      --  the face's underside half a pixel over the lead's end (Halter_Z), as the muzzle's was
      Add (Head, (0.0, -2.5, Neck_P - 3.4), (5.2, 6.5, 7.0), S_Cranium, Taper => 0.18, Round => Sharp_Head_Round,
           Fine => 2.0);
      --  (the face a tenth longer than whole, so that no voxel of its front edges lies as near its front as
      --  its top or its underside: the noseband's ring is whole as voxels are asked)
      Add (Head, (0.0, 3.0, Halter_Z + 0.5), (4.2, 5.1, 5.5), S_Face, Round => 1.6, Fine => 2.0);
      Add (Head, (0.0, 7.0, Neck_P - 1.6), (3.6, 3.5, 4.2), S_Muzzle, Round => 1.5, Fine => 2.0);
      Add (Head, (-2.3, -1.5, Neck_P + 3.0), (1.6, 1.0, 3.0), S_Ear, Centred => False, Taper => -0.7, Round => 0.45,
           Fine => 2.0);
      Add (Head, (0.7, -1.5, Neck_P + 3.0), (1.6, 1.0, 3.0), S_Ear, Centred => False, Taper => -0.7, Round => 0.45,
           Fine => 2.0);
      for L in Leg loop
         Leg_Boxes (L);
      end loop;
      --  the harness: the collar round the foot of the neck, the band round the barrel
      Add (Head, (0.0, -5.9, 0.2), (6.2, 11.3, 2.8), S_Collar, Round => 1.2);
      Add (Chest, (0.0, Band_Y - 1.0, -8.4), (11.8, 2.0, 14.8), S_Band, Round => 1.0);

      Pack_Nets (R, Count, Fits);
      if not Fits then
         raise Program_Error with "horse skin overflow: " & C'Image;
      end if;
      R.Count := Count;
      R.Height := Dims.Shoulder_H + (Neck_P + 3.0) * Px;
      R.Hip := Dims.Hip_H;

      declare
         type Colour is array (1 .. 3) of Float;
         function Tint (A : Colour; K : Float) return Colour is ([A (1) * K, A (2) * K, A (3) * K]);
         function Mix (A, B : Colour; K : Float) return Colour is
           ([A (1) + (B (1) - A (1)) * K, A (2) + (B (2) - A (2)) * K, A (3) + (B (3) - A (3)) * K]);
         --  (the colours a coat are those of the horse as it was)
         Body_C : constant Colour :=
           (case C is
               when Bay      => [0.44, 0.26, 0.14],
               when Dun      => [0.70, 0.58, 0.40],
               when Chestnut => [0.60, 0.32, 0.15],
               when Grey     => [0.68, 0.68, 0.66]);
         Mane_C : constant Colour :=
           (case C is
               when Bay      => [0.10, 0.08, 0.07],
               when Dun      => [0.16, 0.13, 0.10],
               when Chestnut => [0.68, 0.40, 0.20],
               when Grey     => [0.84, 0.84, 0.82]);
         Coat_C : constant Colour := (if Winter then Tint (Body_C, 0.85) else Body_C);
         Points : constant Colour := (if C = Bay then Mane_C elsif C = Grey then Tint (Body_C, 0.8) else Tint (Body_C, 0.75));
         Hoof_C : constant Colour := [0.20, 0.17, 0.14];
         White  : constant Colour := [0.85, 0.82, 0.76];     --  (the star's, as it was)
         Horn_C : constant Colour := Tint (White, 0.7);      --  the horn under a white sock
         Nose_C : constant Colour := (if C = Grey then [0.30, 0.28, 0.28] else [0.14, 0.11, 0.10]);
         Eye_C  : constant Colour := [0.06, 0.05, 0.05];
         Leather : constant Colour := [0.24, 0.15, 0.09];
         Pad     : constant Colour := [0.62, 0.52, 0.36];
         --  a white sock: a chestnut's two hind legs, a bay's near hind
         function Sock (L : Leg) return Boolean is
           ((C = Chestnut and then not Is_Fore (L)) or else (C = Bay and then L = Hind_L));
      begin
         for Bi in 1 .. Count loop
            for F in Face loop
               declare
                  U0, V0, Wf, Hf : Natural;
                  Ro : constant Sharp_Role := Roles (Bi);
                  B  : Box renames R.Boxes (Bi);
               begin
                  Face_Rect (B, F, U0, V0, Wf, Hf);
                  for V in 0 .. Hf - 1 loop
                     for U in 0 .. Wf - 1 loop
                        declare
                           H  : constant Float := Castle.Hash.Unit_2 (Unsigned_64 (211 + Coat'Pos (C)), U0 + U, V0 + V);
                           Gr : constant Float := 1.0 + 0.10 * (H - 0.5);
                           Su : constant Float := (Float (U) + 0.5) / Float (Wf);
                           Sv : constant Float := (Float (V) + 0.5) / Float (Hf);
                           --  where the texel is on its box, each way 0 to 1 (a side face's columns run to the
                           --  viewer's right, the top's rows forward and the underside's backward: the net,
                           --  Castle.Bodies), and in its bone's frame, body pixels (the box not narrowed)
                           Fx : constant Float := (case F is when Pos_X => 1.0, when Neg_X => 0.0, when Neg_Y => Su,
                                                      when others => 1.0 - Su);
                           Fy : constant Float := (case F is when Pos_X => Su, when Neg_X => 1.0 - Su, when Pos_Y => 1.0,
                                                      when Neg_Y => 0.0, when Pos_Z => Sv, when Neg_Z => 1.0 - Sv);
                           Fz : constant Float := (case F is when Pos_Z => 1.0, when Neg_Z => 0.0, when others => 1.0 - Sv);
                           Ax : constant Float := abs (B.Lo.X + Fx * B.Size.X);        --  out from its middle
                           Y  : constant Float := B.Lo.Y + Fy * B.Size.Y;
                           Z  : constant Float := B.Lo.Z + Fz * B.Size.Z;
                           Side : constant Boolean := F in Pos_X | Neg_X;
                           Ring : constant Boolean := F /= Pos_Y and then F /= Neg_Y;   --  a face a strap goes round
                           Cl : Colour := Coat_C;
                        begin
                           case Ro is
                              when S_Rump | S_Barrel | S_Chest =>
                                 --  darker along the back, a shade down the flank, the belly in shadow
                                 Cl := Tint (Coat_C, (if F = Pos_Z then 0.90 elsif F = Neg_Z then 0.85
                                                      else 0.90 + 0.10 * Fz));
                                 if C = Dun and then F = Pos_Z and then Ax < 0.8 then
                                    Cl := Mane_C;                                 --  a dun's stripe down its back
                                 end if;
                                 if C = Grey and then F /= Neg_Z
                                   and then Castle.Hash.Unit_2 (Unsigned_64 (311), (U0 + U) / 2, (V0 + V) / 2) < 0.30
                                 then
                                    Cl := Tint (Cl, 0.84);                        --  a grey's dapples, two pixels each
                                 end if;
                              when S_Tail =>
                                 Cl := Tint (Mane_C, (if (U0 + U) mod 2 = 0 then 0.92 else 1.06));
                              when S_Mane =>
                                 Cl := Tint (Mane_C, (if (V0 + V) mod 2 = 0 then 0.92 else 1.06));
                              when S_Neck =>
                                 --  the mane falls a little way down each side from the crest, its edge even
                                 if F = Neg_Y or else F = Pos_Z or else (Side and then Fy * B.Size.Y < Sharp_Mane_Fall) then
                                    Cl := Tint (Mane_C, (if (V0 + V) mod 2 = 0 then 0.92 else 1.06));
                                 elsif F = Pos_Y then
                                    Cl := Tint (Coat_C, 0.94);
                                 end if;
                              when S_Cranium =>
                                 if Side and then Y in 1.0 .. 2.0 and then Z in Neck_P + 1.3 .. Neck_P + 2.3 then
                                    Cl := (if Y > 1.5 and then Z > Neck_P + 1.8 then Tint (White, 0.5) else Eye_C);   --  an eye
                                 elsif Ring and then Y in -1.2 .. -0.6 then
                                    Cl := Leather;                                --  the halter over its poll
                                 elsif Side and then Y > -0.6 and then Z in Neck_P - 1.7 .. Neck_P - 1.1 then
                                    Cl := Leather;                                --  and along its cheek
                                 elsif F = Pos_Z and then Y > -0.6 and then Ax < 1.5 - 0.45 * (Y + 0.6) then
                                    Cl := Mane_C;                                 --  the forelock
                                 elsif F = Pos_Z and then C = Bay and then Y in 2.2 .. 3.6 and then Ax < 0.5 + 0.35 * (3.6 - Y)
                                 then
                                    Cl := White;                                  --  a bay's star
                                 elsif F = Pos_Z and then C = Chestnut and then Y > 1.6 and then Ax < 0.75 then
                                    Cl := White;                                  --  a chestnut's blaze
                                 end if;
                              when S_Face =>
                                 if Ring and then Y in Halter_Y - 0.5 .. Halter_Y + 0.6 then
                                    Cl := Leather;                                --  the halter's noseband (at Halter_Y)
                                 elsif Side and then Y < Halter_Y - 0.5 and then Z in Neck_P - 1.7 .. Neck_P - 1.1 then
                                    Cl := Leather;                                --  its cheek strap
                                 elsif F = Pos_Z and then C = Chestnut and then Ax < 0.75 then
                                    Cl := White;
                                 end if;
                              when S_Muzzle =>
                                 Cl := Tint (Coat_C, 0.92);
                                 if F /= Pos_Y and then Y in Halter_Y - 0.5 .. Halter_Y + 0.5 then
                                    Cl := Leather;                                --  the noseband, where it is the muzzle's
                                 elsif F = Pos_Y then
                                    Cl := (if Fz < 0.6 then Nose_C else Mix (Coat_C, Nose_C, 0.45));
                                    if Fz in 0.6 .. 0.85 and then Ax > 0.7 then
                                       Cl := Eye_C;                               --  the nostrils
                                    end if;
                                 elsif F = Pos_Z and then C = Chestnut and then Ax < 1.0 and then Y < 9.6 then
                                    Cl := White;
                                 elsif F /= Neg_Y and then Y > 9.4 then
                                    Cl := Mix (Coat_C, Nose_C, 0.6);              --  the soft of its nose
                                    if Side and then Fz in 0.6 .. 0.85 then
                                       Cl := Eye_C;
                                    end if;
                                 elsif Side and then Y > 8.4 and then Fz in 0.2 .. 0.34 then
                                    Cl := Nose_C;                                 --  its mouth
                                 end if;
                              when S_Ear =>
                                 Cl := (if F = Pos_Y and then Fz < 0.75 then Tint (Coat_C, 0.55)
                                        elsif Fz > 0.67 and then C in Bay | Dun then Mane_C else Coat_C);
                              when S_Upper =>
                                 Cl := Mix (Tint (Coat_C, 0.98), Points, Float'Max (0.0, (0.45 - Fz) / 0.45) ** 2
                                            * (if C = Bay then 1.0 else 0.6));
                                 if C = Dun and then F /= Pos_Z and then F /= Neg_Z and then Fz < 0.4 and then V mod 3 = 0 then
                                    Cl := Mix (Cl, Mane_C, 0.5);                  --  a dun's bars above the knee
                                 end if;
                              when S_Cannon =>
                                 Cl := (if Sock (Legs_Of (Bi)) and then Fz < 0.6 then White else Points);
                              when S_Hoof =>
                                 Cl := (if Sock (Legs_Of (Bi)) then Horn_C else Hoof_C);
                                 if F /= Neg_Z and then F /= Pos_Z and then V = 0 then
                                    Cl := (if Sock (Legs_Of (Bi)) then White else Tint (Points, 1.15));   --  the coronet
                                 end if;
                              when S_Collar =>
                                 Cl := (if F in Pos_Y | Neg_Y and then V in 1 .. Hf - 2 then Pad else Leather);
                              when S_Band =>
                                 Cl := Leather;
                           end case;
                           Skin (V0 + V, U0 + U) := RGBA (Cl (1) * Gr, Cl (2) * Gr, Cl (3) * Gr);
                        end;
                     end loop;
                  end loop;
               end;
            end loop;
         end loop;
      end;
   end Build_Sharp;

   procedure Build (C : Coat; Winter : Boolean; R : out Rig; Skin : out Skin_Pixels;
                    Harnessed : Boolean := True) is
   begin
      if Sharp then
         Build_Sharp (C, Winter, R, Skin);
      else
         Build_As_It_Was (C, Winter, R, Skin);
      end if;
      --  Both rigs put the collar and shaft band last. Keep the nets
      --  packed identically so the face and halter never change.
      pragma Assert (R.Boxes (R.Count - 1).On = Head and then R.Boxes (R.Count).On = Chest);
      if not Harnessed then
         R.Count := R.Count - 2;
      end if;
   end Build;

   procedure Build_Harness (R : out Rig; Skin : out Skin_Pixels) is
   begin
      --  Use the same leather grain whichever coat is seen first.
      Build (Bay, False, R, Skin);
      R.Boxes (1 .. 2) := R.Boxes (R.Count - 1 .. R.Count);
      R.Count := 2;
   end Build_Harness;

end Castle.Horses;
