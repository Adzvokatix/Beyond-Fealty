--  Clearance for a paid hovel build on a surveyed lake lot. All
--  coordinates except the frame columns and stand-off are metres.
package Castle.Fisher_Huts.Worksites is
   function In_Pad (F : Castle.Buildings.House; U, V : Integer) return Boolean;
   --  Call in the unturned integer frame, within Buildings.Drawn_Box
   --  with margin Buildings.Apron_B. The pad includes the apron. There
   --  is no street spur and the public landing stays beyond it.

   function Ladder_Foot (P : Plan; Rear : Boolean; Stand_Off_B : Float) return Vec3;
   --  First choice under either eave, at the nominal pad height. Pass
   --  Colony.Stand_Off_B. The stance is outside the levelling work.

   type Verdict is (Clear, Unheld, Landing_Blocked, Front_Blocked, Rear_Blocked);
   function Access_To_Work
     (P : Plan; Within : Castle.Nav.Region; Stand_Off_B : Float;
      Budget : Positive := 512) return Verdict;
   --  Check both trips before committing a build. Use the real dry
   --  footholds and keep clear of the future frame, even on a vacant
   --  lot. Budget per leg. Main thread, like the shore survey.
end Castle.Fisher_Huts.Worksites;
