with Castle.Fisher_Huts;
with Castle.Math; use Castle.Math;
with Castle.Poses;

--  Installed fishing equipment in the finished hut. Main thread.
--  The caller owns every item and decides when the coals are hot.
package Castle.Hut_Fittings is
   subtype Hang_Count is Fisher_Huts.Hang_Count;
   subtype Hook_Id is Fisher_Huts.Hook_Id;
   subtype Pole_Id is Natural range 0 .. 2;    --  zero when the rest is vacant

   function Hook (P : Fisher_Huts.Plan; I : Hook_Id) return Vec3 renames Fisher_Huts.Hook;
   function At_Rail (P : Fisher_Huts.Plan; I : Hook_Id) return Vec3 renames Fisher_Huts.At_Rail;
   --  The contact at the lip of fish I, and the standing place
   --  along the same aisle as Rack_Stand. Face P.V.

   Parcel_Half_M : constant := 0.10;
   procedure Put_Parcel (Base : Castle.Poses.Frame; Progress : Float := 0.0);
   function Parcel_Base (P : Fisher_Huts.Plan; Progress : Float) return Vec3;
   function Parcel_Grip (Progress : Float) return Vec3;
   --  Base.O at the underside of the load. X runs along the shoulder.
   --  Set it down at (P.U, P.V, Up, Parcel_Base (P, Progress)), then
   --  raise Progress to 1 for the same cold, empty rack as Put. Grip
   --  is relative to the fixed P.Smoking_Rack, in the same axes.

   procedure Put_Fish (Lip : Castle.Poses.Frame);
   --  A single fish between the hand and the hook or beside a dropped rod.

   procedure Put_Loose (Place : Vec3; Count : Hang_Count; Hand : Vec3 := (others => 0.0);
                        Heading : Float := 0.0; Right_Handed : Boolean := True; Lift : Float := 0.0);
   --  Place is the ground beneath the rod's grip. The recoverer's
   --  free hand takes the same fish when the pole starts to rise.

   procedure Put (P : Fisher_Huts.Plan; Rack : Boolean := False;
                  Fish : Hang_Count := 0; Active : Boolean := False;
                  Rest : Boolean := False; Pole : Pole_Id := 0);
   --  Rack includes its empty hooks. Active adds the embers.
   --  A rod on the rest is the assigned tackle slot. Pass zero as soon
   --  as the hand owns it. Nothing is drawn for an absent fixture.
end Castle.Hut_Fittings;
