with Castle.Caravan; use Castle.Caravan;
with Castle.Equipment;
with Castle.Math; use Castle.Math;

--  One exposed load. A second worker may approach for the next trip.
--  Counts here locate spares already counted by the settlement. They
--  never mint a tool, change its owner or reset its service interval.
package Castle.Rack_Delivery is
   subtype Pails is Rack_Load range Pail_1 .. Pail_4;
   subtype Timber is Rack_Load range Outer_Posts .. Lower_Sill;
   type Stage is (Established, Unloading, Folding, Moving, Installed);
   type Site is record
      Base : Vec3 := (0.0, 0.0, 0.0);
      X : Vec3 := (1.0, 0.0, 0.0);
   end record;
   type Quantities is array (Rack_Load) of Natural;
   type Shipment is record
      Phase : Stage := Established;       --  older saves and starts without a team
      Origin, Target : Site;
      Items : Quantities := [others => 0];
      Next : Rack_Load := Rack_Load'First;
      Hand, Relief : Natural := 0;
      Loose : Vec3 := (0.0, 0.0, 0.0);   --  only for a dropped load
   end record;

   function Pack (Stock : Equipment.Counts; Destination : Site;
                  From : Site := (others => <>)) return Shipment;
   function Pending (S : Shipment) return Boolean is (S.Phase in Unloading | Folding | Moving);
   function Standing (S : Shipment) return Boolean is (not Pending (S) or else S.Next > Lower_Sill);
   function Handles (S : Shipment; T : Equipment.Tool) return Boolean is
     (Standing (S) or else (S.Phase /= Folding and then Equipment."=" (T, Equipment.Bucket) and then S.Next > Pail_1));
   function Packed (S : Shipment; T : Equipment.Tool) return Natural;
   function At_Source (S : Shipment; K : Rack_Load) return Boolean is
     (Pending (S) and then K >= S.Next and then S.Items (K) > 0
      and then (K /= S.Next or else S.Loose.Z = 0.0));
   function More (S : Shipment) return Boolean is
     (for some K in Rack_Load => K > S.Next and then S.Items (K) > 0);
   procedure Finish (S : in out Shipment);
   function Valid (S : Shipment; Stock : Equipment.Counts) return Boolean;
   --  Stage a flat stack in the order it came off. The pegs and the
   --  working bucket sit clear of the boards until the rails go up.
   function Set_Down (Where : Site; K : Rack_Load) return Vec3;
   --  Pails stand within reach of the same working position but
   --  outside the arc swept by the rising sill.
   function Pail_At (Where : Site; K : Pails) return Vec3;
   function Folded_At (Where : Site; K : Rack_Load) return Vec3;
end Castle.Rack_Delivery;
