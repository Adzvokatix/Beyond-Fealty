with Ada.Numerics.Elementary_Functions;   use Ada.Numerics.Elementary_Functions;

package body Castle.Doors is

   use Castle.Colony;

   function Middle (D : Doorway_View) return Vec3 is (D.Foot + D.Along * (D.Width / 2.0));

   function Turned (D : Doorway_View; Pivot : Vec3; Radians : Float) return Doorway_View is
      C : constant Float := Cos (Radians);
      S : constant Float := Sin (Radians);
      function Dir (V : Vec3) return Vec3 is ((C * V.X - S * V.Y, S * V.X + C * V.Y, V.Z));
      T : Doorway_View := D;
   begin
      if Radians = 0.0 then
         return D;
      end if;
      T.Foot := Pivot + Dir (D.Foot - Pivot);
      T.Foot.Z := D.Foot.Z;
      T.Along := Dir (D.Along);
      T.Inward := Dir (D.Inward);
      return T;
   end Turned;

   function Within (D : Doorway_View; P : Vec3; Metres : Float) return Boolean is
      M : constant Vec3 := Middle (D);
   begin
      return abs (P.Z - M.Z) < Reach_Z_M and then (P.X - M.X) ** 2 + (P.Y - M.Y) ** 2 < Metres ** 2;
   end Within;

   function Wanted (D : Doorway_View; People, Horses : Point_List) return Boolean is
     ((for some P of People => Within (D, P, Near_M)) or else (for some P of Horses => Within (D, P, Horse_Near_M)));

   procedure Swing (Open : in out Float; Want : Boolean; Seconds : Float) is
   begin
      Open := Float'Max (0.0, Float'Min (1.0, Open + (if Want then 1.0 else -1.0) * Seconds / Swing_S));
   end Swing;

   function Angle (Open : Float) return Float is ((Open * Open * (3.0 - 2.0 * Open)) * Full_Rad);

   function Stable_Leaf (D : Doorway_View; Open : Float) return Leaf_Line is
      A   : constant Float := Angle (Open);
      Dir : constant Vec3 := D.Along * Cos (A) + D.Inward * Sin (A);
   begin
      --  (its straps outside: the look whose ledges are on the side that is inward here)
      return (Hinge => D.Foot, Tip => D.Foot + Dir * D.Width, Yaw => Arctan (Dir.Y, Dir.X),
              Mirrored => D.Along.X * D.Inward.Y - D.Along.Y * D.Inward.X < 0.0);
   end Stable_Leaf;

   --  (over the ground: heights left out)
   function Seg_Pt (A, B, P : Vec3) return Float is
      Dx : constant Float := B.X - A.X;
      Dy : constant Float := B.Y - A.Y;
      L2 : constant Float := Dx * Dx + Dy * Dy;
      T  : constant Float :=
        (if L2 < 1.0e-9 then 0.0 else Float'Max (0.0, Float'Min (1.0, ((P.X - A.X) * Dx + (P.Y - A.Y) * Dy) / L2)));
   begin
      return Sqrt ((A.X + Dx * T - P.X) ** 2 + (A.Y + Dy * T - P.Y) ** 2);
   end Seg_Pt;
   function Side (A, B, P : Vec3) return Float is ((B.X - A.X) * (P.Y - A.Y) - (B.Y - A.Y) * (P.X - A.X));

   function Clear_Of (L : Leaf_Line; A, B : Vec3) return Float is
   begin
      if Side (L.Hinge, L.Tip, A) * Side (L.Hinge, L.Tip, B) < 0.0 and then Side (A, B, L.Hinge) * Side (A, B, L.Tip) < 0.0 then
         return 0.0;
      end if;
      return Float'Min (Float'Min (Seg_Pt (L.Hinge, L.Tip, A), Seg_Pt (L.Hinge, L.Tip, B)),
                        Float'Min (Seg_Pt (A, B, L.Hinge), Seg_Pt (A, B, L.Tip)));
   end Clear_Of;

end Castle.Doors;
