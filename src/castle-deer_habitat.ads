with Castle.Dims;
with Castle.Hash;
with Castle.Maps;
with Castle.Math;

--  The original families on the unedited land. Site numbers belong
--  to sectors, even when a sector has no suitable home.
package Castle.Deer_Habitat is
   Sector_M : constant := 64;
   Sites_Across : constant := Castle.Dims.Size_M / Sector_M;
   Max_Sites : constant := Sites_Across * Sites_Across;
   subtype Site_Id is Positive range 1 .. Max_Sites;
   Initial_Size : constant := 5;
   subtype Member_Id is Positive range 1 .. Initial_Size;

   type Footprints is array (Member_Id) of Castle.Math.Vec3;
   type Site is record
      Present : Boolean := False;
      Seed    : Castle.Hash.U64 := 0;
      Centre  : Castle.Math.Vec3 := (0.0, 0.0, 0.0);
      Feet    : Footprints := [others => (0.0, 0.0, 0.0)];
      Graze   : Footprints := [others => (0.0, 0.0, 0.0)];
   end record;
   type Range_Map is array (Site_Id) of Site;

   Separation_M : constant := 58.0;  --  minimum between centres
   procedure Survey (W : Castle.Maps.World; Sites : out Range_Map);
   --  W must be fully generated, including the deposits index.
   --  The caller owns the result. Nothing depends on loaded stacks.

   function At_Point (X, Y : Float) return Site_Id;
   --  From the southwest corner, X first, clamped at the map edge.
end Castle.Deer_Habitat;
