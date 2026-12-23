with Castle.Maps;
with Castle.Math;
with Castle.Nav;

--  A hunter at a stream or river, on ground held by the caller.
--  Main thread only. No request here loads or wakes a stack.
package Castle.Fishing_Banks is
   type Finding is
     (Ready, Off_Map, Unknown, No_Water, Wrong_Water, Too_Shallow,
      Too_High, Too_Steep, No_Room, Changed, No_Path);
   function Feedback (Result : Finding) return String;

   Radius_M      : constant := 3.0;   --  about the indicated walking cell
   Min_Depth_M   : constant := 0.25;
   Max_Drop_M    : constant := 1.0;
   Step_Back_M   : constant := 0.5;
   Separation_M  : constant := 1.5;   --  between the two swept lines
   Hand_M        : constant := 1.05;  --  height of the grip
   Hand_Ahead_M  : constant := 0.20;
   Rod_M         : constant := 1.8;
   Sweep_M       : constant := 2.4;
   Head_M        : constant := 1.75;

   type Spot is record
      Feet, Head, Target : Castle.Math.Vec3;   --  metres, target on the surface
      Kind       : Castle.Maps.Water_Kind := Castle.Maps.Dry;
      Depth_M    : Float := 0.0;              --  least under the float
      Downstream : Castle.Maps.Flow_Dir := Castle.Maps.Flow_Dir'First;
   end record;
   type Places is array (1 .. 2) of Spot;
   type Bank is record
      Result : Finding := No_Water;
      Count  : Natural range 0 .. 2 := 0;
      Rods   : Places;
   end record;

   function Possible (X, Y : Float; Place : Spot) return Boolean;
   --  Could this geometry have come from this anchor? No terrain
   --  required. Use Confirm before relying on the present ground.

   function Apart (A, B : Spot; Same_Bank : Boolean := True) return Boolean;
   --  Clear of the other cast, from step back to rod tip and float.
   --  A pair from the same bank must also face in like directions.

   function Survey (W : Castle.Maps.World; X, Y : Float; Within : Castle.Nav.Region) return Bank;
   --  The anchor may be on either side of the waterline. Ready gives
   --  one or two geometrically sound places. Check access separately.

   function Confirm (W : Castle.Maps.World; Place : Spot; Within : Castle.Nav.Region) return Finding;
   --  Recheck only this spot after an edit. Changed means the same
   --  cast is still possible but the recorded geometry has moved.

   procedure Approach
     (W : Castle.Maps.World; From : Castle.Math.Vec3; Place : Spot; Within : Castle.Nav.Region;
      Way : out Castle.Nav.Route; Result : out Finding; Budget : Positive := 12_000);
   --  Confirm and test a route within the same region. A partial route
   --  or a route to a nearby substitute floor never counts as access.

private
   --  Common measurements for the lake shore. Coordinates are walking
   --  cells, heights are in metres except for ground rows Lo and Hi.
   function On_Map (X, Y : Float) return Boolean;
   function Cell (P : Float) return Integer;
   function Middle (I : Integer) return Float;
   function Held (X, Y : Integer; Within : Castle.Nav.Region) return Boolean;
   function Sound_Cast (X, Y : Float; Place : Spot; Still : Boolean) return Boolean;
   --  Permanent geometry only. Lake and running-water orders remain separate.

   type Reading is record
      Seen    : Boolean := False;
      Status  : Finding := Unknown;
      Lo, Hi  : Integer := 0;
      Wet     : Boolean := False;
      Source  : Boolean := False;
      Depth   : Float := 0.0;
      Low, High, Level : Float := 0.0;
   end record;
   function Read (X, Y : Integer; Within : Castle.Nav.Region;
                  Allow_Path : Boolean := True; Clear_To : Natural := 0) return Reading;
   --  When asked, check each quarter-metre column from its own floor
   --  up to but excluding Clear_To, including shrubs and branches.

   --  Only the lake child supplies Lake_Test. It needs one cast facing
   --  away from a particular lot and connected to open lake water.
   function Probe (W : Castle.Maps.World; X, Y : Float; Within : Castle.Nav.Region;
                   Exact : access constant Spot := null;
                   Lake_Test : access function (P : Spot) return Finding := null) return Bank;
end Castle.Fishing_Banks;
