with Castle.Math; use Castle.Math;
with Castle.Poses; use Castle.Poses;

--  Shared by the walking order and the drawing. Supply the frame
--  from On_Sill to both the grip and the foot calculation.
package Castle.Angling_Geometry is
   subtype Slot is Positive range 1 .. 2;
   Rod_M : constant := 1.84;
   Balance_M : constant := 0.78;
   function On_Sill (Base : Frame; Behind : Boolean) return Frame;
   --  Behind if the usual working side (-Y) would face a wall.
   function Rack_Grip (Base : Frame; Which : Slot) return Vec3;
   function Rack_Feet (Base : Frame; Which : Slot; Right_Handed : Boolean) return Vec3;

   --  At_P is the ground beneath the balance point. Change the
   --  approach side, never the resting pole, if the way is blocked.
   function On_Ground (At_P : Vec3; Which : Slot) return Frame;
   function Ground_Feet (At_P : Vec3; Right_Handed : Boolean; Opposite : Boolean := False) return Vec3;
end Castle.Angling_Geometry;
