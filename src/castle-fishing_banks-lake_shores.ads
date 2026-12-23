with Castle.Buildings;

--  A proposed fisherman's lot. The caller owns the choice of land,
--  existing claims and the walking region. Main thread, held ground only.
package Castle.Fishing_Banks.Lake_Shores is
   subtype Front_Way is Natural range 0 .. 7;   --  east, northeast, north, ...
   Lot_M         : constant := Float (Castle.Buildings.Lot_B) * 0.25;
   Hut_M         : constant := 5.5;    --  outside walls, 5 m clear inside
   Roof_M        : constant := 5.5;    --  headroom from the proposed floor
   Front_M       : constant := 1.0;    --  dry working strip beyond the lot
   Grade_B       : constant := Castle.Buildings.Max_Step_B;   --  high to low across the whole lot
   Front_Step_B  : constant := 1;      --  either side of the landing height
   Bank_Offset_M : constant := 6.5;    --  from centre, look within Radius_M
   Bank_Walk_M   : constant := 12.0;   --  a local walk, even round an obstacle

   type Verdict is
     (Suitable, Beyond_Map, Unheld, No_Lake, Running_Water, Thin_Water,
      High_Bank, Uneven_Bank, No_Cast, Wet_Site, Steep_Site, Obstruction,
      Moved, No_Approach, No_Return);
   function Feedback (Result : Verdict) return String;

   type Site is record
      Result : Verdict := No_Lake;
      Way    : Front_Way := 0;
      Centre : Castle.Math.Vec3;       --  metres, Z is the proposed floor
      U, V   : Castle.Math.Vec3;       --  along the front and inland
      Landing : Castle.Math.Vec3;      --  in front of a central door
      Stand  : Spot;
   end record;

   function Restore (Centre : Castle.Math.Vec3; Way : Front_Way; Stand : Spot) return Site;
   --  Reconstruct the exact frontage and landing before terrain is in.
   --  Moved rejects an impossible saved lot. Confirm after streaming.

   function Survey (W : Castle.Maps.World; X, Y : Float; Way : Front_Way;
                    Within : Castle.Nav.Region) return Site;
   --  Snap the player's centre to a block corner. Never move or turn
   --  the lot to make it fit. Suitable is geometric, not a path test.

   function Confirm (W : Castle.Maps.World; S : Site; Within : Castle.Nav.Region;
                     Built : Boolean := False) return Verdict;
   --  Test this exact lot and cast. Once occupied the lot itself is no
   --  longer vacant, so Built checks the frontage, landing and cast only.

   procedure Approach
     (W : Castle.Maps.World; S : Site; Within : Castle.Nav.Region;
      To_Water, To_Door : out Castle.Nav.Route; Result : out Verdict;
      Budget : Positive := 512; Built : Boolean := False);
   --  Confirm and test the short, dry walk from the landing and back.

   procedure Village_Access
     (W : Castle.Maps.World; S : Site; From : Castle.Math.Vec3; Within : Castle.Nav.Region;
      To_Hut, Home : out Castle.Nav.Route; Result : out Verdict;
      Budget : Positive := 12_000; Weight : Float := Castle.Nav.Heuristic_Weight;
      Built : Boolean := False);
   --  Check the village link separately, with ordinary walking rules.
   --  Budgets are per leg. Both routes are empty on failure.

   function Work_Footing
     (P : Castle.Math.Vec3; Within : Castle.Nav.Region; Row : out Integer) return Verdict;
   --  A worker's dry, unobstructed cell at P.X/Y beside the lot.
   --  On success Row is the standing height in quarter-metre blocks.
end Castle.Fishing_Banks.Lake_Shores;
