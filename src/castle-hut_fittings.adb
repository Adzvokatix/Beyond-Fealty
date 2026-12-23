with Ada.Numerics.Elementary_Functions;
with Interfaces;
with Castle.Bodies;
with Castle.Colors;
with Castle.Figures;
with Castle.Fishing_Tackle;
with Castle.Poses; use Castle.Poses;

package body Castle.Hut_Fittings is
   package Draw renames Castle.Figures;
   package H renames Castle.Fisher_Huts;

   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Hang_M : constant := H.Hang_M;
   Front_M : constant := H.Front_M;
   function Across (I : Hook_Id) return Float renames H.Across;

   type Model is (Trestle, Panels, Ties, Hanger, Catch, Embers, Stand);
   type Finish is
     (Post, Rail, Slat, Blackened, End_Grain, Cover, Peg, Binding, Forged,
      Tile, Coal, Hot, Scales, Head, Gill, Silver, Iris, Pupil, Fin);

   --  Two articulated looks. Each piece is a rigid body even while
   --  fitting, and the stationary rack uses the very same geometry.
   type Piece is
     (Foot_L, Foot_R, Front_L, Front_R, Back_L, Back_R,
      Low_L, Low_R, High_L, High_R, Near_Rail, Far_Rail,
      Near_Lip, Far_Lip, Lip_L, Lip_R, Tile_1, Tile_2, Tile_3, Tile_4,
      Back_1, Back_2, Back_3, Back_4, Back_5, Back_6, Near_Eave, Far_Eave, Near_Cap, Far_Cap);
   function Group (I : Piece) return Model is (if I <= Lip_L then Trestle else Panels);
   function Slot (I : Piece) return Castle.Bodies.Bone is
     (Castle.Bodies.Bone'Val (Piece'Pos (I) mod Draw.Bones_Each));
   pragma Compile_Time_Error (Piece'Pos (Lip_R) /= Draw.Bones_Each
                              or else Piece'Pos (Piece'Last) >= 2 * Draw.Bones_Each, "rack joints");

   type Part is record
      Dye : Finish;
      Size, Packed, Mounted : Vec3;
   end record;
   function Layout (I : Piece) return Part is separate;
   Parts : constant array (Piece) of Part := [for I in Piece => Layout (I)];

   subtype Pixel is Interfaces.Unsigned_32;
   function Paint (Dye : Finish; Index : Positive; Face : Castle.Bodies.Face;
                   U, V, Width, Height : Natural) return Pixel is separate;

   function Make (Kind : Model) return Draw.Look_Id is separate;

   Made : array (Model) of Boolean := [others => False];
   Looks : array (Model) of Draw.Look_Id := [others => 1];

   function Look (Kind : Model) return Draw.Look_Id is
   begin
      if not Made (Kind) then
         Looks (Kind) := Make (Kind);
         Made (Kind) := True;
      end if;
      return Looks (Kind);
   end Look;

   function Slide (T, First, Last : Float) return Float is
      U : constant Float := Float'Min (1.0, Float'Max (0.0, (T - First) / (Last - First)));
   begin
      return U * U * (3.0 - 2.0 * U);
   end Slide;

   function Offset (Progress : Float) return Float is
     (0.16 * (1.0 - Slide (Progress, 0.04, 0.23)));

   function Parcel_Base (P : H.Plan; Progress : Float) return Vec3 is
     (P.Smoking_Rack - P.V * Offset (Progress));

   function Lift (Progress : Float) return Float is
     (Ada.Numerics.Pi * 0.5 * Slide (Progress, 0.22, 0.92));

   function Front_Bar (Progress : Float) return Vec3 is
      D : Part renames Parts (Near_Rail);
      Rise : constant Float := Ada.Numerics.Elementary_Functions.Sin (Lift (Progress));
      Forward : constant Float := Slide (Progress, 0.0, 0.22);
   begin
      return (0.0, D.Packed.Y + (D.Mounted.Y - D.Packed.Y) * Forward,
              D.Packed.Z + (D.Mounted.Z - D.Packed.Z) * Rise);
   end Front_Bar;

   function Parcel_Grip (Progress : Float) return Vec3 is
      --  Loosen the top of the parcel, steady the near rail as it
      --  rises, then seat the two hooks either side of the carrier.
      Bar : constant Vec3 := Front_Bar (Progress);
      Hands : Vec3 := (0.0, -0.100, 0.300);
   begin
      Hands := Hands + (Bar - (0.0, 0.023, 0.0) - Hands) * Slide (Progress, 0.03, 0.26);
      Hands := Hands + (Vec3'(0.0, -Front_M, Hang_M) - Hands) * Slide (Progress, 0.62, 0.81);
      return (H.Hook_Pitch_M * 0.5, Hands.Y - Offset (Progress), Hands.Z);
   end Parcel_Grip;

   procedure Put_Parcel (Base : Frame; Progress : Float := 0.0) is separate;

   procedure Put_Fish (Lip : Frame) is
   begin
      if Draw.Figure_Count < Draw.Max_Figures then
         Draw.Add_Rigid (Look (Catch), [1 => Lip]);
      end if;
   end Put_Fish;

   procedure Put_Loose (Place : Vec3; Count : Hang_Count; Hand : Vec3 := (others => 0.0);
                        Heading : Float := 0.0; Right_Handed : Boolean := True; Lift : Float := 0.0) is
      use Ada.Numerics.Elementary_Functions;
      package FT renames Castle.Fishing_Tackle;
      U : constant Float := Slide (Lift, 0.0, 0.76);
      Angle : constant Float := U * Ada.Numerics.Pi * 0.5;
      Z : constant Vec3 := (0.0, -Cos (Angle), Sin (Angle));
      East : constant Vec3 := (1.0, 0.0, 0.0);
   begin
      if U >= 1.0 then
         FT.Put_Lake_Catch (Hand, Heading, Right_Handed, Count);
         return;
      end if;
      for I in 1 .. Count loop
         declare
            Lip : constant Frame := FT.On_Lake_Line (Hand, Heading, Right_Handed, I);
            Size : constant Float := Lip.Z.Z;
            Start : constant Vec3 := Place + (H.Across (I) * 0.56, 0.062, 0.030 * Size);
            --  Roll onto the hanging axis as the line comes up.
            Yaw : constant Float := Heading_Of (Lip.X, Heading) * U;
            X : constant Vec3 := (East * Cos (Yaw) + Cross (Z, East) * Sin (Yaw)) * Size;
            Point : constant Vec3 := Start + (Lip.O - Start) * U + Up * (0.53 * U * (1.0 - U));
         begin
            Put_Fish ((X, Cross (Z, X), Z * Size, Point));
         end;
      end loop;
   end Put_Loose;

   procedure Put (P : H.Plan; Rack : Boolean := False;
                  Fish : Hang_Count := 0; Active : Boolean := False;
                  Rest : Boolean := False; Pole : Pole_Id := 0) is
      --  Five rigid hooks share a figure. Two fish fit a figure.
      Rack_Figures : constant Natural := 3 + (Fish + 1) / 2 + Boolean'Pos (Active);
   begin
      if Rack and then Draw.Figure_Count + Rack_Figures <= Draw.Max_Figures then
         declare
            Base : constant Frame := (P.U, P.V, Up, P.Smoking_Rack);
            Row : Draw.Placements (1 .. Fish);
         begin
            Put_Parcel (Base, 1.0);
            if Active then
               Draw.Add_Rigid (Look (Embers), [1 => (P.U, P.V, Up, P.Smoking_Rack - Up * 0.087)]);
            end if;
            if Fish > 0 then
               for I in Row'Range loop
                  Row (I) := H.On_Hook (P, I);
               end loop;
               Draw.Add_Rigid (Look (Catch), Row);
            end if;
         end;
      end if;

      if Rest and then Draw.Figure_Count + 1 + Boolean'Pos (Pole > 0) <= Draw.Max_Figures then
         Draw.Add_Rigid (Look (Stand), [1 => (P.V * (-1.0), P.U, Up, P.Rod)]);
         if Pole > 0 then
            Fishing_Tackle.Put_Stored (H.Rod_Frame (P, Pole), Pole);
         end if;
      end if;
   end Put;
end Castle.Hut_Fittings;
