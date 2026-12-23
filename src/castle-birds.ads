with Castle.Maps;
with Castle.Math; use Castle.Math;

--  A handful of birds over the woods, to be looked at and nothing more
--  (John, 2026-12-22).  Each flies its own round above one piece of
--  woodland (Castle.Flora.Forest_Density), beating its wings for a while
--  and then gliding, and leans into its turn.  They are no part of the
--  walking map, the saves, the colony, the streaming, the stores or
--  picking, and nothing here changes the world it is given.  Where each
--  one is follows from the world, the eye and the clock alone (Survey).
package Castle.Birds is

   Max_Birds  : constant := 6;       --  the most in one survey
   Reach_M    : constant := 400.0;   --  how far from the eye, across the ground, a round may be centred
                                     --  (metres): a bird much further off is a speck
   Full_Light : constant := 0.08;    --  sine of the sun's elevation for full visibility
   Max_Bank   : constant := 0.6;     --  the most a bird leans, either way (rad),
   Max_Wing   : constant := 0.9;     --  and the most either half of a wing swings, up or down (rad)

   type Bird is record
      Where   : Vec3;           --  the middle of its body, world metres
      Heading : Float := 0.0;   --  the way it flies (radians from +X toward +Y, -pi .. pi)
      Bank    : Float := 0.0;   --  rolled, right wing down (rad): above 0 in a right-hand turn
      Wing    : Float := 0.0;   --  both wings up from level at the shoulder (rad): below 0 when they are down
      Tip     : Float := 0.0;   --  and the outer half of each up from the inner: it trails the beat
      Size    : Float := 1.0;   --  the share of its full size it is drawn at (above 0, to 1): it dwindles
                                --  toward the edge of the survey and either end of the day, so that none
                                --  comes or goes at a stroke
   end record;

   type Bird_Slots is array (1 .. Max_Birds) of Bird;
   type Bird_List is record
      Count : Natural range 0 .. Max_Birds := 0;
      Items : Bird_Slots;       --  1 .. Count are in the air
   end record;

   function Survey (W : Castle.Maps.World; Eye : Vec3; Seconds : Long_Float; Sun_Height : Float) return Bird_List;
   --  Up to Max_Birds within Reach_M of the eye, nearest woodland
   --  centres first. Sun_Height comes from the season's light clock
   --  (Castle.Climate.Sun_Height). Nothing is visible below the horizon.
   --  Seconds drives flight and can be held still or run backwards.
   --  The same arguments always give the same birds, and nothing is kept
   --  between calls.  While Eye stays where it is, bird I is the same bird
   --  from one time to the next, so its flight can be followed and checked.

   procedure Submit (W : Castle.Maps.World; Eye : Vec3; Seconds : Long_Float; Sun_Height : Float);
   --  The birds of that Survey into Castle.Figures for this frame (after
   --  Castle.Serfs.Submit, which begins the frame's figures, and best after
   --  everything else).  It remembers the land it has read, so only new
   --  ground within reach of Eye is ever looked at.  As the frame's figures
   --  run short the birds dwindle and then are left out: the last of them
   --  are for everyone else.  The first bird drawn takes one look slot, for
   --  good.  Main thread only.

   function Count return Natural;
   --  How many birds the last Submit put there; 0 before the first.

end Castle.Birds;
