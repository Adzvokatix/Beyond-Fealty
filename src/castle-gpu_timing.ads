with Interfaces.C;

--  A query is read several frames after issue. A clock reading returned
--  in place of a duration can dwarf the entire wait, even on a slow GPU.
package Castle.GPU_Timing is
   function Sample_Ms (Ns : Interfaces.C.unsigned_long_long; Since_Issue : Duration;
                       Previous : Float) return Float is
     (if Float (Ns) / 1.0E6 <= Float (Since_Issue) * 1_000.0 + 1.0
      then Float (Ns) / 1.0E6 else Previous);
   --  Allow a millisecond for the two clocks' resolution.
end Castle.GPU_Timing;
