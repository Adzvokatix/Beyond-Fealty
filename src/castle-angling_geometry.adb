package body Castle.Angling_Geometry is
   Mid : constant := 1.185;   --  opposite sides of the same right post
   function Along (Which : Slot) return Float is
     (Mid + (if Which = 1 then -0.030 else 0.030));

   function On_Sill (Base : Frame; Behind : Boolean) return Frame is
     (if Behind then (Base.X * (-1.0), Base.Y * (-1.0), Base.Z,
                      Base.O + Base.X * (2.0 * Mid) + Base.Y * 0.10)
      else Base);

   function Rack_Grip (Base : Frame; Which : Slot) return Vec3 is
     (Base.O + Base.X * Along (Which) - Base.Y * 0.09 + Base.Z * (0.10 + Balance_M));

   function Rack_Feet (Base : Frame; Which : Slot; Right_Handed : Boolean) return Vec3 is
     (Base.O + Base.X * (Along (Which) + (if Right_Handed then -0.20 else 0.20)) - Base.Y * (0.09 + 0.28));

   function On_Ground (At_P : Vec3; Which : Slot) return Frame is
      F : Frame := ((0.0, 1.0, 0.0), (0.0, 0.0, -1.0), (-1.0, 0.0, 0.0), (0.0, 0.0, 0.0));
   begin
      F.O := At_P + (0.0, 0.0, 0.08) - Rack_Grip (F, Which);
      return F;
   end On_Ground;

   function Ground_Feet (At_P : Vec3; Right_Handed : Boolean; Opposite : Boolean := False) return Vec3 is
      D : constant Vec3 := (0.18, (if Right_Handed then 0.58 else -0.58), 0.0);
   begin
      return (if Opposite then At_P + D else At_P - D);
   end Ground_Feet;
end Castle.Angling_Geometry;
