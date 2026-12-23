with Castle.Deer;
with Castle.Deer_Habitat;
with Castle.Hash;
with Castle.Maps;
with Castle.Math; use Castle.Math;

--  The original population of this map. An undisturbed family can be read
--  at any time from its patch and the clock. No per-tick work, no observer
--  state, and no collision or path queries on unstreamed ground.
package Castle.Deer_Ranges is
   package Habitat renames Castle.Deer_Habitat;

   procedure Prepare (W : Castle.Maps.World);
   function Ready return Boolean;
   function World_Seed return Castle.Hash.U64;
   function Count return Natural;
   function Occupied (Id : Habitat.Site_Id) return Boolean;
   function Centre (Id : Habitat.Site_Id) return Vec3;
   function Family (Id : Habitat.Site_Id) return Castle.Hash.U64;

   procedure Nearby (X, Y, Radius : Float; Visit : not null access procedure (Id : Habitat.Site_Id));
   --  Visit the occupied centres in the circle, in stable sector order.

   type Animal is record
      Seed : Castle.Hash.U64;
      Feet : Vec3;
      Facing : Float;
      Act : Castle.Deer.Standing_Mode;
      Male : Boolean;
      Born : Long_Float;
   end record;
   function At_Hour (Id : Habitat.Site_Id; I : Habitat.Member_Id; Hours : Long_Float) return Animal;
   function Class_At (Male : Boolean; Born, Hours : Long_Float) return Castle.Deer.Class;
end Castle.Deer_Ranges;
