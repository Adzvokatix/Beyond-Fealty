with Interfaces;    use Interfaces;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Castle.Bodies; use Castle.Bodies;
with Castle.Blocks;
with Castle.Buildings;
with Castle.Poses;  use Castle.Poses;
with Castle.Colors;
with Castle.Domestic;
with Castle.Textures;
with Castle.Mesher;
with Castle.Grading;

with Castle.Piles;

package body Castle.Props is

   Made     : Boolean := False;
   Basket_L : Castle.Figures.Look_Id := 1;

   function RGBA (R, G, B : Integer) return Unsigned_32 is
     (Unsigned_32 (R) or Shift_Left (Unsigned_32 (G), 8) or Shift_Left (Unsigned_32 (B), 16)
      or Shift_Left (Unsigned_32'(255), 24));

   --  A palette colour as a skin texel, brightened by Gain.
   function Hex (H : Castle.Colors.Hex_Code; Gain : Float := 1.0; Alpha : Integer := 255) return Unsigned_32 is
      C : constant Castle.Colors.RGB := Castle.Colors.Of_Hex (H);
      function G (V : Unsigned_8) return Integer is (Integer'Min (255, Integer (Float (V) * Gain)));
   begin
      return Unsigned_32 (G (C.R)) or Shift_Left (Unsigned_32 (G (C.G)), 8) or Shift_Left (Unsigned_32 (G (C.B)), 16)
        or Shift_Left (Unsigned_32 (Alpha), 24);
   end Hex;

   function Basket return Castle.Figures.Look_Id is
      R    : Rig;
      Skin : Skin_Pixels := [others => [others => 0]];
   begin
      if Made then
         return Basket_L;
      end if;
      --  (berries: the first basket, its colours as they were)
      R.Count := 2;
      R.Boxes (1) := (On => Pelvis, Lo => (-3.0, -3.0, 0.0), Size => (6.0, 6.0, 4.0),
                      W => 6, D => 6, H => 4, U => 0, V => 0, Cutout => False, Glow => False, others => <>);
      R.Boxes (2) := (On => Pelvis, Lo => (-2.5, -2.5, 4.0), Size => (5.0, 5.0, 1.0),
                      W => 5, D => 5, H => 1, U => 0, V => 10, Cutout => False, Glow => False, others => <>);
      --  wicker: the weave in alternate texels, a lighter rim along the top
      for F in Face loop
         declare
            U0, V0, Wf, Hf : Natural;
         begin
            Face_Rect (R.Boxes (1), F, U0, V0, Wf, Hf);
            for V in 0 .. Hf - 1 loop
               for U in 0 .. Wf - 1 loop
                  Skin (V0 + V, U0 + U) :=
                    (if F = Neg_Z then RGBA (92, 66, 38)
                     elsif F = Pos_Z then RGBA (70, 50, 30)
                     elsif V = 0 then RGBA (176, 140, 88)
                     elsif (U + V) mod 2 = 0 then RGBA (150, 112, 64) else RGBA (118, 86, 48));
               end loop;
            end loop;
            Face_Rect (R.Boxes (2), F, U0, V0, Wf, Hf);
            for V in 0 .. Hf - 1 loop
               for U in 0 .. Wf - 1 loop
                  declare
                     H : constant Float := Castle.Hash.Unit_2 (77, U0 + U, V0 + V);
                  begin
                     Skin (V0 + V, U0 + U) :=
                       (if H < 0.45 then RGBA (128, 26, 48)
                        elsif H < 0.75 then RGBA (92, 24, 66)
                        elsif H < 0.92 then RGBA (60, 18, 40) else RGBA (70, 104, 52));
                  end;
               end loop;
            end loop;
         end;
      end loop;
      Basket_L := Castle.Figures.New_Look (R, Skin);
      Made := True;
      return Basket_L;
   end Basket;

   Heaped   : array (Heap_Kind) of Castle.Figures.Look_Id := [others => 1];
   Heaped_Made : array (Heap_Kind) of Boolean := [others => False];

   function Basket_Of (Heap : Heap_Kind) return Castle.Figures.Look_Id is
      R    : Rig;
      Skin : Skin_Pixels := [others => [others => 0]];
   begin
      if Heap = Berry_Heap then
         return Basket;
      elsif Heaped_Made (Heap) then
         return Heaped (Heap);
      end if;
      R.Count := 2;
      R.Boxes (1) := (On => Pelvis, Lo => (-3.0, -3.0, 0.0), Size => (6.0, 6.0, 4.0),
                      W => 6, D => 6, H => 4, U => 0, V => 0, Cutout => False, Glow => False, others => <>);
      R.Boxes (2) := (On => Pelvis, Lo => (-2.5, -2.5, 4.0), Size => (5.0, 5.0, 1.0),
                      W => 5, D => 5, H => 1, U => 0, V => 10, Cutout => False, Glow => False, others => <>);
      for F in Face loop
         declare
            U0, V0, Wf, Hf : Natural;
         begin
            Face_Rect (R.Boxes (1), F, U0, V0, Wf, Hf);
            for V in 0 .. Hf - 1 loop
               for U in 0 .. Wf - 1 loop
                  Skin (V0 + V, U0 + U) :=
                    (if F = Neg_Z then RGBA (92, 66, 38)
                     elsif F = Pos_Z then RGBA (70, 50, 30)
                     elsif V = 0 then RGBA (176, 140, 88)
                     elsif (U + V) mod 2 = 0 then RGBA (150, 112, 64) else RGBA (118, 86, 48));
               end loop;
            end loop;
            Face_Rect (R.Boxes (2), F, U0, V0, Wf, Hf);
            for V in 0 .. Hf - 1 loop
               for U in 0 .. Wf - 1 loop
                  declare
                     use Castle.Colors;
                     H : constant Float := Castle.Hash.Unit_2 (79, U0 + U, V0 + V);
                  begin
                     Skin (V0 + V, U0 + U) :=
                       (case Heap is
                           when Vegetable_Heap =>      --  roots, and their greens
                              (if H < 0.3 then Hex (Warm_Copper, 1.2) elsif H < 0.5 then Hex (Salt_Pale)
                               elsif H < 0.65 then Hex (Sand_Tan, 1.2) else Hex (Sprout_Green)),
                           when Apple_Heap =>
                              (if H < 0.55 then Hex (Brightened_Crimson) elsif H < 0.8 then Hex (Heraldic_Crimson)
                               elsif H < 0.92 then Hex (Brightened_Gold) else Hex (Emerald_Lift)),
                           when Grain_Heap =>
                              (if H < 0.5 then Hex (Brightened_Gold) elsif H < 0.85 then Hex (Gilded_Amber)
                               else Hex (Sand_Tan)),
                           when Berry_Heap => 0);
                  end;
               end loop;
            end loop;
         end;
      end loop;
      Heaped (Heap) := Castle.Figures.New_Look (R, Skin);
      Heaped_Made (Heap) := True;
      return Heaped (Heap);
   end Basket_Of;

   Log_Made : Boolean := False;
   Log_L    : Castle.Figures.Look_Id := 1;

   function Log return Castle.Figures.Look_Id is
      R    : Rig;
      Skin : Skin_Pixels := [others => [others => 0]];
   begin
      if Log_Made then
         return Log_L;
      end if;
      R.Count := 1;
      R.Boxes (1) := (On => Pelvis, Lo => (-10.0, -Log_Half_M / Px, 0.0), Size => (20.0, 2.0 * Log_Half_M / Px, 4.0),
                      W => 20, D => 4, H => 4, U => 0, V => 0, Cutout => False, Glow => False, others => <>);
      for F in Face loop
         declare
            U0, V0, Wf, Hf : Natural;
         begin
            Face_Rect (R.Boxes (1), F, U0, V0, Wf, Hf);
            for V in 0 .. Hf - 1 loop
               for U in 0 .. Wf - 1 loop
                  declare
                     H : constant Float := Castle.Hash.Unit_2 (91, U0 + U, V0 + V);
                  begin
                     if F in Pos_X | Neg_X then
                        --  end grain: a pale face, a ring round the middle, bark at the rim
                        declare
                           Rim  : constant Boolean := U = 0 or else V = 0 or else U = Wf - 1 or else V = Hf - 1;
                        begin
                           Skin (V0 + V, U0 + U) :=
                             (if Rim then RGBA (84, 60, 38)
                              elsif H < 0.5 then RGBA (196, 160, 108) else RGBA (176, 140, 92));
                        end;
                     else
                        --  bark: dark, in streaks along the log, a few lighter flecks
                        declare
                           Streak : constant Float := Castle.Hash.Unit_2 (93, (if F in Pos_Z | Neg_Z then V else U), 0);
                           Along  : constant Boolean := F in Pos_Y | Neg_Y;
                           S      : constant Float := (if Along then Castle.Hash.Unit_2 (95, V, 1) else Streak);
                        begin
                           Skin (V0 + V, U0 + U) :=
                             (if H < 0.06 then RGBA (128, 104, 76)
                              elsif S < 0.4 then RGBA (82, 60, 40)
                              elsif S < 0.75 then RGBA (98, 72, 48) else RGBA (70, 50, 34));
                        end;
                     end if;
                  end;
               end loop;
            end loop;
         end;
      end loop;
      Log_L := Castle.Figures.New_Look (R, Skin);
      Log_Made := True;
      return Log_L;
   end Log;

   --  A one-box prop: Paint gives each texel of each face its colour.
   function One_Box
     (Lo, Size : Vec3;
      Paint    : not null access function (F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32;
      Glow     : Boolean := False;
      Casts    : Boolean := True;
      Thin     : Boolean := False)
      return Castle.Figures.Look_Id
   is
      R    : Rig;
      Skin : Skin_Pixels := [others => [others => 0]];
   begin
      R.Count := 1;
      R.Boxes (1) := (On => Pelvis, Lo => Lo, Size => Size,
                      W => Natural (Size.X), D => Natural (Size.Y), H => Natural (Size.Z),
                      U => 0, V => 0, Cutout => False, Glow => Glow, others => <>);
      for F in Face loop
         declare
            U0, V0, Wf, Hf : Natural;
         begin
            Face_Rect (R.Boxes (1), F, U0, V0, Wf, Hf);
            for V in 0 .. Hf - 1 loop
               for U in 0 .. Wf - 1 loop
                  Skin (V0 + V, U0 + U) := Paint (F, U, V, Wf, Hf, Castle.Hash.Unit_2 (97, U0 + U, V0 + V));
               end loop;
            end loop;
         end;
      end loop;
      return Castle.Figures.New_Look (R, Skin, Casts, Thin);
   end One_Box;

   Sheaf_Made, Stone_Made : Boolean := False;
   Sheaf_L, Stone_L : Castle.Figures.Look_Id := 1;

   function Paint_Stone (F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (U, V, Wf, Hf);
      Lit : constant Integer := (if F = Pos_Z then 14 else 0);
   begin
      return (if H < 0.35 then RGBA (118 + Lit, 116 + Lit, 110 + Lit)
              elsif H < 0.8 then RGBA (100 + Lit, 98 + Lit, 94 + Lit) else RGBA (84 + Lit, 82 + Lit, 80 + Lit));
   end Paint_Stone;

   function Paint_Clod (F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (U, V, Wf, Hf);
      use Castle.Colors;
      Gain : constant Float := (if F = Pos_Z then 1.15 else 1.0);
   begin
      return (if H < 0.3 then Hex (Ashen_Brown, Gain) elsif H < 0.75 then Hex (Mudstone, Gain)
              else Hex (Shadow_Earth, Gain));
   end Paint_Clod;

   --  A bowl: turned wood, a darker ring at the lip, the food in it.
   Bowl_Made : Boolean := False;
   Bowl_L : array (Boolean) of Castle.Figures.Look_Id := [others => 1];
   Bowl_Stew_Now : Boolean := False;   --  which bowl Paint_Bowl paints
   function Paint_Bowl (F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      use Castle.Colors;
   begin
      if F = Pos_Z then
         if U = 0 or else V = 0 or else U = Wf - 1 or else V = Hf - 1 then
            return Hex (Weathered_Oak, 2.5);                   --  the lip
         elsif Bowl_Stew_Now then
            return (if H < 0.15 then Hex (Forest_Gold_Green, 1.2)
                    elsif H < 0.25 then Hex (Heraldic_Crimson)
                    elsif H < 0.7 then Hex (Copper_Brown) else Hex (Warm_Umber));
         else
            return (if H < 0.3 then Hex (Heraldic_Crimson, 1.1)  --  berries,
                    elsif H < 0.5 then Hex (Forest_Gold_Green, 1.3)   --  greens,
                    elsif H < 0.75 then Hex (Gilded_Amber)        --  an apple's skin,
                    else Hex (Warm_Umber, 1.1));                  --  roots
         end if;
      elsif F = Neg_Z then
         return Hex (Weathered_Oak, 1.2);
      end if;
      return (if V = 0 then Hex (Weathered_Oak, 2.5)                --  the lip, pale
              elsif H < 0.5 then Hex (Weathered_Oak, 2.2) else Hex (Weathered_Oak, 2.0));   --  turned wood
   end Paint_Bowl;

   procedure Make_Shaped_Bowls;         --  (of three boxes: after Many_Boxes, below)
   function Bowl (Stew : Boolean) return Castle.Figures.Look_Id is
   begin
      if not Bowl_Made and then Bowl_Shape then
         Make_Shaped_Bowls;
         Bowl_Made := True;
      elsif not Bowl_Made then
         for B in Boolean loop
            Bowl_Stew_Now := B;
            Bowl_L (B) := One_Box ((-1.8, -1.8, 0.0), (3.6, 3.6, 1.4), Paint_Bowl'Access);
         end loop;
         Bowl_Made := True;
      end if;
      return Bowl_L (Stew);
   end Bowl;

   Joint_Made, Hide_Made, Arrow_Made : Boolean := False;
   Joint_L, Hide_L, Arrow_L : Castle.Figures.Look_Id := 1;

   function Paint_Hide (F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (U, V, Wf, Hf);
   begin
      if F = Pos_Z then
         return (if H < 0.5 then RGBA (150, 96, 58) else RGBA (136, 86, 50));          --  the hair side
      end if;
      return (if H < 0.5 then RGBA (214, 196, 168) else RGBA (200, 182, 152));        --  the flesh side and edges
   end Paint_Hide;

   function Paint_Arrow (F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (F, U, Wf, Hf, H);
   begin
      --  rows run along the shaft from its top end (the fletching, V small) to the point
      return (if V < 3 then RGBA (220, 220, 210) elsif V >= 13 then RGBA (70, 70, 74) else RGBA (150, 116, 70));
   end Paint_Arrow;

   function Hide return Castle.Figures.Look_Id is
   begin
      if not Hide_Made then
         Hide_L := One_Box ((-4.0, -3.0, 0.0), (8.0, 6.0, 1.0), Paint_Hide'Access);
         Hide_Made := True;
      end if;
      return Hide_L;
   end Hide;

   function Arrow return Castle.Figures.Look_Id is
   begin
      if not Arrow_Made then
         --  along Z in its own box (so a side face's rows run down the shaft); laid
         --  along Y by the frame the game gives it
         Arrow_L := One_Box ((-0.3, -0.3, -14.0), (0.6, 0.6, 14.0), Paint_Arrow'Access);
         Arrow_Made := True;
      end if;
      return Arrow_L;
   end Arrow;

   --  Cloaks: a folded one and a spread one of each colour asked for (the
   --  band's cloaks are of a handful of wools).
   Max_Cloaks : constant := 12;
   type Cloak_Looks is record
      C      : RGB;
      Folded : Castle.Figures.Look_Id := 1;
      Spread : Castle.Figures.Look_Id := 1;
   end record;
   Cloaks   : array (1 .. Max_Cloaks) of Cloak_Looks;
   N_Cloaks : Natural := 0;

   function Wool (C : RGB; Gain : Float) return Unsigned_32 is
      function B8 (F : Float) return Integer is (Integer (Float'Max (0.0, Float'Min (255.0, F * Gain * 255.0))));
   begin
      return RGBA (B8 (C.R), B8 (C.G), B8 (C.B));
   end Wool;

   --  A look of boxes all of one wool: woven (a little lighter and darker,
   --  texel by texel), a lighter hem along the rim of each top.
   function Wool_Look (C : RGB; R0 : Rig) return Castle.Figures.Look_Id is
      R    : Rig := R0;
      Skin : Skin_Pixels := [others => [others => 0]];
      V_At : Natural := 0;
   begin
      for K in 1 .. R.Count loop
         R.Boxes (K).W := Natural (R.Boxes (K).Size.X);
         R.Boxes (K).D := Natural (R.Boxes (K).Size.Y);
         R.Boxes (K).H := Natural (R.Boxes (K).Size.Z);
         R.Boxes (K).U := 0;
         R.Boxes (K).V := V_At;
         V_At := V_At + R.Boxes (K).D + R.Boxes (K).H;
         for F in Face loop
            declare
               U0, V0, Wf, Hf : Natural;
            begin
               Face_Rect (R.Boxes (K), F, U0, V0, Wf, Hf);
               for V in 0 .. Hf - 1 loop
                  for U in 0 .. Wf - 1 loop
                     declare
                        H   : constant Float := Castle.Hash.Unit_2 (131, U0 + U, V0 + V);
                        Hem : constant Boolean :=
                          F = Pos_Z and then (U = 0 or else V = 0 or else U = Wf - 1 or else V = Hf - 1);
                     begin
                        Skin (V0 + V, U0 + U) :=
                          Wool (C, (if Hem then 1.22 elsif F = Neg_Z then 0.8 else 0.9 + 0.2 * H));
                     end;
                  end loop;
               end loop;
            end;
         end loop;
      end loop;
      return Castle.Figures.New_Look (R, Skin, True, False);
   end Wool_Look;

   function Cloak_Slot (C : RGB) return Positive is
      Folded, Spread : Rig;
   begin
      for K in 1 .. N_Cloaks loop
         if abs (Cloaks (K).C.R - C.R) + abs (Cloaks (K).C.G - C.G) + abs (Cloaks (K).C.B - C.B) < 0.02 then
            return K;
         end if;
      end loop;
      if N_Cloaks = Max_Cloaks then
         return 1;                                   --  (more wools than there is room for: the first)
      end if;
      --  folded: three thicknesses of cloth, 45 x 30 cm
      Folded.Count := 2;
      Folded.Boxes (1) := (On => Pelvis, Lo => (-4.5, -3.0, 0.0), Size => (9.0, 6.0, 1.0), others => <>);
      Folded.Boxes (2) := (On => Pelvis, Lo => (-4.0, -3.0, 1.0), Size => (8.0, 5.0, 1.0), others => <>);
      --  spread over a sleeper on its side: over its shoulders and its
      --  body, and lower over its legs drawn up
      Spread.Count := 2;
      Spread.Boxes (1) := (On => Pelvis, Lo => (-5.0, -7.0, 0.0), Size => (18.0, 15.0, 12.0), Round => 3.0, others => <>);
      Spread.Boxes (2) := (On => Pelvis, Lo => (-14.0, -7.5, 0.0), Size => (14.0, 16.0, 11.0), Round => 3.0, others => <>);
      N_Cloaks := N_Cloaks + 1;
      Cloaks (N_Cloaks) := (C => C, Folded => Wool_Look (C, Folded), Spread => Wool_Look (C, Spread));
      return N_Cloaks;
   end Cloak_Slot;

   function Cloak_Folded (C : RGB) return Castle.Figures.Look_Id is (Cloaks (Cloak_Slot (C)).Folded);
   function Cloak_Spread (C : RGB) return Castle.Figures.Look_Id is (Cloaks (Cloak_Slot (C)).Spread);

   --  Cut ends and streaks of straw on the bed and rolled camp bundles.
   function Paint_Pallet (F : Face; U, V, Wf, Hf : Natural; H : Float; Bundle : Natural := 0) return Unsigned_32 is
      pragma Unreferenced (Wf, Hf);
      use Castle.Colors;
      Grain : constant Float := 0.90 + 0.20 * H;
   begin
      if F in Pos_X | Neg_X then
         return Hex (Sand_Tan, 0.84 + 0.40 * H);
      end if;
      return Hex (Thatch_Straw, Grain *
        (if H < 0.10 then 0.78 else 1.02 + 0.42 * Castle.Hash.Unit_2 (211, (U + V) / 3, 5 * Bundle + V)));
   end Paint_Pallet;

   function Stone return Castle.Figures.Look_Id is
   begin
      if not Stone_Made then
         Stone_L := One_Box ((-2.0, -1.5, 0.0), (4.0, 3.0, 3.0), Paint_Stone'Access);
         Stone_Made := True;
      end if;
      return Stone_L;
   end Stone;

   Clod_Made : Boolean := False;
   Clod_L    : Castle.Figures.Look_Id := 1;

   function Clod return Castle.Figures.Look_Id is
   begin
      if not Clod_Made then
         Clod_L := One_Box ((-2.5, -2.5, 0.0), (5.0, 5.0, 4.0), Paint_Clod'Access);
         Clod_Made := True;
      end if;
      return Clod_L;
   end Clod;

   ------------------------------------------------------------------ the camp

   Seat_Made, Crossbar_Made, Pot_Made, Embers_Made, Ashes_Made : Boolean := False;
   Seat_L, Crossbar_L, Embers_L, Ashes_L : Castle.Figures.Look_Id := 1;
   Pot_L : array (Boolean) of Castle.Figures.Look_Id := [others => 1];

   function Paint_Seat (F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      use Castle.Colors;
   begin
      if F in Pos_X | Neg_X then                       --  sawn ends: pale wood, rings, bark rim
         declare
            Rim : constant Boolean := U = 0 or else V = 0 or else U = Wf - 1 or else V = Hf - 1;
            Ring : constant Boolean := (U = Wf / 2 or else V = Hf / 2) and then not Rim;
         begin
            return (if Rim then Hex (Dark_Bark)
                    elsif Ring then Hex (Sand_Tan, 0.85)
                    elsif H < 0.5 then Hex (Gilded_Amber, 0.95) else Hex (Sand_Tan, 1.15));
         end;
      elsif F = Pos_Z and then V in Hf / 2 - 1 .. Hf / 2 then   --  the top worn smooth where people sit
         return (if H < 0.5 then Hex (Weathered_Oak, 1.35) else Hex (Mudstone, 1.2));
      else
         declare
            S : constant Float := Castle.Hash.Unit_2 (131, (if F in Pos_Z | Neg_Z then V else 0) + 7 * V, 3);
         begin
            return (if H < 0.07 then Hex (Ashen_Brown, 1.3)
                    elsif S < 0.45 then Hex (Weathered_Oak) elsif S < 0.8 then Hex (Dark_Bark) else Hex (Mudstone));
         end;
      end if;
   end Paint_Seat;

   function Seat return Castle.Figures.Look_Id is
   begin
      if not Seat_Made then
         Seat_L := One_Box ((-10.0, -3.5, 0.0), (20.0, 7.0, 7.0), Paint_Seat'Access);
         Seat_Made := True;
      end if;
      return Seat_L;
   end Seat;

   --  Several boxes, each painted by Paint, in one look.
   type Box_Spec is record
      Lo, Size : Vec3;
      Glow     : Boolean := False;
      On       : Bone := Pelvis;          --  the bone it hangs on (a prop of one piece: all on the first)
      Round    : Float := Auto_Round;
      Taper    : Float := 0.0;
   end record;
   type Box_Specs is array (Positive range <>) of Box_Spec;

   --  (Fill: what the skin is where no face of a box lies.  Nothing is drawn of it close to, but far
   --  off the sampler takes in what lies round a face: left clear and black, a large flat face shows
   --  a dark rim.)
   function Many_Boxes
     (Specs : Box_Specs;
      Paint : not null access function (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float)
                                        return Unsigned_32;
      Fill  : Unsigned_32 := 0;
      Roof  : Boolean := False;
      Casts : Boolean := True;
      Texels_Per_Px : Positive := 1)
      return Castle.Figures.Look_Id
   is
      R    : Rig;
      Skin : Skin_Pixels := [others => [others => Fill]];
      U_At : Natural := 0;
      V_At : Natural := 0;
      Row_H : Natural := 0;
   begin
      --  Release builds omit index checks. Enforce this before
      --  writing even the first box into a fixed-size rig.
      if Specs'Length > R.Boxes'Length then
         raise Program_Error with "too many boxes for one prop rig";
      end if;
      R.Count := Specs'Length;
      for K in Specs'Range loop
         declare
            W : constant Natural := Texels_Per_Px * Natural'Max (1, Natural (Float'Ceiling (Specs (K).Size.X)));
            D : constant Natural := Texels_Per_Px * Natural'Max (1, Natural (Float'Ceiling (Specs (K).Size.Y)));
            Hh : constant Natural := Texels_Per_Px * Natural'Max (1, Natural (Float'Ceiling (Specs (K).Size.Z)));
            Net_W : constant Natural := 2 * (W + D);
            Net_H : constant Natural := Hh + 2 * D;
         begin
            if U_At + Net_W > Skin'Length (2) then          --  next row of nets
               U_At := 0;
               V_At := V_At + Row_H;
               Row_H := 0;
            end if;
            R.Boxes (K - Specs'First + 1) :=
              (On => Specs (K).On, Lo => Specs (K).Lo, Size => Specs (K).Size, W => W, D => D, H => Hh,
               U => U_At, V => V_At, Cutout => False, Glow => Specs (K).Glow,
               Round => Specs (K).Round, Taper => Specs (K).Taper, Round_Ends => 0.0);
            U_At := U_At + Net_W;
            Row_H := Natural'Max (Row_H, Net_H);
            if Net_W > Skin'Length (2) or else V_At + Row_H > Skin'Length (1) then
               raise Program_Error with "a prop's boxes do not fit one skin: make it of several looks";
            end if;
         end;
      end loop;
      for K in Specs'Range loop
         for F in Face loop
            declare
               U0, V0, Wf, Hf : Natural;
            begin
               Face_Rect (R.Boxes (K - Specs'First + 1), F, U0, V0, Wf, Hf);
               for V in 0 .. Hf - 1 loop
                  for U in 0 .. Wf - 1 loop
                     Skin (V0 + V, U0 + U) :=
                       Paint (K - Specs'First + 1, F, U, V, Wf, Hf, Castle.Hash.Unit_2 (Castle.Hash.U64 (101 + K), U0 + U, V0 + V));
                  end loop;
               end loop;
            end;
         end loop;
      end loop;
      return Castle.Figures.New_Look
        (R, Skin, Casts => Casts, Thatch => Roof and then Castle.Mesher.Full_Thatch and then Castle.Mesher.Ragged_Surface);
   end Many_Boxes;

   type Bee_Part is (Straw_Coil, Hive_Wood, Water_Dish, Honey_Crock, Open_Crock, Bound_Wax, Flying_Bee, Swarm_Cluster);
   Bee_Made : array (Bee_Part) of Boolean := [others => False];
   Bee_Looks : array (Bee_Part) of Castle.Figures.Look_Id := [others => 1];
   function Bee_Look (Part : Bee_Part) return Castle.Figures.Look_Id is separate;
   function Honey_Jar (Covered : Boolean := True) return Castle.Figures.Look_Id is
     (Bee_Look (if Covered then Honey_Crock else Open_Crock));
   function Wax_Cakes return Castle.Figures.Look_Id is (Bee_Look (Bound_Wax));

   procedure Put_Hive_Boards (Base : Frame) is
      --  Keep the cloth dry on four short boards across two battens.
      Timber : Castle.Figures.Placements (1 .. 6);
      Up : constant Vec3 := Base.Z * (Castle.Piles.Hive_Boards_M / 2.0);
   begin
      for J in 1 .. 2 loop
         Timber (J) := (Base.Y * (-0.09 / (4.0 * Px)), Base.X * 0.85, Up * (1.0 / (2.0 * Px)),
                        Base.O + Base.Y * (if J = 1 then -0.32 else 0.32) + Up * 0.5);
      end loop;
      for J in 1 .. 4 loop
         Timber (2 + J) := (Base.X * (0.216 / (4.0 * Px)), Base.Y * 0.9, Up * (1.0 / (2.0 * Px)),
                            Base.O + Base.X * ((Float (J) - 2.5) * 0.225) + Up * 1.5);
      end loop;
      Castle.Figures.Add_Rigid (Bee_Look (Hive_Wood), Timber);
   end Put_Hive_Boards;

   --  Give the keeper's hands and the rising straw the same profile.
   Coils : constant array (0 .. 11) of Float :=
     [Skep_Radius_M, 0.254, Skep_Radius_M, 0.258, 0.252, 0.247, 0.239, 0.227, 0.207, 0.177, 0.134, 0.082];
   Coil_M : constant Float := Skep_Height_M / Float (Coils'Last);
   function Course (Fraction : Float) return Natural is
     (Natural (Float'Ceiling (Float (Coils'Last) * Float'Max (0.0, Float'Min (Fraction, 1.0)))));
   function Skep_Top (Fraction : Float) return Float is (Float (Course (Fraction)) * Coil_M);
   function Skep_Radius (Fraction : Float) return Float is (Coils (Course (Fraction)));
   procedure Put_Skep (F : Frame; Fraction : Float := 1.0) is separate;
   procedure Put_Apiary (Base : Frame; Raising, Weaving : Float;
                         Skeps, Occupied, Selected : Natural; Tilt : Float; Flying : Boolean; Seconds : Float;
                         Missing : Natural := 0) is separate;
   procedure Put_Swarm (Branch : Vec3; Seconds : Float) is separate;
   Tool_Made : array (Bee_Tool) of Boolean := [others => False];
   Tool_Looks : array (Bee_Tool) of Castle.Figures.Look_Id := [others => 1];
   function Keeper_Tool (Part : Bee_Tool) return Castle.Figures.Look_Id is separate;

   function Joint return Castle.Figures.Look_Id is
      function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
         pragma Unreferenced (U, V, Wf, Hf);
         use Castle.Colors;
      begin
         if Box >= 4 then
            return Hex (Thatch_Straw, 1.45 + 0.15 * H);
         elsif Box = 3 or else (F = Neg_Y and then H < 0.18) then
            return Hex (Daub_Clay, 1.13);
         elsif F = Neg_Y then
            return Hex (Brightened_Crimson, 0.92 + 0.25 * H);
         else
            return Hex (Burgundy_Velvet, 1.08 + 0.32 * H);
         end if;
      end Paint;
   begin
      if not Joint_Made then
         Joint_L := Many_Boxes
           ([(Lo => (-2.0, -1.6, 0.0), Size => (4.0, 2.5, 2.5), Round => 0.85, others => <>),
             (Lo => (-1.4,  0.4, 0.2), Size => (2.7, 1.2, 2.1), others => <>),
             (Lo => (-0.7,  1.4, 0.7), Size => (1.2, 0.8, 1.1), others => <>),
             (Lo => (-1.3, -1.7, 0.0), Size => (0.3, 2.7, 2.6), others => <>),
             (Lo => ( 0.9, -1.7, 0.0), Size => (0.3, 2.7, 2.6), others => <>)], Paint'Access);
         Joint_Made := True;
      end if;
      return Joint_L;
   end Joint;

   Tub_Made : Boolean := False;
   Tub_L, Linen_L : Castle.Figures.Look_Id := 1;
   procedure Put_Tub (Base : Frame; Opening : Float) is separate;
   Meat_Rail_Made : Boolean := False;
   Post_L, Bar_L, Fly_L, Flank_L, Loop_L : Castle.Figures.Look_Id := 1;
   procedure Put_Meat_Rail (Base : Frame; Pounds : Natural; Unhook : Float) is separate;

   type Pack_Piece is (Rack, Staves, Bolt, Bedroll, Chest_Lid);
   Packs : array (Pack_Piece) of Castle.Figures.Look_Id := [others => 1];
   Packs_Made : Boolean := False;
   procedure Make_Packs is separate;
   procedure Put_Pack (Ground : Vec3; Turn : Float; Kind : Castle.Caravan.Camp_Load) is
      use Castle.Caravan;
   begin
      if not Packs_Made then
         Make_Packs;
      end if;
      Put (Packs (case Kind is when Fly => Bolt, when Poles => Staves, when Blankets => Bedroll), Ground, Turn);
   end Put_Pack;

   --  The tool rack taken apart, and the chest once its lid is up.
   type Road_Piece is (Post_Row, Half_Sill, Shelf_Parts, Open_Chest);
   Road_Made : array (Road_Piece) of Boolean := [others => False];
   Road_Looks : array (Road_Piece) of Castle.Figures.Look_Id := [others => 1];
   function Road_Look (Part : Road_Piece) return Castle.Figures.Look_Id is separate;

   procedure Put_Packs (Ground : Vec3; Turn : Float; Baggage, Cask : Boolean;
                       Left : Castle.Caravan.Stacks := Castle.Caravan.Full_Rack; Secured : Boolean := True;
                       Cargo : Castle.Caravan.Rack_Cargo := [others => True]) is separate;

   type Saddle_Piece is (Red_Cloth, Blue_Cloth, Rein);
   Tack_L : array (Saddle_Piece) of Castle.Figures.Look_Id := [others => 1];
   Tack_Ready : array (Boolean) of Boolean := [others => False];
   function Saddle_Seat (Lord : Boolean) return Castle.Figures.Look_Id is separate;
   procedure Put_Saddle (Seat, Head_Bone : Frame; Rider : Frames; Mounted, Lord : Boolean; Down : Float) is separate;
   Saddle_Arm_L : Castle.Figures.Look_Id := 1;
   Saddle_Arm_Made : Boolean := False;
   procedure Put_Stored_Saddle (Anchor : Frame; Lord : Boolean) is separate;

   type Canvas_Part is (Support, Spar, Cord, Bundle, Straw_Roll, Madder, Woad, Moss);
   Canvas_L : array (Canvas_Part) of Castle.Figures.Look_Id := [others => 1];
   type Tent_Trim is (Gable, Valance, Curtain, Tieback, Finial, Peg, Pennon);
   Tent_Parts : array (Canvas_Part range Madder .. Moss, Tent_Trim) of Castle.Figures.Look_Id;
   Tent_Made : Boolean := False;
   procedure Put_Tent (Base : Frame; Width, Depth : Float; Mark : Positive;
                       Cleared : Boolean; Packed : Natural; Outside : Boolean := False;
                       Ground : access function (X, Y, Near_Z : Float) return Float := null;
                       Raising : Float := 1.0; Folding : Float := 0.0;
                       Rolled : Castle.Canvas.Bed_Rolls := [others => False]) is separate;

   --  A tight waist under two laps of straw rope, blunt butts and
   --  uneven ears. Keep the same footprint on the shoulder and stack.
   function Sheaf return Castle.Figures.Look_Id is
      function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
         pragma Unreferenced (Wf, Hf);
         use Castle.Colors;
         Light : constant Float := (if (V + Box) mod 3 = 0 then 1.07 else 0.93) + H * 0.10;
      begin
         if Box >= 8 then
            return Hex (Warm_Umber, (if (U + V) mod 2 = 0 then 1.35 else 1.12));
         elsif F = Neg_X then
            return (if H < 0.5 then RGBA (150, 122, 60) else RGBA (118, 92, 44));
         elsif F = Pos_X or else (Box in 5 .. 7 and then H > 0.7) then
            return Hex (Brightened_Gold, Light);
         else
            return Hex (Thatch_Straw, Light * (if Box in 3 .. 4 then 1.18 else 1.37));
         end if;
      end Paint;
      Half : constant Float := Sheaf_Half_M / Px;
   begin
      if not Sheaf_Made then
         Sheaf_L := Many_Boxes
           ([(Lo => (-7.8, -1.9, 0.51), Size => (14.9, 3.8, 3.98), Round => 0.68, others => <>),
             (Lo => (-7.9, -1.4, 0.10), Size => (15.5, 2.8, 1.00), Round => 0.29, others => <>),
             (Lo => (-8.0, -2.3, 1.44), Size => (6.6, 4.6, 1.91), Round => 0.52, others => <>),
             (Lo => (-7.7, -1.5, 3.80), Size => (6.8, 3.1, 1.00), Round => 0.34, others => <>),
             (Lo => (1.05, -2.4, 1.10), Size => (6.95, 1.53, 2.37), Round => 0.48, others => <>),
             (Lo => (1.26, 0.76, 1.17), Size => (6.22, 1.64, 2.59), Round => 0.45, others => <>),
             (Lo => (0.93, -1.2, 3.88), Size => (6.93, 2.7, 1.02), Round => 0.32, others => <>),
             (Lo => (-0.81, -Half, 0.0), Size => (0.78, Half * 2.0, 5.0), Round => 0.29, others => <>),
             (Lo => (0.03, -Half, 0.0), Size => (0.78, Half * 2.0, 5.0), Round => 0.29, others => <>),
             (Lo => (-0.63, -0.78, 4.68), Size => (1.36, 1.24, 0.64), Round => 0.25, others => <>)],
            Paint'Access);
         Sheaf_Made := True;
      end if;
      return Sheaf_L;
   end Sheaf;

   --  The bowl shaped (Bowl_Shape): a foot (box 1), a body narrowing to it from the lip (2), the food heaped
   --  in it (3).  4.4 px across at the lip, 1.8 px from its foot to its lip.
   function Paint_Shaped_Bowl (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      use Castle.Colors;
   begin
      if Box = 3 then                                           --  the food
         if Bowl_Stew_Now then
            return (if H < 0.15 then Hex (Forest_Gold_Green, 1.2)
                    elsif H < 0.25 then Hex (Heraldic_Crimson)
                    elsif H < 0.7 then Hex (Copper_Brown) else Hex (Warm_Umber));
         end if;
         return (if H < 0.3 then Hex (Heraldic_Crimson, 1.1) elsif H < 0.5 then Hex (Forest_Gold_Green, 1.3)
                 elsif H < 0.75 then Hex (Gilded_Amber) else Hex (Warm_Umber, 1.1));
      elsif Box = 1 or else F = Neg_Z then                      --  the foot, and under the body
         return Hex (Weathered_Oak, 1.6);
      elsif F = Pos_Z then                                      --  the lip round the food
         return (if U = 0 or else V = 0 or else U = Wf - 1 or else V = Hf - 1 then Hex (Weathered_Oak, 2.6)
                 else Hex (Warm_Umber));
      end if;
      return (if V = 0 then Hex (Weathered_Oak, 2.6)             --  the lip, pale
              elsif H < 0.5 then Hex (Weathered_Oak, 2.2) else Hex (Weathered_Oak, 2.0));   --  turned wood
   end Paint_Shaped_Bowl;

   procedure Make_Shaped_Bowls is
   begin
      for B in Boolean loop
         Bowl_Stew_Now := B;
         Bowl_L (B) := Many_Boxes
           ([(Lo => (-1.0, -1.0, 0.0), Size => (2.0, 2.0, 0.5), Round => 0.2, others => <>),
             (Lo => (-2.2, -2.2, 0.4), Size => (4.4, 4.4, 1.4), Round => 0.6, Taper => 0.45, others => <>),
             (Lo => (-1.6, -1.6, 1.5), Size => (3.2, 3.2, 0.6), Round => 0.28, others => <>)],
            Paint_Shaped_Bowl'Access, Fill => Hex (Castle.Colors.Weathered_Oak, 2.2));
      end loop;
   end Make_Shaped_Bowls;

   --  Both halves share a single look for each face of the wool.
   --  Give the reverse smaller texels at the very same panel size.
   type Tile_Looks is array (Boolean) of Castle.Figures.Look_Id;
   Tile_Px : constant array (Boolean) of Float := [2.0, 8.0];
   Tile_Thick_Px : constant := 0.5;
   Max_Cloth_Wools : constant := 16;
   Cloth_Wools : array (1 .. Max_Cloth_Wools) of RGB;
   Cloth_Tiles : array (1 .. Max_Cloth_Wools) of Tile_Looks;
   N_Cloth_Wools : Natural := 0;

   function Tiles_Of (C : RGB) return Tile_Looks is
      function Make_Face (Inside_Up : Boolean) return Castle.Figures.Look_Id is
         Specs : Box_Specs (1 .. 15);
         Side : constant Float := Tile_Px (Inside_Up);
         function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
         begin
            if not Inside_Up then
               return Wool (C, (if F = Neg_Z then 0.84 else 0.95 + 0.03 * H));
            elsif F not in Neg_Z | Pos_Z then
               return Wool (C, 0.78 + 0.15 * H);
            end if;
            --  Follow the weft across panel seams. One broad and two
            --  narrow changes of yarn, then a hem at each short end.
            declare
               X : constant Natural := (Box - 1) mod 5 * Wf + (Wf - 1 - U);
               Y : constant Natural := (Box - 1) / 5 * Hf + (if F = Neg_Z then Hf - 1 - V else V);
               Selvedge : constant Boolean := X = 0 or else X = 5 * Wf - 1;
               Undyed : constant RGB := (0.83, 0.78, 0.66);
               Light : constant Float :=
                 (if Selvedge or else Y in 0 | 3 | 7 | 8 | 10 then 0.0
                  elsif Y in 1 | 4 .. 6 | 9 then 1.0
                  else 0.39);
               Yarn : constant RGB := (C.R + (Undyed.R - C.R) * Light,
                                       C.G + (Undyed.G - C.G) * Light,
                                       C.B + (Undyed.B - C.B) * Light);
               Twill : constant Float := (if (X + Y) mod 4 < 2 then 1.05 else 0.95);
               Hem : constant Float := (if Y in 1 | 5 then 1.10 elsif Y in 0 | 2 | 7 then 0.75 else 1.0);
            begin
               return Wool (Yarn, Hem * Twill * (0.95 + 0.12 * H));
            end;
         end Paint;
      begin
         for K in Specs'Range loop
            Specs (K) := (Lo => (0.0, 0.0, 0.0), Size => (Side, Side, Tile_Thick_Px), On => Bone'Val (K - 1),
                          Round => 0.0, others => <>);
         end loop;
         return Many_Boxes (Specs, Paint'Access);
      end Make_Face;
   begin
      for K in 1 .. N_Cloth_Wools loop
         if abs (Cloth_Wools (K).R - C.R) + abs (Cloth_Wools (K).G - C.G) + abs (Cloth_Wools (K).B - C.B) < 0.02 then
            return Cloth_Tiles (K);
         end if;
      end loop;
      declare
         T : constant Tile_Looks := [Make_Face (False), Make_Face (True)];
      begin
         if N_Cloth_Wools < Max_Cloth_Wools then
            N_Cloth_Wools := N_Cloth_Wools + 1;
            Cloth_Wools (N_Cloth_Wools) := C;
            Cloth_Tiles (N_Cloth_Wools) := T;
         end if;
         return T;
      end;
   end Tiles_Of;

   procedure Put_Cloth (C : Castle.Cloth.Cloth_Id; Colour : RGB;
                        Pivot : Vec3 := (0.0, 0.0, 0.0); Radians : Float := 0.0;
                        Inside_Up : Boolean := False) is
      Tc : constant Float := (if Radians = 0.0 then 1.0 else Cos (Radians));
      Ts : constant Float := (if Radians = 0.0 then 0.0 else Sin (Radians));
      function Point (C : Castle.Cloth.Cloth_Id; I, J : Positive) return Vec3 is
         P : constant Vec3 := Castle.Cloth.Point (C, I, J);
      begin
         return (if Radians = 0.0 then P
                 else (Pivot.X + Tc * (P.X - Pivot.X) - Ts * (P.Y - Pivot.Y),
                       Pivot.Y + Ts * (P.X - Pivot.X) + Tc * (P.Y - Pivot.Y), P.Z));
      end Point;
      use Castle.Cloth;
      T  : constant Castle.Figures.Look_Id := Tiles_Of (Colour) (Inside_Up);
      W  : constant Float := Tile_Px (Inside_Up) * Px;
      Fs : array (1 .. 2) of Frames;
      K  : Natural := 0;
      Over : constant := 1.1;            --  each panel a little wider than its four points, so that none parts
      Thick : constant := 0.014;         --  metres
   begin
      for J in 1 .. Nv - 1 loop
         for I in 1 .. Nu - 1 loop
            declare
               P00 : constant Vec3 := Point (C, I, J);
               P10 : constant Vec3 := Point (C, I + 1, J);
               P01 : constant Vec3 := Point (C, I, J + 1);
               P11 : constant Vec3 := Point (C, I + 1, J + 1);
               Eu  : constant Vec3 := ((P10 - P00) + (P11 - P01)) * (0.5 * Over);
               Ev  : constant Vec3 := ((P01 - P00) + (P11 - P10)) * (0.5 * Over);
               Ctr : constant Vec3 := (P00 + P10 + P01 + P11) * 0.25;
               N   : constant Vec3 := Cross (Eu, Ev);
               Nl  : constant Float := Sqrt (Dot (N, N));
               Nz  : constant Vec3 := (if Nl > 1.0e-6 then N * (1.0 / Nl) else (0.0, 0.0, 1.0));
               --  Rotate the second half about its normal. Both hems
               --  face out, and one skin serves both ends.
               Flip : constant Boolean := Inside_Up and then K >= 15;
               Index : constant Natural := (if Flip then 29 - K else K mod 15);
               Scale : constant Float := (if Flip then -1.0 / W else 1.0 / W);
               X   : constant Vec3 := Eu * Scale;
               Y   : constant Vec3 := Ev * Scale;
               Z   : constant Vec3 := Nz * (Thick / (Tile_Thick_Px * Px));
            begin
               K := K + 1;
               Fs ((K - 1) / 15 + 1) (Bone'Val (Index)) :=
                 (X => X, Y => Y, Z => Z,
                  O => Ctr - X * (0.5 * W) - Y * (0.5 * W) - Z * (0.5 * Tile_Thick_Px * Px));
            end;
         end loop;
      end loop;
      Castle.Figures.Add (T, Fs (1));
      Castle.Figures.Add (T, Fs (2));
   end Put_Cloth;


   function Paint_Crossbar (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (U, Wf, Hf);
      use Castle.Colors;
   begin
      if Box = 5 then                                     --  the hook: iron
         return (if H < 0.5 then Hex (Iron) else Hex (Charcoal));
      elsif F in Pos_Z | Neg_Z and then Box /= 3 then     --  cut ends of the posts and forks
         return Hex (Sand_Tan);
      end if;
      return (if H < 0.1 then Hex (Ashen_Brown, 1.2)
              elsif (V + Box) mod 3 = 0 then Hex (Dark_Bark) else Hex (Weathered_Oak));
   end Paint_Crossbar;

   function Crossbar return Castle.Figures.Look_Id is
   begin
      if not Crossbar_Made then
         Crossbar_L := Many_Boxes
           ([(Lo => (-15.5, -0.6, 0.0), Size => (1.2, 1.2, 23.0), Glow => False, others => <>),     --  the posts, 1.5 m apart
             (Lo => (14.3, -0.6, 0.0), Size => (1.2, 1.2, 23.0), Glow => False, others => <>),
             (Lo => (-16.5, -0.5, 23.5), Size => (33.0, 1.0, 1.0), Glow => False, others => <>),   --  the bar on their forks
             (Lo => (-16.0, -0.8, 22.0), Size => (1.0, 1.6, 2.4), Glow => False, others => <>),    --  the forks
             (Lo => (-0.3, -0.3, 17.0), Size => (0.6, 0.6, 6.5), Glow => False, others => <>),     --  the hook and chain
             (Lo => (15.0, -0.8, 22.0), Size => (1.0, 1.6, 2.4), Glow => False, others => <>)],
            Paint_Crossbar'Access);
         Crossbar_Made := True;
      end if;
      return Crossbar_L;
   end Crossbar;

   Spadeful_Made : Boolean := False;
   Spadeful_L : Castle.Figures.Look_Id := 1;
   function Spadeful return Castle.Figures.Look_Id is
      function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
         pragma Unreferenced (Box);
      begin
         return Paint_Clod (F, U, V, Wf, Hf, H);
      end Paint;
   begin
      if not Spadeful_Made then
         Spadeful_L := Many_Boxes
           ([(Lo => (-1.8, -0.95, -1.65), Size => (3.6, 1.3, 3.3), Round => 0.45, others => <>),
             (Lo => (-1.2,  0.15, -1.10), Size => (2.1, 0.9, 1.8), Round => 0.35, others => <>),
             (Lo => ( 0.6, -0.45,  0.25), Size => (1.0, 1.1, 1.6), Round => 0.3, others => <>)],
            Paint'Access);
         Spadeful_Made := True;
      end if;
      return Spadeful_L;
   end Spadeful;

   --  A spade: the blade (wood), its iron edge, the haft, the crutch.
   Shovel_Made : Boolean := False;
   Shovel_L    : Castle.Figures.Look_Id := 1;
   function Paint_Shovel (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (F, U, Wf, Hf);
      use Castle.Colors;
   begin
      case Box is
         when 1 => return (if V = 0 then Hex (Weathered_Oak, 1.2)            --  the blade, its top darker
                           elsif H < 0.5 then Hex (Weathered_Oak, 1.75) else Hex (Weathered_Oak, 1.6));
         when 2 | 6 => return (if H < 0.5 then Hex (Iron, 1.1) else Hex (Silvered_Steel, 0.8));   --  the edge
         when others => return (if H < 0.4 then Hex (Weathered_Oak, 2.0) else Hex (Weathered_Oak, 1.85));   --  ash
      end case;
   end Paint_Shovel;

   function Shovel return Castle.Figures.Look_Id is
   begin
      if not Shovel_Made then
         Shovel_L := Many_Boxes
           ([(Lo => (-2.0, -0.25, 0.8), Size => (4.0, 0.5, 4.8), Round => 0.2, others => <>),     --  the blade
             (Lo => (-2.05, -0.3, 0.0), Size => (4.1, 0.6, 0.9), Round => 0.15, others => <>),    --  its iron edge
             (Lo => (-0.35, -0.35, 5.2), Size => (0.7, 0.7, 15.8), Round => 0.3, others => <>),   --  the haft
             (Lo => (-1.7, -0.35, 20.4), Size => (3.4, 0.7, 0.7), Round => 0.3, others => <>),   --  the crutch
             (Lo => (-0.55, -0.42, 3.7), Size => (1.1, 0.84, 3.4), Round => 0.2, others => <>),   --  socket
             (Lo => (-0.6, -0.45, 6.2), Size => (1.2, 0.9, 0.55), Round => 0.2, others => <>)],  --  band
            Paint_Shovel'Access);
         Shovel_Made := True;
      end if;
      return Shovel_L;
   end Shovel;

   --  A wooden mallet, a ridged thatcher's paddle and the small section
   --  being fitted. The top of each piece meets the tool at Work_Top.
   type Kit_Part is (Maul, Paddle, Post, Joint_Peg, Bunch, Rack, Pick, Reaping_Hook, Grass_Heads, Grain_Heads, Spoon, Bench,
                     Spoon_Blank, Staves, Roll_Parts, Chisel, Scoop, Stave, Haft,
                     Shavings, Open_Pail, Paddle_Blank, Trade_Board,
                     Uprights, Bracket, Rafters, Trestle, Shed_Roof,
                     Store_Post, Store_Plate, Store_Spars, Store_Roof, Sleeper,
                     Partition, Jamb, Lintel, Timber_Rack, Shutter, Cheek, Hinge,
                     Short_Rafters, Hipped_Front, Hipped_Side, Hip_Roll,
                     Shop_Truss, Shop_Barge, Shop_Mat, Shop_Return, Valley_Roll, Shop_Ridge,
                     Table_Board, Edge_Board, Table_Blank, Split_Stock, Table_Leg, Head_Rail, Stretcher, Lash,
                     Stool_Top, Stool_Leg, Stool_Blank, Eating_Utensil, Peg_Shelf, Shelf_Blank, Rack_Top, Rack_Stops, Empty_Pail, Full_Pail,
                     Tray_Empty, Tray_One, Tray_Two, Tray_Three, Tray_Four,
                     Shaft, Tenon, Seated_Peg, Ash_Rung, Ladder_Rest, Rung_Box, Stage_Deck, Cart_Handle,
                     Beaker, Filled_Beaker, Rick_Foot, Rick_Posts, Rick_Cap, Wet_Daub, Jaws, Dowel, Old_Wattle);
   Wright_Made : array (Kit_Part) of Boolean := [others => False];
   Kit_Look : array (Kit_Part) of Castle.Figures.Look_Id := [others => 1];

   function Kit (Part : Kit_Part; Specs : Box_Specs) return Castle.Figures.Look_Id is
      function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
         pragma Unreferenced (Wf, Hf);
         use Castle.Colors;
         Grain : constant Float := 0.90 + H * 0.20;
      begin
         if Part = Ash_Rung then
            return (if H < 0.5 then Hex (Sand_Tan, 0.9) else Hex (Gilded_Amber, 0.8));
         elsif Part = Stage_Deck then
            return (if Box <= 2 then Hex (Weathered_Oak, (if V mod 3 = 0 then 1.18 else 1.42) * Grain)
                    elsif Box <= 4 then Hex (Warm_Umber, Grain)
                    else Hex (Sand_Tan, Grain));
         elsif Part = Jaws then
            return (if Box = 4 or else Box >= 7 then Hex (Silvered_Steel, 0.95 * Grain)
                    elsif Box <= 2 then Hex (Warm_Umber, 1.32 * Grain)
                    else Hex (Iron, 1.18 * Grain));
         elsif Part = Dowel then
            return Hex (Sand_Tan, (if Box = 1 then 1.18 else 0.86) * Grain);
         elsif Part = Old_Wattle then
            return (if Box >= 7 then Hex (Daub_Clay, 0.78 * Grain)
                    elsif Box <= 3 then Hex (Warm_Umber, 1.20 * Grain)
                    else Hex (Sand_Tan, 0.84 * Grain));
         elsif Part = Wet_Daub then
            return (if Box > 3 or else (H > 0.92 and then F = Pos_Z) then Hex (Thatch_Straw, 1.25)
                    else Hex (Daub_Clay, Grain * (if F = Pos_Z then 0.87 else 0.72)));
         elsif Part = Bunch then
            return (if Box = 4 then Hex (Warm_Umber, Grain)
                    elsif (U + V) mod 3 = 0 then Hex (Brightened_Gold, Grain)
                    else Hex (Thatch_Straw, 1.34 * Grain));
         elsif Part in Grain_Heads | Grass_Heads then
            return (if Part = Grain_Heads then Hex ((if Box <= 3 then Thatch_Straw else Brightened_Gold), 1.23 * Grain)
                    else Hex (Grass_Seed, (if Box <= 3 then 1.44 else 1.85) * Grain));
         elsif Part = Reaping_Hook and then Box > 1 then
            return Hex (Silvered_Steel, Grain * (if F = Neg_Z then 1.12 elsif F = Pos_Z then 0.82 else 0.61));
         elsif Part in Pick | Chisel and then Box > 1 then
            return Hex (Silvered_Steel, (if F = Pos_Z then Grain else Grain * 0.7));
         elsif Part in Tray_Empty .. Tray_Four then
            --  Alternate willow strands at the sides with a doubled
            --  binding at the rim and beneath the two handles.
            return (if Box > 15 then Paint_Stone (F, 0, 0, 0, 0, H)
                    elsif Box in 8 .. 15 then Hex (Copper_Brown, 1.20 * Grain)
                    elsif Box = 1 then Hex (Warm_Umber, Grain)
                    elsif (U + V) mod 2 = 0 then Hex (Thatch_Straw, 0.80 * Grain)
                    else Hex (Copper_Brown, Grain));
         elsif Part in Beaker | Filled_Beaker then
            return (if Box = 4 and then Part = Filled_Beaker then RGBA (74, 126, 163)
                    elsif Box = 4 then Hex (Dark_Bark, 0.82 * Grain)
                    elsif Box = 3 then Hex (Thatch_Straw, 1.12 * Grain)
                    elsif Box = 1 then Hex (Warm_Umber, Grain)
                    else Hex (Copper_Brown, 1.25 * Grain));
         elsif Part in Empty_Pail | Full_Pail then
            --  The same staves, hoops and bail whether hung up or full.
            return (if Box = 21 then RGBA (56, 101, 145)
                    elsif Box in 10 .. 17 then Hex (Iron, Grain)
                    elsif Box in 18 .. 20 then Hex (Copper_Brown, 1.2 * Grain)
                    else Hex ((if Box mod 2 = 0 then Weathered_Oak else Warm_Umber), Grain));
         elsif Part = Rack then
            return Hex ((if Box <= 2 then Warm_Umber else Weathered_Oak), Grain);
         elsif Part = Trade_Board then
            return Hex ((case Box is
                            when 1 => Warm_Umber,
                            when 2 | 3 => Weathered_Oak,
                            when 4 => Brightened_Gold,
                            when others => Thatch_Straw),
                        (if F = Neg_Y then 1.85 else 1.05) * Grain);
         elsif Part in Partition .. Hinge | Shop_Truss | Shop_Barge then
            if Part = Shop_Truss and then Box = 1 then
               --  Horizontal courses stay level under the taper.
               return Hex (Copper_Brown, (case V mod 4 is when 0 => 0.77, when 1 => 1.62, when others => 1.35) * Grain);
            elsif Part in Partition | Shutter | Cheek and then Box = 1 then
               --  A planed edge and a dark groove between split boards.
               return Hex ((if Part = Shutter then Copper_Brown else Weathered_Oak),
                           (case U mod 5 is when 0 => 0.73, when 1 => 1.45, when others => 1.16) * Grain);
            elsif Part = Hinge or else (Part = Shutter and then Box >= 5) then
               return Hex ((if Box = 6 then Brightened_Gold else Silvered_Steel), 0.88 * Grain);
            else
               return Hex ((if Part = Timber_Rack and then Box >= 3 then Copper_Brown else Warm_Umber),
                           (if F = Pos_Z then 1.68 else 1.18) * Grain);
            end if;
         elsif Part in Uprights | Bracket | Rafters | Short_Rafters | Trestle
           | Store_Post | Store_Plate | Store_Spars | Sleeper
         then
            return Hex ((if Part = Trestle and then Box in 7 .. 10 then Copper_Brown
                         elsif Part = Uprights and then Box in 8 | 9 | 11 .. 13 then Brightened_Gold
                         elsif Part = Uprights and then Box >= 5 then Thatch_Straw
                         elsif Part = Store_Post and then Box = 3 then Brightened_Gold
                         elsif Part in Bracket | Rafters | Short_Rafters | Store_Spars | Sleeper then Warm_Umber
                         else Weathered_Oak),
                        (if F = Pos_Z then 1.55 else 1.22) * Grain);
         elsif Part = Rack_Top then
            return Hex ((if Box = 1 then Warm_Umber elsif Box = 2 then Weathered_Oak else Thatch_Straw),
                        (if F = Pos_Z then 1.60 else 1.15) * Grain);
         elsif Part = Rack_Stops then
            return Hex (Copper_Brown, (if F = Pos_Z then 1.60 else 1.15) * Grain);
         elsif Part in Peg_Shelf | Shelf_Blank then
            return Hex ((if Box in 1 | 3 then Weathered_Oak elsif Box = 2 then Copper_Brown
                         elsif Box in 4 .. 7 then Warm_Umber else Thatch_Straw),
                        (if F = Pos_Z then 1.8 else 1.4) * Grain
                        * (if (U / 5 + V) mod 4 = 1 then 0.89 else 1.0));
         elsif Part in Stool_Top | Stool_Leg | Stool_Blank then
            return Hex ((if Part = Stool_Leg then Warm_Umber
                         elsif Box > 1 then Weathered_Oak else Copper_Brown),
                        (if F = Pos_Z then 1.80 else 1.30) * Grain
                        * (if (V + U / 4) mod 4 = 0 then 0.86 else 1.0));
         elsif Part in Table_Board | Edge_Board | Table_Blank | Split_Stock | Table_Leg | Head_Rail | Stretcher | Lash then
            --  Saw marks along the board, pegs set across the grain.
            return Hex ((if Part = Lash then Thatch_Straw
                         elsif Box > 1 then Warm_Umber
                         elsif Part in Table_Board | Edge_Board | Stretcher | Split_Stock then Copper_Brown
                         else Weathered_Oak),
                        (if F = Pos_Z then 1.66 else 1.24) * Grain * (if Part = Edge_Board then 0.85 else 1.0)
                        * (if (U + V / 5) mod 5 = 0 then 0.87 else 1.0));
         elsif Part = Bench then
            return Hex ((if Box <= 4 or else Box >= 12 then Warm_Umber
                         elsif Box in 9 .. 11 then Copper_Brown else Weathered_Oak),
                        (if F = Pos_Z then 1.35 else 1.0) * Grain);
         elsif Part in Spoon_Blank | Staves | Roll_Parts | Shavings | Open_Pail | Paddle_Blank | Eating_Utensil then
            --  Pale cut wood, with the bowl hollow and the mortise in shade.
            return Hex ((if (Part = Spoon_Blank and then Box = 3) or else (Part = Roll_Parts and then Box = 2)
                         then Warm_Umber elsif Part in Staves | Open_Pail and then Box mod 2 = 0 then Weathered_Oak
                         else Thatch_Straw), (if F = Pos_Z then 1.78 else 1.26) * Grain);
         elsif Part in Scoop | Stave | Haft then
            return Hex ((if (Part = Scoop and then Box = 3) or else (Part = Stave and then Box = 3)
                         then Warm_Umber elsif Box = 1 then Copper_Brown else Thatch_Straw),
                        (if F = Pos_Z then 1.7 else 1.26) * Grain);
         elsif Part in Maul | Paddle | Spoon | Chisel | Cart_Handle and then Box = 1 then
            return Hex (Copper_Brown, (if V < 3 then 0.85 else 1.5) * Grain);
         elsif (Part = Maul and then Box = 2 and then F in Pos_Y | Neg_Y)
           or else (Part = Paddle and then Box >= 3) or else (Part in Post | Joint_Peg | Tenon | Seated_Peg and then Box = 2)
         then
            return Hex (Copper_Brown, 1.65 * Grain);
         elsif Box >= 3 then
            return Hex (Weathered_Oak, Grain);
         end if;
         return Hex (Copper_Brown, (if U mod 3 = 0 then 0.88 else 1.13) * Grain);
      end Paint;
   begin
      if not Wright_Made (Part) then
         Kit_Look (Part) := Many_Boxes (Specs, Paint'Access);
         Wright_Made (Part) := True;
      end if;
      return Kit_Look (Part);
   end Kit;

   --  The two ears carry a dowel through the palm, 27 cm above the
   --  base. Keep the top open so the water can be seen from above.
   function Pail (Full : Boolean) return Castle.Figures.Look_Id is
      type Float_Pair is array (1 .. 2) of Float;
      Parts : Box_Specs (1 .. 21);
      N : Natural := 0;
      procedure Piece (Lo, Size : Vec3) is
      begin
         N := N + 1;
         Parts (N) := (Lo => Lo, Size => Size, others => <>);
      end Piece;
   begin
      Piece ((-2.0, -2.0, 0.0), (4.0, 4.0, 0.4));
      for End_X of Float_Pair'[-2.0, 1.60] loop
         Piece ((End_X, -1.6, 0.0), (0.4, 1.6, 3.8));
         Piece ((End_X, 0.0, 0.0), (0.4, 1.6, 3.8));
         Piece ((-2.0, End_X, 0.0), (2.0, 0.4, 3.8));
         Piece ((0.0, End_X, 0.0), (2.0, 0.4, 3.8));
      end loop;
      for Z of Float_Pair'[0.45, 2.85] loop
         Piece ((-2.1, -2.1, Z), (4.2, 0.15, 0.44));
         Piece ((-2.1, 1.95, Z), (4.2, 0.15, 0.44));
         Piece ((-2.1, -1.95, Z), (0.15, 3.9, 0.44));
         Piece ((1.95, -1.95, Z), (0.15, 3.9, 0.44));
      end loop;
      Piece ((-2.0, -0.34, 3.8), (0.4, 0.68, 1.85));
      Piece ((1.6, -0.34, 3.8), (0.4, 0.68, 1.85));
      Piece ((-2.15, -0.25, 5.15), (4.3, 0.5, 0.5));
      if Full then
         Piece ((-1.6, -1.6, 3.0), (3.2, 3.2, 0.35));
      end if;
      return Kit ((if Full then Full_Pail else Empty_Pail), Parts (1 .. N));
   end Pail;

   function Bucket return Castle.Figures.Look_Id is (Pail (True));

   function Stone_In_Tray (N : Positive) return Vec3 is
     ((if N in 1 | 3 then -0.105 else 0.105), (if N in 1 | 4 then -0.075 else 0.075),
      (if N in 1 | 4 then 0.105 else 0.095));

   function Stone_Tray (Count : Natural) return Castle.Figures.Look_Id is
      Parts : Box_Specs (1 .. 19);
      Loads : constant array (0 .. 4) of Kit_Part := [Tray_Empty, Tray_One, Tray_Two, Tray_Three, Tray_Four];
      Size : constant Natural := Natural'Min (Loads'Last, Count);
      Look : constant Kit_Part := Loads (Size);
      N : Natural := 0;
      procedure Piece (Lo, Extent : Vec3; Round : Float := 0.0) is
      begin
         N := N + 1;
         Parts (N) := (Lo => Lo, Size => Extent, Round => Round, others => <>);
      end Piece;
   begin
      if Wright_Made (Look) then
         return Kit_Look (Look);
      end if;
      Piece ((-4.6, -3.4, 0.0), (9.2, 6.8, 0.4));
      for J in 0 .. 1 loop
         Piece ((-4.6 + 8.8 * Float (J), -3.0, 0.4), (0.4, 6.0, 2.0));
         Piece ((-4.6, -3.4 + 6.4 * Float (J), 0.4), (9.2, 0.4, 2.0));
         Piece ((-4.7, -3.5 + 6.4 * Float (J), 2.4), (9.4, 0.6, 0.5));
      end loop;
      for J in 0 .. 1 loop
         declare
            X : constant Float := -4.4 + 8.8 * Float (J);
         begin
            Piece ((X - 0.3, -2.9, 2.4), (0.6, 5.8, 0.5));
            Piece ((X - 0.2, -1.45, 2.9), (0.4, 0.4, 1.3));
            Piece ((X - 0.2, 1.05, 2.9), (0.4, 0.4, 1.3));
            Piece ((X - 0.25, -1.5, 3.95), (0.5, 3.0, 0.5), 0.18);
         end;
      end loop;
      --  Fill diagonally to balance the first two stones.
      for J in 1 .. Size loop
         declare
            C : constant Vec3 := Stone_In_Tray (J) * (1.0 / Px);
         begin
            Piece ((C.X - 1.9, C.Y - 1.4, 0.4), (3.8, 2.8, 2.0 * (C.Z - 0.4)), 0.65);
         end;
      end loop;
      return Kit (Look, Parts (1 .. N));
   end Stone_Tray;

   --  A pale wooden mallet in relief. The back sits against the wall,
   --  within the two blocks kept clear on either side of the opening.
   function Joiners_Sign return Castle.Figures.Look_Id is
     (Kit (Trade_Board,
           [(Lo => (-4.0, -1.0, -6.0), Size => (8.0, 1.0, 12.0), Round => 0.30, others => <>),
            (Lo => (-4.1, -1.35, -6.0), Size => (8.2, 0.55, 0.85), others => <>),
            (Lo => (-4.1, -1.35, 5.15), Size => (8.2, 0.55, 0.85), others => <>),
            (Lo => (-0.75, -1.60, -4.0), Size => (1.5, 0.65, 8.25), Round => 0.16, others => <>),
            (Lo => (-2.90, -2.0, 0.5), Size => (5.8, 1.0, 3.0), Round => 0.24, others => <>)]));

   --  Four legs, stretchers and a low shelf for the logs staged here.
   --  The three top planks leave a narrow seam. Two dogs hold the work.
   function Joiners_Bench return Castle.Figures.Look_Id is
     (Kit (Bench,
           [(Lo => (-14.0, -6.0, 0.0), Size => (3.0, 3.0, 14.0), others => <>),
            (Lo => (-14.0, 3.0, 0.0), Size => (3.0, 3.0, 14.0), others => <>),
            (Lo => (11.0, -6.0, 0.0), Size => (3.0, 3.0, 14.0), others => <>),
            (Lo => (11.0, 3.0, 0.0), Size => (3.0, 3.0, 14.0), others => <>),
            (Lo => (-12.0, -5.0, 3.0), Size => (24.0, 10.0, 1.0), others => <>),
            (Lo => (-12.0, -5.5, 11.0), Size => (24.0, 1.0, 3.0), others => <>),
            (Lo => (-12.0, 4.5, 11.0), Size => (24.0, 1.0, 3.0), others => <>),
            (Lo => (-14.0, -3.0, 10.0), Size => (3.0, 6.0, 4.0), others => <>),
            (Lo => (-16.0, -7.5, 14.0), Size => (32.0, 4.9, 2.0), others => <>),
            (Lo => (-16.0, -2.45, 14.0), Size => (32.0, 4.9, 2.0), others => <>),
            (Lo => (-16.0, 2.6, 14.0), Size => (32.0, 4.9, 2.0), others => <>),
            (Lo => (-12.0, -2.0, 16.0), Size => (1.0, 1.0, 1.0), others => <>),
            (Lo => (-12.0, 1.0, 16.0), Size => (1.0, 1.0, 1.0), others => <>)]));

   --  Keep the middle clear for the carpenter's hands and mallet. These
   --  parts have no ownership or wear until the job credits the rack.
   function Rough_Work (P : Castle.Equipment.Product; In_Hand : Boolean) return Castle.Figures.Look_Id is
      use Castle.Equipment;
      --  Once the carpenter picks up a piece leave just the other parts
      --  on the bench. Both states draw from the same assembly.
      function Parts (Whole, Rest : Kit_Part; First, Last : Positive; Specs : Box_Specs)
                      return Castle.Figures.Look_Id is
        (if In_Hand then Kit (Rest, Specs (First .. Last)) else Kit (Whole, Specs));
   begin
      case P is
         when Carve_Ladle =>
            --  A squared handle, a shallow bowl and two curls of waste.
            return Parts (Spoon_Blank, Shavings, 4, 5,
              [(Lo => (-5.0, -5.5, 0.0), Size => (14.5, 1.1, 1.0), Round => 0.25, others => <>),
               (Lo => (9.0, -6.5, 0.0), Size => (3.3, 3.1, 1.3), Round => 0.60, others => <>),
               (Lo => (9.7, -5.9, 1.22), Size => (2.0, 1.9, 0.15), Round => 0.07, others => <>),
               (Lo => (8.4, -2.2, 0.0), Size => (1.4, 0.5, 0.3), others => <>),
               (Lo => (10.5, -1.1, 0.0), Size => (0.6, 1.0, 0.4), others => <>)]);
         when Make_Bucket =>
            --  One stave still lies alongside the open pail.
            return Parts (Staves, Open_Pail, 1, 8,
              [(Lo => (7.0, -5.0, 0.0), Size => (6.0, 6.0, 0.6), others => <>),
               (Lo => (7.0, -5.0, 0.6), Size => (2.9, 0.6, 5.5), others => <>),
               (Lo => (10.0, -5.0, 0.6), Size => (3.0, 0.6, 5.2), others => <>),
               (Lo => (12.4, -4.4, 0.6), Size => (0.6, 2.3, 5.6), others => <>),
               (Lo => (12.4, -2.0, 0.6), Size => (0.6, 2.4, 5.3), others => <>),
               (Lo => (10.0, 0.4, 0.6), Size => (3.0, 0.6, 5.5), others => <>),
               (Lo => (7.0, -4.4, 0.6), Size => (0.6, 2.3, 5.1), others => <>),
               (Lo => (7.0, -2.0, 0.6), Size => (0.6, 2.4, 5.4), others => <>),
               (Lo => (7.0, 2.1, 0.0), Size => (5.6, 2.9, 0.6), others => <>)]);
         when Carve_Roll =>
            --  A bored mallet head, loose haft, wedge and paddle.
            return Parts (Roll_Parts, Paddle_Blank, 5, 6,
              [(Lo => (6.0, -4.8, 0.0), Size => (3.0, 4.2, 2.8), Round => 0.32, others => <>),
               (Lo => (7.0, -3.3, 2.72), Size => (1.0, 1.2, 0.16), others => <>),
               (Lo => (-7.0, 2.5, 0.0), Size => (8.0, 1.0, 1.0), Round => 0.25, others => <>),
               (Lo => (7.0, 3.4, 0.0), Size => (1.6, 0.8, 0.5), others => <>),
               (Lo => (10.5, -5.5, 0.0), Size => (3.5, 5.0, 0.9), others => <>),
               (Lo => (11.7, -0.5, 0.0), Size => (1.1, 5.0, 1.1), others => <>)]);
      end case;
   end Rough_Work;

   function Slide (Progress, A, B : Float) return Float is
      T : constant Float := Float'Max (0.0, Float'Min (1.0, (Progress - A) / (B - A)));
   begin
      return T * T * (3.0 - 2.0 * T);
   end Slide;
   function Board_Height (Progress : Float) return Float is
     (0.24 + 0.64 * Slide (Progress, 0.0, 0.50) - 0.16 * Slide (Progress, 0.83, 1.0));
   function Board_Spread (Progress : Float) return Float is (Slide (Progress, 0.54, 0.88));
   --  Hold the near edge of the upper plank as it slides outwards.
   function Table_Grip (Progress : Float) return Vec3 is
     (0.0, 0.10 + 0.20 * Board_Spread (Progress),
      Board_Height (Progress) + 0.10 * (1.0 - Board_Spread (Progress)));

   --  Progress 0 is a bound load. Lift the boards clear, unfold both
   --  trestles, slide in the stretcher and lower the boards on the pegs.
   procedure Put_Table (Base : Frame; Progress : Float := 1.0) is
      function At_Point (X, Y, Z : Float) return Vec3 is (Base.O + Base.X * X + Base.Y * Y + Base.Z * Z);
      function Flat (X, Y, Z : Float) return Frame is (Base.X, Base.Y, Base.Z, At_Point (X, Y, Z));
      Legs : constant Float := Slide (Progress, 0.18, 0.64);
      Spread : constant Float := Board_Spread (Progress);
   begin
      for End_N in 0 .. 1 loop
         declare
            Side : constant Float := Float (2 * End_N - 1);
            X : constant Float := Side * 0.39;
            A : constant Float := Legs * Ada.Numerics.Pi * 0.5;
            Along : constant Vec3 := Base.X * Cos (A) + Base.Y * Sin (A);
            Height : constant Float := 0.08 + 0.55 * Legs;
         begin
            Put_In (Kit (Head_Rail,
              [1 => (Lo => (-5.5, -0.9, 0.0), Size => (11.0, 1.8, 1.8), others => <>)]),
              (Along, Cross (Base.Z, Along), Base.Z, At_Point (Side * (0.28 + Legs * 0.11), 0.0, Height)));
            for Foot in 0 .. 1 loop
               declare
                  Sign : constant Float := Float (2 * Foot - 1);
                  Aim : constant Vec3 := Normalize (Base.Z - Base.Y * (0.195 * Sign));
                  Axis : constant Vec3 := Base.X * (Side * Cos (A)) + Aim * Sin (A);
                  Across : constant Vec3 := Normalize (Cross (Base.Y, Axis));
                  --  The lowest corner stays on the floor as the leg rises.
                  Mid : constant Vec3 := At_Point
                    (Side * (0.30 + Legs * 0.09), Sign * (0.05 + Legs * 0.125),
                     0.32 * Axis.Z + 0.04 * (abs Across.Z + abs Cross (Axis, Across).Z));
               begin
                  Put_In (Kit (Table_Leg,
                    [1 => (Lo => (-0.8, -0.8, -6.4), Size => (1.6, 1.6, 12.8), others => <>)]),
                    (Across, Cross (Axis, Across), Axis, Mid));
               end;
            end loop;
            if Progress = 0.0 then
               Put_In (Kit (Lash,
                 [(Lo => (-0.45, -2.35, 0.0), Size => (0.9, 0.35, 8.2), others => <>),
                  (Lo => (-0.45, 2.0, 0.0), Size => (0.9, 0.35, 8.2), others => <>),
                  (Lo => (-0.45, -2.0, 7.8), Size => (0.9, 4.0, 0.4), others => <>)]), Flat (X, 0.0, 0.0));
            end if;
         end;
      end loop;
      Put_In (Kit (Stretcher,
        [(Lo => (-9.8, -0.8, 0.0), Size => (19.6, 1.6, 1.4), others => <>),
         (Lo => (-9.2, -0.45, -0.4), Size => (0.45, 0.9, 2.1), others => <>),
         (Lo => (8.75, -0.45, -0.4), Size => (0.45, 0.9, 2.1), others => <>)]),
        Flat (0.0, 0.0, 0.17 + 0.39 * Slide (Progress, 0.12, 0.72)));
      for Row in -1 .. 1 loop
         Put_In (Kit ((if Row = 0 then Table_Board else Edge_Board),
           [(Lo => (-12.0, -1.96, 0.0), Size => (24.0, 3.92, 1.0), Round => 0.14, others => <>),
            (Lo => (-8.1, -0.3, 1.0), Size => (0.60, 0.60, 0.06), others => <>),
            (Lo => (7.5, -0.3, 1.0), Size => (0.60, 0.60, 0.06), others => <>)]),
           Flat (0.0, Float (Row) * 0.20 * Spread,
                 Board_Height (Progress) + Float (Row + 1) * 0.05 * (1.0 - Spread)));
      end loop;
   end Put_Table;

   --  Three splayed legs, with their tenons showing through the seat.
   --  The narrow feet fit between both trestles when pushed under.
   procedure Put_Stool (Base : Frame) is
   begin
      Put_In (Kit (Stool_Top,
        [(Lo => (-3.60, -3.12, 6.0), Size => (7.20, 6.24, 1.10), Round => 0.46, others => <>),
         (Lo => (-2.94, -2.45, 5.6), Size => (5.88, 4.90, 0.40), Round => 0.18, others => <>)]), Base);
      for K in 0 .. 2 loop
         declare
            Angle : constant Float := (0.5 + Float (K) * 2.0 / 3.0) * Ada.Numerics.Pi;
            Radial : constant Vec3 := Base.X * Cos (Angle) + Base.Y * Sin (Angle);
            Axis : constant Vec3 := Normalize (Base.Z - Radial * 0.20);
            Side : constant Vec3 := Cross (Base.Z, Radial);
            Foot : constant Vec3 := Base.O + Radial * 0.15 + Base.Z * (0.50 * Px * Dot (Axis, Base.Z) * 0.20);
         begin
            Put_In (Kit (Stool_Leg,
              [(Lo => (-0.50, -0.50, 0.0), Size => (1.0, 1.0, 6.20), Round => 0.18, others => <>),
               (Lo => (-0.32, -0.32, 6.0), Size => (0.64, 0.64, 1.25), Round => 0.09, others => <>)]),
                    (Side, Cross (Axis, Side), Axis, Foot));
         end;
      end loop;
   end Put_Stool;

   --  A split top on the existing uprights. Low stops keep the
   --  trestles, inverted stool and peg board in their own places.
   procedure Put_Rack_Top (Base : Frame; Wide : Boolean := False) is
      Bay : constant Castle.Figures.Look_Id := Kit (Rack_Top,
        [(Lo => (-10.0, -4.0, -1.0), Size => (20.0, 3.95, 1.0), Round => 0.12, others => <>),
         (Lo => (-10.0, 0.0, -1.0), Size => (20.0, 4.30, 1.0), Round => 0.12, others => <>),
         (Lo => (-9.6, 4.25, -0.74), Size => (0.48, 0.20, 0.48), others => <>),
         (Lo => (9.1, 4.25, -0.74), Size => (0.48, 0.20, 0.48), others => <>)]);
      Stop : constant Castle.Figures.Look_Id := Kit (Rack_Stops,
        [1 => (Lo => (-0.25, -3.9, 0.0), Size => (0.50, 8.0, 1.0), others => <>)]);
      Stops : constant array (1 .. 4) of Float := [-29.75, -3.75, 6.85, 29.75];
   begin
      for J in -1 .. 1 loop
         Put_In (Bay, (Base.X, Base.Y, Base.Z, Base.O + Base.X * Float (J)));
      end loop;
      for I in Stops'Range loop
         if not Wide or else I in Stops'First | Stops'Last then
            Put_In (Stop, (Base.X, Base.Y, Base.Z, Base.O + Base.X * (Px * Stops (I))));
         end if;
      end loop;
   end Put_Rack_Top;

   procedure Put_Tool_Shelf (Base : Frame) is
   begin
      --  Split backboard against the wall, a narrow ledge, two
      --  projecting pegs with turned ends and a pair of wedged pins.
      Put_In (Kit (Peg_Shelf,
        [(Lo => (-9.5, 5.40, -2.40), Size => (19.0, 1.30, 2.35), others => <>),
         (Lo => (-9.5, 5.40, -0.05), Size => (19.0, 1.30, 2.45), others => <>),
         (Lo => (-10.0, 1.9, 2.40), Size => (20.0, 4.80, 0.85), Round => 0.12, others => <>),
         (Lo => (-8.80, 2.8, 0.10), Size => (1.05, 2.60, 2.30), others => <>),
         (Lo => (7.75, 2.8, 0.10), Size => (1.05, 2.60, 2.30), others => <>),
         (Lo => (-4.40, -0.85, -0.50), Size => (0.8, 6.25, 0.80), Round => 0.20, others => <>),
         (Lo => (3.60, -0.85, -0.50), Size => (0.8, 6.25, 0.80), Round => 0.20, others => <>),
         (Lo => (-4.50, -1.15, -0.60), Size => (1.0, 0.70, 1.40), Round => 0.18, others => <>),
         (Lo => (3.50, -1.15, -0.60), Size => (1.0, 0.70, 1.40), Round => 0.18, others => <>),
         (Lo => (-8.60, 5.1, -1.55), Size => (0.7, 0.30, 0.70), others => <>),
         (Lo => (7.90, 5.1, -1.55), Size => (0.7, 0.30, 0.70), others => <>)]), Base);
   end Put_Tool_Shelf;

   procedure Put_Stock (Base : Frame; Standing : Boolean; Logs : Natural;
                        Order : Castle.Equipment.Project; In_Hand : Boolean; Narrow : Boolean := False) is
      Loose : Natural := Logs;
      F : Frame := Base;
   begin
      if Standing and then Logs > 0 and then Castle.Equipment."=" (Order, Castle.Equipment.Make_Table) then
         F.O := Base.O + Base.Z * (16.0 * Px);
         Put_In (Kit (Table_Blank,
           [(Lo => (-11.5, -2.0, 0.0), Size => (23.0, 4.0, 1.15), others => <>),
            (Lo => (-9.0, -1.2, 1.15), Size => (18.0, 2.4, 0.95), others => <>),
            (Lo => (-8.0, -1.8, 2.10), Size => (1.0, 3.6, 0.25), others => <>),
            (Lo => (7.0, -1.8, 2.10), Size => (1.0, 3.6, 0.25), others => <>)]), F);
         Loose := Loose - 1;
      elsif Standing and then Logs > 0 and then Castle.Equipment."=" (Order, Castle.Equipment.Make_Stool) then
         F.O := Base.O + Base.Z * (16.0 * Px);
         Put_In (Kit (Stool_Blank,
           [(Lo => (-3.60, -3.12, 0.0), Size => (7.20, 6.24, 1.10), Round => 0.46, others => <>),
            (Lo => (-0.5, -0.5, 1.10), Size => (1.0, 1.0, 1.15), others => <>),
            (Lo => (-5.0, -3.0, 0.0), Size => (1.0, 6.0, 1.0), others => <>),
            (Lo => (4.0, -3.0, 0.0), Size => (1.0, 6.0, 1.0), others => <>),
            (Lo => (5.2, -3.0, 0.0), Size => (1.0, 6.0, 1.0), others => <>)]), F);
         Loose := Loose - 1;
      elsif Standing and then Logs > 0 and then Castle.Equipment."=" (Order, Castle.Equipment.Make_Shelves) then
         F.O := Base.O + Base.Z * (16.0 * Px);
         Put_In (Kit (Shelf_Blank,
           [(Lo => (-9.5, -2.4, 0.0), Size => (19.0, 4.8, 1.3), others => <>),
            (Lo => (-10.0, -2.4, 1.3), Size => (20.0, 3.2, 0.85), others => <>),
            (Lo => (-7.0, 1.3, 1.3), Size => (6.2, 0.8, 0.8), others => <>),
            (Lo => (0.8, 1.3, 1.3), Size => (6.2, 0.8, 0.8), others => <>)]), F);
         Loose := Loose - 1;
      elsif Standing and then Logs > 0 and then Order in Castle.Equipment.Product then
         F.O := Base.O + Base.Z * (16.0 * Px);
         if Narrow then
            --  Between the stops, clear of the wall behind the trestle.
            F.O := F.O - Base.X * 0.13 - Base.Y * 0.05;
         end if;
         Put_In (Rough_Work (Order, In_Hand), F);
         Loose := Loose - 1;
      end if;
      for K in 0 .. Integer (Loose) - 1 loop
         F.O := Base.O + Base.Y * (if K mod 2 = 0 then -0.11 else 0.11)
           + Base.Z * (2.0 * Log_Half_M * Float (K / 2) + (if Standing then 4.0 * Px else 0.0));
         Put_In (Log, F);
      end loop;
   end Put_Stock;

   procedure Put_Bench (Base : Frame; Standing : Boolean; Logs : Natural;
                        Order : Castle.Equipment.Project; In_Hand : Boolean := False) is
   begin
      if Standing then
         Put_In (Joiners_Bench, Base);
      end if;
      Put_Stock (Base, Standing, Logs, Order, In_Hand);
   end Put_Bench;

   procedure Put_Tool_Rack (Base : Frame; Stock : Castle.Equipment.Counts;
                            Bows_In_Service : Natural := 0) is
      package EQ renames Castle.Equipment;
      use type EQ.Tool;
      --  A gap for the long bow. The lower rail holds the other five
      --  mallets of the kit cart. The next one to take is always on top.
      --  The square and the storehouse approach are on the -Y side.
      Spare : constant array (1 .. 5) of Float := [-0.73, -0.43, 0.06, 0.29, 0.56];
      --  The ready shovel stands at the right upright. Five more
      --  stand behind the rail with their blades on the sill.
      Last_Peg : constant Positive := 7 + EQ.Tool'Pos (EQ.Tool'Last);
      --  Hang the other tools in their own groups, leaving the
      --  working peg for the next exchange. Depth faces the worker.
      type Hook is record
         Kind : EQ.Tool;
         Number : Positive;
         X, Depth : Float;
      end record;
      Extra : constant array (1 .. 6) of Hook :=
        [(EQ.Axe, 2, -0.643, 0.17), (EQ.Axe, 3, -0.807, 0.17), (EQ.Axe, 4, -0.889, 0.22),
         (EQ.Pickaxe, 2, 0.517, 0.26), (EQ.Pickaxe, 3, 0.353, 0.26), (EQ.Pickaxe, 4, 0.599, 0.26)];
      Sickle_Peg : constant Positive := Last_Peg + Spare'Length + 1;
      Collar_Peg : constant Positive := Sickle_Peg + Extra'Length + 1;
      Planks : Box_Specs (1 .. Collar_Peg + 1);
      Lower_Hook : constant Float := EQ.Rack_X (EQ.Sickle) - 0.05;
      F : Frame := Base;
      procedure Peg (I : Positive; X, Y, Z : Float) is
      begin
         Planks (I) := (Lo => (X / Px - 0.36, -Y / Px - 0.5, Z / Px - 0.4),
                        Size => (0.72, Y / Px + 0.5, 0.8), others => <>);
      end Peg;

      procedure Hang (T : EQ.Tool; X, Depth : Float; Ready : Boolean := False) is
         G : Frame := Base;
      begin
         G.O := Base.O + Base.X * X - Base.Y * Depth + Base.Z * EQ.Rack_Z;
         --  Turn the axe bits out of the upper rail. The pick on
         --  the short peg lies across it, the others hang edge on.
         case T is
            when EQ.Axe =>
               G.X := Base.X * (-1.0);
               G.Y := Base.Y * (-1.0);
            when EQ.Pickaxe | EQ.Builders_Roll =>
               if Ready then
                  G.X := Base.Y;
                  G.Y := Base.X * (-1.0);
               end if;
            when others => null;
         end case;
         Put_Tool (T, G);
      end Hang;
   begin
      Planks (1 .. 6) :=
        [(Lo => (-24.0, -1.0, 0.0), Size => (2.0, 2.0, 22.0), others => <>),
         (Lo => (22.0, -1.0, 0.0), Size => (2.0, 2.0, 22.0), others => <>),
         (Lo => (-25.0, 0.0, 16.0), Size => (50.0, 1.0, 3.0), others => <>),
         (Lo => (-25.0, -3.0, 1.0), Size => (50.0, 9.0, 1.0), others => <>),
         (Lo => (-25.0, -0.5, 22.0), Size => (50.0, 2.4, 1.0), others => <>),
         (Lo => (-24.0, 0.0, 5.4), Size => (48.0, 1.0, 2.0), others => <>)];
      for T in EQ.Tool loop
         Peg (7 + EQ.Tool'Pos (T), EQ.Rack_X (T), (if T = EQ.Ladle then 0.27 else EQ.Rack_Y), EQ.Rack_Z);
      end loop;
      for I in Spare'Range loop
         Peg (Last_Peg + I, Spare (I), 0.13, 0.32);
      end loop;
      Peg (Sickle_Peg, Lower_Hook, 0.155, 0.32);
      for I in Extra'Range loop
         Peg (Sickle_Peg + I, Extra (I).X, Extra (I).Depth, EQ.Rack_Z);
      end loop;
      --  The three bows rest against the same short block. Beside
      --  them a long peg carries the collar of the ready quiver.
      Planks (7 + EQ.Tool'Pos (EQ.Bow)) :=
        (Lo => ((EQ.Rack_X (EQ.Bow) - 0.11) / Px, -2.4, 16.6), Size => (4.4, 2.4, 0.75), others => <>);
      Peg (Collar_Peg, EQ.Rack_X (EQ.Bow) - EQ.Quiver_Aside, EQ.Quiver_Out, EQ.Rack_Z - 0.065);
      --  Only the bucket shelf projects beyond the upper rail. Leave
      --  the limbs of the bows and the T-grip of the shovel clear.
      Planks (Planks'Last) := (Lo => (0.0, -2.8, 22.0), Size => (17.0, 2.3, 1.0), others => <>);
      Put_In (Kit (Rack, Planks), Base);
      for T in EQ.Tool loop
         if Stock (T) > 0 then
            Hang (T, EQ.Rack_X (T), EQ.Rack_Y, Ready => True);
         end if;
      end loop;
      for H of Extra loop
         if Stock (H.Kind) >= H.Number then
            Hang (H.Kind, H.X, H.Depth);
         end if;
      end loop;
      for I in 2 .. Natural'Min (Stock (EQ.Bow), EQ.Opening (EQ.Bow)) loop
         Hang (EQ.Bow, EQ.Rack_X (EQ.Bow) + (if I = 2 then -0.076 else 0.076), EQ.Rack_Y);
      end loop;
      --  A repair takes down just the stave. The quiver stays put.
      if Stock (EQ.Bow) + Bows_In_Service > 0 then
         F.O := EQ.Quiver_At (Base.O + Base.X * EQ.Rack_X (EQ.Bow) - Base.Y * EQ.Rack_Y
                              + Base.Z * EQ.Rack_Z, Base.X) - Base.Z * Quiver_Mouth_M;
         Put_In (Quiver, F);
      end if;
      for I in 2 .. Natural'Min (Stock (EQ.Bow) + Bows_In_Service, EQ.Opening (EQ.Bow)) loop
         F.O := Base.O + Base.X * (-1.0 + 0.14 * Float (I - 2)) + Base.Y * 0.225 + Base.Z * 0.10;
         Put_In (Quiver, F);
      end loop;
      --  Keep empty pails above the picks, with their bails up.
      for I in 2 .. Natural'Min (Stock (EQ.Bucket), EQ.Opening (EQ.Bucket)) loop
         F.O := Base.O + Base.X * (0.18 + 0.25 * Float (I - 2)) - Base.Y * 0.03 + Base.Z * 1.15;
         Put_In (Pail (False), F);
      end loop;
      for I in 2 .. Natural'Min (Stock (EQ.Ladle), 3) loop
         Hang (EQ.Ladle, EQ.Rack_X (EQ.Ladle), EQ.Rack_Y + 0.10 * Float (I - 1));
      end loop;
      for I in Spare'Range loop
         exit when I >= Stock (EQ.Builders_Roll);
         F.O := Base.O + Base.X * Spare (I) - Base.Y * 0.13 + Base.Z * 0.32;
         Put_Tool (EQ.Builders_Roll, F);
      end loop;
      --  Two spare sickles sit below the ready one on the left.
      for I in 1 .. 2 loop
         exit when I >= Stock (EQ.Sickle);
         F.O := Base.O + Base.X * Lower_Hook - Base.Y * (0.05 + 0.05 * Float (I)) + Base.Z * 0.32;
         Put_Tool (EQ.Sickle, F);
      end loop;
      for I in Spare'Range loop
         exit when I >= Stock (EQ.Shovel);
         F.O := Base.O + Base.X * (0.32 * Float (I - 3)) + Base.Y * 0.12 + Base.Z * 0.10;
         Put_In (Shovel, F);
      end loop;
   end Put_Tool_Rack;

   --  The spoon's grip is at the origin and its bowl down the shaft.
   function Eating_Spoon return Castle.Figures.Look_Id is
     (Kit (Eating_Utensil,
           [(Lo => (-0.23, -1.6, -0.20), Size => (0.46, 4.6, 0.4), Round => 0.15, others => <>),
            (Lo => (-0.59, 2.55, -0.28), Size => (1.18, 1.5, 0.50), Round => 0.24, Taper => 0.35, others => <>)]));

   --  Turned wood with a narrow foot and a lighter lip. Local
   --  origin halfway between the palms, rim 6 cm above the grip.
   function Drinking_Cup (Full : Boolean) return Castle.Figures.Look_Id is
     (Kit ((if Full then Filled_Beaker else Beaker),
           [(Lo => (-1.03, -1.03, -1.35), Size => (2.06, 2.06, 0.36), Round => 0.55, others => <>),
            (Lo => (-1.30, -1.30, -1.02), Size => (2.60, 2.60, 1.89), Round => 0.71, others => <>),
            (Lo => (-1.40, -1.40,  0.84), Size => (2.80, 2.80, 0.36), Round => 0.76, others => <>),
            (Lo => (-1.13, -1.13,  1.19), Size => (2.26, 2.26, 0.06), Round => 0.57, others => <>)]));

   function Ladle return Castle.Figures.Look_Id is
     (Kit (Spoon,
           [(Lo => (-0.34, -0.34, -14.8), Size => (0.68, 0.68, 16.5), Round => 0.24, others => <>),
            (Lo => (-1.0, -0.95, -15.4), Size => (2.0, 2.0, 0.75), Round => 0.35, others => <>),
            (Lo => (-0.44, -0.44, 1.2), Size => (0.88, 0.88, 0.65), others => <>)]));

   --  Double points narrowing away from the eye (Medieval Industry,
   --  fig. 52). Leave the wood showing through the top of the socket.
   function Pickaxe return Castle.Figures.Look_Id is
     (Kit (Pick,
           [(Lo => (-0.39, -0.39, -9.3), Size => (0.78, 0.78, 12.1), Round => 0.2, others => <>),
            (Lo => (-0.63, -0.7, 1.4), Size => (1.26, 1.4, 1.2), others => <>),
            (Lo => (-0.42, -1.7, 1.6), Size => (0.84, 3.4, 0.8), others => <>),
            (Lo => (-0.21, -2.6, 1.8), Size => (0.42, 5.2, 0.4), others => <>)]));

   --  Short wooden handle, ferrule and a curved iron blade tapering
   --  towards the point (Luttrell Psalter, Work, fig. 3.2).
   function Sickle return Castle.Figures.Look_Id is
      Specs : Box_Specs (1 .. 19);
   begin
      if Wright_Made (Reaping_Hook) then
         return Kit_Look (Reaping_Hook);
      end if;
      Specs (1) := (Lo => (-0.37, -0.37, -2.0), Size => (0.74, 0.74, 4.35), Round => 0.15, others => <>);
      Specs (2) := (Lo => (-0.46, -0.42, 1.68), Size => (0.92, 0.84, 0.68), others => <>);
      for I in 0 .. 16 loop
         declare
            A : constant Float := Ada.Numerics.Pi / 2.0 + 0.20 * Float (I - 10);
            X : constant Float := 1.9 - 2.2 * Cos (A);
            Z : constant Float := 3.25 + 2.22 * Sin (A);
            W : constant Float := 0.78 - 0.09 * Float (Integer'Max (0, I - 10));
         begin
            Specs (I + 3) :=
              (Lo => (X - W * 0.5, -0.15, Z - 0.32), Size => (W, 0.30, 0.64), Round => 0.05, others => <>);
         end;
      end loop;
      return Kit (Reaping_Hook, Specs);
   end Sickle;

   --  The gathered stems stay planted at the cut and pass through
   --  the free hand at one metre in the unscaled model.
   function Stems (Grain : Boolean) return Castle.Figures.Look_Id is
     (Kit ((if Grain then Grain_Heads else Grass_Heads),
           [(Lo => (-0.14, -0.20, -4.0), Size => (0.28, 0.28, 35.0), others => <>),
            (Lo => (-0.38, -0.02, -3.0), Size => (0.24, 0.25, 29.0), others => <>),
            (Lo => (0.13, -0.04, -3.5), Size => (0.25, 0.25, 32.5), others => <>),
            (Lo => (-0.20, -0.34, 30.0), Size => (0.44, 0.45, 5.2), Round => 0.12, others => <>),
            (Lo => (-0.60, -0.09, 25.0), Size => (0.46, 0.40, 5.0), Round => 0.10, others => <>),
            (Lo => (0.12, -0.02, 28.5), Size => (0.45, 0.42, 4.8), Round => 0.10, others => <>)]));

   procedure Put_Tool (T : Castle.Equipment.Tool; Grip : Frame) is
      F : Frame := Grip;
   begin
      case T is
         when Castle.Equipment.Axe =>
            F.O := F.O - F.Z * (Axe_Head_M - 0.1);
            Put_In (Axe, F);
         when Castle.Equipment.Builders_Roll =>
            F.O := F.O - F.Z * 0.12;
            Put_In (Mallet, F);
         when Castle.Equipment.Bow => Put_Bow (F);
         when Castle.Equipment.Bucket =>
            F.O := F.O - F.Z * Bail_M;
            Put_In (Pail (False), F);
         when Castle.Equipment.Pickaxe => Put_In (Pickaxe, F);
         when Castle.Equipment.Ladle => Put_In (Ladle, F);
         when Castle.Equipment.Sickle => Put_In (Sickle, F);
         when Castle.Equipment.Shovel =>
            F.O := F.O - F.Z * Shovel_Hook_M;
            Put_In (Shovel, F);
      end case;
   end Put_Tool;

   procedure Put_Rack_Load (Ground : Vec3; Turn : Float; Kind : Castle.Caravan.Rack_Load;
                            Count : Positive := Positive'Last) is separate;

   function Mallet return Castle.Figures.Look_Id is
     (Kit (Maul,
           [(Lo => (-0.46, -0.46, -2.0), Size => (0.92, 0.92, 7.55), Round => 0.32, others => <>),
            (Lo => (-1.35, -Mallet_Face, Mallet_Reach - 1.4), Size => (2.7, 2.0 * Mallet_Face, 2.8),
             Round => 0.35, others => <>),
            (Lo => (-1.42, -0.38, Mallet_Reach - 1.45), Size => (2.84, 0.76, 2.9), Round => 0.2, others => <>)]));

   --  A short gouge from the roll. Its cutting lip lies on the tool axis.
   function Gouge return Castle.Figures.Look_Id is
     (Kit (Chisel,
           [(Lo => (-0.68, -0.68, -1.9), Size => (1.36, 1.36, 3.3), Round => 0.3, others => <>),
            (Lo => (-0.45, -0.25, 1.4), Size => (0.9, 0.5, Gouge_Reach - 1.4), others => <>),
            (Lo => (-0.65, -0.6, 2.7), Size => (0.23, 0.75, Gouge_Reach - 2.7), others => <>),
            (Lo => (0.42, -0.6, 2.7), Size => (0.23, 0.75, Gouge_Reach - 2.7), others => <>)]));

   function Bowl_Blank return Castle.Figures.Look_Id is
     (Kit (Scoop,
           [(Lo => (-12.5, -0.58, 0.5), Size => (11.4, 1.16, 1.3), Round => 0.22, others => <>),
            (Lo => (-1.8, -1.65, 1.3), Size => (3.6, 3.3, 1.65), Round => 0.65, others => <>),
            (Lo => (-1.16, -1.0, 2.90), Size => (2.32, 2.0, Work_Top - 2.90), others => <>)]));

   function Stave_Pair return Castle.Figures.Look_Id is
     (Kit (Stave,
           [(Lo => (-2.5, -0.55, -1.9), Size => (1.8, 1.1, 4.55), others => <>),
            (Lo => (-0.7, -0.55, -1.9), Size => (1.8, 1.1, Work_Top + 1.9), others => <>),
            (Lo => (-2.6, -0.65, 1.4), Size => (3.8, 1.3, 0.52), others => <>)]));

   function Wedged_Haft return Castle.Figures.Look_Id is
     (Kit (Haft,
           [(Lo => (-0.5, -0.5, -3.1), Size => (1.0, 1.0, 5.5), Round => 0.18, others => <>),
            (Lo => (-2.0, -1.2, 0.35), Size => (4.0, 2.4, 2.15), Round => 0.25, others => <>),
            (Lo => (-0.68, -0.28, 2.5), Size => (1.36, 0.56, Work_Top - 2.5), others => <>)]));

   function Thatch_Paddle return Castle.Figures.Look_Id is
     (Kit (Paddle,
           [(Lo => (-0.43, -0.8, -1.9), Size => (0.86, 0.9, 7.6), Round => 0.28, others => <>),
            (Lo => (-2.0, -0.5, Paddle_Reach - 2.6), Size => (4.0, 0.95, 5.2), Round => 0.2, others => <>),
            (Lo => (-1.9, 0.4, Paddle_Reach - 2.2), Size => (3.8, Paddle_Face - 0.4, 0.6), others => <>),
            (Lo => (-1.9, 0.4, Paddle_Reach - 0.3), Size => (3.8, Paddle_Face - 0.4, 0.6), others => <>),
            (Lo => (-1.9, 0.4, Paddle_Reach + 1.6), Size => (3.8, Paddle_Face - 0.4, 0.6), others => <>)]));

   --  Each braced section runs five pixels from the sill to the
   --  next shoulder. The cap and peg finish at the mallet face.
   function Post_Block return Castle.Figures.Look_Id is
     (Kit (Shaft, [(Lo => (-1.6, -1.5, -2.0), Size => (3.2, 3.0, 5.0), Round => 0.12, others => <>)]));
   function Post_End (Seated : Boolean := False) return Castle.Figures.Look_Id is
     (Kit ((if Seated then Tenon else Post),
           [(Lo => (-1.6, -1.5, (if Seated then -2.0 else -9.0)), Size => (3.2, 3.0, (if Seated then 4.0 else 11.0)),
             Round => 0.12, others => <>),
            (Lo => (-1.0, -0.85, 2.0), Size => (2.0, 1.7, Work_Top - 2.0), others => <>)]));

   function Pincers return Castle.Figures.Look_Id is
     (Kit (Jaws,
           [(Lo => (-0.60, -1.9, -0.26), Size => (0.46, 3.2, 0.52), Round => 0.15, others => <>),
            (Lo => ( 0.14, -1.9, -0.26), Size => (0.46, 3.2, 0.52), Round => 0.15, others => <>),
            (Lo => (-0.75, 1.1, -0.34), Size => (1.5, 0.94, 0.68), Round => 0.2, others => <>),
            (Lo => (-0.23, 1.35, -0.48), Size => (0.46, 0.46, 0.96), Round => 0.10, others => <>),
            (Lo => (-0.85, 1.72, -0.32), Size => (0.45, 1.16, 0.64), Round => 0.12, others => <>),
            (Lo => ( 0.40, 1.72, -0.32), Size => (0.45, 1.16, 0.64), Round => 0.12, others => <>),
            (Lo => (-0.79, Jaw_Reach - 0.24, -0.28), Size => (0.51, 0.38, 0.56), others => <>),
            (Lo => ( 0.28, Jaw_Reach - 0.24, -0.28), Size => (0.51, 0.38, 0.56), others => <>)]));

   function Oak_Pin return Castle.Figures.Look_Id is
     (Kit (Dowel,
           [(Lo => (-0.31, -0.24, -0.31), Size => (0.62, 3.3, 0.62), Round => 0.13, others => <>),
            (Lo => (-0.21, 3.06, -0.21), Size => (0.42, 0.44, 0.42), Round => 0.10, others => <>)]));

   --  A broken piece of infill with the three rods still bound
   --  together. The alternating withies show through the old clay.
   function Wattle_Piece return Castle.Figures.Look_Id is
     (Kit (Old_Wattle,
           [(Lo => (-3.9, -0.30, -2.8), Size => (0.60, 0.60, 5.8), others => <>),
            (Lo => (-0.3, -0.30, -3.2), Size => (0.60, 0.60, 6.9), others => <>),
            (Lo => ( 3.3, -0.30, -2.7), Size => (0.60, 0.60, 6.0), others => <>),
            (Lo => (-4.5, -0.48, -2.1), Size => (9.5, 0.38, 0.56), others => <>),
            (Lo => (-4.8,  0.15, -0.2), Size => (9.5, 0.38, 0.56), others => <>),
            (Lo => (-4.2, -0.48,  1.8), Size => (8.9, 0.38, 0.56), others => <>),
            (Lo => (-3.5, -0.57, -1.7), Size => (5.8, 1.04, 3.6), Round => 0.3, others => <>),
            (Lo => (-2.7, -0.60,  1.5), Size => (3.8, 1.08, 1.5), Round => 0.3, others => <>)]));

   function Pegged_Joint (Seated : Boolean := False) return Castle.Figures.Look_Id is
     (Kit ((if Seated then Seated_Peg else Joint_Peg),
           [(Lo => (-4.5, -1.5, 0.8), Size => (9.0, 3.0, 1.45), Round => 0.1, others => <>),
            (Lo => (-0.45, -0.45, 2.25), Size => (0.9, 0.9, Work_Top - 2.25), Round => 0.25, others => <>),
            (Lo => (-1.2, -1.85, (if Seated then -2.0 else -0.35)),
             Size => (2.4, 3.7, (if Seated then 2.8 else 1.15)), others => <>)]));

   function Straw_Bunch return Castle.Figures.Look_Id is
     (Kit (Bunch,
           [(Lo => (-4.5, -0.8, 0.8), Size => (9.4, 1.6, Work_Top - 0.8), Round => 0.32, others => <>),
            (Lo => (-4.9, -2.0, 0.9), Size => (9.0, 1.3, 1.8), Round => 0.28, others => <>),
            (Lo => (-4.0, 0.75, 0.7), Size => (8.7, 1.3, 2.1), Round => 0.3, others => <>),
            (Lo => (-2.9, -2.1, 0.55), Size => (0.65, 4.25, 2.55), Round => 0.35, others => <>)]));

   --  Damp clay around two exposed ends of chopped straw. Local Z
   --  points up out of the cupped hand or away from the wall.
   function Daub_Pat return Castle.Figures.Look_Id is
     (Kit (Wet_Daub,
           [(Lo => (-1.45, -0.90, 0.00), Size => (2.90, 1.80, 1.15), Round => 0.30, others => <>),
            (Lo => (-1.14, -1.18, 0.18), Size => (2.33, 2.36, 0.85), Round => 0.24, others => <>),
            (Lo => (-1.05, -0.72, 0.91), Size => (1.85, 1.32, 0.66), Round => 0.23, others => <>),
            (Lo => (-0.52, -0.28, 1.51), Size => (0.89, 0.16, 0.11), others => <>),
            (Lo => (0.78, 0.12, 1.04), Size => (0.16, 0.98, 0.15), others => <>)]));

   Pot_Full_Now : Boolean := False;   --  which pot Paint_Pot paints

   function Paint_Pot (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Wf);
      use Castle.Colors;
   begin
      if Box = 2 then                                     --  the bail: a band of iron
         return Hex (Iron, 0.9);
      elsif Box = 3 then                                  --  the rim
         return (if H < 0.5 then Hex (Iron, 1.1) else Hex (Charcoal, 1.2));
      elsif F = Pos_Z then                                --  inside: stew, or the dark iron bottom
         if not Pot_Full_Now then
            return Hex (Charcoal, 0.7);
         end if;
         return (if H < 0.12 then Hex (Forest_Gold_Green, 1.2)
                 elsif H < 0.22 then Hex (Heraldic_Crimson)
                 elsif H < 0.3 then Hex (Gilded_Amber)
                 elsif H < 0.7 then Hex (Copper_Brown) else Hex (Warm_Umber));
      elsif F = Neg_Z then
         return Hex (Ash_Stone, 0.6);                     --  sooted
      end if;
      --  the sides: cast iron, sooty toward the bottom, a seam of rivets
      return (if V >= Hf - 2 then Hex (Ash_Stone, 0.7)
              elsif V = 1 and then U mod 2 = 0 then Hex (Silvered_Steel, 0.9)
              elsif H < 0.5 then Hex (Charcoal) else Hex (Ash_Stone));
   end Paint_Pot;

   function Pot (Full : Boolean) return Castle.Figures.Look_Id is
   begin
      if not Pot_Made then
         for B in Boolean loop
            Pot_Full_Now := B;
            Pot_L (B) := Many_Boxes
              ([(Lo => (-3.5, -3.5, 0.0), Size => (7.0, 7.0, 5.0), Glow => False, others => <>),      --  the belly
                (Lo => (-0.25, -3.2, 5.0), Size => (0.5, 6.4, 2.0), Glow => False, others => <>),    --  the bail, up to the hook
                (Lo => (-3.7, -3.7, 5.0), Size => (7.4, 7.4, 0.6), Glow => False, others => <>)],    --  the rim
               Paint_Pot'Access);
         end loop;
         Pot_Made := True;
      end if;
      return Pot_L (Full);
   end Pot;

   --  A handled earthenware crock. The narrow foot, rounded shoulder
   --  and knobbed lid follow Tacuinus XII and XXII. The two grips run
   --  fore and aft through the closed palms.
   Crock_Made : Boolean := False;
   Crock_L : Castle.Figures.Look_Id := 1;

   function Crock return Castle.Figures.Look_Id is
      function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
         pragma Unreferenced (Wf, Hf);
         use Castle.Colors;
      begin
         case Box is
            when 1 => return Hex (Shadow_Earth, 0.92 + H * 0.16);
            when 2 .. 4 =>
               if Box = 3 and then F not in Pos_Z | Neg_Z and then V = 0 then
                  return Hex ((if U mod 2 = 0 then Sand_Tan else Warm_Umber), 1.36);
               end if;
               return Hex (Warm_Copper, 1.00 + Float (Box - 2) * 0.17 + H * 0.16);
            when 5 | 7 => return Hex (Shadow_Earth, 1.12 + H * 0.16);
            when 6 => return Hex (Gilded_Amber, 0.95 + H * 0.20);
            when 8 | 9 => return Hex (Copper_Brown, 1.25 + H * 0.16);
            when 10 => return Hex (Warm_Umber, 0.76 + H * 0.20);
            when 11 | 12 => return Hex (Sand_Tan, 1.30 + H * 0.32);
            when others => return Hex (Warm_Copper, 1.20 + H * 0.12);
         end case;
      end Paint;
      function Ring (Width, Bottom, Height : Float) return Box_Spec is
        ((Lo => (-Width / 2.0, -Width / 2.0, Bottom), Size => (Width, Width, Height),
          Round => Width * 0.29, others => <>));
      function Ear (X, Y, Length, Width : Float) return Box_Spec is
        ((Lo => (X - Length * 0.5, Y - Width * 0.5, Castle.Equipment.Crock_Grip_M / Px - 0.35),
          Size => (Length, Width, 0.7), Round => 0.17, others => <>));
      X : constant Float := Castle.Equipment.Crock_Half_M / Px;
   begin
      if not Crock_Made then
         Crock_L := Many_Boxes
           ([Ring (4.0, 0.0, 0.5), Ring (4.8, 0.5, 1.0), Ring (5.6, 1.5, 2.0), Ring (5.2, 3.5, 0.65),
             Ring (4.5, 4.15, 0.36), Ring (4.9, 4.51, 0.34), Ring (4.3, 4.85, 0.20),
             Ring (4.6, 5.05, 0.33), Ring (3.4, 5.38, 0.42), Ring (1.15, 5.8, 0.68),
             Ear (-X, 0.0, 0.70, 3.3), Ear (X, 0.0, 0.70, 3.3),
             Ear (-3.1, -1.3, 1.80, 0.7), Ear (3.1, -1.3, 1.80, 0.7),
             Ear (-3.1,  1.3, 1.80, 0.7), Ear (3.1,  1.3, 1.80, 0.7)], Paint'Access);
         Crock_Made := True;
      end if;
      return Crock_L;
   end Crock;

   --  The pieces a fire is drawn from: one small cube each, in the colours
   --  of a flame from its heart to its tips, and of smoke.
   Bit_Px     : constant := Bit_M / 0.05;      --  body pixels on a side
   Flame_Made : array (Flame_Heat) of Boolean := [others => False];
   Flame_L    : array (Flame_Heat) of Castle.Figures.Look_Id := [others => 1];
   Smoke_Made : array (Smoke_Shade) of Boolean := [others => False];
   Smoke_L    : array (Smoke_Shade) of Castle.Figures.Look_Id := [others => 1];
   Heat_Now   : Flame_Heat := 1;               --  which piece Paint_Flame_Bit paints
   Shade_Now  : Smoke_Shade := 1;

   function Paint_Flame_Bit (F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (F, U, V, Wf, Hf);
      use Castle.Colors;
   begin
      return (case Heat_Now is
                 when 1 => (if H < 0.5 then Hex (Flame_Core, 1.15) else Hex (Flame_Core)),
                 when 2 => (if H < 0.5 then Hex (Flame_Core) else Hex (Aged_Gold, 1.25)),
                 when 3 => (if H < 0.35 then Hex (Aged_Gold, 1.25) else Hex (Flame_Edge)),
                 when 4 => (if H < 0.5 then Hex (Flame_Edge, 0.95) else Hex (Ember_Glow)),
                 when 5 => (if H < 0.5 then Hex (Ember_Glow, 0.8) else Hex (Ember_Glow, 0.6)));
   end Paint_Flame_Bit;

   function Flame_Bit (Heat : Flame_Heat) return Castle.Figures.Look_Id is
   begin
      if not Flame_Made (Heat) then
         Heat_Now := Heat;
         Flame_L (Heat) := One_Box ((-0.5 * Bit_Px, -0.5 * Bit_Px, 0.0), (Bit_Px, Bit_Px, Bit_Px),
                                    Paint_Flame_Bit'Access, Glow => True);
         Flame_Made (Heat) := True;
      end if;
      return Flame_L (Heat);
   end Flame_Bit;

   function Paint_Smoke_Bit (F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (F, U, V, Wf, Hf);
      use Castle.Colors;
   begin
      return (case Shade_Now is
                 when 1 => (if H < 0.5 then Hex (Fog_Gray) else Hex (Fog_Gray, 1.15)),
                 when 2 => (if H < 0.5 then Hex (Silvered_Steel) else Hex (Silvered_Steel, 1.2)),
                 when 3 => (if H < 0.5 then Hex (Salt_Pale, 0.85) else Hex (Salt_Pale)));
   end Paint_Smoke_Bit;

   function Smoke_Bit (Shade : Smoke_Shade) return Castle.Figures.Look_Id is
   begin
      if not Smoke_Made (Shade) then
         Shade_Now := Shade;
         Smoke_L (Shade) := One_Box ((-0.5 * Bit_Px, -0.5 * Bit_Px, 0.0), (Bit_Px, Bit_Px, Bit_Px),
                                     Paint_Smoke_Bit'Access, Casts => False, Thin => True);
         Smoke_Made (Shade) := True;
      end if;
      return Smoke_L (Shade);
   end Smoke_Bit;

   function Paint_Embers (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (U, V, Wf, Hf);
      use Castle.Colors;
   begin
      if Box = 1 then                                     --  the bed of coals
         return (if F /= Pos_Z then Hex (Charcoal, 0.8)
                 elsif H < 0.3 then Hex (Ember_Glow, 1.0) elsif H < 0.5 then Hex (Flame_Edge, 0.9)
                 elsif H < 0.8 then Hex (Charcoal) else Hex (Ash_Stone, 1.4));
      end if;
      --  charred sticks across it, glowing in places
      return (if H < 0.15 then Hex (Ember_Glow, 0.9) elsif H < 0.6 then Hex (Charcoal) else Hex (Dark_Bark, 0.7));
   end Paint_Embers;

   --  The bed and the sticks across it; Lit: the coals glow.
   function Bed_Boxes (Lit : Boolean) return Box_Specs is
     ([(Lo => (-4.0, -4.0, 0.0), Size => (8.0, 8.0, 0.6), Glow => Lit, others => <>),    --  the coals, or the ash
       (Lo => (-4.0, -0.6, 0.6), Size => (8.0, 1.2, 1.2), Glow => False, others => <>),
       (Lo => (-0.6, -4.0, 1.4), Size => (1.2, 8.0, 1.2), Glow => False, others => <>),
       (Lo => (-3.0, -3.0, 0.6), Size => (6.0, 1.0, 1.0), Glow => False, others => <>)]);

   function Embers return Castle.Figures.Look_Id is
   begin
      if not Embers_Made then
         Embers_L := Many_Boxes (Bed_Boxes (Lit => True), Paint_Embers'Access);
         Embers_Made := True;
      end if;
      return Embers_L;
   end Embers;

   function Paint_Ashes (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (U, V, Wf, Hf);
      use Castle.Colors;
   begin
      if Box = 1 then                                     --  grey ash, a few dead coals in it
         return (if F /= Pos_Z then Hex (Charcoal, 0.8)
                 elsif H < 0.35 then Hex (Fog_Gray, 1.2) elsif H < 0.7 then Hex (Stone_Gray) else Hex (Charcoal));
      end if;
      return (if H < 0.5 then Hex (Charcoal) elsif H < 0.85 then Hex (Dark_Bark, 0.7) else Hex (Stone_Gray, 0.9));
   end Paint_Ashes;

   --  The bed stays a hand high under the sleeper and the cloak.
   --  Five straw bundles sit on a plaited mat. Stagger their cut
   --  ends, with a short roll under the head at the negative X end.
   type Pallet_Part is (Finished_Mat, Bare_Mat, Moving_Roll);
   Pallet_Made : array (Pallet_Part) of Boolean := [others => False];
   Pallet_L : array (Pallet_Part) of Castle.Figures.Look_Id := [others => 1];

   function Straw_Bed (Part : Pallet_Part) return Castle.Figures.Look_Id is
      use Castle.Colors;
      First : constant Positive := (if Part = Bare_Mat then 2 else 1);

      --  The roll winds around Y. Both ends show the same coil seen
      --  from opposite sides. Two straw twists bind the outer turn.
      function Roll_Colour (F : Face; U, V, Wf, Hf : Natural; Grain : Float) return Unsigned_32 is
         Along : constant Natural := (if F in Pos_Z | Neg_Z then V else U);
         Span : constant Natural := (if F in Pos_Z | Neg_Z then Hf else Wf);
         Edge : constant Natural := Natural'Min (Along, Span - Along - 1);
      begin
         if F in Pos_Y | Neg_Y then
            declare
               X : constant Float := (2.0 * Float (U) + 1.0) / Float (Wf) - 1.0;
               Z : constant Float := (2.0 * Float (V) + 1.0) / Float (Hf) - 1.0;
               R : constant Float := Sqrt (X * X + Z * Z);
               Turn : constant Float := 2.35 * R - (if R = 0.0 then 0.0 else Arctan (Z, X, 1.0));
            begin
               if R < 0.10 or else abs (Turn - Float'Rounding (Turn)) < 0.15 then
                  return Hex (Warm_Umber, Grain);
               end if;
               return Hex (Gilded_Amber, 1.2 * Grain);
            end;
         elsif Edge in Span / 10 .. Span / 7 then
            return Hex (Copper_Brown, (if (U + V) mod 2 = 0 then 0.86 else 1.22) * Grain);
         end if;
         return Hex (Thatch_Straw, Grain * (if (U + V / 4) mod 4 = 0 then 1.05 else 1.38));
      end Roll_Colour;

      function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
         K : constant Positive := Box + First - 1;
         Grain : constant Float := 0.90 + 0.20 * H;
      begin
         if K = 1 then
            return Roll_Colour (F, U, V, Wf, Hf, Grain);
         elsif K = 4 then
            --  Pairs of stems over and under, offset on the next course.
            return Hex ((if (U + 2 * V) mod 4 < 2 then Gilded_Amber else Sand_Tan), Grain);
         elsif K in 2 | 3 | 14 | 15 then
            return Hex (Copper_Brown, (if (U + V) mod 3 = 0 then 1.27 else 0.88) * Grain);
         elsif K in 10 .. 13 then
            return Hex (Gilded_Amber, (if U mod 5 = 0 then 0.91 else 1.41) * Grain);
         end if;
         return Paint_Pallet (F, U, V, Wf, Hf, H, K);
      end Paint;

      function Make return Castle.Figures.Look_Id is
         --  Keep the transverse pieces together on the first row of
         --  the skin. Omitting the bolster leaves the mat's nets in place.
         Mat : constant Box_Specs :=
           [(Lo => (-18.6, -6.5, 1.62), Size => (6.0, 13.0, 1.14), Round => 0.50, others => <>),
            (Lo => ( -9.4, -7.7, 0.40), Size => (0.62, 15.3, 1.68), Round => 0.23, others => <>),
            (Lo => ( 11.5, -7.6, 0.38), Size => (0.55, 15.4, 1.67), Round => 0.21, others => <>),
            (Lo => (-18.5, -8.0, 0.00), Size => (37.0, 16.0, 0.56), others => <>),
            (Lo => (-18.3, -7.5, 0.46), Size => (36.0, 3.0, 1.28), Round => 0.57, others => <>),
            (Lo => (-18.8, -4.5, 0.46), Size => (37.8, 3.0, 1.49), Round => 0.65, others => <>),
            (Lo => (-19.0, -1.5, 0.46), Size => (37.3, 3.0, 1.54), Round => 0.65, others => <>),
            (Lo => (-18.6,  1.5, 0.46), Size => (37.4, 3.0, 1.45), Round => 0.63, others => <>),
            (Lo => (-18.1,  4.5, 0.46), Size => (35.8, 3.0, 1.34), Round => 0.60, others => <>),
            --  Stalks sticking out of the sides and the staggered foot.
            (Lo => (-12.2, -7.9, 0.55), Size => (6.5, 0.51, 0.36), others => <>),
            (Lo => (  7.4,  7.3, 0.56), Size => (8.5, 0.58, 0.42), others => <>),
            (Lo => ( 13.5, -6.1, 1.53), Size => (5.4, 0.38, 0.33), others => <>),
            (Lo => ( 11.9,  5.6, 1.56), Size => (6.6, 0.43, 0.40), others => <>),
            --  Tuck each twist into the opposite selvage, clear of the sleeper.
            (Lo => ( -9.8, -7.7, 1.47), Size => (1.37, 1.12, 0.72), Round => 0.31, others => <>),
            (Lo => ( 11.1,  6.4, 1.53), Size => (1.29, 1.24, 0.65), Round => 0.28, others => <>)];
      begin
         if Part = Moving_Roll then
            --  Give the spiral a 15-texel end face on a single rounded box.
            return Many_Boxes
              ([(Lo => (-2.5, -6.5, -2.5), Size => (5.0, 13.0, 5.0), Round => 2.25, others => <>)],
               Paint'Access, Fill => Hex (Thatch_Straw), Casts => False, Texels_Per_Px => 3);
         end if;
         return Many_Boxes (Mat (First .. Mat'Last), Paint'Access, Fill => Hex (Thatch_Straw), Casts => False);
      end Make;
   begin
      if not Pallet_Made (Part) then
         Pallet_L (Part) := Make;
         Pallet_Made (Part) := True;
      end if;
      return Pallet_L (Part);
   end Straw_Bed;

   function Pallet return Castle.Figures.Look_Id is (Straw_Bed (Finished_Mat));
   function Pallet_Body return Castle.Figures.Look_Id is (Straw_Bed (Bare_Mat));
   function Pallet_Roll return Castle.Figures.Look_Id is (Straw_Bed (Moving_Roll));

   Litter_Made : Boolean := False;
   Litter_L : Castle.Figures.Look_Id := 1;

   procedure Spread_Litter (Base : Frame; Bay : Positive; Wear : Natural; Dirty : Boolean) is separate;

   procedure Spread_Litter (Base : Frame; Bay : Positive := 1; Wear : Natural := 0) is
   begin
      --  The loose straw is either a fresh sheaf or a dirty shovel load.
      Spread_Litter (Base, Bay, Wear, Dirty => Wear > 0);
   end Spread_Litter;

   procedure Put_Stall_Bed (Front, Back, Pivot : Vec3; Turn : Float; Bay : Positive;
                            Wear : Natural := 0; Dirty : Boolean := False) is
      Up : constant Vec3 := (0.0, 0.0, 1.0);
      Start : constant Vec3 := Pivot + Rotate (Front - Pivot, Up, Turn);
      --  The footprint can already include bays that have no bedding.
      Step : constant Vec3 := Rotate (Normalize (Back - Front), Up, Turn) * (Float (Castle.Buildings.Stall_B) * 0.25);
      Yaw : constant Float := Heading_Of ((Step.Y, -Step.X, 0.0), 0.0);
      Across : constant Vec3 := (Cos (Yaw), Sin (Yaw), 0.0);
   begin
      Spread_Litter ((Across, Cross (Up, Across), Up, Start + Step * (Float (Bay) + 0.5)), Bay, Wear, Dirty);
   end Put_Stall_Bed;

   procedure Put_Stall_Straw (Front, Back, Pivot : Vec3; Turn : Float; Count : Natural) is
   begin
      for K in 1 .. Count loop
         Put_Stall_Bed (Front, Back, Pivot, Turn, K);
      end loop;
   end Put_Stall_Straw;

   type Muck_Size is (On_Spade, One_Load, Small_Heap, Half_Heap, Full_Heap);
   Muck_Made : array (Muck_Size) of Boolean := [others => False];
   Muck_L : array (Muck_Size) of Castle.Figures.Look_Id := [others => 1];

   function Muck_Look (Kind : Muck_Size) return Castle.Figures.Look_Id is
      use Castle.Colors;
      --  The heap spreads before it rises. Its outline stays fixed
      --  between these stages, regardless of how often a yard is drawn.
      Scale : constant Vec3 :=
        (case Kind is
            when One_Load => (0.51, 0.54, 0.38),
            when Small_Heap => (0.65, 0.69, 0.53),
            when Half_Heap => (0.80, 0.84, 0.74),
            when Full_Heap | On_Spade => (1.0, 1.0, 1.0));
      Pieces : Box_Specs (1 .. 18);
      N, Clods : Natural := 0;

      --  Work in body pixels from the centre of each clod's base.
      procedure Lump (X, Y, Bottom, Length, Depth, Height : Float) is
         Size : constant Vec3 := (Length * Scale.X, Depth * Scale.Y, Height * Scale.Z);
         Edge : constant Float := (if Kind = On_Spade then 0.43 else 0.20);
      begin
         N := N + 1;
         Pieces (N) :=
           (Lo => (X * Scale.X - 0.5 * Size.X, Y * Scale.Y - 0.5 * Size.Y, Bottom * Scale.Z),
            Size => Size, Round => Edge * Float'Min (Size.Z, Float'Min (Size.X, Size.Y)),
            Taper => (if Kind = On_Spade then -0.32 else -0.59), others => <>);
      end Lump;

      --  A few broken stems protrude from the clods. Bury the
      --  underside in the supporting lump, also on the smallest heap.
      procedure Stalk (At_Clod : Positive; Dx, Dy, Length : Float; Across : Boolean := False) is
         B : Box_Spec renames Pieces (At_Clod);
         --  The exposed 0.29 of a stem finishes the last fifth of a
         --  pixel above the crown, also on the shallow one-load heap.
         W : constant Float := (if Kind = On_Spade then 0.20 elsif Across then 0.46 * Scale.Z
                                else 0.20 * Scale.Z / 0.29);
         X : constant Float := (if Across then W else Length * Scale.X);
         Y : constant Float := (if Across then Length * Scale.Y else W);
      begin
         N := N + 1;
         Pieces (N) :=
           (Lo => B.Lo + (0.5 * (B.Size.X - X) + Dx * Scale.X,
                          0.5 * (B.Size.Y - Y) + Dy * Scale.Y, B.Size.Z - 0.52 * W),
            Size => (X, Y, 0.81 * W), Round => 0.24 * W, others => <>);
      end Stalk;

      function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
         pragma Unreferenced (Wf);
         --  Broken straw catches across each slope in loose diagonal
         --  swathes. Vary the pitch and direction between shoulders.
         Thread : constant Integer := V + (if Box mod 2 = 0 then 1 else -1) * (U / (2 + Box mod 3));
         Strand : constant Float := Castle.Hash.Unit_2 (201, (U + V) / 6, 17 * Box + Thread);
         Crumb : constant Float := Castle.Hash.Unit_2 (379, U / 2, V / 2 + 17 * Box);
         Dark : constant Boolean := F = Neg_Z or else (F /= Pos_Z and then 3 * V >= 2 * Hf);
      begin
         if Box > Clods then
            return Hex ((if Box mod 3 = 0 then Sand_Tan else Thatch_Straw), 1.01 + 0.32 * H);
         elsif Strand > 0.70 and then not Dark and then H > 0.08 then
            return Hex ((if Strand > 0.84 then Thatch_Straw else Sand_Tan), 0.71 + 0.50 * H);
         end if;
         return Hex ((if Crumb < 0.38 then Shadow_Earth else Ashen_Brown),
                     (if Dark then 0.58 else 0.73) + 0.20 * Strand + 0.31 * H);
      end Paint;
   begin
      if Muck_Made (Kind) then
         return Muck_L (Kind);
      end if;
      if Kind = On_Spade then
         Lump (0.0, 0.0, 0.0, 4.0, 4.4, 1.2);
         Lump (-0.35, 0.35, 0.56, 2.65, 2.8, 1.24);
         Lump (0.95, -0.85, 0.37, 1.91, 2.2, 1.03);
         Clods := N;
         Stalk (1, -0.6, -1.05, 2.1);
         Stalk (3, 0.0, -0.15, 1.9, Across => True);
      else
         --  Loose earth and spent bedding, heaped before carting
         --  (Henley, Husbandry, p. 19). The crown sinks into a wide
         --  apron. Each shoulder overlaps the centre below its ridge.
         --  Pack the six slopes in pairs across the three skin rows.
         Lump (-1.65, 0.4, 0.0, 23.0, 16.0, 14.8);
         Lump (-1.6, -6.0, 0.0, 17.0, 8.0, 6.6);
         Lump (0.0, -0.45, 0.0, 30.0, 12.0, 9.2);
         Lump (9.0, 3.7, 0.0, 12.0, 8.0, 5.6);
         Lump (2.0, -0.65, 1.2, 22.0, 13.0, 11.5);
         Lump (0.5, 6.0, 0.0, 14.0, 8.0, 8.1);
         Clods := N;
         Stalk (1, -2.5, 0.2, 4.9, Across => True);
         Stalk (1, 0.1, -0.8, 7.9);
         Stalk (1, 1.3, 0.1, 5.3);
         Stalk (1, -1.0, 1.6, 6.1);
         Stalk (2, 1.0, -0.2, 4.9);
         Stalk (2, -0.8, -1.1, 6.7);
         Stalk (5, 1.8, -1.6, 5.1);
         Stalk (5, 1.3, -0.5, 5.9);
         Stalk (4, 0.4, 0.7, 3.7);
         Stalk (4, -0.6, 0.0, 4.1);
         Stalk (6, -0.3, 0.1, 5.7);
         Stalk (6, 0.9, 1.0, 6.1);
      end if;
      Muck_L (Kind) := Many_Boxes
        (Pieces (1 .. N), Paint'Access, Fill => Hex (Ashen_Brown), Texels_Per_Px => (if Kind = On_Spade then 3 else 1));
      Muck_Made (Kind) := True;
      return Muck_L (Kind);
   end Muck_Look;

   function Muck_Heap (Loads : Positive) return Castle.Figures.Look_Id is
     (Muck_Look ((case Loads is
                     when 1 => One_Load, when 2 .. 3 => Small_Heap,
                     when 4 .. 7 => Half_Heap, when others => Full_Heap)));

   function Muck_Clump return Castle.Figures.Look_Id is (Muck_Look (On_Spade));

   Hearth_Made : array (Hearth_State) of Boolean := [others => False];
   Hearth_L : array (Hearth_State) of Castle.Figures.Look_Id := [others => 1];

   function Hearth_Cover_At (Base : Frame; Phase : Float) return Frame is
      T : constant Float := Float'Min (1.0, Float'Min ((Phase - 0.16) / 0.24, (0.85 - Phase) / 0.20));
      Lift : constant Float := T * T * (3.0 - 2.0 * T);
      F : Frame := Base;
   begin
      if T > 0.0 then
         --  Tip about the far edge and lift the lip clear of the ash.
         F.Y := Rotate (Base.Y, Base.X, 0.48 * Lift);
         F.Z := Rotate (Base.Z, Base.X, 0.48 * Lift);
         F.O := Base.O + (F.Y - Base.Y) * 0.225 + (Base.Z - F.Z) * 0.034 + Base.Z * (0.045 * Lift);
      end if;
      return F;
   end Hearth_Cover_At;

   function Covered_Hearth (State : Hearth_State := Hearth_Cold) return Castle.Figures.Look_Id is
      use Castle.Colors;
      X : constant := Castle.Domestic.Hearth_X / Px;
      Y : constant := Castle.Domestic.Hearth_Y / Px;
      Hot : constant Boolean := State = Hearth_Heating;

      function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
         Grain : constant Float := 0.87 + 0.26 * H;
      begin
         if Box = 12 then
            --  One short split over the ash, char showing along its grain.
            return (if F in Pos_X | Neg_X then Hex (Weathered_Oak, 0.88 * Grain)
                    elsif H < 0.35 then Hex (Charcoal) else Hex (Dark_Bark, Grain));
         elsif Box > 12 then
            --  Orange flecks under a hot lid. A banked fire shows
            --  through fewer holes and only a dull red at the rim.
            if Integer'Max (Wf, Hf) >= 4 and then H < 0.32 then
               return Hex (Warm_Copper, 0.28);  --  broken light at the lip
            end if;
            return (if Hot then Hex (Flame_Edge, 0.55 + 0.45 * H)
                    else Hex (Ember_Glow, 0.34 + 0.21 * H));
         elsif Box <= 5 then
            return Hex ((if Box = 1 then Ashen_Brown else Copper_Brown), Grain);
         elsif Box = 6 then
            return Paint_Ashes (1, F, U, V, Wf, Hf, H);
         elsif Box = 7 or else F = Neg_Z then
            return Hex (Charcoal, Grain);
         elsif Box = 8 and then F = Pos_Z  --  soot stays in the vents when the embers go out
           and then U in 2 | 5 | 8 and then V in 2 | 6
         then
            return Hex (Charcoal, Grain);
         else
            return Hex (Aged_Leather, (if F = Pos_Z then 1.65 else 1.15) * Grain);
         end if;
      end Paint;

      function Make return Castle.Figures.Look_Id is
         Bed : constant Box_Specs :=
            [(Lo => (-X, -Y, 0.0), Size => (2.0 * X, 2.0 * Y, 0.40), others => <>),
             --  Raised clay curb, with cold ash below the lip.
             (Lo => (-X, -Y, 0.3), Size => (2.0 * X, 1.5, 1.0), Round => 0.4, others => <>),
             (Lo => (-X, Y - 1.5, 0.3), Size => (2.0 * X, 1.5, 1.0), Round => 0.4, others => <>),
             (Lo => (-X, 1.5 - Y, 0.3), Size => (1.5, 2.0 * Y - 3.0, 1.0), Round => 0.4, others => <>),
             (Lo => (X - 1.5, 1.5 - Y, 0.3), Size => (1.5, 2.0 * Y - 3.0, 1.0), Round => 0.4, others => <>),
             (Lo => (1.5 - X, 1.5 - Y, 0.3), Size => (2.0 * X - 3.0, 2.0 * Y - 3.0, 0.38), others => <>),
             --  A broad flat cover with a blackened lip and a loop handle.
             (Lo => (-5.5, -4.5, 0.65), Size => (11.0, 9.0, 0.48), On => Chest, others => <>),
             (Lo => (-5.1, -4.1, 1.05), Size => (10.2, 8.2, 0.87), Round => 0.38, On => Chest, others => <>),
             (Lo => (-1.9, -0.55, 1.85), Size => (0.8, 1.1, 1.3), On => Chest, others => <>),
             (Lo => ( 1.1, -0.55, 1.85), Size => (0.8, 1.1, 1.3), On => Chest, others => <>),
             (Lo => (-1.9, -0.55, 3.05), Size => (3.8, 1.1, 0.7), On => Chest, others => <>)];
         function Hole (A, B : Float) return Box_Spec is
           ((Lo => (A - 0.28, B - 0.28, 1.78), Size => (0.56, 0.56, 0.18),
             Glow => True, On => Head, Round => 0.08, others => <>));
         Split : constant Vec3 := (6.8, 1.4, 1.0);
         --  Pinholes lie in the centre of sooted texels on the cover.
         --  The four slits sit between the ash and the blackened lip.
         Gaps : constant Box_Specs :=
           [(Lo => Hearth_Fuel_At * (1.0 / Px) - Split * 0.5, Size => Split, Round => 0.28, others => <>),
            (Lo => (-2.1, -2.1, 0.66), Size => (2.5, 1.0, 0.27), Glow => True, others => <>),
            (Lo => ( 0.9, -1.0, 0.66), Size => (1.6, 0.7, 0.32), Glow => True, others => <>),
            Hole (-2.78, -1.82), Hole (0.0, 1.82),
            (Lo => (-3.9, -4.56, 0.70), Size => (4.8, 0.30, 0.22), Glow => True, On => Head, others => <>),
            (Lo => (-1.5,  4.26, 0.70), Size => (5.2, 0.30, 0.22), Glow => True, On => Head, others => <>),
            Hole (2.78, 1.82), Hole (2.78, -1.82), Hole (0.0, -1.82), Hole (-2.78, 1.82),
            (Lo => (-5.56, -0.8, 0.70), Size => (0.30, 3.4, 0.22), Glow => True, On => Head, others => <>),
            (Lo => ( 5.26, -2.3, 0.70), Size => (0.30, 3.6, 0.22), Glow => True, On => Head, others => <>)];
         N : constant Natural :=
           (case State is when Hearth_Cold => 0, when Hearth_Heating => Gaps'Length, when Hearth_Banked => 7);
      begin
         return Many_Boxes (Bed & Gaps (1 .. N), Paint'Access, Fill => Hex (Ashen_Brown));
      end Make;
   begin
      if not Hearth_Made (State) then
         Hearth_L (State) := Make;
         Hearth_Made (State) := True;
      end if;
      return Hearth_L (State);
   end Covered_Hearth;

   procedure Put_Hearth (Base : Frame; State : Hearth_State; Phase : Float := 0.0) is
      Cover : constant Frame := Hearth_Cover_At (Base, Phase);
      Parts : Frames := [Chest | Head => Cover, others => Base];
   begin
      --  The lid tips in the worker's hand while the fuel stays below.
      --  Hide the glints inside the clay once the lid clears the fire.
      --  Only the embers themselves shine while it is open.
      if Cover.O.Z - Base.O.Z > 0.01 then
         Parts (Head) := (Cover.X * 0.88, Cover.Y * 0.88, Cover.Z * 0.65, Cover.O + Cover.Z * 0.018);
      end if;
      Castle.Figures.Add (Covered_Hearth (State), Parts);
   end Put_Hearth;

   function Ashes return Castle.Figures.Look_Id is
   begin
      if not Ashes_Made then
         Ashes_L := Many_Boxes (Bed_Boxes (Lit => False), Paint_Ashes'Access);
         Ashes_Made := True;
      end if;
      return Ashes_L;
   end Ashes;

   ------------------------------------------------------------------ tools

   Axe_Made, Bow_Made : Boolean := False;
   Axe_L, Bow_L : Castle.Figures.Look_Id := 1;

   function Paint_Axe (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (U, Wf, Hf);
      use Castle.Colors;
   begin
      case Box is
         when 1 =>                                        --  the haft: ash, worn pale where it is held
            return (if V >= 8 then Hex (Copper_Brown, (if H < 0.5 then 1.1 else 1.25))
                    elsif H < 0.25 then Hex (Warm_Umber, 0.9) else Hex (Copper_Brown, 0.95));
         when 2 =>                                        --  the poll and the eye
            return (if H < 0.5 then Hex (Iron) else Hex (Iron, 1.2));
         when others =>                                   --  the bit, bright along its edge
            return (if F = Pos_Y then Hex (Salt_Pale)
                    elsif H < 0.5 then Hex (Silvered_Steel, 0.85) else Hex (Silvered_Steel));
      end case;
   end Paint_Axe;

   function Axe return Castle.Figures.Look_Id is
   begin
      if not Axe_Made then
         Axe_L := Many_Boxes
           ([(Lo => (-0.45, -0.55, 0.0), Size => (0.9, 1.1, 11.0), Taper => -0.15, others => <>),   --  the haft
             (Lo => (-0.7, -1.1, 8.4), Size => (1.4, 2.0, 2.4), others => <>),                      --  the poll and eye
             (Lo => (-0.4, 0.7, 7.9), Size => (0.8, 2.7, 3.4), Round => 0.15, others => <>)],       --  the bit
            Paint_Axe'Access);
         Axe_Made := True;
      end if;
      return Axe_L;
   end Axe;

   Quiver_Made : Boolean := False;
   Quiver_L    : Castle.Figures.Look_Id := 1;

   function Paint_Quiver (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (U, Wf);
      use Castle.Colors;
   begin
      case Box is
         when 1 =>                                        --  the tube: leather, a seam of stitches down it
            return (if F = Neg_Y and then V mod 2 = 0 then Hex (Warm_Umber, 0.8)
                    elsif H < 0.3 then Hex (Aged_Leather, 0.9) else Hex (Aged_Leather, 1.05));
         when 2 =>                                        --  the band round its mouth
            return (if H < 0.5 then Hex (Warm_Umber, 0.85) else Hex (Warm_Umber));
         when others =>                                   --  an arrow's end: the shaft, the fletching, the nock
            if F in Pos_Z | Neg_Z then
               return Hex (Copper_Brown, 1.2);
            end if;
            return (if V = 0 then Hex (Copper_Brown, 1.2)
                    elsif V + 2 >= Hf then RGBA (150, 116, 70)
                    elsif Box mod 2 = 0 then RGBA (220, 220, 210) else RGBA (196, 198, 190));
      end case;
   end Paint_Quiver;

   function Quiver return Castle.Figures.Look_Id is
   begin
      if not Quiver_Made then
         Quiver_L := Many_Boxes
           ([(Lo => (-1.1, -1.1, 0.0), Size => (2.2, 2.2, 8.0), Taper => -0.22, Round => 0.8, others => <>),    --  the tube
             (Lo => (-1.3, -1.3, 6.8), Size => (2.6, 2.6, 1.2), Round => 0.8, others => <>),                    --  the band
             (Lo => (-0.85, -0.75, 7.0), Size => (0.6, 0.6, 5.0), Round => 0.0, others => <>),                  --  four arrows
             (Lo => (0.30, -0.55, 7.0), Size => (0.6, 0.6, 5.6), Round => 0.0, others => <>),
             (Lo => (-0.55, 0.25, 7.0), Size => (0.6, 0.6, 6.0), Round => 0.0, others => <>),
             (Lo => (0.35, 0.40, 7.0), Size => (0.6, 0.6, 4.6), Round => 0.0, others => <>)],
            Paint_Quiver'Access);
         Quiver_Made := True;
      end if;
      return Quiver_L;
   end Quiver;

   procedure Put_In (L : Castle.Figures.Look_Id; F : Frame) is
   begin
      Castle.Figures.Add (L, [others => F]);
   end Put_In;

   --  The bow: a grip, four pieces to a limb, each turned a little further
   --  toward the string than the one before, and the string in two halves
   --  from the tips to where it is held.
   Bow_Grip_M   : constant := 0.12;
   Bow_Piece_M  : constant := 0.12;
   Bow_Pieces   : constant := 4;
   Bow_Bend     : constant array (1 .. Bow_Pieces) of Float := [0.10, 0.24, 0.40, 0.58];
   --  each piece's turn from the grip's line at rest (rad); drawn, they grow by
   Bow_Flex     : constant := 0.55;
   String_M     : constant := 0.5;                        --  the length a half of the string is made at
   Bow_Limb     : constant array (Boolean, 1 .. Bow_Pieces) of Bone :=
     [True  => [Chest, Head, Upper_Arm_L, Forearm_L],     --  the upper limb, from the grip out
      False => [Hand_L, Upper_Arm_R, Forearm_R, Hand_R]];
   Bow_String   : constant array (Boolean) of Bone := [True => Thigh_L, False => Shin_L];

   function Paint_Bow (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (U, Wf, Hf);
      use Castle.Colors;
   begin
      if Box = 1 then                                     --  the grip, bound in leather
         return (if V mod 2 = 0 then Hex (Aged_Leather) else Hex (Dark_Bark, 1.2));
      elsif Box >= 10 then                                --  the string: flax
         return Hex (Sand_Tan, (if H < 0.5 then 1.5 else 1.65));
      elsif (Box = 5 or else Box = 9) and then V = 0 then --  the horn nocks at the tips
         return Hex (Salt_Pale, 0.8);
      end if;
      --  yew: pale sapwood on the back, the heartwood darker on the belly
      return (if F = Pos_Y then Hex (Gilded_Amber, (if H < 0.5 then 0.85 else 0.95))
              elsif F = Neg_Y then Hex (Warm_Umber, (if H < 0.5 then 0.8 else 0.9))
              else Hex (Copper_Brown, (if H < 0.5 then 0.85 else 0.95)));
   end Paint_Bow;

   function Bow return Castle.Figures.Look_Id is
      Wide : constant array (1 .. Bow_Pieces) of Float := [1.0, 0.95, 0.85, 0.7];    --  across the limb
      Deep : constant array (1 .. Bow_Pieces) of Float := [0.85, 0.75, 0.65, 0.55];  --  back to belly
      Long : constant Float := Bow_Piece_M / Px + 0.35;   --  each piece reaches a little into the next
      Specs : Box_Specs (1 .. 3 + 2 * Bow_Pieces);
   begin
      if not Bow_Made then
         Specs (1) := (Lo => (-0.6, -0.6, -0.5 * Bow_Grip_M / Px), Size => (1.2, 1.2, Bow_Grip_M / Px),
                       others => <>);
         for Up in Boolean loop
            for I in 1 .. Bow_Pieces loop
               Specs (1 + (if Up then 0 else Bow_Pieces) + I) :=
                 (Lo => (-0.5 * Wide (I), -0.5 * Deep (I), -0.2), Size => (Wide (I), Deep (I), Long),
                  On => Bow_Limb (Up, I), Taper => -0.12, others => <>);
            end loop;
         end loop;
         for Up in Boolean loop
            Specs (2 * Bow_Pieces + (if Up then 2 else 3)) :=
              (Lo => (-0.15, -0.15, 0.0), Size => (0.3, 0.3, String_M / Px), On => Bow_String (Up),
               Round => 0.1, others => <>);
         end loop;
         Bow_L := Many_Boxes (Specs, Paint_Bow'Access);
         Bow_Made := True;
      end if;
      return Bow_L;
   end Bow;

   --  The frames of a limb's pieces, the bow bent Bend times its rest (1: at
   --  rest), and where its tip comes to.
   procedure Bow_Limb_Frames (Grip : Frame; Up : Boolean; Bend : Float; Fs : in out Frames; Tip : out Vec3) is
      S  : constant Float := (if Up then 1.0 else -1.0);
      Here : Vec3 := Grip.O + Grip.Z * (S * 0.5 * Bow_Grip_M);
   begin
      for I in 1 .. Bow_Pieces loop
         declare
            A : constant Float := Bow_Bend (I) * Bend;
            Z : constant Vec3 := Grip.Z * (S * Cos (A)) - Grip.Y * Sin (A);
            X : constant Vec3 := Grip.X * S;
         begin
            Fs (Bow_Limb (Up, I)) := (X => X, Y => Cross (Z, X), Z => Z, O => Here);
            Here := Here + Z * Bow_Piece_M;
         end;
      end loop;
      Tip := Here;
   end Bow_Limb_Frames;

   function Bow_Rest (Grip : Frame) return Vec3 is
      Fs : Frames := [others => Grip];
      A, B : Vec3;
   begin
      Bow_Limb_Frames (Grip, True, 1.0, Fs, A);
      Bow_Limb_Frames (Grip, False, 1.0, Fs, B);
      return (A + B) * 0.5;
   end Bow_Rest;

   procedure Put_Bow (Grip : Frame; Held : Boolean := False; Nock : Vec3 := (0.0, 0.0, 0.0)) is
      Fs   : Frames := [others => Grip];
      Rest : constant Vec3 := Bow_Rest (Grip);
      Back : constant Float := (if Held then Float'Max (0.0, Dot (Rest - Nock, Grip.Y)) else 0.0);
      Bend : constant Float := 1.0 + Bow_Flex * Float'Min (1.0, Back / Bow_Draw_M);
      Tip  : array (Boolean) of Vec3;
   begin
      for Up in Boolean loop
         Bow_Limb_Frames (Grip, Up, Bend, Fs, Tip (Up));
      end loop;
      declare
         Mid : constant Vec3 := (if Held then Nock else (Tip (True) + Tip (False)) * 0.5);
      begin
         for Up in Boolean loop
            declare
               D  : constant Vec3 := Mid - Tip (Up);
               L  : constant Float := Float'Max (1.0E-4, Sqrt (Dot (D, D)));
               Zu : constant Vec3 := D * (1.0 / L);
               X0 : constant Vec3 := Grip.X - Zu * Dot (Grip.X, Zu);
               X  : constant Vec3 := X0 * (1.0 / Float'Max (1.0E-4, Sqrt (Dot (X0, X0))));
            begin
               --  (its Z is as long as the half is, against the length it was made at)
               Fs (Bow_String (Up)) := (X => X, Y => Cross (Zu, X), Z => D * (1.0 / String_M), O => Tip (Up));
            end;
         end loop;
      end;
      Castle.Figures.Add (Bow, Fs);
   end Put_Bow;

   procedure Put_Scaled (L : Castle.Figures.Look_Id; Ground : Vec3; Turn : Float; Wide, Tall, Lean_X : Float) is
      Xa : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
      F  : constant Frame := (X => Xa * Wide, Y => (-Sin (Turn) * Wide, Cos (Turn) * Wide, 0.0),
                              Z => (Xa.X * Lean_X * Tall, Xa.Y * Lean_X * Tall, Tall), O => Ground);
   begin
      Castle.Figures.Add (L, [others => F]);
   end Put_Scaled;

   ------------------------------------------------------------------ the lord's cart

   --  A skin is 128 by 64 texels and a box's net 2 (W + D) by H + 2 D of
   --  them, so the cart is several looks of a few boxes each, long boxes
   --  lying along X, put together by Put_Cart.
   Cart_Made, Wheel_Made : Boolean := False;
   Sack_Made : array (Sack_Load) of Boolean := [others => False];
   Bed_L, Side_L, End_L, Shafts_L, Prop_L, Wheel_L : Castle.Figures.Look_Id := 1;
   Sack_L : array (Sack_Load) of Castle.Figures.Look_Id := [others => 1];

   --  boards: uneven grain, a darker line between two of them
   function Board (H : Float; Line : Boolean) return Unsigned_32 is
      use Castle.Colors;
   begin
      return (if Line then Hex (Dark_Bark, 0.85)
              elsif H < 0.15 then Hex (Mudstone, 1.1) elsif H < 0.6 then Hex (Weathered_Oak, 1.12)
              else Hex (Weathered_Oak, 1.28));
   end Board;

   function Paint_Bed (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Box, F, V, Wf, Hf);
   begin
      return Board (H, U mod 4 = 0);                      --  laid across the cart
   end Paint_Bed;

   --  a side or an end: two boards one over the other, a post at one end of
   --  it (box 2), and under an end its axle (box 3)
   function Paint_Side (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (U, Wf);
      use Castle.Colors;
   begin
      if Box = 3 then                                     --  the axle: dark, greased
         return (if H < 0.5 then Hex (Dark_Bark, 0.8) else Hex (Charcoal, 1.2));
      elsif Box = 2 then                                  --  the post: its top sawn pale
         return (if F = Pos_Z then Hex (Sand_Tan, 0.9) elsif H < 0.5 then Hex (Weathered_Oak) else Hex (Dark_Bark, 1.1));
      end if;
      return Board (H, F not in Pos_Z | Neg_Z and then V = Hf / 2);
   end Paint_Side;

   function Paint_Shafts (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Box, F, U, V, Wf, Hf);
      use Castle.Colors;
   begin
      return (if H < 0.3 then Hex (Dark_Bark, 1.1) else Hex (Weathered_Oak));
   end Paint_Shafts;

   --  A wheel is three slabs that make a stepped round (18 px across), and
   --  a hub.  On its two faces: the tyre on the rim, the felloes inside it,
   --  eight spokes to the hub.
   Wheel_Lo : constant array (1 .. 4) of Vec3 :=
     [(-9.0, -1.0, 5.0), (-5.0, -1.0, 0.0), (-7.5, -1.05, 1.5), (-1.5, -1.8, 7.5)];
   Wheel_Size : constant array (1 .. 4) of Vec3 :=
     [(18.0, 2.0, 8.0), (10.0, 2.0, 18.0), (15.0, 2.1, 15.0), (3.0, 3.6, 3.0)];

   function Paint_Wheel (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Wf, Hf);
      use Castle.Colors;
   begin
      if Box = 4 then                                     --  the hub
         return (if F in Pos_Y | Neg_Y then Hex (Iron, 0.9) elsif H < 0.5 then Hex (Dark_Bark) else Hex (Weathered_Oak, 0.9));
      elsif F not in Pos_Y | Neg_Y then                   --  the tread: the iron tyre
         return (if H < 0.5 then Hex (Iron, 0.8) else Hex (Charcoal, 1.3));
      end if;
      declare
         --  where this texel is on the wheel, from its middle (pixels; a face's V runs down from its top)
         X : constant Float := Wheel_Lo (Box).X + Float (U) + 0.5;
         Z : constant Float := Wheel_Lo (Box).Z + Wheel_Size (Box).Z - Float (V) - 0.5 - 9.0;
         R : constant Float := Sqrt (X * X + Z * Z);
         On_Spoke : constant Boolean :=
           abs X < 0.8 or else abs Z < 0.8 or else abs (abs X - abs Z) < 0.8;
      begin
         return (if R > 8.1 then Hex (Iron, 0.8)
                 elsif R > 6.2 then (if H < 0.5 then Hex (Weathered_Oak) else Hex (Dark_Bark, 1.15))
                 elsif R < 2.0 then Hex (Dark_Bark)
                 elsif On_Spoke then Hex (Weathered_Oak, 1.2)
                 else Hex (Shadow_Earth, 0.55));           --  between the spokes: the dark under the cart
      end;
   end Paint_Wheel;

   function Wheel return Castle.Figures.Look_Id is
   begin
      if not Wheel_Made then
         Wheel_L := Many_Boxes
           ([(Lo => Wheel_Lo (1), Size => Wheel_Size (1), Round => 0.6, others => <>),
             (Lo => Wheel_Lo (2), Size => Wheel_Size (2), Round => 0.6, others => <>),
             (Lo => Wheel_Lo (3), Size => Wheel_Size (3), Round => 0.6, others => <>),
             (Lo => Wheel_Lo (4), Size => Wheel_Size (4), others => <>)],
            Paint_Wheel'Access);
         Wheel_Made := True;
      end if;
      return Wheel_L;
   end Wheel;

   function Paint_Sack (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (F, Wf, Hf);
      use Castle.Colors;
   begin
      if Box = 2 then                                     --  its neck, tied with cord
         return (if U = 0 then Hex (Dark_Bark) elsif H < 0.5 then Hex (Sand_Tan, 0.9) else Hex (Sand_Tan, 1.05));
      end if;
      return (if (U + 2 * V) mod 5 = 0 then Hex (Sand_Tan, 0.85)       --  coarse cloth, a seam, salt showing pale
              elsif H < 0.08 then Hex (Salt_Pale)
              elsif H < 0.5 then Hex (Sand_Tan) else Hex (Sand_Tan, 1.12));
   end Paint_Sack;

   function Sack (Kind : Sack_Load := Bagged) return Castle.Figures.Look_Id is
      --  The woven bands run round the sack. The bread parcel has two
      --  narrow ties, seed grain a broad stripe, garden seed a pair.
      function Cloth (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
         use Castle.Colors;
         Weave : constant Float := (if (U + 2 * V) mod 5 = 0 then 0.84 elsif H < 0.5 then 1.0 else 1.11);
      begin
         if Kind = Bagged then
            return Paint_Sack (Box, F, U, V, Wf, Hf, H);
         elsif Box = 2 then
            return Hex ((if U = 0 then Dark_Bark else Sand_Tan), Weave);
         elsif F not in Pos_X | Neg_X then
            if Kind = Garden_Load and then U in 2 .. 3 | 7 .. 8 then
               return Hex (Forest_Gold_Green, Weave);
            elsif Kind = Sowing_Load and then U in 4 .. 6 then
               return Hex (Aged_Gold, Weave);
            elsif Kind = Bread_Load and then U in 2 | 9 then
               return Hex (Warm_Copper, Weave);
            end if;
         end if;
         return Hex ((if Kind = Bread_Load then Daub_Clay else Sand_Tan), Weave);
      end Cloth;
   begin
      if not Sack_Made (Kind) then
         if Kind = Bread_Load then
            Sack_L (Kind) := Many_Boxes
              ([(Lo => (-6.0, -3.5, 0.0), Size => (12.0, 7.0, 5.0), Round => 1.2, others => <>)], Cloth'Access);
         else
            Sack_L (Kind) := Many_Boxes
              ([(Lo => (-6.0, -3.5, 0.0), Size => (11.0, 7.0, 5.0), Round => 2.2, others => <>),
                (Lo => (4.6, -1.3, 1.3), Size => (2.4, 2.6, 2.6), Round => 0.8, others => <>)],
               Cloth'Access);
         end if;
         Sack_Made (Kind) := True;
      end if;
      return Sack_L (Kind);
   end Sack;

   type Field_Look is (Clod, Greens, Turnip, Blades, Ripening, Ears);
   Field_L : array (Field_Look) of Castle.Figures.Look_Id := [others => 1];
   Field_Made : array (Field_Look) of Boolean := [others => False];
   type Mark_Counts is array (Field_Look) of Natural;

   function Field_Range_2 (S : Castle.Arable.Strip; Focus : Vec3) return Float is
      package A renames Castle.Arable;
      Q : constant Vec3 := Focus - S.Centre;
      U : constant Float := Float'Max (0.0, abs Dot (Q, A.Along (S.Way)) - A.Length_M (S) * 0.5);
      V : constant Float := Float'Max (0.0, abs Dot (Q, A.Across (S.Way)) - A.Width_M * 0.5);
   begin
      return U * U + V * V;
   end Field_Range_2;

   function Plant (Crop : Castle.Arable.Crop_Kind; Height : Float) return Field_Look is
      use type Castle.Arable.Crop_Kind;
   begin
      return (if Crop = Castle.Arable.Roots then (if Height >= 1.0 then Turnip else Greens)
              elsif Height >= 1.0 then Ears elsif Height >= 0.82 then Ripening else Blades);
   end Plant;

   --  As in Add_Rigid. One bone per copy, with the boxes in Put_Field.Make.
   function Copies (K : Field_Look) return Positive is
     (Positive'Min (Castle.Figures.Bones_Each, Max_Boxes /
        (case K is when Clod => 2, when Turnip | Greens => 9, when Ears | Ripening | Blades => 3)));

   procedure Put_Field
     (S : Castle.Arable.Strip; Day : Natural; Near : Boolean;
      Wanted, Kept : Mark_Counts;
      Floor : not null access function (At_P : Vec3) return Float) is separate;

   procedure Put_Fields
     (Plots : Field_List; Day : Natural;
      Floor : not null access function (At_P : Vec3) return Float)
   is
      package A renames Castle.Arable;
      package CF renames Castle.Figures;
      Wanted : array (Plots'Range) of Mark_Counts := [others => [others => 0]];
      type Share is record
         Need, Grant, Remainder : Natural := 0;
      end record;
      Pools : array (Boolean) of Share;  --  plants first, loose clods last
      Free : Natural := CF.Max_Figures - CF.Figure_Count;
      function Slots (N : Natural; K : Field_Look) return Natural is ((N + Copies (K) - 1) / Copies (K));
   begin
      --  Count live patches by appearance. Ripe and green sections
      --  of the same strip each finish their own partial batch.
      for I in Plots'Range loop
         declare
            S : Castle.Arable.Strip renames Plots (I).Land;
            Near : constant Boolean := Plots (I).Near;
            W : Mark_Counts renames Wanted (I);
         begin
            W (Clod) := (if Near then S.Bed.Turned * 3 else 0);
            for B in 1 .. S.Bed.Sown loop
               declare
                  H : constant Float := A.Growth (S.Bed.Crop, S.Bed.When_Sown (B), Day);
                  K : constant Field_Look := Plant (S.Bed.Crop, H);
                  Live : constant Integer := B * A.Area_Per_Bay - S.Bed.Reaped;
               begin
                  if H > 0.0 and then Live > 0 then
                     W (K) := W (K) + Integer'Min (A.Area_Per_Bay, Live)
                       * (if Near then 2 else 1) * (if K in Turnip | Greens then 1 elsif Near then 6 else 4);
                  end if;
               end;
            end loop;
            for K in Field_Look loop
               Pools (K = Clod).Need := Pools (K = Clod).Need + Slots (W (K), K);
            end loop;
         end;
      end loop;
      for P of Pools loop
         P.Grant := Natural'Min (Free, P.Need);
         Free := Free - P.Grant;
      end loop;
      for I in Plots'Range loop
         declare
            Kept : Mark_Counts := Wanted (I);
         begin
            for K in Field_Look loop
               declare
                  P : Share renames Pools (K = Clod);
               begin
                  if P.Grant < P.Need then
                     --  Divide whole batches proportionally. Carry the
                     --  fraction to the next strip, including across farms.
                     P.Remainder := P.Remainder + Slots (Kept (K), K) * P.Grant;
                     Kept (K) := Natural'Min (Kept (K), P.Remainder / P.Need * Copies (K));
                     P.Remainder := P.Remainder mod P.Need;
                  end if;
               end;
            end loop;
            if (for some N of Kept => N > 0) then
               Put_Field (Plots (I).Land, Day, Plots (I).Near, Wanted (I), Kept, Floor);
            end if;
         end;
      end loop;
   end Put_Fields;

   Pouch_Made : Boolean := False;
   Pouches : array (Boolean) of Castle.Figures.Look_Id := [others => 1];
   Kernel : Castle.Figures.Look_Id := 1;

   procedure Put_Pouch (Rim, Palm : Frame; Grain : Boolean; Progress : Float) is
      use Castle.Colors;
      Cereal : Boolean := False;
      function Cloth (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
         pragma Unreferenced (F, Wf, Hf);
      begin
         if Box in 3 .. 6 then
            return Hex (Thatch_Straw, 1.34 + H * 0.2);
         elsif Box = 7 then
            return Hex (Aged_Gold, 1.0 + H * 0.23);
         elsif Box > 7 then
            return Hex ((if Cereal then Aged_Gold else Forest_Gold_Green), 1.25 + H * 0.20);
         else
            return Hex (Daub_Clay, 0.71 + H * 0.12 + (if (U + V) mod 2 = 0 then 0.10 else 0.0));
         end if;
      end Cloth;

      function Hull (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
         pragma Unreferenced (Box, F, U, V, Wf, Hf);
      begin
         return Hex (Aged_Gold, 1.26 + H * 0.25);
      end Hull;
   begin
      if not Pouch_Made then
         for K in Boolean loop
            Cereal := K;
            Pouches (K) := Many_Boxes
              ([(Lo => (-2.3, -1.9, -5.4), Size => (4.6, 3.8, 1.7), Round => 0.65, others => <>),
                (Lo => (-2.6, -2.0, -4.6), Size => (5.2, 4.0, 3.8), Round => 0.55, others => <>),
                (Lo => (-2.7, -2.2, -1.5), Size => (5.4, 0.6, 1.6), others => <>),
                (Lo => (-2.7,  1.6, -1.5), Size => (5.4, 0.6, 1.6), others => <>),
                (Lo => (-2.7, -1.6, -1.5), Size => (0.6, 3.2, 1.6), others => <>),
                (Lo => ( 2.1, -1.6, -1.5), Size => (0.6, 3.2, 1.6), others => <>),
                (Lo => (-2.0, -1.5, -0.9), Size => (4.0, 3.0, 0.42), others => <>),
                (Lo => (-1.1,  1.9, -4.2), Size => (2.2, 0.28, 2.8), others => <>),
                (Lo => (-2.5,  1.94, -2.3), Size => (5.0, 0.22, 0.5), others => <>)], Cloth'Access);
         end loop;
         Kernel := Many_Boxes ([(Lo => (-0.22, -0.2, -0.18), Size => (0.44, 0.4, 0.36), others => <>)], Hull'Access);
         Pouch_Made := True;
      end if;
      Put_In (Pouches (Grain), Rim);
      --  Release over the outward sweep. These are strokes of the
      --  animation. The simulation counts one whole section at a time.
      for K in 0 .. 10 loop
         declare
            Age : constant Float := (Progress - 0.49 - 0.009 * Float (K)) * 1.05;
            Across : constant Float := Float (K - 5) * 0.22;
            Ahead : constant Float := 1.5 + 0.34 * Float (K mod 5);
            F : Frame := Palm;
         begin
            if Age > 0.0 and then Age < 0.44 then
               F.O := F.O + F.X * (Age * Across) + F.Y * (Age * Ahead)
                 + F.Z * (Age * (0.4 - 4.905 * Age));
               Put_In (Kernel, F);
            end if;
         end;
      end loop;
   end Put_Pouch;

   Pegs : array (Field_Tag) of Castle.Figures.Look_Id := [others => 1];
   Peg_Made : array (Field_Tag) of Boolean := [others => False];
   procedure Put_Field_Peg (Base : Frame; Tag : Field_Tag) is
      use Castle.Colors;
      Dye : constant Hex_Code := (case Tag is
         when Uncoloured => Daub_Clay, when Garden => Sprout_Green,
         when Corn => Aged_Gold, when Meadow => Thatch_Straw);

      function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
         pragma Unreferenced (Wf, Hf);
      begin
         if Box = 1 then
            return Hex ((if F = Pos_Z then Thatch_Straw elsif U = 0 then Weathered_Oak else Warm_Umber),
                        0.97 + 0.29 * H);
         elsif Box <= 4 then
            return Hex (Thatch_Straw, 1.07 + 0.26 * H);
         elsif Box in 5 .. 7 then
            return Hex (Daub_Clay, 0.74 + 0.23 * H);
         end if;
         return Hex (Dye, (if (U + V) mod 3 = 0 then 1.0 else 1.18) + 0.2 * H);
      end Paint;
   begin
      --  Split stake, shaved crown, two turns of cord and a knotted
      --  strip of dyed cloth. Shorter ends hang down the inside face.
      if not Peg_Made (Tag) then
         Pegs (Tag) := Many_Boxes
           ([(Lo => (-1.0, -0.9, -5.0), Size => (2.0, 1.8, 23.0), others => <>),
             (Lo => (-0.9, -0.8, 18.0), Size => (1.8, 1.6, 1.3), others => <>),
             (Lo => (-0.7, -0.6, 19.3), Size => (1.4, 1.2, 0.7), others => <>),
             (Lo => (-0.45, -0.5, 20.0), Size => (0.9, 1.0, 0.5), others => <>),
             (Lo => (-1.25, -1.2, 14.0), Size => (2.5, 2.4, 0.6), others => <>),
             (Lo => (-1.25, -1.2, 15.0), Size => (2.5, 2.4, 0.6), others => <>),
             (Lo => (0.8, -0.75, 14.0), Size => (1.5, 1.5, 1.65), others => <>),
             (Lo => (1.9, -0.6, 13.6), Size => (2.6, 1.25, 2.0), others => <>),
             (Lo => (4.3, -0.52, 12.8), Size => (2.3, 1.25, 2.2), others => <>),
             (Lo => (6.4, -0.35, 12.1), Size => (1.5, 1.2, 1.9), others => <>),
             (Lo => (1.0, -0.35, 11.0), Size => (1.15, 1.0, 3.05), others => <>)], Paint'Access);
         Peg_Made (Tag) := True;
      end if;
      Put_In (Pegs (Tag), Base);
   end Put_Field_Peg;

   Hurdle_Made : Boolean := False;
   Hurdle_L : Castle.Figures.Look_Id := 1;
   Seed_Marks : array (Seed_Load) of Castle.Figures.Look_Id := [others => 1];
   procedure Put_Seed_Sacks (Base : Frame; Kind : Seed_Load; Count, Per_Sack : Positive; On_Farm : Boolean)
     is separate;

   ------------------------------------------------------------------ a crate

   Crate_Made : Boolean := False;
   Crate_L    : Castle.Figures.Look_Id := 1;

   function Paint_Crate (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (U, Wf);
      use Castle.Colors;
   begin
      if Box > 1 then                                     --  a batten nailed over the boards' ends
         return Hex (Dark_Bark, (if H < 0.5 then 1.05 else 1.2));
      elsif F in Pos_Z | Neg_Z then                       --  the lid: boards laid along it
         return Board (H, V mod 3 = 0 and then V > 0);
      end if;
      return Board (H, Hf > 3 and then V mod 3 = 2 and then V < Hf - 1);   --  boards one over the other
   end Paint_Crate;

   function Crate return Castle.Figures.Look_Id is
   begin
      if not Crate_Made then
         Crate_L := Many_Boxes
           ([(Lo => (-5.0, -4.0, 0.0), Size => (10.0, 8.0, 7.0), Round => 0.2, others => <>),
             (Lo => (-5.2, -4.2, 0.0), Size => (1.0, 8.4, 7.0), Round => 0.1, others => <>),
             (Lo => (4.2, -4.2, 0.0), Size => (1.0, 8.4, 7.0), Round => 0.1, others => <>)],
            Paint_Crate'Access);
         Crate_Made := True;
      end if;
      return Crate_L;
   end Crate;

   ------------------------------------------------------------------ the stable's trough

   Trough_Made : Boolean := False;
   Trough_L    : Castle.Figures.Look_Id := 1;
   Trough_Legs : constant := 2;         --  its first boxes: the legs
   Trough_Bed  : constant := 7;         --  its last: the board over the crate's top

   function Paint_Trough (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Wf);
      use Castle.Colors;
   begin
      if Box <= Trough_Legs then                          --  a leg: its top sawn pale
         return (if F = Pos_Z then Hex (Sand_Tan, 0.9) elsif H < 0.5 then Hex (Weathered_Oak) else Hex (Dark_Bark, 1.1));
      elsif Box = Trough_Bed then                         --  the bed: boards laid across it, straw trodden in
         return (if F = Pos_Z and then H > 0.88 then Hex (Thatch_Straw, 0.8) else Board (H, U mod 4 = 0));
      elsif F in Pos_Z | Neg_Z then                       --  a board's edge, worn pale
         return Hex (Weathered_Oak, (if H < 0.5 then 1.5 else 1.7));
      end if;
      return Board (H, Hf > 4 and then V mod 4 = 3 and then V < Hf - 1);   --  boards one over the other
   end Paint_Trough;

   function Trough return Castle.Figures.Look_Id is
      R  : constant := Trough_Rim_M / 0.05;                          --  the rim over the bed, body pixels
      Y1 : constant := (Trough_In_Y + Trough_In_M / 2.0) / 0.05;     --  the inner face of the pen's side
   begin
      if not Trough_Made then
         --  (the crate: X -10 .. 10, Y -5 .. 5, Z -10 .. 0; the wall's face at Y -5.  Nothing of it reaches
         --  past the crate's two ends: the wall it stands against is as long as the crate, a doorway at one
         --  end of it and a stall's open side at the other.  No face of a board lies in a face of a block
         --  or of another board that is seen: the boards are a tenth of a pixel off the wall and in from the
         --  crate's ends, and stand on its top.  The legs go half a block into the ground, for a pen that is
         --  not level; their tops are under a horse's belly, 0.76 m.)
         Trough_L := Many_Boxes
           ([(Lo => (-10.0, Y1 - 0.3, -12.0), Size => (1.6, 1.6, 12.2 + R), Round => 0.25, others => <>),
             (Lo => (8.4, Y1 - 0.3, -12.0), Size => (1.6, 1.6, 12.2 + R), Round => 0.25, others => <>),
             (Lo => (-9.7, Y1, -1.0), Size => (19.4, 1.0, R + 1.0), Round => 0.2, others => <>),          --  the pen's side
             (Lo => (-9.5, -4.9, 0.0), Size => (19.0, 0.9, R), Round => 0.2, others => <>),               --  against the wall
             (Lo => (-9.9, -4.9, 0.0), Size => (1.0, Y1 + 5.4, R), Round => 0.2, others => <>),           --  the two ends
             (Lo => (8.9, -4.9, 0.0), Size => (1.0, Y1 + 5.4, R), Round => 0.2, others => <>),
             (Lo => (-9.5, -4.8, 0.0), Size => (19.0, Y1 + 5.0, 0.4), Round => 0.0, others => <>)],       --  the bed
            Paint_Trough'Access, Fill => Hex (Castle.Colors.Weathered_Oak, 1.12));
         Trough_Made := True;
      end if;
      return Trough_L;
   end Trough;

   Barrel_Made : array (Boolean) of Boolean := [others => False];
   Barrel_L    : array (Boolean) of Castle.Figures.Look_Id := [others => 1];
   Shelf_Made  : Boolean := False;
   Shelf_L     : Castle.Figures.Look_Id := 1;

   function Paint_Barrel_Shut (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Box);
      use Castle.Colors;
   begin
      if F = Pos_Z then                                   --  the lid: boards across, a rim
         return (if U = 0 or else V = 0 or else U = Wf - 1 or else V = Hf - 1 then Hex (Dark_Bark)
                 elsif V mod 3 = 0 then Hex (Weathered_Oak, 0.85) else Hex (Weathered_Oak, (if H < 0.5 then 1.0 else 1.08)));
      elsif F = Neg_Z then
         return Hex (Dark_Bark);
      elsif V in 2 | 3 or else V = Hf / 2 or else V in Hf - 4 | Hf - 3 then
         return Hex (Iron, (if H < 0.5 then 0.8 else 0.9));          --  the hoops
      else
         return (if U mod 3 = 0 then Hex (Dark_Bark, 1.2) else Hex (Weathered_Oak, (if H < 0.5 then 0.95 else 1.05)));
      end if;
   end Paint_Barrel_Shut;

   function Paint_Barrel_Water (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
   begin
      if F = Pos_Z then                                   --  open: water inside a rim of staves
         return (if U = 0 or else V = 0 or else U = Wf - 1 or else V = Hf - 1 then RGBA (110, 78, 46)
                 elsif H < 0.4 then RGBA (64, 108, 150) else RGBA (52, 92, 134));
      end if;
      return Paint_Barrel_Shut (Box, F, U, V, Wf, Hf, H);
   end Paint_Barrel_Water;

   function Barrel (Water : Boolean) return Castle.Figures.Look_Id is
   begin
      if not Barrel_Made (Water) then
         Barrel_L (Water) :=
           Many_Boxes ([(Lo => (-5.5, -5.5, 0.0), Size => (11.0, 11.0, 16.0), Round => 3.0, others => <>)],
                       (if Water then Paint_Barrel_Water'Access else Paint_Barrel_Shut'Access));
         Barrel_Made (Water) := True;
      end if;
      return Barrel_L (Water);
   end Barrel;

   function Paint_Shelf (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (V, Wf, Hf);
      use Castle.Colors;
   begin
      if Box <= 4 then                                    --  a post
         return Hex (Weathered_Oak, (if H < 0.5 then 0.75 else 0.85));
      end if;
      return (if F in Pos_Z | Neg_Z and then U mod 7 = 0 then Hex (Weathered_Oak, 0.8)   --  a board's planks
              else Hex (Weathered_Oak, (if H < 0.5 then 1.0 else 1.1)));
   end Paint_Shelf;

   function Shelf return Castle.Figures.Look_Id is
   begin
      if not Shelf_Made then
         Shelf_L := Many_Boxes
           ([(Lo => (-10.0, 0.0, 0.0), Size => (1.4, 1.4, 30.0), Round => 0.3, others => <>),
             (Lo => (8.6, 0.0, 0.0), Size => (1.4, 1.4, 30.0), Round => 0.3, others => <>),
             (Lo => (-10.0, 6.6, 0.0), Size => (1.4, 1.4, 30.0), Round => 0.3, others => <>),
             (Lo => (8.6, 6.6, 0.0), Size => (1.4, 1.4, 30.0), Round => 0.3, others => <>),
             (Lo => (-10.0, 0.0, 4.0), Size => (20.0, 8.0, 1.0), Round => 0.2, others => <>),
             (Lo => (-10.0, 0.0, 14.0), Size => (20.0, 8.0, 1.0), Round => 0.2, others => <>),
             (Lo => (-10.0, 0.0, 24.0), Size => (20.0, 8.0, 1.0), Round => 0.2, others => <>)],
            Paint_Shelf'Access);
         Shelf_Made := True;
      end if;
      return Shelf_L;
   end Shelf;

   --  The kit cart's load (Put_Cart's Kit): a chest, a bundle of tools in sacking, the pot, two buckets; and
   --  the same packed at the front of the bed, for a stockhand's loads behind it (Kit_With_Loads).
   Kit_Made, Packed_Made : Boolean := False;
   Kit_L, Packed_L       : Castle.Figures.Look_Id := 1;
   function Paint_Kit (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Wf);
      use Castle.Colors;
   begin
      case Box is
         when 1 =>                                         --  the chest: boards, two iron bands, a hasp
            if F not in Pos_Z | Neg_Z and then (U mod 6 = 2) then
               return Hex (Iron, 0.85);
            elsif F = Pos_Y and then V in Hf / 2 - 1 .. Hf / 2 and then U = 6 then
               return Hex (Iron, 1.1);
            end if;
            return Board (H, F not in Pos_Z | Neg_Z and then V = Hf / 2);
         when 2 =>                                         --  the bundle: sacking, tied in three places
            return (if F not in Pos_X | Neg_X and then U mod 7 = 3 then Hex (Dark_Bark)
                    elsif H < 0.5 then Hex (Sand_Tan, 0.88) else Hex (Sand_Tan, 1.0));
         when 3 =>                                         --  the pot: cast iron
            return (if V = 0 and then F not in Pos_Z | Neg_Z then Hex (Ash_Stone, 0.9)
                    elsif H < 0.5 then Hex (Charcoal) else Hex (Ash_Stone, 0.8));
         when others =>                                    --  a bucket: staves, an iron hoop
            return (if F not in Pos_Z | Neg_Z and then V in 1 | Hf - 2 then Hex (Iron, 0.8)
                    elsif F = Pos_Z then Hex (Shadow_Earth, 0.6)
                    else Board (H, F not in Pos_Z | Neg_Z and then U mod 2 = 0));
      end case;
   end Paint_Kit;

   Rod_Made : array (Boolean) of Boolean := [others => False];
   Rod_L    : array (Boolean) of Castle.Figures.Look_Id := [others => 1];
   function Paint_Rope (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Box, F, U, Wf, Hf);
      use Castle.Colors;
   begin
      return (if V mod 2 = 0 then Hex (Sand_Tan, 0.62 + 0.1 * H) else Hex (Sand_Tan, 0.78));   --  a twist of hemp
   end Paint_Rope;

   function Shaft return Castle.Figures.Look_Id is
   begin
      if not Rod_Made (True) then
         Rod_L (True) := Many_Boxes ([(Lo => (-0.7, -0.7, 0.0), Size => (1.4, 1.4, 20.0), Round => 0.3, others => <>)],
                                     Paint_Shafts'Access);
         Rod_Made (True) := True;
      end if;
      return Rod_L (True);
   end Shaft;

   function Shaft_Handle return Castle.Figures.Look_Id is
     (Kit (Cart_Handle,
       [1 => (Lo => (-0.40, -0.40, 0.0), Size => (0.80, 0.80, 20.0), Round => 0.3, others => <>)]));

   function Lead_Rope return Castle.Figures.Look_Id is
   begin
      if not Rod_Made (False) then
         Rod_L (False) := Many_Boxes ([(Lo => (-0.3, -0.3, 0.0), Size => (0.6, 0.6, 20.0), Round => 0.0, others => <>)],
                                      Paint_Rope'Access);
         Rod_Made (False) := True;
      end if;
      return Rod_L (False);
   end Lead_Rope;

   procedure Put_Tether (Post, Halter : Vec3; Turn, Ground_Z : Float) is separate;

   procedure Put_Stretched (L : Castle.Figures.Look_Id; From, To : Vec3) is
      D  : constant Vec3 := To - From;
      Ln : constant Float := Sqrt (Dot (D, D));
      Zu : constant Vec3 := (if Ln > 1.0E-4 then D * (1.0 / Ln) else (0.0, 0.0, 1.0));
      X0 : constant Vec3 := (if abs Zu.Z < 0.9 then Cross (Zu, (0.0, 0.0, 1.0)) else Cross (Zu, (1.0, 0.0, 0.0)));
      X  : constant Vec3 := X0 * (1.0 / Float'Max (1.0E-4, Sqrt (Dot (X0, X0))));
   begin
      --  (its Z as long as From to To, against the metre it was made at)
      Castle.Figures.Add (L, [others => (X => X, Y => Cross (Zu, X), Z => Zu * Ln, O => From)]);
   end Put_Stretched;

   function Shaft_Root (Ground : Vec3; Turn : Float; Left : Boolean) return Vec3 is
      Ct : constant Float := Cos (Turn);
      St : constant Float := Sin (Turn);
      A  : constant Float := 20.6 * Px;                                  --  the front end of the cart
      Bb : constant Float := (if Left then 6.7 else -6.7) * Px;          --  (as the shafts are drawn)
   begin
      return Ground + (A * Ct - Bb * St, A * St + Bb * Ct, 9.7 * Px);
   end Shaft_Root;

   --  One packing order for the stationary goods and the moving one.
   type Row_Levels is array (1 .. 4) of Float;
   type Stacks is record
      Base : Frame;
      Columns : Positive;
      Centre, Top : Row_Levels;
   end record;
   function Arrange (Ground : Vec3; Turn : Float; Front_Full, Has_Pad : Boolean) return Stacks is
      Fw : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
      Sideways : constant Vec3 := (-Fw.Y, Fw.X, 0.0);
      Bed : constant Vec3 := Ground + (0.0, 0.0, Cart_Bed_M);
   begin
      if Has_Pad then
         --  Crosswise stacks leave the pad clear on the way home.
         return ((Sideways, Fw * (-1.0), (0.0, 0.0, 1.0), Bed),
                 3, [-0.155, 0.10, 0.845, 0.0], [others => 0.0]);
      else
         return ((Fw, Sideways, (0.0, 0.0, 1.0), (if Front_Full then Bed - Fw * 0.34 else Bed)),
                 4, [-0.345, -0.115, 0.115, 0.345], [others => 0.0]);
      end if;
   end Arrange;

   function Bundles (Freight : Cart_Freight; Kind : Freight_Kind) return Natural is
     (if Kind = Fieldstones then (Freight (Kind) + 3) / 4 else Freight (Kind));

   procedure Stack (S : in out Stacks; Kind : Freight_Kind; Here : out Frame; Fraction : Float := 1.0) is
      Best : Positive := 2;
      Height : constant array (Freight_Kind) of Float :=
        [Timber => 2.0 * Log_Half_M, Fieldstones => 0.15, Bundled_Straw => 2.0 * Sheaf_Half_M,
         Folded_Hides => 0.05, Sack_Load => 0.25, others => Basket_Tall];
   begin
      for K in 1 .. S.Columns loop
         if S.Top (K) < S.Top (Best)
           or else (S.Top (K) = S.Top (Best) and then abs S.Centre (K) < abs S.Centre (Best))
         then
            Best := K;
         end if;
      end loop;
      Here := S.Base;
      Here.O := Here.O + Here.Y * S.Centre (Best) + Here.Z * S.Top (Best);
      --  A tighter tie sits lower and must support the next load,
      --  including the rope laid over it at departure.
      if Kind = Bundled_Straw and then Fraction < 1.0 then
         declare
            Size : constant Float := Sqrt (Fraction);
         begin
            Here.Y := Here.Y * Size;
            Here.Z := Here.Z * Size;
         end;
      end if;
      S.Top (Best) := S.Top (Best) + Height (Kind) * Here.Z.Z;
   end Stack;

   function On_Bed (Ground : Vec3; Turn : Float; Freight : Cart_Freight; Kind : Freight_Kind;
                    Front_Full, Has_Pad : Boolean; Across : Vec3; Last_Tie : Float := 1.0) return Bed_Place is
      S : Stacks := Arrange (Ground, Turn, Front_Full, Has_Pad);
      Result : Bed_Place := (S.Base, Ground.Z + (if Has_Pad then 1.24 else Cart_Side_M));
   begin
      for K in Freight_Kind loop
         for J in 1 .. Bundles (Freight, K) loop
            if K = Kind and then J = Bundles (Freight, K) then
               declare
                  Full : Stacks := S;
               begin
                  Stack (Full, K, Result.Rest, Last_Tie);
               end;
            else
               declare
                  Other : Frame;
               begin
                  Stack (S, K, Other, (if J = Bundles (Freight, K) then Last_Tie else 1.0));
               end;
            end if;
         end loop;
      end loop;
      --  Only the columns crossed on the way to the chosen slot
      --  set the lifting height. A higher stack beyond it is harmless.
      for J in 1 .. S.Columns loop
         if Dot (S.Base.O + S.Base.Y * S.Centre (J) - Result.Rest.O, Across) <= 0.001 then
            Result.Clear_Z := Float'Max (Result.Clear_Z, S.Base.O.Z + S.Top (J));
         end if;
      end loop;
      return Result;
   end On_Bed;

   --  Fill outwards from the middle so a partial row stays put when
   --  another hand adds a stone beside it.
   function Stone_Place (Row : Frame; N : Positive) return Frame is
      Along : constant array (1 .. 4) of Float := [-0.10, 0.10, -0.30, 0.30];
   begin
      return (Row.X, Row.Y, Row.Z, Row.O + Row.X * Along (N));
   end Stone_Place;

   function Stones_On_Bed (Ground : Vec3; Turn : Float; Freight : Cart_Freight; Amount : Positive;
                           Front_Full, Has_Pad : Boolean; Across : Vec3; Last_Tie : Float := 1.0) return Stone_Places is
      Still : Cart_Freight := Freight;
      Result : Stone_Places (1 .. Amount);
      Right : constant Vec3 := (Across.Y, -Across.X, 0.0);
      --  Tray slots from the handler's left to right. Send the front
      --  pair wide so the nearer pair can pass between them.
      Order : constant array (1 .. 4) of Positive := [3, 1, 4, 2];
   begin
      for J in Result'Range loop
         Still (Fieldstones) := Freight (Fieldstones) - Amount + J;
         Result (J) := On_Bed (Ground, Turn, Still, Fieldstones, Front_Full, Has_Pad, Across, Last_Tie);
         Result (J).Rest := Stone_Place (Result (J).Rest, (Still (Fieldstones) - 1) mod 4 + 1);
      end loop;
      for L in Order'Range loop
         for H in L + 1 .. Order'Last loop
            declare
               J : constant Positive := Order (L);
               K : constant Positive := Order (H);
               Swap : Bed_Place;
            begin
               if J <= Amount and then K <= Amount and then Dot (Result (K).Rest.O - Result (J).Rest.O, Right) < -0.001 then
                  Swap := Result (K);
                  Result (K) := Result (J);
                  Result (J) := Swap;
               end if;
            end;
         end loop;
      end loop;
      return Result;
   end Stones_On_Bed;

   procedure Put_Freight (Ground : Vec3; Turn : Float; Freight : Cart_Freight; Salt_Sacks : Natural;
                          Kit, Has_Pad, Tied : Boolean; Last_Tie : Float) is separate;

   procedure Put_Cart (Ground : Vec3; Turn : Float; Sacks : Natural; Towed : Boolean := False; Roll : Float := 0.0;
                       Hitched : Boolean := False; Kit : Boolean := False; Meal : Crock_State := No_Crock;
                       Freight : Cart_Freight := Empty_Bed; Tied : Boolean := True; Moving : Boolean := False;
                       Last_Tie : Float := 1.0; Salt_In_Front : Boolean := False) is
      Ct : constant Float := Cos (Turn);
      St : constant Float := Sin (Turn);
      Pi : constant := Ada.Numerics.Pi;
      function At_Cart (A, Bb, Up : Float) return Vec3 is (Ground + (A * Ct - Bb * St, A * St + Bb * Ct, Up));
   begin
      if not Cart_Made then
         --  the bed's boards, over the slab (its top at 15 px)
         Bed_L := Many_Boxes ([(Lo => (-20.3, -10.3, 15.0), Size => (40.6, 20.6, 0.5), Round => 0.0, others => <>)],
                              Paint_Bed'Access);
         --  a side: its boards along X at the look's -Y edge, a post at its -X end
         Side_L := Many_Boxes
           ([(Lo => (-20.8, -11.0, 9.6), Size => (41.6, 0.8, 11.4), Round => 0.2, others => <>),
             (Lo => (-21.2, -11.4, 9.6), Size => (1.6, 1.6, 13.4), others => <>)],
            Paint_Side'Access);
         --  an end, as it lies turned a quarter: its boards along X at the look's -Y edge (the cart's
         --  end), a post at its -X end, and its axle 7 px in from it, under the bed
         End_L := Many_Boxes
           ([(Lo => (-10.6, -20.9, 9.6), Size => (21.2, 0.8, 11.4), Round => 0.2, others => <>),
             (Lo => (9.8, -21.2, 9.6), Size => (1.6, 1.6, 13.4), others => <>),
             (Lo => (-12.6, -13.8, 8.0), Size => (25.2, 1.6, 1.6), others => <>)],
            Paint_Side'Access);
         --  the shafts out of its front end, the bar across them, the prop they rest on
         Shafts_L := Many_Boxes
           ([(Lo => (20.6, -7.4, 9.0), Size => (26.0, 1.4, 1.4), others => <>),
             (Lo => (20.6, 6.0, 9.0), Size => (26.0, 1.4, 1.4), others => <>),
             (Lo => (45.0, -7.4, 9.0), Size => (1.4, 14.8, 1.4), others => <>)],
            Paint_Shafts'Access);
         Prop_L := Many_Boxes ([(Lo => (44.0, -0.6, 0.0), Size => (1.2, 1.2, 9.2), others => <>)], Paint_Shafts'Access);
         Cart_Made := True;
      end if;
      Put (Bed_L, Ground, Turn);
      Put (Side_L, Ground, Turn);
      Put (Side_L, Ground, Turn + Pi);
      Put (End_L, Ground, Turn + Pi / 2.0);
      Put (End_L, Ground, Turn - Pi / 2.0);
      if not Hitched then
         Put (Shafts_L, Ground, Turn);
         if not Towed then
            Put (Prop_L, Ground, Turn);
         end if;
      end if;
      if Kit then
         if not Kit_Made then
            Kit_L := Many_Boxes
              ([(Lo => (-18.0, -8.5, 0.0), Size => (13.0, 9.0, 8.0), Round => 0.4, others => <>),     --  the chest
                (Lo => (-4.0, -8.0, 0.0), Size => (21.0, 5.0, 4.0), Round => 1.4, others => <>),      --  the bundle
                (Lo => (-3.0, 1.5, 0.0), Size => (7.0, 7.0, 5.0), Round => 0.8, others => <>),        --  the pot
                (Lo => (7.0, 2.5, 0.0), Size => (5.0, 5.0, 5.0), Round => 0.6, others => <>),         --  a bucket
                (Lo => (13.0, 2.5, 0.0), Size => (5.0, 5.0, 5.0), Round => 0.6, others => <>)],       --  another
               Paint_Kit'Access);
            Kit_Made := True;
         end if;
         if Moving or else Meal /= No_Crock or else Freight /= Empty_Bed or else (Sacks > 0 and then Kit_With_Loads) then
            if not Packed_Made then
               --  (px, the cart's front +X: the bed runs from -20.3 to 20.3; the sacks lie behind 6)
               Packed_L := Many_Boxes
                 ([(Lo => (6.5, -9.5, 0.0), Size => (13.0, 9.0, 8.0), Round => 0.4, others => <>),     --  the chest
                   (Lo => (6.5, -8.5, 8.0), Size => (13.0, 5.0, 4.0), Round => 1.4, others => <>),     --  the bundle on it
                   (Lo => (12.5, 1.5, 0.0), Size => (7.0, 7.0, 5.0), Round => 0.8, others => <>),      --  the pot
                   (Lo => (6.5, 2.0, 0.0), Size => (5.0, 5.0, 5.0), Round => 0.6, others => <>),       --  a bucket
                   (Lo => (6.5, 2.0, 5.0), Size => (5.0, 5.0, 5.0), Round => 0.6, others => <>)],      --  in the other
                  Paint_Kit'Access);
               Packed_Made := True;
            end if;
            Put (Packed_L, Ground + (0.0, 0.0, Cart_Bed_M), Turn);
         else
            Put (Kit_L, Ground + (0.0, 0.0, Cart_Bed_M), Turn);
         end if;
      end if;
      for Ax in 0 .. 1 loop
         for Side in 0 .. 1 loop
            --  (turned by Roll about its axle, its top going the way the shafts point: the look
            --  stands on its ground point, its hub Wheel_Hub_M over it)
            declare
               Hub : constant Vec3 := At_Cart ((if Ax = 0 then -Cart_Axle_M else Cart_Axle_M),
                                               (if Side = 0 then -Cart_Track_M else Cart_Track_M), Wheel_Hub_M);
               Fx  : constant Vec3 := (Ct, St, 0.0);
               Up  : constant Vec3 := (0.0, 0.0, 1.0);
               Zr  : constant Vec3 := Up * Cos (Roll) + Fx * Sin (Roll);
               F   : constant Frame := (X => Fx * Cos (Roll) - Up * Sin (Roll), Y => (-St, Ct, 0.0), Z => Zr,
                                        O => Hub - Zr * Wheel_Hub_M);
               Fs  : constant Frames := [others => F];
            begin
               Castle.Figures.Add (Wheel, Fs);
            end;
         end loop;
      end loop;
      if Meal /= No_Crock then
         --  A small straw pad keeps the crock off the boards. The kit
         --  packs at the front, the rest of the bed still takes sacks.
         declare
            Pad : constant Frame :=
              ((Ct * 0.65, St * 0.65, 0.0), (-St * 1.05, Ct * 1.05, 0.0), (0.0, 0.0, 0.38),
               At_Cart (-0.48, 0.0, Cart_Bed_M));
         begin
            Put_In (Sack, Pad);
            if Meal = On_Pad then
               Put (Crock, Castle.Equipment.Crock_On_Bed (Ground, (Ct, St, 0.0)), Turn);
            end if;
         end;
      end if;
      if Freight /= Empty_Bed or else (Salt_In_Front and then Sacks > 0) then
         Put_Freight (Ground, Turn, Freight, Sacks, Kit, Meal /= No_Crock, Tied, Last_Tie);
         return;
      elsif Meal /= No_Crock then
         for J in 1 .. Natural'Min ((if Kit then 2 else 4), Sacks) loop
            Put (Sack, At_Cart (0.01 + Float ((J - 1) / 2) * 0.55, 0.0,
                               Cart_Bed_M + Float ((J - 1) mod 2) * 0.24), Turn + Pi / 2.0);
         end loop;
         return;
      end if;
      --  the sacks left in it: three across the bed, and three more on those (behind the kit packed at the
      --  front, Kit_With_Loads: closer, and none of it over the kit)
      for K in 1 .. (if Kit and then not Kit_With_Loads then 0 else Natural'Min (6, Sacks)) loop
         declare
            Layer : constant Natural := (K - 1) / 3;
            Slot  : constant Natural := (K - 1) mod 3;
         begin
            Put (Sack,
                 At_Cart ((if Kit then (if Layer = 1 then -0.63 + 0.375 * Float (Slot) else -0.78 + 0.4 * Float (Slot))
                           else -0.62 + 0.62 * Float (Slot) + (if Layer = 1 then 0.2 else 0.0)),
                          (if Layer = 1 then 0.0 else (if Slot mod 2 = 0 then -0.1 else 0.1)),
                          Cart_Bed_M + 0.24 * Float (Layer)),
                 Turn + Pi / 2.0 + 0.15 * Float (K mod 3 - 1));
         end;
      end loop;
   end Put_Cart;

   ------------------------------------------------------------------ a door's leaf

   Leaf_Made : array (Boolean) of Boolean := [others => False];
   Leaf_L    : array (Boolean) of Castle.Figures.Look_Id := [others => 1];

   --  Planks upright, a ledge across near its head and its foot on the side
   --  that swings into the house, two iron straps on the other, a latch.
   function Paint_Leaf_Side
     (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float; Out_F : Face) return Unsigned_32
   is
      use Castle.Colors;
      --  how far a texel of the outside is from the hinge edge (a face's U runs the other way on the other side)
      From_Hinge : constant Natural := (if Out_F = Neg_Y then U else Wf - 1 - U);
   begin
      if Box > 1 then                                     --  a ledge
         return Hex (Dark_Bark, (if H < 0.5 then 1.15 else 1.3));
      elsif F = Out_F and then V in 6 | 7 | Hf - 8 | Hf - 7 and then From_Hinge < 13 then
         return Hex (Iron, (if H < 0.5 then 0.75 else 0.9));           --  the straps, from the hinge
      elsif F = Out_F and then From_Hinge in 16 | 17 and then V in Hf / 2 - 1 .. Hf / 2 then
         return Hex (Iron, 0.8);                                         --  the latch
      elsif F in Pos_Y | Neg_Y and then U mod 4 = 3 then
         return Hex (Dark_Bark, 1.1);                                    --  between two planks
      else
         return Hex (Weathered_Oak, (if H < 0.33 then 0.82 elsif H < 0.66 then 0.9 else 0.98));
      end if;
   end Paint_Leaf_Side;

   function Paint_Leaf (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
     (Paint_Leaf_Side (Box, F, U, V, Wf, Hf, H, Neg_Y));
   function Paint_Leaf_Mirrored (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
     (Paint_Leaf_Side (Box, F, U, V, Wf, Hf, H, Pos_Y));

   function Door_Leaf (Mirrored : Boolean := False) return Castle.Figures.Look_Id is
      Ledge_Y : constant Float := (if Mirrored then -1.3 else 0.6);
   begin
      if not Leaf_Made (Mirrored) then
         Leaf_L (Mirrored) := Many_Boxes
           ([(Lo => (0.2, -0.6, 0.2), Size => (19.6, 1.2, 39.4), Round => 0.1, others => <>),
             (Lo => (1.0, Ledge_Y, 6.0), Size => (18.0, 0.7, 2.4), Round => 0.1, others => <>),
             (Lo => (1.0, Ledge_Y, 30.0), Size => (18.0, 0.7, 2.4), Round => 0.1, others => <>)],
            (if Mirrored then Paint_Leaf_Mirrored'Access else Paint_Leaf'Access));
         Leaf_Made (Mirrored) := True;
      end if;
      return Leaf_L (Mirrored);
   end Door_Leaf;

   --  The stable's leaf (30 by 45 texels a side): painted by itself, so that a house's leaf is as it was.
   Stable_Leaf_Made : array (Boolean) of Boolean := [others => False];
   Stable_Leaf_L    : array (Boolean) of Castle.Figures.Look_Id := [others => 1];
   Stable_Ledge_Z   : constant array (1 .. 3) of Float := [5.0, 21.3, 37.6];     --  the ledges' feet over the leaf's

   function Paint_Stable_Leaf_Side
     (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float; Out_F : Face) return Unsigned_32
   is
      use Castle.Colors;
      From_Hinge : constant Natural := (if Out_F = Neg_Y then U else Wf - 1 - U);
      --  (inside, a face's U runs from the free edge; a texel's height over the leaf's foot)
      In_Hinge   : constant Integer := Wf - 1 - From_Hinge;
      Up         : constant Integer := Hf - 1 - V;
      --  the brace between two ledges: two texels across, from the hinge's side at the lower to the free
      --  edge at the upper
      function On_Brace (Lo, Hi : Natural) return Boolean is
      begin
         if Up not in Lo .. Hi or else Hi <= Lo or else Wf <= 6 then
            return False;
         end if;
         return abs (In_Hinge - (2 + ((Up - Lo) * (Wf - 5)) / (Hi - Lo))) <= 1;
      end On_Brace;
   begin
      if Box > 1 then                                     --  a ledge
         return Hex (Dark_Bark, (if H < 0.5 then 1.15 else 1.3));
      elsif F = Out_F and then Up in 5 .. 7 | 37 .. 39 and then From_Hinge < (2 * Wf) / 3 then
         return Hex (Iron, (if H < 0.5 then 0.75 else 0.9));           --  the straps, from the hinge
      elsif F = Out_F and then From_Hinge in Wf - 4 | Wf - 3 and then V in Hf / 2 - 1 .. Hf / 2 then
         return Hex (Iron, 0.8);                                         --  the latch
      elsif F in Pos_Y | Neg_Y and then F /= Out_F and then (On_Brace (8, 20) or else On_Brace (24, 36)) then
         return Hex (Dark_Bark, (if H < 0.5 then 1.15 else 1.3));       --  the brace
      elsif F in Pos_Y | Neg_Y and then U mod 4 = 3 then
         return Hex (Dark_Bark, 1.1);                                    --  between two planks
      else
         return Hex (Weathered_Oak, (if H < 0.33 then 0.82 elsif H < 0.66 then 0.9 else 0.98));
      end if;
   end Paint_Stable_Leaf_Side;

   function Paint_Stable_Leaf (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
     (Paint_Stable_Leaf_Side (Box, F, U, V, Wf, Hf, H, Neg_Y));
   function Paint_Stable_Leaf_Mirrored (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32
   is (Paint_Stable_Leaf_Side (Box, F, U, V, Wf, Hf, H, Pos_Y));

   function Stable_Leaf (Mirrored : Boolean := False) return Castle.Figures.Look_Id is
      Ledge_Y : constant Float := (if Mirrored then -1.3 else 0.6);
   begin
      if not Stable_Leaf_Made (Mirrored) then
         Stable_Leaf_L (Mirrored) := Many_Boxes
           ([(Lo => (0.2, -0.6, 0.2), Size => (29.6, 1.2, 44.6), Round => 0.1, others => <>),
             (Lo => (1.0, Ledge_Y, Stable_Ledge_Z (1)), Size => (28.0, 0.7, 2.4), Round => 0.1, others => <>),
             (Lo => (1.0, Ledge_Y, Stable_Ledge_Z (2)), Size => (28.0, 0.7, 2.4), Round => 0.1, others => <>),
             (Lo => (1.0, Ledge_Y, Stable_Ledge_Z (3)), Size => (28.0, 0.7, 2.4), Round => 0.1, others => <>)],
            (if Mirrored then Paint_Stable_Leaf_Mirrored'Access else Paint_Stable_Leaf'Access));
         Stable_Leaf_Made (Mirrored) := True;
      end if;
      return Stable_Leaf_L (Mirrored);
   end Stable_Leaf;

   ------------------------------------------------------------------ a gate's leaf, a window's trim

   Gate_Made : array (Boolean) of Boolean := [others => False];
   Gate_L    : array (Boolean) of Castle.Figures.Look_Id := [others => 1];
   Trim_Made : array (Boolean) of Boolean := [others => False];
   Trim_L    : array (Boolean) of Castle.Figures.Look_Id := [others => 1];

   function Paint_Gate (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (F, U, V, Wf, Hf);
      use Castle.Colors;
   begin
      return (if Box <= 3 then Hex (Dark_Bark, (if H < 0.5 then 1.15 else 1.3))            --  its stiles
              else Hex (Weathered_Oak, (if H < 0.33 then 0.8 elsif H < 0.66 then 0.9 else 1.0)));   --  its rails
   end Paint_Gate;

   function Gate_Leaf (Mirrored : Boolean := False) return Castle.Figures.Look_Id is
      Y : constant Float := (if Mirrored then 0.5 else -1.3);      --  (the rails on the side that is outward)
   begin
      if not Gate_Made (Mirrored) then
         Gate_L (Mirrored) := Many_Boxes
           ([(Lo => (0.2, -0.7, 1.0), Size => (1.4, 1.4, 20.0), others => <>),
             (Lo => (9.2, -0.5, 1.0), Size => (1.2, 1.0, 19.0), others => <>),
             (Lo => (18.2, -0.7, 1.0), Size => (1.4, 1.4, 20.0), others => <>),
             (Lo => (0.4, Y, 4.0), Size => (19.0, 0.8, 2.0), Round => 0.2, others => <>),
             (Lo => (0.4, Y, 10.0), Size => (19.0, 0.8, 2.0), Round => 0.2, others => <>),
             (Lo => (0.4, Y, 16.0), Size => (19.0, 0.8, 2.0), Round => 0.2, others => <>)],
            Paint_Gate'Access);
         Gate_Made (Mirrored) := True;
      end if;
      return Gate_L (Mirrored);
   end Gate_Leaf;

   ------------------------------------------------------------------ a stockyard's pieces

   Rail_Made  : array (Boolean) of Boolean := [others => False];
   Rail_L     : array (Boolean) of Castle.Figures.Look_Id := [others => 1];
   Tile_Made  : Boolean := False;
   Tile_L     : Castle.Figures.Look_Id := 1;
   Roll_Made  : array (Boolean) of Boolean := [others => False];
   Roll_L     : array (Boolean) of Castle.Figures.Look_Id := [others => 1];

   --  The land's own texels of thatch (Cover_Thatch): made once, from the
   --  seed the land's are made from.
   Texel_Seed : Castle.Hash.U64 := 1;
   Land_Set   : Castle.Textures.Texture_Set;
   Land_Made  : Boolean := False;
   procedure Set_Texel_Seed (Seed : Castle.Hash.U64) is
   begin
      if Land_Made and then Seed /= Texel_Seed then
         Castle.Textures.Free (Land_Set);
         Land_Made := False;
      end if;
      Texel_Seed := Seed;
   end Set_Texel_Seed;
   --  Texel (Tx, Ty) of the block at (Bu, Bv) of a face: one of the land's
   --  variants by the block's place there, as the land takes one by a
   --  block's place in the world.  Row 0 is the dark line where one course
   --  of straw overlaps the next.
   function Land_Thatch (Bu, Bv, Tx, Ty : Natural) return Unsigned_32 is
      use Castle.Textures;
      Var : constant Natural :=
        Natural (Castle.Hash.Mix (Castle.Hash.U64 (Bu) * 7_919 + Castle.Hash.U64 (Bv) * 104_729 + 13)
                 mod Castle.Hash.U64 (Variants));
      I   : constant Natural :=
        (((Castle.Blocks.Material'Pos (Castle.Blocks.Thatch) * Variants + Var) * Size + Ty) * Size + Tx) * 4;
   begin
      if not Land_Made then
         Land_Set := Generate (Texel_Seed);
         Land_Made := True;
      end if;
      return Unsigned_32 (Land_Set.Detail (I)) or Shift_Left (Unsigned_32 (Land_Set.Detail (I + 1)), 8)
        or Shift_Left (Unsigned_32 (Land_Set.Detail (I + 2)), 16) or Shift_Left (Unsigned_32'(255), 24);
   end Land_Thatch;

   --  (a log's texels: its colour, each its own brightness, the bark's furrows along it)
   function Paint_Rail (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Box, U, Wf, Hf);
      K : Float := 0.88 + 0.24 * H;
   begin
      if F not in Pos_X | Neg_X and then V mod 2 = 0 then
         K := K * 0.82;
      end if;
      return Hex (Castle.Colors.Weathered_Oak, K);
   end Paint_Rail;
   --  (a plank's: a seam where one board meets the next)
   function Paint_Plank (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Box, F, U, Wf, Hf);
      K : Float := 0.88 + 0.24 * H;
   begin
      if V mod 5 = 0 then
         K := K * 0.72;
      end if;
      return Hex (Castle.Colors.Copper_Brown, K);
   end Paint_Plank;
   function Rail (Plank : Boolean := False) return Castle.Figures.Look_Id is
   begin
      if not Rail_Made (Plank) then
         Rail_L (Plank) := Many_Boxes
           ([1 => (Lo => (0.0, -2.5, -2.5), Size => (20.0, 5.0, 5.0), Round => 0.4, others => <>)],
            (if Plank then Paint_Plank'Access else Paint_Rail'Access));
         Rail_Made (Plank) := True;
      end if;
      return Rail_L (Plank);
   end Rail;

   --  (thatch's texels: courses of straw, a dark line where one overlaps the next every block
   --  down the slope, the stalks running down it between, on the face that is its top; its other
   --  faces plain straw)
   function Paint_Thatch_On (Top : Face; F : Face; U, V : Natural; H : Float) return Unsigned_32 is
      K : Float := 0.88 + 0.24 * H;
   begin
      if F = Top then
         if V mod 5 = 2 then
            K := K * 0.7;
         elsif (U + V / 5) mod 2 = 0 then
            K := K * 0.9;
         end if;
      end if;
      return Hex (Castle.Colors.Thatch_Straw, K);
   end Paint_Thatch_On;
   function Paint_Thatch (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Box, Wf, Hf);
   begin
      return Paint_Thatch_On (Pos_Z, F, U, V, H);
   end Paint_Thatch;
   function Paint_Roof (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Box, Wf, Hf);
   begin
      return Paint_Thatch_On (Pos_Y, F, U, V, H);
   end Paint_Roof;
   --  (a covering's whole roof, one box: 3 m along X, 4 px thick along Y under its top (Y = 0), and
   --  2.1 m down its slope along Z: so its skin's net, 2 (60 + 4) by 42 + 8, fits one skin, and no
   --  seam crosses it.  Tiles of a metre square were tried first: from twenty metres off a dark
   --  seam showed at every tile's edge, where the sampler took in what lies round its face in the skin)
   --  (with Cover_Thatch: the land's texels.  A face's U and V run back along the box's X and up its
   --  Z (Castle.Render, Box_Face_Source), so on the roof's top a block's place and its texel are
   --  counted from the front's corner along it and down the slope, the dark row at each course's
   --  lower edge; its other faces, and a roll's, a block every five texels as they come)
   function Paint_Roof_Land (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Box, H);
      X : constant Natural := Wf - 1 - U;
      Z : constant Natural := Hf - 1 - V;
   begin
      if F = Pos_Y then
         return Land_Thatch (X / 5, Z / 5, X mod 5, 4 - Z mod 5);
      else
         return Land_Thatch (U / 5 + 40 + 16 * Face'Pos (F), V / 5 + 40, U mod 5, V mod 5);
      end if;
   end Paint_Roof_Land;
   function Paint_Roll_Land (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Box, Wf, Hf, H);
   begin
      return Land_Thatch (U / 5 + 16 * Face'Pos (F), V / 5 + 80, U mod 5, V mod 5);
   end Paint_Roll_Land;
   Straw_Fill : constant Unsigned_32 := Hex (Castle.Colors.Thatch_Straw, 0.9);
   procedure Put_Workroom (P : Castle.Workrooms.Plan; Stage : Castle.Equipment.Room_Stage;
                           Logs : Castle.Equipment.Rack_Count; Cut_Screen, Cut_Return : Boolean := False) is
      package WR renames Castle.Workrooms;
      package EQ renames Castle.Equipment;
      use type EQ.Room_Stage;
      Up : constant Vec3 := (0.0, 0.0, 1.0);
      A : constant Vec3 := WR.Place (P, WR.Far_Jamb, WR.Screen);
      B : constant Vec3 := WR.Place (P, WR.Front, WR.Near_Jamb);
      Across : constant Vec3 := Normalize (A - B);
      function Local (O, X : Vec3) return Frame is ((X, Cross (Up, X), Up, O));

      --  One shared doorpost per return. Fit full panels from that
      --  jamb to the existing wall, varying only the width of a board.
      procedure Wall (Foot, Along : Vec3; Span : Float; Count : Positive; Low : Boolean) is
         W : constant Float := (Span - WR.Half_Post) / Float (Count);
         Panel : Frame := Local (Foot, Along);
      begin
         if Low then
            Panel.Z := Up * 0.17;
         end if;
         Put_In (Kit (Jamb,
           [(Lo => (-1.5, -1.5, 0.0), Size => (3.0, 3.0, 41.0), others => <>),
            (Lo => (-1.7, -1.7, 38.0), Size => (3.4, 3.4, 2.0), others => <>)]), Panel);
         Panel.X := Along * (W / 0.75);
         for K in 0 .. Count - 1 loop
            Panel.O := Foot + Along * (WR.Half_Post + W * Float (K));
            Put_In (Kit (Partition,
              [(Lo => (0.0, -0.75, 1.5), Size => (15.0, 1.5, 30.0), others => <>),
               (Lo => (0.0, -1.1, 0.0), Size => (15.0, 2.2, 2.0), others => <>),
               (Lo => (0.0, -1.1, 30.0), Size => (15.0, 2.2, 1.8), others => <>),
               (Lo => (0.0, -1.2, 40.0), Size => (15.0, 2.4, 3.0), others => <>),
               (Lo => (0.0, -1.0, 2.0), Size => (1.4, 2.0, 38.0), others => <>),
               (Lo => (5.0, -0.7, 31.8), Size => (1.0, 1.4, 8.2), others => <>),
               (Lo => (10.0, -0.7, 31.8), Size => (1.0, 1.4, 8.2), others => <>)]), Panel);
         end loop;
      end Wall;
   begin
      if Stage >= EQ.Screened then
         Wall (A, P.X, P.Rear - WR.Far_Jamb, 2, Cut_Screen);
      end if;
      if Stage >= EQ.Partitioned then
         Wall (B, P.Y * (-1.0), WR.Near_Jamb - WR.Side, 1, Cut_Return);
         if not Cut_Screen and then not Cut_Return then
            Put_In (Kit (Lintel,
              [(Lo => (-24.0, -1.4, 40.5), Size => (48.0, 2.8, 3.0), others => <>),
               (Lo => (-22.6, -1.7, 41.2), Size => (1.0, 3.4, 1.0), others => <>),
               (Lo => (21.6, -1.7, 41.2), Size => (1.0, 3.4, 1.0), others => <>)]),
               Local ((A + B) * 0.5, Across));
         end if;
      end if;
      if Stage >= EQ.Racked then
         declare
            F : Frame := Local (WR.Target (P, EQ.Fit_Log_Rack), P.X);
         begin
            Put_In (Kit (Timber_Rack,
              [(Lo => (-12.0, -3.0, 0.0), Size => (2.0, 6.0, 21.0), others => <>),
               (Lo => (10.0, -3.0, 0.0), Size => (2.0, 6.0, 21.0), others => <>),
               (Lo => (-11.0, -3.0, 3.0), Size => (22.0, 6.0, 1.5), others => <>),
               (Lo => (-11.0, -3.0, 12.0), Size => (22.0, 6.0, 1.5), others => <>),
               (Lo => (-12.0, -3.4, 20.0), Size => (24.0, 6.8, 1.5), others => <>),
               (Lo => (-10.0, -3.0, 4.5), Size => (20.0, 0.8, 1.0), others => <>),
               (Lo => (-10.0, -3.0, 13.5), Size => (20.0, 0.8, 1.0), others => <>)]), F);
            for K in 1 .. Logs loop
               F.O := WR.Log_Base (P, K);
               Put_In (Log, F);
            end loop;
         end;
      elsif EQ.Supplied (Stage) then
         --  A single log waits at the actual fitting, clear of any
         --  two-log order which interrupts construction on the bench.
         if Stage = EQ.Passage_Log then
            Put_In (Log, Local (B, P.X));
         else
            Put_In (Log, Local (WR.Target (P, EQ.Next_Piece (Stage)), P.X));
         end if;
      end if;
   end Put_Workroom;

   --  Paired folding leaves fit between the posts. Fold them against
   --  the two cheeks when the trestle is in use, clear of the street.
   procedure Put_Shutters (Base : Frame; Closed : Boolean) is
      Leaf : constant Castle.Figures.Look_Id := Kit (Shutter,
        [(Lo => (-3.65, -0.45, 0.0), Size => (7.3, 0.9, 21.0), others => <>),
         (Lo => (-3.7, -0.8, 1.0), Size => (7.4, 1.5, 1.2), others => <>),
         (Lo => (-3.7, -0.8, 18.8), Size => (7.4, 1.5, 1.2), others => <>),
         (Lo => (-0.6, -0.75, 2.2), Size => (1.2, 1.5, 16.6), others => <>),
         (Lo => (-2.0, -1.0, 9.0), Size => (4.0, 2.0, 1.0), others => <>),
         (Lo => (-0.5, -1.4, 9.0), Size => (1.0, 2.8, 1.0), others => <>)]);
      F : Frame;
   begin
      for Sign in -1 .. 1 loop
         if Sign /= 0 then
            declare
               S : constant Float := Float (Sign);
            begin
               F := (Base.Y, Base.X * (-1.0), Base.Z, Base.O + Base.X * (0.865 * S));
               Put_In (Kit (Cheek,
                 [(Lo => (-4.6, -0.7, 0.0), Size => (7.2, 1.4, 39.0), others => <>),
                  (Lo => (-4.9, -1.2, 0.0), Size => (2.0, 2.4, 40.0), others => <>),
                  (Lo => (-4.8, -1.0, 15.0), Size => (7.0, 2.0, 1.5), others => <>)]), F);
               Put_In (Kit (Hinge,
                 [(Lo => (-5.1, -1.25, 18.2), Size => (2.4, 2.5, 1.1), others => <>),
                  (Lo => (-5.1, -1.25, 36.0), Size => (2.4, 2.5, 1.1), others => <>)]), F);
               for K in 0 .. 1 loop
                  if Closed then
                     F := Base;
                     F.O := Base.O + Base.X * (S * (0.1875 + 0.375 * Float (K))) - Base.Y * 0.215;
                  else
                     F.O := Base.O + Base.X * (S * (0.77 - 0.085 * Float (K))) - Base.Y * 0.06;
                  end if;
                  F.O := F.O + Base.Z * 0.87;
                  Put_In (Leaf, F);
               end loop;
            end;
         end if;
      end loop;
   end Put_Shutters;

   procedure Lay_Thatch (K : Kit_Part; Specs : Box_Specs; Where : Frame) is
   begin
      if not Wright_Made (K) then
         Kit_Look (K) := Many_Boxes (Specs, Paint_Roof_Land'Access, Fill => Straw_Fill, Roof => True);
         Wright_Made (K) := True;
      end if;
      Put_In (Kit_Look (K), Where);
   end Lay_Thatch;

   Hay_L : array (Hay_Place) of Castle.Figures.Look_Id := [others => 1];
   Hay_Made : array (Hay_Place) of Boolean := [others => False];
   procedure Put_Hay (Base : Frame; Where : Hay_Place; Count : Positive) is separate;

   --  Re-lay the existing thatch over the shutter cheeks. On plan each
   --  hip runs 60 cm along the street and 60 cm out from the ridge. Both
   --  slopes fall 36 cm per metre, so the seam is shared at every height.
   procedure Put_Hips (Base, Roof : Frame) is
      Pitch : constant := 0.36;
      Run : constant Float := 1.0 / Sqrt (1.0 + Pitch ** 2);
      Span : constant Float := 12.0 / Run;
      Centre : constant Vec3 := Roof.O - Roof.Y * 0.08;
      F : Frame;
   begin
      F := Roof;
      F.O := Centre;
      Lay_Thatch (Hipped_Front,
           [(Lo => (-19.0, -1.6, 0.0), Size => (38.0, 3.2, Span), Taper => 12.0 / 19.0, Round => 0.1, others => <>),
            (Lo => (-19.0, -1.6, Span - 0.1), Size => (38.0, 3.2, 22.1 - Span), Round => 0.15, others => <>)], F);
      for Left in Boolean loop
         declare
            S : constant Float := (if Left then -1.0 else 1.0);
            Outward : constant Vec3 := Base.X * S;
            Down : constant Vec3 := (Outward - Base.Z * Pitch) * Run;
            Apex : constant Vec3 := Centre + Outward * 0.35;
            Hip : constant Vec3 := Normalize (Outward - Base.Y - Base.Z * Pitch);
            Across : constant Vec3 := Normalize (Cross (Base.Z, Hip));
         begin
            --  Offset the centreline by half the run to keep the back
            --  edge of the triangular return flush against the house.
            F := (Base.Y * S, Cross (Down, Base.Y * S), Down - Base.Y * (0.5 * Run), Apex);
            Lay_Thatch (Hipped_Side, [1 => (Lo => (-6.3, -1.6, 0.0), Size => (12.6, 3.2, Span),
                                            Taper => 0.98, Round => 0.1, others => <>)], F);
            F := (Across, Cross (Hip, Across), Hip, Apex + Base.Z * 0.055);
            Lay_Thatch (Hip_Roll, [1 => (Lo => (-1.15, -1.0, -0.35), Size => (2.3, 2.0, 18.0),
                                         Round => 0.7, others => <>)], F);
         end;
      end loop;
   end Put_Hips;

   --  Over an eave the shutter frame takes a little transverse gable.
   --  Local X runs along the street, Y into the wall. The front face
   --  of the wall is at +0.225 m (the trestle is centred on V = -1.4).
   --  The main roof climbs from the outside of V = -1 at Y = -0.025.
   --  Its intersection with the two new slopes is therefore
   --     Eave + Y + 0.025 = Peak - abs X.
   procedure Put_Shop_Gable (Base : Frame; Eave : Float) is
      Peak : constant := 3.125;
      Run : constant Float := Peak - Eave;
      Join_Y : constant Float := Run - 0.025;
      Toe : constant := -0.735;
      --  Turn the back of each mat into the valley by another 15 cm.
      --  This lap reaches under even the lowest hanging straw ends.
      Back : constant := 0.215;
      Lap : constant := 0.15;
      Tuck : constant := 0.006;
      Wing : constant Float := Join_Y + Lap - Back - Tuck;
      Root : constant Vec3 := Base.O + Base.Z * Peak;
      Half : constant Float := 1.0 / Sqrt (2.0);
      F : Frame;
   begin
      --  Close the triangle above the original lintel with split boards.
      --  The king post, two short plates and ridge bear on the same frame.
      Put_In (Kit (Shop_Truss,
        [(Lo => (-18.0, -8.5, 40.0), Size => (36.0, 1.6, 18.5), Taper => -0.99, others => <>),
         (Lo => (-1.1, -10.0, 40.0), Size => (2.2, 2.5, 18.0), others => <>),
         (Lo => (-17.1, -9.6, 39.4), Size => (2.5, 13.9, 2.2), others => <>),
         (Lo => (14.6, -9.6, 39.4), Size => (2.5, 13.9, 2.2), others => <>),
         (Lo => (-1.2, -13.3, 55.6), Size => (2.4, 19.0, 2.6), others => <>),
         (Lo => (-0.5, -10.5, 41.6), Size => (1.0, 1.0, 1.0), others => <>)]), Base);
      for Side in -1 .. 1 loop
         if Side /= 0 then
            declare
               S : constant Float := Float (Side);
               Across : constant Vec3 := Base.Y * S;
               Outward : constant Vec3 := Base.X * S;
               Down : constant Vec3 := (Outward - Base.Z) * Half;
               Normal : constant Vec3 := Cross (Down, Across);
               Valley : constant Vec3 := Outward - Base.Y - Base.Z;
               Edge : constant Vec3 := Normalize (Cross (Base.Z, Valley));
            begin
               F := (Across, Normal, Down, Root - Base.Y * 0.45 - Base.Z * 0.28);
               Put_In (Kit (Shop_Barge,
                 [(Lo => (-1.7, -1.3, -0.4), Size => (3.4, 2.5, 25.2), others => <>),
                  (Lo => (-4.8, -0.5, -0.4), Size => (9.6, 1.5, 25.2), others => <>)]), F);
               --  The street half has a square end under the wall.
               F := (Across, Normal, Down, Root + Base.Y * (Toe + 0.49));
               Lay_Thatch (Shop_Mat, [1 => (Lo => (-9.8, -3.2, 0.0), Size => (19.6, 3.2, 27.6), others => <>)], F);

               --  Taper down to the valley foot. Shift the centreline
               --  as the width and depth narrow so the top face stays
               --  parallel to the mat. Tuck the overlapping edge 6 mm
               --  below its face so the two surfaces never flicker.
               F := (Across * Wing, Normal,
                     Down * Wing + (Normal * 0.08 - Base.Y * (0.5 * Wing)) * Half,
                     Root + Base.Y * (Back + 0.5 * Wing) - Base.Z * Tuck);
               Lay_Thatch (Shop_Return,
                 [1 => (Lo => (-10.0, -3.2, 0.0), Size => (20.0, 3.2, 20.0 / Half), Taper => -1.0, others => <>)], F);
               F := (Edge, Normalize (Cross (Valley, Edge)), Valley * Run, Root + Base.Y * Join_Y);
               Lay_Thatch (Valley_Roll,
                 [1 => (Lo => (-1.6, -1.2, -0.8), Size => (3.2, 2.4, 22.0), Round => 0.6, others => <>)], F);
            end;
         end if;
      end loop;
      F := (Base.X, Base.Z, Base.Y * (Toe - Join_Y - Lap), Root + Base.Y * (Join_Y + Lap));
      Lay_Thatch (Shop_Ridge,
        [1 => (Lo => (-2.1, -1.4, 0.0), Size => (4.2, 2.8, 20.4), Round => 1.1, others => <>)], F);
   end Put_Shop_Gable;

   procedure Put_Timber_Store (P : Castle.Workrooms.Store_Plan; S : Castle.Workrooms.Timber_Store;
                               Cutaway : Boolean := False) is
      package WR renames Castle.Workrooms;
      use type WR.Store_Stage;
      Up : constant Vec3 := (0.0, 0.0, 1.0);
      Base : constant Frame := (P.Along, P.Outward, Up, P.Root);
      F : Frame := Base;
      --  The high purlin tucks under the existing thatch. Cut the posts
      --  to the wall height, leaving the cradles at a common lifting height.
      Fall : constant := 0.44;
      Down : constant Vec3 := Normalize (P.Outward - Up * Fall);
      Roof : constant Frame := (P.Along * (-1.0), Cross (P.Along, Down), Down,
                                P.Root + Up * (P.Height - 0.05));
      Plate : constant Float := P.Height - 0.05 - 0.65 * Fall - 0.22;
   begin
      F.O := WR.Stock (P);
      if S.Stage = WR.Frame_Log then
         Put_In (Log, F);
      elsif S.Stage >= WR.Framed then
         --  A pair of notched sleepers with upstanding dogs. No stock
         --  is part of the frame. Each log appears when set down.
         for Side in 0 .. 1 loop
            F.O := WR.Place (P, 0.39 * Float (Side * 2 - 1), 0.0);
            --  The upper seat needs stops. Leave the lower seat open
            --  towards the worker so a log can slide underneath.
            Put_In (Kit (Sleeper,
              [(Lo => (-1.3, 2.0, 0.0), Size => (2.6, 11.6, 2.2), others => <>),
               (Lo => (-1.0, 2.6, 2.2), Size => (2.0, 3.6, 4.2), others => <>),
               (Lo => (-1.0, 2.5, 6.4), Size => (2.0, 11.5, 1.6), others => <>),
               (Lo => (-0.8, 6.6, 8.0), Size => (1.6, 1.2, 1.4), others => <>),
               (Lo => (-0.8, 12.6, 8.0), Size => (1.6, 1.2, 1.4), others => <>)]), F);
         end loop;
         if S.Stage = WR.Roof_Straw then
            F.O := WR.Place (P, 0.0, 0.43) + Up * 0.40;
            Put_In (Sheaf, F);
         end if;
         for K in 1 .. S.Logs loop
            F.O := WR.Log_Base (P, K);
            Put_In (Log, F);
         end loop;
         for Side in 0 .. 1 loop
            declare
               Sign : constant Float := Float (Side * 2 - 1);
               Post : constant Vec3 := WR.Place (P, Sign * 0.91, 0.65);
               Brace : constant Vec3 := Normalize (Up - P.Along * Sign);
            begin
               Put_In (Kit (Store_Post,
                 [(Lo => (-1.4, -1.4, 0.0), Size => (2.8, 2.8, 36.0), others => <>),
                  (Lo => (-1.6, -1.6, 1.0), Size => (3.2, 3.2, 1.6), others => <>),
                  (Lo => (-0.5, 1.4, 27.9), Size => (1.0, 0.6, 1.0), others => <>)]),
                 (P.Along, P.Outward, Up * (Plate / 1.8), Post));
               if not Cutaway then
                  Put_In (Kit (Bracket,
                    [1 => (Lo => (-1.2, -1.1, 0.0), Size => (2.4, 2.2, 15.6), others => <>)]),
                    (P.Outward, Cross (Brace, P.Outward), Brace * 0.68, Post + Up * (Plate - 0.41)));
               end if;
            end;
         end loop;
         if not Cutaway then
            F.O := P.Root + Up * Plate;
            Put_In (Kit (Store_Plate,
              [(Lo => (-20.5, 11.6, -1.8), Size => (41.0, 2.8, 2.0), others => <>),
               (Lo => (-20.5, 0.0, 3.3), Size => (41.0, 2.5, 2.0), others => <>)]), F);
            Put_In (Kit (Store_Spars,
              [(Lo => (-19.3, -4.0, -1.0), Size => (2.2, 2.4, 18.5), others => <>),
               (Lo => (-1.1, -4.0, -1.0), Size => (2.2, 2.4, 18.5), others => <>),
               (Lo => (17.1, -4.0, -1.0), Size => (2.2, 2.4, 18.5), others => <>)]), Roof);
            if S.Stage = WR.Covered then
               Lay_Thatch (Store_Roof,
                 [(Lo => (-22.5, -2.3, -0.3), Size => (45.0, 2.3, 19.4), Round => 0.38, others => <>),
                  (Lo => (-22.4, -3.0, 16.0), Size => (44.8, 1.0, 3.1), Round => 0.28, others => <>)], Roof);
            end if;
         end if;
      end if;
   end Put_Timber_Store;

   procedure Put_Shed (Base : Frame; Stage : Castle.Equipment.Shed_Stage;
                       Logs : Natural; Order : Castle.Equipment.Project; In_Hand : Boolean := False;
                       Cutaway : Boolean := False; Room : Castle.Equipment.Room_Stage := Castle.Equipment.Open_Shop;
                       Boards : Natural := 0; Eave : Float := 0.0) is
      use type Castle.Equipment.Shed_Stage;
      use type Castle.Equipment.Room_Stage;
      package EQ renames Castle.Equipment;
      --  The top of the canopy is local +Y, downhill +Z, as on the
      --  stockyard coverings. The braces are sawn at 45 degrees.
      Down : constant Vec3 := Normalize (Base.Y * (-1.0) - Base.Z * 0.36);
      Roof : constant Frame := (Base.X, Cross (Down, Base.X), Down,
                                Base.O + Base.Y * 0.30 + Base.Z * 2.46);
      Knee : constant Vec3 := Normalize (Base.Z - Base.Y);
      Gabled : constant Boolean := Stage = EQ.Covered and then Room = EQ.Enclosed and then Eave in 2.25 .. 2.75;
      F : Frame := Base;
   begin
      if Stage >= EQ.Framed and then not Cutaway then
         --  Two posts against the wall, a ledger, front plate and pegs.
         Put_In (Kit (Uprights,
           [(Lo => (-17.0, 1.0, 0.0), Size => (3.0, 3.0, 43.0), others => <>),
            (Lo => (14.0, 1.0, 0.0), Size => (3.0, 3.0, 43.0), others => <>),
            (Lo => (-18.0, 0.5, 42.0), Size => (36.0, 4.0, 3.0), others => <>),
            (Lo => (-18.0, -10.0, 37.8), Size => (36.0, 2.5, 3.0), others => <>),
            (Lo => (-16.0, -10.5, 38.7), Size => (1.0, 1.0, 1.0), others => <>),
            (Lo => (15.0, -10.5, 38.7), Size => (1.0, 1.0, 1.0), others => <>),
            --  A pegged wooden square on one post, a row of gauges on
            --  the other. Leave the window and the work surface clear.
            (Lo => (-15.7, -0.8, 25.5), Size => (0.8, 2.0, 0.8), others => <>),
            (Lo => (-16.6, 0.1, 26.3), Size => (7.0, 0.7, 1.0), others => <>),
            (Lo => (-16.6, 0.1, 19.0), Size => (0.9, 0.7, 7.3), others => <>),
            (Lo => (12.3, -1.0, 21.8), Size => (5.0, 2.0, 1.1), others => <>),
            (Lo => (12.8, -0.8, 22.9), Size => (0.6, 0.8, 3.4), others => <>),
            (Lo => (14.5, -0.8, 22.9), Size => (0.9, 0.8, 4.2), others => <>),
            (Lo => (16.3, -0.8, 22.9), Size => (0.7, 0.8, 2.7), others => <>)]), Base);
         for End_Post in 0 .. 1 loop
            Put_In (Kit (Bracket,
              [1 => (Lo => (-1.2, -1.1, 0.0), Size => (2.4, 2.2, 15.6), others => <>)]),
              (Base.X, Cross (Knee, Base.X), Knee,
               Base.O + Base.X * (1.55 * Float (End_Post) - 0.775) + Base.Y * 0.10 + Base.Z * 1.42));
         end loop;
         if Gabled then
            Put_Shop_Gable (Base, Eave);
         else
            declare
               Start : constant Float := (if Room = EQ.Enclosed then 10.0 else 0.0);
            begin
               Put_In (Kit ((if Room = EQ.Enclosed then Short_Rafters else Rafters),
                 [(Lo => (-16.7, -5.2, Start), Size => (2.4, 2.5, 20.0 - Start), others => <>),
                  (Lo => (-1.0, -5.2, 0.0), Size => (2.0, 2.5, 20.0), others => <>),
                  (Lo => (14.3, -5.2, Start), Size => (2.4, 2.5, 20.0 - Start), others => <>)]), Roof);
            end;
         end if;
      end if;
      if Stage >= EQ.Equipped then
         --  A narrow split top, two stops and a log cradle below it.
         Put_In (Kit (Trestle,
           [(Lo => (-13.5, -4.0, 0.0), Size => (2.5, 2.5, 14.0), others => <>),
            (Lo => (11.0, -4.0, 0.0), Size => (2.5, 2.5, 14.0), others => <>),
            (Lo => (-14.0, -4.0, 3.0), Size => (28.0, 8.0, 1.0), others => <>),
            (Lo => (-14.0, -4.0, 11.0), Size => (28.0, 1.5, 3.0), others => <>),
            (Lo => (-13.5, -4.0, 12.0), Size => (2.5, 8.0, 2.0), others => <>),
            (Lo => (11.0, -4.0, 12.0), Size => (2.5, 8.0, 2.0), others => <>),
            (Lo => (-14.0, -4.5, 14.0), Size => (28.0, 4.4, 2.0), others => <>),
            (Lo => (-14.0, 0.1, 14.0), Size => (28.0, 4.4, 2.0), others => <>),
            (Lo => (-12.5, -3.8, 16.0), Size => (1.0, 7.6, 0.8), others => <>),
            (Lo => (11.5, -3.8, 16.0), Size => (1.0, 7.6, 0.8), others => <>),
            (Lo => (-13.5, 1.5, 0.0), Size => (2.5, 2.5, 14.0), others => <>),
            (Lo => (11.0, 1.5, 0.0), Size => (2.5, 2.5, 14.0), others => <>)]), Base);
      end if;
      if Stage = EQ.Covered and then not Cutaway then
         if Room = EQ.Enclosed then
            if not Gabled then
               Put_Hips (Base, Roof);
            end if;
            Put_Shutters (Base, Closed => Logs = 0 and then Order not in EQ.Make_Bucket | EQ.Carve_Roll | EQ.Furniture);
         else
            Lay_Thatch (Shed_Roof,
              [1 => (Lo => (-19.0, -3.2, 0.0), Size => (38.0, 3.2, 22.0), Round => 0.35, others => <>)], Roof);
         end if;
      end if;
      if Stage = EQ.Covered then
         Put_Stock (Base, True, Logs, Order, In_Hand, Narrow => True);
         --  Keep the split stock under the work surface while the
         --  carpenter handles an urgent tool or works in another croft.
         for K in 1 .. Boards loop
            F.O := Base.O + Base.Z * (0.20 + 0.05 * Float (K - 1)
                   + (if Logs > 0 or else Room = EQ.Shutter_Log then 2.0 * Log_Half_M else 0.0));
            Put_In (Kit (Split_Stock,
              [1 => (Lo => (-10.9, -3.4, 0.0), Size => (21.8, 6.8, 1.0), others => <>)]), F);
         end loop;
         if Room = EQ.Shutter_Log then
            F.O := Base.O + Base.Y * 0.11 + Base.Z *
              (if Logs = 2 and then Order not in EQ.Product then 0.20 + 2.0 * Log_Half_M else 0.20);
            Put_In (Log, F);
         end if;
      elsif Stage = EQ.Roof_Straw then
         F.O := Base.O + Base.Z * 0.20;
         Put_In (Sheaf, F);
      elsif Stage in EQ.Frame_Log | EQ.Trestle_Log then
         Put_In (Log, Base);
      end if;
   end Put_Shed;

   function Thatch_Tile return Castle.Figures.Look_Id is
   begin
      if not Tile_Made then
         Tile_L := Many_Boxes
           ([1 => (Lo => (0.0, -4.0, 0.0), Size => (60.0, 4.0, 42.0), Round => 0.0, others => <>)],
            (if Cover_Thatch then Paint_Roof_Land'Access else Paint_Roof'Access),
            Fill => (if Cover_Thatch then Straw_Fill else 0), Roof => Cover_Thatch);
         Tile_Made := True;
      end if;
      return Tile_L;
   end Thatch_Tile;
   --  (with Cover_Thatch a piece is 1.3 m long, its metre from 0 to 20 along X: it reaches Roll_Lap_M
   --  past each end, where its ends are rounded off, and the next piece, the other width, is whole
   --  there)
   function Thatch_Roll (Inner : Boolean := False) return Castle.Figures.Look_Id is
      Lap : constant Float := Roll_Lap_M * 20.0;
   begin
      if not Roll_Made (Inner) then
         if not Cover_Thatch then
            Roll_L (Inner) := Many_Boxes
              ([1 => (Lo => (0.0, -3.0, -3.0), Size => (20.0, 6.0, 6.0), Round => 2.8, others => <>)],
               Paint_Thatch'Access);
         elsif Inner then
            Roll_L (Inner) := Many_Boxes
              ([1 => (Lo => (-Lap, -2.9, -2.9), Size => (20.0 + 2.0 * Lap, 5.8, 5.8), Round => 2.7, others => <>)],
               Paint_Roll_Land'Access, Fill => Straw_Fill, Roof => True);
         else
            Roll_L (Inner) := Many_Boxes
              ([1 => (Lo => (-Lap, -3.0, -3.0), Size => (20.0 + 2.0 * Lap, 6.0, 6.0), Round => 2.8, others => <>)],
               Paint_Roll_Land'Access, Fill => Straw_Fill, Roof => True);
         end if;
         Roll_Made (Inner) := True;
      end if;
      return Roll_L (Inner);
   end Thatch_Roll;

   function Paint_Trim (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (F, Wf, Hf);
      use Castle.Colors;
   begin
      --  (plank: the grain along each piece)
      return (if (if Box = 3 then V else U) mod 2 = 1 and then H < 0.3 then Hex (Weathered_Oak, 1.0)
              else Hex (Sand_Tan, (if H < 0.5 then 0.82 else 0.9)));
   end Paint_Trim;

   function Window_Trim (Tall : Boolean) return Castle.Figures.Look_Id is
      Hh : constant Float := (if Tall then 15.0 else 10.0);
   begin
      if not Trim_Made (Tall) then
         Trim_L (Tall) := Many_Boxes
           ([(Lo => (-Trim_W, -3.0, 0.0), Size => (Trim_W, 0.6, Hh), Round => 0.05, others => <>),
             (Lo => (10.0, -3.0, 0.0), Size => (Trim_W, 0.6, Hh), Round => 0.05, others => <>),
             (Lo => (-Trim_W, -3.0, Hh), Size => (10.0 + 2.0 * Trim_W, 0.6, Trim_W), Round => 0.05, others => <>)],
            Paint_Trim'Access);
         Trim_Made (Tall) := True;
      end if;
      return Trim_L (Tall);
   end Window_Trim;

   ------------------------------------------------------------------ a ladder

   Ladder_Made : array (Boolean) of Boolean := [others => False];
   Ladder_L : array (Boolean) of Castle.Figures.Look_Id := [others => 1];

   function Paint_Ladder (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (F, V, Wf, Hf);
      use Castle.Colors;
   begin
      if Box > 4 then                                     --  a rung: split ash, paler
         return (if H < 0.5 then Hex (Sand_Tan, 0.9) else Hex (Gilded_Amber, 0.8));
      end if;
      return (if U mod 9 = 4 then Hex (Dark_Bark)          --  a rail: a pole with its knots
              elsif H < 0.4 then Hex (Weathered_Oak, 1.1) else Hex (Weathered_Oak, 1.3));
   end Paint_Ladder;

   --  Rung centres in body pixels measured from the foot of either rail.
   First_Rung : constant := Castle.Construction.First_Rung_M / Px;
   Rung_Pitch : constant := Castle.Construction.Rung_Step_M / Px;
   Rung_Half  : constant := 0.4;

   function Ladder_Rung (Foot, Top : Vec3; Number : Natural := 0; Grip : Boolean := False) return Castle.Poses.Frame is
      D : constant Vec3 := Top - Foot;
      Len : constant Float := Sqrt (Dot (D, D));
      Across : constant Float := Sqrt (D.X * D.X + D.Y * D.Y);
      Fw : constant Vec3 := (if Across > 0.01 then (D.X / Across, D.Y / Across, 0.0) else (1.0, 0.0, 0.0));
      Along : constant Vec3 := D * (1.0 / Float'Max (0.01, Len));
      Outward : constant Vec3 := Cross (Along, (-Fw.Y, Fw.X, 0.0));
      K : constant Natural := (if Number = 0 then Castle.Construction.Work_Rung (Foot, Top) else Number) - 1;
   begin
      return (X => (Fw.Y, -Fw.X, 0.0), Y => Fw, Z => (0.0, 0.0, 1.0),
              O => Foot + Along * ((First_Rung + Rung_Pitch * Float (K)) * Px)
                + (Along + Outward) * (if Grip then 0.0 else Rung_Half * Px));
   end Ladder_Rung;

   function Loose_Rung return Castle.Figures.Look_Id is
     (Kit (Ash_Rung, [(Lo => (-Rung_Half, -4.0, -Rung_Half), Size => (2.0 * Rung_Half, 8.0, 2.0 * Rung_Half),
                        others => <>)]));
   function Rung_Tray return Castle.Figures.Look_Id is
     (Kit (Rung_Box,
        [(Lo => (-3.35, -4.3, -0.8), Size => (6.7, 8.6, 0.8), others => <>),
         (Lo => (-3.35, -4.3, 0.0), Size => (0.55, 8.6, 1.1), others => <>),
         (Lo => (2.8, -4.3, 0.0), Size => (0.55, 8.6, 1.1), others => <>),
         (Lo => (-2.8, -4.5, 0.0), Size => (5.6, 0.5, 1.1), others => <>),
         (Lo => (-1.0, -0.95, -15.8), Size => (2.0, 1.9, 15.0), others => <>),
         (Lo => (-3.0, -1.25, -15.8), Size => (6.0, 2.5, 1.0), others => <>)]));
   --  The three timber cradles take the weight while the builder
   --  slides the rails one pitch between blows. Stops keep them parallel.
   function Rung_Rest return Castle.Figures.Look_Id is
      H : constant Float := Castle.Construction.Rest_M / Px;
   begin
      return Kit (Ladder_Rest,
        [(Lo => (-1.1, -6.1, H - 1.4), Size => (2.2, 12.2, 1.4), others => <>),
         (Lo => (-0.9, -5.3, 0.0), Size => (1.8, 1.8, H - 1.4), others => <>),
         (Lo => (-0.9, 3.5, 0.0), Size => (1.8, 1.8, H - 1.4), others => <>),
         (Lo => (-0.65, -3.5, 3.0), Size => (1.3, 7.0, 1.0), others => <>),
         (Lo => (-0.7, -5.8, H), Size => (1.4, 1.0, 0.9), others => <>),
         (Lo => (-0.7, 4.8, H), Size => (1.4, 1.0, 0.9), others => <>)]);
   end Rung_Rest;

   function Ladder (Rails_Only : Boolean := False) return Castle.Figures.Look_Id is
      Specs : Box_Specs (1 .. 4 + Castle.Construction.Rung_Count);
   begin
      if not Ladder_Made (Rails_Only) then
         --  each rail in two lengths (a net 68 px long would not fit the skin's width)
         Specs (1) := (Lo => (-34.0, -4.6, -0.6), Size => (34.0, 1.2, 1.2), others => <>);
         Specs (2) := (Lo => (0.0, -4.6, -0.6), Size => (34.0, 1.2, 1.2), others => <>);
         Specs (3) := (Lo => (-34.0, 3.4, -0.6), Size => (34.0, 1.2, 1.2), others => <>);
         Specs (4) := (Lo => (0.0, 3.4, -0.6), Size => (34.0, 1.2, 1.2), others => <>);
         for K in 0 .. Castle.Construction.Rung_Count - 1 loop
            Specs (5 + K) := (Lo => (First_Rung - 34.0 - Rung_Half + Rung_Pitch * Float (K), -4.0, -Rung_Half),
                              Size => (2.0 * Rung_Half, 8.0, 2.0 * Rung_Half), others => <>);
         end loop;
         Ladder_L (Rails_Only) := Many_Boxes (Specs (1 .. (if Rails_Only then 4 else Specs'Last)), Paint_Ladder'Access);
         Ladder_Made (Rails_Only) := True;
      end if;
      return Ladder_L (Rails_Only);
   end Ladder;

   --  A look that lies 3.4 m along its X about its middle, leaning from
   --  Foot toward Top.
   procedure Put_Leaning (L : Castle.Figures.Look_Id; Foot, Top : Vec3) is
      D   : constant Vec3 := Top - Foot;
      Len : constant Float := Sqrt (Dot (D, D));
      Flat : constant Float := Sqrt (D.X * D.X + D.Y * D.Y);
   begin
      if Len < 0.3 then
         return;
      end if;
      declare
         X  : constant Vec3 := D * (1.0 / Len);                           --  up it
         Y  : constant Vec3 := (if Flat > 0.01 then (-D.Y / Flat, D.X / Flat, 0.0) else (0.0, 1.0, 0.0));   --  across it, level
         Z  : constant Vec3 := (X.Y * Y.Z - X.Z * Y.Y, X.Z * Y.X - X.X * Y.Z, X.X * Y.Y - X.Y * Y.X);
         F  : constant Frame := (X => X, Y => Y, Z => Z, O => Foot + X * Castle.Construction.Half_Ladder_M);
      begin
         Put_In (L, F);
      end;
   end Put_Leaning;

   --  The eave projects half a block beyond the survey line. Allow
   --  for the full ragged lip, then space the uprights off the straw
   --  so a hand can still close behind the eighth rung.
   Eave_Space_M : constant := 0.10;
   function Eave_Reach return Float is
     (0.125 + (if Castle.Mesher.Full_Thatch then (0.2 + Castle.Mesher.Thatch_Rag_Out) * 0.0625 else 0.0));

   function Seat_Ladder (Foot, Survey, Outward : Vec3; Eave_Z : Float) return Ladder_Seat is
      Aim : constant Vec3 := Survey - Foot;
      Length : constant Float := Sqrt (Dot (Aim, Aim));
      Run : constant Float := Dot (Foot - Survey, Outward) - Eave_Reach - Eave_Space_M;
      Rise : constant Float := Eave_Z - Foot.Z - 0.17;
   begin
      --  The bank can put the foot above the lip. Keep the surveyed
      --  lean in that case. Never attach brackets beyond the rails.
      if Run < 0.01 or else Rise < 1.3 * Run then
         return (Survey, 0.0);
      end if;
      declare
         --  Both rails land together even if the approach stopped a
         --  little to one side. Keep the distance used by Work_Rung
         --  so the height change cannot advance the climbing clock.
         D : constant Float := Sqrt (Run * Run + Rise * Rise);
         U : constant Vec3 := (Outward * (-Run) + (0.0, 0.0, Rise)) * (1.0 / D);
      begin
         return (Foot + U * Length, (if D < 2.0 * Castle.Construction.Half_Ladder_M then D else 0.0));
      end;
   end Seat_Ladder;

   procedure Put_Ladder (Foot, Top : Vec3; Staged : Boolean := False; Brace : Float := 0.0) is
      use Castle.Construction;
      N : constant Positive := Work_Rung (Foot, Top);
   begin
      Put_Leaning (Ladder, Foot, Top);
      if Brace > 0.0 then
         declare
            Axes : constant Frame := Ladder_Rung (Foot, Top);
            Mid : constant Vec3 := Foot + Normalize (Top - Foot) * Brace;
            --  Two short arms at rail width, connected by an ash
            --  bearing across the eave. Keep the climbing lane open.
            Bearing : constant Vec3 := Mid + Axes.Y * (Eave_Space_M + Eave_Reach - 0.15);
         begin
            for Right in Boolean loop
               declare
                  Side : constant Vec3 := Axes.X * (if Right then Half_Width_M else -Half_Width_M);
               begin
                  Put_Stretched (Shaft, Mid + Side, Bearing + Side);
               end;
            end loop;
            Put_Stretched (Shaft, Bearing - Axes.X * 0.27, Bearing + Axes.X * 0.27);
         end;
      end if;
      if not Staged or else N < 3 then
         return;
      end if;
      declare
         --  Level even on uneven ground. The rung takes the toes, the
         --  planks take the heels. The brackets splay away from the
         --  climbing lane down to the rails two rungs below.
         Deck : constant Frame := Ladder_Rung (Foot, Top);
         Base : constant Vec3 := Ladder_Rung (Foot, Top, N - 2, Grip => True).O;
         W : constant Float := Stage_Half_M / Px;
         D : constant Float := Stage_Depth_M / Px;
      begin
         Put_In (Kit (Stage_Deck,
           [(Lo => (-W, -D, -0.78), Size => (2.0 * W, D * 0.49, 0.78), others => <>),
            (Lo => (-W, -D * 0.49, -0.78), Size => (2.0 * W, D * 0.49, 0.78), others => <>),
            (Lo => (-8.3, -D, -1.9), Size => (1.30, D + 0.3, 1.12), others => <>),
            (Lo => (7.0, -D, -1.9), Size => (1.30, D + 0.3, 1.12), others => <>),
            (Lo => (-7.95, -D - 0.12, -1.98), Size => (0.6, D + 0.54, 2.08), others => <>),
            (Lo => (7.35, -D - 0.12, -1.98), Size => (0.6, D + 0.54, 2.08), others => <>)]), Deck);
         for Right in Boolean loop
            declare
               Across : constant Vec3 := Deck.X * (if Right then 1.0 else -1.0);
               End_Beam : constant Vec3 := Deck.O + Across * (7.65 * Px) - Deck.Z * (1.34 * Px);
            begin
               Put_Stretched (Shaft, Base + Across * Half_Width_M, End_Beam - Deck.Y * (D - 0.6) * Px);
               Put_Stretched (Shaft, Deck.O + Across * Half_Width_M - Deck.Z * (1.34 * Px), End_Beam);
            end;
         end loop;
      end;
   end Put_Ladder;

   procedure Show_Scaffold (S : Castle.Construction.Scaffold; Opening : Float := 1.0;
                            Wing : Castle.Construction.Scaffold_Side := 0) is separate;

   Pole_Made : Boolean := False;
   Pole_L    : Castle.Figures.Look_Id := 1;

   function Paint_Pole (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Box, F, V, Wf, Hf);
      use Castle.Colors;
   begin
      return (if U mod 11 = 5 then Hex (Dark_Bark) elsif H < 0.4 then Hex (Weathered_Oak) else Hex (Weathered_Oak, 1.2));
   end Paint_Pole;

   procedure Put_Ladder_Stood (Ground : Vec3; Turn : Float; Nth : Positive := 1) is
      D    : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
      Side : constant Vec3 := (-Sin (Turn), Cos (Turn), 0.0) * (0.28 * Float (Nth - 1));
      Apex : constant Vec3 := Ground + (0.0, 0.0, 3.37);
   begin
      if not Pole_Made then            --  (the pole it is propped on: in two lengths, as a ladder's rails are)
         Pole_L := Many_Boxes
           ([(Lo => (-34.0, -0.7, -0.7), Size => (34.0, 1.4, 1.4), others => <>),
             (Lo => (0.0, -0.7, -0.7), Size => (34.0, 1.4, 1.4), others => <>)],
            Paint_Pole'Access);
         Pole_Made := True;
      end if;
      Put_Leaning (Ladder, Ground + Side - D * 0.40, Apex + Side);
      if Nth = 1 then
         Put_Leaning (Pole_L, Ground + D * 0.40, Apex);
      end if;
   end Put_Ladder_Stood;

   procedure Put (L : Castle.Figures.Look_Id; Ground : Vec3; Turn : Float) is
      F  : constant Frame := (X => (Cos (Turn), Sin (Turn), 0.0), Y => (-Sin (Turn), Cos (Turn), 0.0),
                              Z => (0.0, 0.0, 1.0), O => Ground);
      Fs : constant Frames := [others => F];
   begin
      Castle.Figures.Add (L, Fs);
   end Put;

end Castle.Props;
