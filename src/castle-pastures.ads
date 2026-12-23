--  A grazed enclosure abutting a level apron. Distances are measured from
--  the edge of the hard standing, in the local frame of the enclosure.
package Castle.Pastures with Pure is
   --  Keep the surveyed top where possible. Allow a quarter metre of
   --  relief for every half metre clear of doors, wheel tracks and sills.
   function Ground_Row (Survey, Apron : Integer; Clear_M : Float) return Integer is
     (declare
         Limit : constant Natural := Integer (Float'Floor (Float'Max (0.0, Clear_M) * 2.0));
      begin
         Integer'Max (Apron - Limit, Integer'Min (Apron + Limit, Survey)));
end Castle.Pastures;
