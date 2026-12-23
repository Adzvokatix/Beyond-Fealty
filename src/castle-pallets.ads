with Castle.Math; use Castle.Math;
with Castle.Poses; use Castle.Poses;

--  A bound load leaves the shoulder and opens away from the foot
--  of a sleeping place. All positions are in the bed's walking frame.
package Castle.Pallets is
   Unbind : constant := 0.45;

   function Rest (Feet, Toward : Vec3; Tuck_M : Float := 0.0) return Frame;
   --  X points towards the feet. Y runs across the sleeper.

   function Reach (Worker : Vec3; Bed : Frame) return Vec3;
   --  A mark within reach of the worker for opening the first tie.

   type Opening is record
      Mat, Roll : Frame;
      Laid : Boolean;
   end record;
   function Unroll (Bed : Frame; Contact : Vec3; Share, Progress : Float) return Opening;
end Castle.Pallets;
