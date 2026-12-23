with Castle.Buildings;
with Castle.Math; use Castle.Math;
with Castle.Workrooms;

--  Home fittings measured from the front left wall post, in blocks.
--  Keep the eating place even before a carpenter brings its furniture.
package Castle.Domestic is
   type Site is record
      U, V : Float;
   end record;
   type Plan is record
      Table, Hearth : Site;
   end record;

   --  Half extents of the packed earth bed, in metres.
   Hearth_X : constant := 0.45;
   Hearth_Y : constant := 0.35;

   function Layout (F : Castle.Buildings.House) return Plan;

   --  Tend from the aisle once the passage return is in place.
   function Workshop_Stance (Fire : Vec3; Room : Castle.Workrooms.Plan) return Vec3;

   --  Family workshop. Slots 1 and 3 have room for the adults' metre
   --  wide shelves. Keep the standing places a metre off their wall,
   --  sliding the straw closer to it where the aisle needs the space.
   type Sleeping_Row is record
      Along_Left : Boolean;
      First : Site;
      Tuck_M : Float;
   end record;
   function Workshop_Row (F : Castle.Buildings.House) return Sleeping_Row;
   function Standing_Place (Row : Sleeping_Row; Slot : Positive) return Site;
end Castle.Domestic;
