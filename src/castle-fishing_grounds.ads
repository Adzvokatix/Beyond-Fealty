with Castle.Fishing_Banks;
with Castle.Maps;
with Castle.Math;
with Castle.Nav;

--  Permission to fish at exact places, kept by the caller. A free
--  slot has Count = 0. Withdrawing it never renumbers other grounds.
package Castle.Fishing_Grounds is
   Max_Grounds : constant := 16;
   subtype Ground_Id is Positive range 1 .. Max_Grounds;
   subtype Rod_Id is Positive range 1 .. 2;
   type Ground is record
      X, Y  : Float := 0.0;                   --  original anchor, metres
      Count : Natural range 0 .. 2 := 0;
      Rods  : Castle.Fishing_Banks.Places;
   end record;
   type Grounds is array (Ground_Id) of Ground;

   type Outcome is (Granted, Refused, Overlap, Full, No_Return, Unmarked);
   type Decision is record
      Result : Outcome := Unmarked;
      Reason : Castle.Fishing_Banks.Finding := Castle.Fishing_Banks.Ready;
   end record;
   function Feedback (D : Decision) return String;

   function Valid (List : Grounds) return Boolean;
   --  Structural checks only, including separation. Safe before any
   --  stacks are loaded. The caller checks IDs while reading them.

   procedure Mark
     (List : in out Grounds; W : Castle.Maps.World; X, Y : Float;
      Origin : Castle.Math.Vec3; Within : Castle.Nav.Region;
      Id : out Natural; D : out Decision; Budget : Positive := 12_000);
   --  Add in the first free slot. On failure Id = 0 and List is intact.
   --  Check both walks for each rod. Budget is per leg.

   procedure Withdraw (List : in out Grounds; Id : Ground_Id);
   --  The caller handles anyone already assigned to these rods.

   function Check_Access
     (List : Grounds; Id : Ground_Id; Rod : Rod_Id; W : Castle.Maps.World;
      Origin : Castle.Math.Vec3; Within : Castle.Nav.Region;
      Budget : Positive := 12_000) return Decision;
   --  Recheck only the recorded cast, including both walks.
end Castle.Fishing_Grounds;
