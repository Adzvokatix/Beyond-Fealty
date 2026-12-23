with Castle.Math; use Castle.Math;
with Castle.Equipment;
with Castle.Nav;

--  Local metres from the bench. X goes towards the back wall, Y away
--  from the side wall. Either handedness is possible on a turned street.
package Castle.Workrooms is
   package EQ renames Castle.Equipment;
   type Plan is record
      Origin, X, Y : Vec3;
      Rear : Float;
   end record;
   function Place (P : Plan; X, Y : Float) return Vec3 is (P.Origin + P.X * X + P.Y * Y);

   --  The two new walls end in shared jambs. Their ends are equally
   --  far apart along each axis, so the lintel always crosses at 45°.
   Side : constant := -0.625;
   Front : constant := -1.325;
   Near_Jamb : constant := 0.075;
   Screen : constant := 1.65;
   Far_Jamb : constant := Front + Screen - Near_Jamb;
   Half_Post : constant := 0.075;
   function Rack_X (P : Plan) return Float is ((Far_Jamb + P.Rear) * 0.5);
   Rack_Y : constant := Screen - 0.285;

   subtype Fitting is EQ.Project range EQ.Raise_Screen .. EQ.Fit_Log_Rack;
   function Footprint (P : Plan; Job : Fitting) return Castle.Nav.Kept_Corners;
   function Installed (R : EQ.Room_Stage; Job : Fitting) return Boolean is
     (case Job is
         when EQ.Raise_Screen => R in EQ.Screened .. EQ.Enclosed,
         when EQ.Frame_Passage => R in EQ.Partitioned .. EQ.Enclosed,
         when EQ.Fit_Log_Rack => R in EQ.Racked .. EQ.Enclosed);
   function Target (P : Plan; Job : Fitting) return Vec3 is
     (case Job is
         when EQ.Raise_Screen => Place (P, Rack_X (P), Screen),
         when EQ.Frame_Passage => Place (P, Front, Near_Jamb),
         when EQ.Fit_Log_Rack => Place (P, Rack_X (P), Rack_Y));
   function Stance (P : Plan; Job : Fitting) return Vec3 is
     (case Job is
         when EQ.Raise_Screen => Place (P, Rack_X (P), Screen - 0.70),
         when EQ.Frame_Passage => Place (P, Front, Near_Jamb + 0.70),
         when EQ.Fit_Log_Rack => Place (P, Rack_X (P), Rack_Y - 0.70));

   subtype Shelf is EQ.Rack_Count range 1 .. EQ.Rack_Count'Last;
   function Log_Base (P : Plan; K : Shelf) return Vec3 is
     (Target (P, EQ.Fit_Log_Rack) + (0.0, 0.0, 0.225 + 0.45 * Float (K - 1)));

   --  A roof running down from an eave shelters long wood outside.
   --  The rack backs on the wall. Both trades stand outside its posts.
   type Eave is (No_Space, Left_Wall, Right_Wall, Rear_Wall);
   type Store_Stage is (Planned, Frame_Log, Framed, Roof_Straw, Covered);
   type Timber_Store is record
      Wall : Eave := No_Space;
      Stage : Store_Stage := Planned;
      Logs : EQ.Rack_Count := 0;
   end record;
   --  Dismantling returns loose deliveries and stock. Fitted members
   --  are already part of the building.
   function Loose_Logs (S : Timber_Store) return Natural is (S.Logs + Boolean'Pos (S.Stage = Frame_Log));
   function Loose_Straw (S : Timber_Store) return Natural is (Boolean'Pos (S.Stage = Roof_Straw));
   type Store_Plan is record
      Wall : Eave := No_Space;
      Root, Along, Outward : Vec3;
      Height : Float := 0.0;
   end record;
   Half_Span : constant := 1.125;
   Projection : constant := 0.875;
   function Place (P : Store_Plan; X, Y : Float) return Vec3 is (P.Root + P.Along * X + P.Outward * Y);
   function Stock (P : Store_Plan) return Vec3 is (Place (P, 0.0, 0.53));
   function Log_Base (P : Store_Plan; K : Shelf) return Vec3 is
     (Place (P, 0.0, (if K = 1 then 0.426 else 0.51)) + (0.0, 0.0, (if K = 1 then 0.11 else 0.40)));
   function Approach (P : Store_Plan) return Vec3;
   function Footprint (P : Store_Plan) return Castle.Nav.Kept_Corners is
     ([Place (P, -1.0, 0.0), Place (P, 1.0, 0.0), Place (P, 1.0, 0.75), Place (P, -1.0, 0.75)]);
   function Obstacle (P : Store_Plan) return Castle.Nav.Footprint is
     ((Place (P, 0.0, 0.375), P.Along, 1.20, 0.575));
end Castle.Workrooms;
