with Ada.Numerics;
with Castle.Colony;

--  A turned hovel's detached mesh, footprint and all its separate props
--  must use the same pivot as the builder and the pointer. A street
--  cottage turns about its doorway, a lake hut about its middle.
function Castle.Render.Hovel_Turn
  (V : Castle.Colony.House_View; Force : Boolean := False) return Turn
is
   use Castle.Colony;
   use type Castle.Buildings.Bay_End;
   Along : constant Vec3 := V.Corner (2) - V.Corner (1);
   Sign  : constant Float := (if V.Bay = Castle.Buildings.Left_Bay then -1.0 else 1.0);
   Edge  : constant Bay_Edge :=
     (if V.Bay = Castle.Buildings.No_Bay then No_Edge
      elsif Sign * Along.X < 0.0 then Low_X
      elsif Sign * Along.X > 0.0 then High_X
      elsif Sign * Along.Y < 0.0 then Low_Y else High_Y);
   X0, Y0 : Float := Float'Last;
   X1, Y1 : Float := Float'First;
begin
   for C of V.Corner loop
      X0 := Float'Min (X0, C.X);  X1 := Float'Max (X1, C.X);
      Y0 := Float'Min (Y0, C.Y);  Y1 := Float'Max (Y1, C.Y);
   end loop;
   return (X0 => X0 - 0.5, Y0 => Y0 - 0.5, X1 => X1 + 0.5, Y1 => Y1 + 0.5, Z0 => V.Corner (1).Z,
           Pivot => V.Pivot, Radians => (if Force and then V.Turn = 0.0 then Ada.Numerics.Pi / 4.0 else V.Turn),
           Margin => 0.5, Floor => Castle.Blocks.Footpath,
           Laid => V.Phase not in Ground | Flooring, Bay => Edge, Fitted => V.Fitted);
end Castle.Render.Hovel_Turn;
