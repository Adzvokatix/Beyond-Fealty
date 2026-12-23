with Castle.Bodies;
with Castle.Math; use Castle.Math;
with Castle.Poses;

--  Timber, thatch and fieldstone as they lie in one stockpile place.
package Castle.Piles is
   type Goods is (Logs, Sheaves, Stones);
   type Bed is record
      Centre : Vec3;
      Turn, Length, Width : Float;
      Sheltered : Boolean;
   end record;

   --  A temporary stack inside a hovel's front wall. Door is the
   --  centre of the opening at the exterior face. Across and Inward
   --  are unit vectors. Left and Right are metres to the two ends.
   function By_Door (Door, Across, Inward : Vec3; Left, Right : Float; Kind : Goods) return Bed;

   --  Use the same place for the last jar drawn and the one lifted.
   Hive_Boards_M : constant := 0.08;
   Jar_Grip_M : constant := 0.108;
   function Hive_Offset (Number : Positive; Turn : Float; Honey : Boolean) return Vec3;

   Stones_Per_Tier : constant := 16;
   Stone_Rise : constant := 0.15;
   function Stone_Height (Count : Natural) return Float is
     (Stone_Rise * Float ((Count + Stones_Per_Tier - 1) / Stones_Per_Tier));

   --  Centre the end of a sheaf on its underside, as it will ride
   --  on the shoulder. In storage its knot points out to one side.
   function Upright (Sheaf : Castle.Poses.Frame) return Castle.Poses.Frame is
     ((Sheaf.X, Sheaf.Z * (-1.0), Sheaf.Y, Sheaf.O + (Sheaf.Z - Sheaf.Y) * 0.125));

   --  Bring an upper log out along the shoulder. For low loads the
   --  worker squares up to the end and can step a little either way.
   High_M : constant := 1.05;
   function Stand (Piece : Castle.Poses.Frame; Ground_Z : Float; Facing : Vec3;
                   Hand : Castle.Bodies.Side; Shift : Float := 0.0) return Vec3;

   --  Each log and stone has its own place. Straw is tied in the same
   --  loads as on the cart, the last tie drawn tight around a part load.
   --  Adding or removing a load leaves all earlier full loads in place.
   function Place (On_Bed : Bed; Kind : Goods; N : Positive; Fullness : Float := 1.0)
                   return Castle.Poses.Frame;

   --  Handle the loose end of a straw stack. The moving bundle can
   --  consist of part of one tie or the end of two consecutive ties.
   --  Full and Part describe what to draw alongside it in this frame.
   type Shares is record
      Full : Natural;
      Part, Moving : Float range 0.0 .. 1.0;
      Shared : Boolean;  --  taking part of one tie in its own slot
   end record;
   function Divide (Total, Amount, Bundle : Positive; Joined : Float) return Shares
     with Pre => Amount <= Integer'Min (Total, Bundle) and then Joined in 0.0 .. 1.0;

   type Ties is record
      Full : Natural;
      Part : Float range 0.0 .. 1.0;
      Moving : Castle.Poses.Frame;
   end record;
   function Untie (On_Bed : Bed; Total, Amount, Bundle : Positive; At_Stack : Float) return Ties
     with Pre => Amount <= Integer'Min (Total, Bundle) and then At_Stack in 0.0 .. 1.0;

end Castle.Piles;
