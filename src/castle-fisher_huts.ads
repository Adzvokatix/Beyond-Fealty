with Castle.Angling_Geometry;
with Castle.Buildings;
with Castle.Fishing_Banks.Lake_Shores;
with Castle.Math; use Castle.Math;
with Castle.Nav;
with Castle.Poses;

--  Tier one. A single workplace and sleeping place on a chosen lake
--  lot. This describes a building, never an order, worker or inventory.
package Castle.Fisher_Huts is
   type Plan is record
      Frame : Castle.Buildings.House;
      Centre, U, V : Vec3;
      Threshold, Landing, Inside : Vec3;
      Bed, Bed_Stand : Vec3;
      Rod, Rod_Stand : Vec3;
      Smoking_Rack, Rack_Stand : Vec3;
      Hearth, Hearth_Stand : Vec3;
   end record;

   function Design (S : Castle.Fishing_Banks.Lake_Shores.Site) return Plan;
   --  Requires a suitable survey. All points in world metres, including
   --  those on a diagonal. U along the front, V inland. Bed is the mat
   --  centre with its pillow towards +V. Rod is the butt of an upright
   --  pole. The smoke frame runs along U. All four fittings are optional.
   --  Landing is the surveyed outdoor walk cell. Inside and the four
   --  stands are fixed walking targets on the level floor.

   subtype Hang_Count is Natural range 0 .. 5;
   subtype Hook_Id is Hang_Count range 1 .. Hang_Count'Last;
   Hook_Pitch_M : constant := 0.22;
   Hang_M : constant := 1.185;
   Front_M : constant := 0.296;
   function Across (I : Hook_Id) return Float is (Float (I - 3) * Hook_Pitch_M);
   function Hook (P : Plan; I : Hook_Id) return Vec3 is
     (P.Smoking_Rack + P.U * Across (I) - P.V * Front_M + Vec3'(0.0, 0.0, Hang_M));
   function At_Rail (P : Plan; I : Hook_Id) return Vec3 is (P.Rack_Stand + P.U * Across (I));
   function On_Hook (P : Plan; I : Hook_Id) return Castle.Poses.Frame;
   --  Stand at At_Rail facing V. The same frame takes the fish at
   --  the end of the lift and holds it on the iron after the hand leaves.

   function Parcel_Approach (P : Plan) return Vec3 is (P.Threshold - P.V * 1.125);
   --  Line up the long load outside, then walk straight to Inside.
   function Parcel_Feet (P : Plan) return Vec3 is
     (P.Rack_Stand + P.U * (Hook_Pitch_M * 0.5) + P.V * 0.025);
   --  Set the cold rack down between the centre and next hook. Face V.

   --  Keep the worker in the aisle when making the bed. Move only
   --  the resting pallet and the sleeping pose back to the pillow.
   Pallet_Tuck_M : constant := 1.05 - 1.58;
   function Bed_Frame (P : Plan) return Castle.Poses.Frame;
   function Rod_Frame (P : Plan; Which : Castle.Angling_Geometry.Slot) return Castle.Poses.Frame;
   function Rod_Feet (P : Plan; Right_Handed : Boolean) return Vec3;
   --  A single rod on a 10 cm sill. Give the same slot to Rod_Frame
   --  and the tackle pose. Rod_Stand is the right-handed approach.

   type Stage_Counts is array (Castle.Buildings.Stage) of Natural;
   type Bill is record
      Work : Stage_Counts := [others => 0];
      Earth, Timber, Daub, Thatch : Natural := 0;
      Logs, Sheaves : Natural := 0;
   end record;

   function Schedule (P : Plan; Planks_Per_Log, Thatch_Per_Sheaf : Positive) return Bill;
   --  Work counts the non-air operations of Buildings.Blueprint (P.Frame)
   --  in execution order by stage. Earth is floor beating. Roof dressing
   --  costs work alone. As for a hovel, measure levelling, hauling and
   --  any retaining stone separately on the actual ground.

   type Fitting is (Pallet, Pole, Smoke_Frame, Fire_Bed);
   type Fixtures is array (Fitting) of Boolean;
   function Footprint (P : Plan; Item : Fitting) return Castle.Nav.Kept_Corners;
   function Walking (P : Plan; Installed : Fixtures := [others => False]) return Castle.Nav.Drawn_House;
   --  Submit once the frame stands. Keeps the real terrain, doorway and
   --  clearances. Only installed fittings are obstacles.
end Castle.Fisher_Huts;
