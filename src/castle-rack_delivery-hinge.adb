with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Castle.Poses;

--  One hinge for the timber, the two rods and the worker's hands.
--  Fold runs from upright at zero to the separated bundles at one.
function Castle.Rack_Delivery.Hinge
  (Rest : Site; Fold : Float; Behind, At_Store : Boolean) return Castle.Poses.Frame
is
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Y : constant Vec3 := Cross (Up, Rest.X);
   U : constant Float := Float'Min (1.0, 2.0 * Fold);
   Tilt : constant Float := U * U * (3.0 - 2.0 * U);
   --  At a wall the crew brace the top and separate the boards
   --  before the rod tips reach the wall. On the back approach
   --  they also slide the feet out, clear of the waiting pails.
   Angle : constant Float :=
     (if Behind then -0.48 elsif At_Store then 0.22 else Ada.Numerics.Pi * 0.5) * Tilt;
   Foot : constant Vec3 := Rest.Base + (if Behind then Y * (0.36 * Tilt) else (0.0, 0.0, 0.0));
begin
   return (Rest.X, Y * Cos (Angle) - Up * Sin (Angle), Y * Sin (Angle) + Up * Cos (Angle),
           Foot + Up * (0.30 * abs Sin (Angle)));
end Castle.Rack_Delivery.Hinge;
