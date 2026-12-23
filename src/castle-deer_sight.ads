with Castle.Deer;
with Castle.Deer_Habitat;
with Castle.Hash;
with Castle.Herds;
with Castle.Math; use Castle.Math;

--  The renderer and pointer share this view. Local numbers are the hunt
--  slots themselves. The extra slots exist for observing distant families
--  only and are never passed to a hunter or written into a settlement.
package Castle.Deer_Sight is
   Max_Groups : constant := 8;
   Max_View : constant := Castle.Herds.Max_Deer + Max_Groups * Castle.Deer_Habitat.Initial_Size;
   Look_M : constant := 96.0;

   type Sighting is record
      Present : Boolean := False;
      Seed : Castle.Hash.U64 := 0;
      Feet : Vec3;
      Facing : Float := 0.0;
      Kind : Castle.Deer.Class := Castle.Deer.Doe;
      Activity : Castle.Deer.Standing_Mode := Castle.Deer.Idle;
      Size : Natural := 0;
      Alarmed : Boolean := False;
   end record;

   procedure Clear;
   procedure Survey (X, Y, Radius : Float; Hours : Long_Float;
                     Available : access function (P : Vec3) return Boolean := null);
   --  Read only nearby sectors. A streamed view may defer a group until
   --  the walking surface under every hoof has arrived.
   function Last return Natural;
   function Present (K : Positive) return Boolean;
   function Read (K : Positive; Blend : Float := 1.0) return Sighting;
end Castle.Deer_Sight;
