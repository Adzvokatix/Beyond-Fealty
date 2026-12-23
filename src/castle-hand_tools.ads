with Castle.Bodies; use Castle.Bodies;
with Castle.Equipment; use Castle.Equipment;
with Castle.Math; use Castle.Math;
with Castle.Poses; use Castle.Poses;

--  Work at the rack, the food stores and the hearth. The pose and
--  the attached props are evaluated from the same colony step.
package Castle.Hand_Tools is
   procedure Reach (R : Rig; P : in out Pose; Dom : Side; Work : Hand_Work);
   function Hearth_Fuel (F : Frames; Dom : Side; Inward : Vec3) return Frame;
   function Sickle_Edge (Grip : Frame) return Vec3;
   function Gathering_Stems (Work : Hand_Work) return Boolean is
     (Work.Kind = Reap_Straw and then Work.Progress >= 0.30);
   function In_Hand (F : Frames; Heading : Float; Dom : Side; Work : Hand_Work) return Frame;
   --  In_Hand places the origin at the lower palm for the pick and
   --  through the dowel held by the drawing hand for the bucket.
   function Pick_Point (Grip : Frame) return Vec3;
   function Stone_At_Rail (Held, Rest : Frame; Clear_Z : Float; Work : Hand_Work; J : Positive) return Frame
     with Pre => Work.Kind in Rail_Stones and then J <= Work.Amount;
   --  Both palms with whole fish at a cart's long side, out over the board
   --  and back. Aboard is 0 with the fish in the palms and 1 once they lie
   --  on the bed. Cart is the ground under its middle, Across the level way
   --  over its side. Castle.Fish_Stock.Pass draws the fish: Amount is 0.
   function Over_Side (Feet, Across, Cart : Vec3; Aboard : Float) return Hand_Work;
   Grounded : constant := 0.24;
   Taken : constant := 0.46;
   function Released (W : Hand_Work) return Float;
   function Holding_Crock (Work : Hand_Work) return Boolean is
     (Work.Kind in Crock_Work and then Released (Work) = 0.0);
   function Holding_Tray (Work : Hand_Work) return Boolean is
     (Work.Kind in Stone_Handling and then (Work.Kind /= Lay_Stone or else Work.Progress < Grounded));
   function Width (Food : Ingredient) return Float is (case Food is when Red_Meat | River_Fish => 0.10,
                                                        when Honey => 0.092, when others => 0.15);
   function Stir_Point (Work : Hand_Work) return Vec3;
   function Lifting (Work : Hand_Work) return Boolean is
     (Work.Kind = Service_Tool or else (Work.Kind = Take_Tool and then Work.Progress >= 0.55));
   function Off_Peg (Work : Hand_Work) return Boolean is
     (Work.Kind = Unhook_Tool and then Work.Progress >= 0.55);
   function Held (Work : Hand_Work) return Boolean is
     (Work.Kind in Return_Tool | Hang_Tool | Give_Tool | Carry_Tool | Strike_Stone | Dip_Bucket | Reap_Straw
      or else Lifting (Work) or else Off_Peg (Work));
   --  A porter setting out for water holds the empty pail by its
   --  bail. A spare bucket in an older, mixed kit stays on the belt.
   function Holds_Pail (Gear : Kit; Full : Boolean) return Boolean is
     (Gear (Bucket) and then (Full or else Gear = Kit'[Bucket => True, others => False]));
   procedure Show (F : Frames; Heading : Float; Dom : Side; Work : Hand_Work; Gear : Kit;
                   Building, Drawing_Water : Boolean);
end Castle.Hand_Tools;
