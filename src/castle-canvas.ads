--  The pitched canvas, its four uprights and the standing room around
--  them. Distances in metres along (X) and across (Y) the ridge.
package Castle.Canvas with Pure is
   Depth     : constant := 2.14;
   Spacing   : constant := 0.915;
   Inset     : constant := 0.60;
   Edge      : constant := 0.04;
   Clearance : constant := 0.20;
   Guy_X     : constant := 0.35;
   Guy_Y     : constant := 0.31;
   Post_X    : constant := Depth / 2.0 - Inset;
   --  Lower the roof before rolling bedding. Keep each roll in its
   --  own bay until the last one can be stacked under the poles.
   Roof_Down : constant := 0.70;
   type Bed_Rolls is array (1 .. 4) of Boolean;
   function Rolled_At (Slot, Places : Positive) return Float is
     (Roof_Down + 0.20 * Float (Slot) / Float (Places));
   function Post_Y (Places : Positive) return Float is
     (Float (Places) * Spacing / 2.0 - Edge);
end Castle.Canvas;
