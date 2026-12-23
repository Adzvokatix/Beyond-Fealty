with Castle.Math;   use Castle.Math;
with Castle.Colony;

--  A door's leaf: when it is wanted open, how it swings and where it then
--  lies, worked out from the points handed in.  Nothing here reads the
--  colony or draws: the game hands it the places it draws things at, and a
--  check or the runner the colony's own, so that what is counted is the
--  rule that is drawn.  A leaf is drawn only (John, 2026-11-17: "Add doors
--  and animations to buildings"): its doorway stays open to walk through.
--
--  **The stable's leaf** (John, 2026-11-27: "the stable needs a leaf at it's
--  entrance too").  First values of mine, his to tune: one leaf the width
--  of the entrance on the yard (Castle.Colony.Stable_Doorway: 1.5 m by
--  2.25 m), hung from the jamb at the doorway's foot, which is the one on
--  the zone's edge, away from the doorway onto the pen, and swung into the
--  entry way to lie along its outer wall.  Open while one of the band is
--  within Near_M of the doorway's middle, as at a hovel, or a horse is
--  within Horse_Near_M of it that is led by its halter or that stands in
--  the yard or in the building (Horse_Opens: one in the pen, which begins
--  1.75 m from the doorway's middle beside the building's corner, does not
--  open it through the wall).
package Castle.Doors is

   Near_M       : constant := 1.3;     --  one of the band this near a doorway's middle opens its leaf
   Swing_S      : constant := 0.45;    --  drawn seconds to open, or to shut
   Full_Rad     : constant := 1.75;    --  open: a little past square, back toward the wall inside
   Reach_Z_M    : constant := 1.5;     --  and within this of its floor's height
   Horse_Near_M : constant := 2.3;     --  a horse's middle this near the stable's entrance opens its leaf
                                       --  (a led horse's middle is Castle.Colony.Horse_Back_M behind its leader)

   type Point_List is array (Positive range <>) of Vec3;

   function Middle (D : Castle.Colony.Doorway_View) return Vec3;
   --  The doorway drawn turned by Radians about Pivot (a building drawn turned; 0: as it stands).
   function Turned (D : Castle.Colony.Doorway_View; Pivot : Vec3; Radians : Float) return Castle.Colony.Doorway_View;

   --  Whether a horse opens the stable's leaf at all: one in hand, or one standing in the yard or the building.
   function Horse_Opens (In_Hand : Boolean; Part : Castle.Colony.Stable_Part) return Boolean is
     (In_Hand or else Castle.Colony."=" (Part, Castle.Colony.Yard) or else Castle.Colony."=" (Part, Castle.Colony.Building));

   --  The leaf is wanted open: People are the living of the band, Horses the horses that open it (Horse_Opens).
   function Wanted (D : Castle.Colony.Doorway_View; People, Horses : Point_List) return Boolean;

   --  How far open a leaf is (0 shut .. 1 open), moved on by Seconds toward what is wanted; and the angle
   --  it is then drawn at (eased).
   procedure Swing (Open : in out Float; Want : Boolean; Seconds : Float);
   function Angle (Open : Float) return Float;

   --  The stable's leaf as it lies when Open: from its hinge to its free edge, on the floor.
   type Leaf_Line is record
      Hinge    : Vec3 := (0.0, 0.0, 0.0);
      Tip      : Vec3 := (0.0, 0.0, 0.0);
      Yaw      : Float := 0.0;                --  the way it runs from its hinge (radians)
      Mirrored : Boolean := False;            --  which look hangs there (Castle.Props.Stable_Leaf)
   end record;
   function Stable_Leaf (D : Castle.Colony.Doorway_View; Open : Float) return Leaf_Line;

   --  How near the leaf's line comes to the line from A to B, or to P, over the ground (metres; 0: they cross).
   function Clear_Of (L : Leaf_Line; A, B : Vec3) return Float;
   function Clear_Of (L : Leaf_Line; P : Vec3) return Float is (Clear_Of (L, P, P));

end Castle.Doors;
